import logging
import re
from typing import Any, Dict, List, Optional
import httpx
from sqlalchemy import desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.anime import Anime
from app.models.character import Character, VoiceActor
from app.schemas.voice_actor import (
    VoiceActorDetailResponse,
    VoiceActorRoleItem,
    VoiceActorSocialLink,
)

logger = logging.getLogger(__name__)

ANILIST_STAFF_QUERY = """
query ($name: String, $id: Int) {
  Staff(id: $id, search: $name) {
    id
    name {
      full
      native
    }
    image {
      large
      medium
    }
    description(asHtml: false)
    gender
    dateOfBirth {
      year
      month
      day
    }
    age
    homeTown
    yearsActive
    favourites
    siteUrl
    characterMedia(page: 1, perPage: 35, sort: POPULARITY_DESC) {
      edges {
        characterRole
        characters {
          id
          name {
            full
          }
          image {
            medium
          }
        }
        node {
          id
          title {
            romaji
            english
          }
          coverImage {
            large
            medium
          }
          format
          seasonYear
          averageScore
        }
      }
    }
  }
}
"""


class VoiceActorService:

    @staticmethod
    def _extract_social_links(site_url: Optional[str], description: Optional[str]) -> List[VoiceActorSocialLink]:
        links: List[VoiceActorSocialLink] = []
        seen_urls = set()

        if site_url and site_url not in seen_urls:
            links.append(VoiceActorSocialLink(site="AniList Profile", url=site_url, icon="globe"))
            seen_urls.add(site_url)

        if not description:
            return links

        # Extract markdown links: [Label](url) to capture specific blogs and agency profiles
        md_matches = re.findall(r'\[([^\]]+)\]\((https?://[^)]+)\)', description)
        for label, raw_url in md_matches:
            lbl_low = label.lower().strip()
            url_low = raw_url.lower().strip()
            if any(d in url_low for d in ["twitter.com", "x.com", "instagram.com", "youtube.com", "anilist.co", "wikipedia.org"]):
                continue
            if "blog" in lbl_low or any(b in url_low for b in ["ameblo.jp", "lineblog.me", "note.com", "blog."]):
                if raw_url not in seen_urls:
                    links.append(VoiceActorSocialLink(site="Blog", url=raw_url, icon="article"))
                    seen_urls.add(raw_url)
            elif any(k in lbl_low for k in ["profile", "agency", "office", "official site"]):
                if raw_url not in seen_urls:
                    links.append(VoiceActorSocialLink(site="Official Site", url=raw_url, icon="link"))
                    seen_urls.add(raw_url)

        # Twitter / X pattern
        tw_matches = re.findall(r'(?:https?://)?(?:www\.)?(?:twitter\.com|x\.com)/([a-zA-Z0-9_]+)', description, re.IGNORECASE)
        for handle in tw_matches:
            if handle.lower() not in {"intent", "share", "home", "search"}:
                url = f"https://x.com/{handle}"
                if url not in seen_urls:
                    links.append(VoiceActorSocialLink(site="Twitter / X", url=url, icon="twitter"))
                    seen_urls.add(url)

        # Instagram pattern
        ig_matches = re.findall(r'(?:https?://)?(?:www\.)?instagram\.com/([a-zA-Z0-9_.]+)', description, re.IGNORECASE)
        for handle in ig_matches:
            if handle.lower() not in {"p", "reel", "stories", "explore"}:
                url = f"https://instagram.com/{handle}"
                if url not in seen_urls:
                    links.append(VoiceActorSocialLink(site="Instagram", url=url, icon="instagram"))
                    seen_urls.add(url)

        # YouTube pattern
        yt_matches = re.findall(r'https?://(?:www\.)?youtube\.com/(?:c/|channel/|user/|@)?([a-zA-Z0-9_\-]+)', description, re.IGNORECASE)
        for match in yt_matches:
            url = f"https://youtube.com/@{match}"
            if url not in seen_urls:
                links.append(VoiceActorSocialLink(site="YouTube", url=url, icon="youtube"))
                seen_urls.add(url)

        # Fallback for any other official / agency URLs
        web_matches = re.findall(r'https?://[^\s<>"\'\)]+', description)
        for raw_url in web_matches:
            low = raw_url.lower()
            if any(d in low for d in ["twitter.com", "x.com", "instagram.com", "youtube.com", "anilist.co", "wikipedia.org"]):
                continue
            if raw_url not in seen_urls:
                links.append(VoiceActorSocialLink(site="Official Site", url=raw_url, icon="link"))
                seen_urls.add(raw_url)

        return links

    @staticmethod
    def _clean_bio(raw: Optional[str]) -> Optional[str]:
        if not raw:
            return None
        # Remove markdown spoiler / html
        clean = re.sub(r'~!.*?~!', '', raw, flags=re.DOTALL)
        clean = re.sub(r'<[^>]+>', '', clean)

        # Remove pure markdown link lines (e.g. [Profile](url) | [Twitter](url) | [Blog](url))
        link_line_re = re.compile(r'^\s*(?:\[[^\]]+\]\([^\)]+\)\s*(?:[|/•·-]\s*)?)+$')
        lines = clean.split('\n')
        filtered = [line for line in lines if not link_line_re.match(line.strip())]
        clean = '\n'.join(filtered)

        # In-text markdown links: [Saki Nakajima](url) -> Saki Nakajima
        clean = re.sub(r'\[([^\]]+)\]\([^\)]+\)', r'\1', clean)

        # Clean markdown bold/italic tags and excess newlines
        clean = re.sub(r'[*_]{2}', '', clean)
        clean = re.sub(r'\n{3,}', '\n\n', clean)
        return clean.strip() or None

    @classmethod
    async def get_voice_actor_detail(
        cls,
        db: AsyncSession,
        identifier: str,
    ) -> Optional[VoiceActorDetailResponse]:
        """Fetch comprehensive voice actor profile, biographical details, socials, and all voiced works."""
        clean_id = identifier.strip()

        local_va: Optional[VoiceActor] = None
        target_name = clean_id

        # 1. Lookup in local database
        if clean_id.isdigit():
            stmt = select(VoiceActor).where(VoiceActor.id == int(clean_id))
            local_va = (await db.execute(stmt)).scalar_one_or_none()
            if local_va:
                target_name = local_va.name_full
        else:
            stmt = select(VoiceActor).where(func.lower(VoiceActor.name_full) == clean_id.lower()).limit(1)
            local_va = (await db.execute(stmt)).scalar_one_or_none()
            if local_va:
                target_name = local_va.name_full

        # 2. Query all local anime and characters voiced by this person
        local_roles_stmt = (
            select(Anime, Character, VoiceActor)
            .join(Character, Character.anime_id == Anime.id)
            .join(VoiceActor, VoiceActor.character_id == Character.id)
            .where(func.lower(VoiceActor.name_full) == target_name.lower())
            .order_by(desc(Anime.popularity))
        )
        local_rows = (await db.execute(local_roles_stmt)).all()

        roles_dict: Dict[int, VoiceActorRoleItem] = {}
        for anime_row, char_row, va_row in local_rows:
            if anime_row.id not in roles_dict:
                roles_dict[anime_row.id] = VoiceActorRoleItem(
                    anime_id=anime_row.id,
                    anilist_id=anime_row.anilist_id,
                    anime_title=anime_row.title_english or anime_row.title_romaji,
                    anime_cover=anime_row.cover_image_large or anime_row.cover_image_medium,
                    character_name=char_row.name_full,
                    character_image=char_row.image_url,
                    role_type=char_row.role or "MAIN",
                    format=anime_row.format,
                    year=anime_row.season_year,
                    score=anime_row.avg_score,
                )

        # 3. Query AniList Staff GraphQL via UpstreamRequestManager (with Redis Cache)
        from app.config import settings
        from app.core.cache import cache_service
        from app.services.sync.http_pool import http_pool
        from app.services.sync.request_manager import RequestPriority, upstream_request_manager

        anilist_staff_data: Optional[Dict[str, Any]] = None
        cache_key = f"va_anilist_staff:{clean_id.lower()}"
        cached_staff = await cache_service.get_json(cache_key)
        if isinstance(cached_staff, dict):
            anilist_staff_data = cached_staff
        else:
            try:
                async def _fetch_staff():
                    client = http_pool.get_client("anilist")
                    variables: Dict[str, Any] = (
                        {"id": int(clean_id)}
                        if (clean_id.isdigit() and not local_va)
                        else {"name": target_name}
                    )
                    return await client.post(
                        settings.ANILIST_GRAPHQL_URL,
                        json={"query": ANILIST_STAFF_QUERY, "variables": variables},
                        timeout=8.0,
                    )

                resp = await upstream_request_manager.execute(
                    "anilist",
                    _fetch_staff,
                    priority=RequestPriority.INTERACTIVE,
                    dedupe_key=cache_key,
                    action_name="voice_actor_staff",
                    timeout=8.0,
                )
                if resp.status_code == 200:
                    anilist_staff_data = (resp.json().get("data") or {}).get("Staff")
                    if anilist_staff_data:
                        await cache_service.set_json(cache_key, anilist_staff_data, ttl_seconds=604800)
            except Exception as e:
                logger.warning(f"Failed querying AniList Staff for {target_name}: {e}")

        # If voice actor was not found locally or on AniList, return None
        if not local_va and not anilist_staff_data and not roles_dict:
            return None

        # Build combined biographical fields
        va_id = local_va.id if local_va else (int(clean_id) if clean_id.isdigit() else 1)
        name_full = target_name
        name_native: Optional[str] = None
        image_url: Optional[str] = local_va.image_url if local_va else None
        language = local_va.language if local_va else "Japanese"
        bio: Optional[str] = None
        age: Optional[int] = None
        date_of_birth: Optional[str] = None
        hometown: Optional[str] = None
        gender: Optional[str] = None
        years_active: Optional[str] = None
        favorites: Optional[int] = None
        social_links: List[VoiceActorSocialLink] = []

        if anilist_staff_data:
            name_obj = anilist_staff_data.get("name") or {}
            name_full = name_obj.get("full") or name_full
            name_native = name_obj.get("native")

            img_obj = anilist_staff_data.get("image") or {}
            if img_obj.get("large"):
                image_url = img_obj["large"]
            elif img_obj.get("medium") and not image_url:
                image_url = img_obj["medium"]

            bio = cls._clean_bio(anilist_staff_data.get("description"))
            age = anilist_staff_data.get("age")
            hometown = anilist_staff_data.get("homeTown")
            gender = anilist_staff_data.get("gender")
            favorites = anilist_staff_data.get("favourites")

            y_active = anilist_staff_data.get("yearsActive")
            if isinstance(y_active, list) and y_active:
                years_active = f"{y_active[0]}-present" if len(y_active) == 1 else f"{y_active[0]}-{y_active[-1]}"

            dob_obj = anilist_staff_data.get("dateOfBirth") or {}
            if dob_obj.get("year"):
                dob_parts = [str(dob_obj["year"])]
                if dob_obj.get("month"):
                    dob_parts.append(f"{dob_obj['month']:02d}")
                if dob_obj.get("day"):
                    dob_parts.append(f"{dob_obj['day']:02d}")
                date_of_birth = "-".join(dob_parts)

            social_links = cls._extract_social_links(
                anilist_staff_data.get("siteUrl"),
                anilist_staff_data.get("description"),
            )

            # Process AniList characterMedia
            media_edges = (anilist_staff_data.get("characterMedia") or {}).get("edges") or []
            for edge in media_edges:
                if not isinstance(edge, dict):
                    continue
                node = edge.get("node") or {}
                node_id = node.get("id")
                chars = edge.get("characters") or []
                char_first = chars[0] if chars and isinstance(chars[0], dict) else {}

                c_name = (char_first.get("name") or {}).get("full") or "Character"
                c_img = (char_first.get("image") or {}).get("medium")

                t_obj = node.get("title") or {}
                a_title = t_obj.get("english") or t_obj.get("romaji") or "Anime"
                c_obj = node.get("coverImage") or {}
                a_cover = c_obj.get("large") or c_obj.get("medium")

                # Match with local anime if present
                local_match_id = None
                if node_id:
                    matched_anime = (
                        await db.execute(select(Anime.id).where(Anime.anilist_id == node_id))
                    ).scalar_one_or_none()
                    if matched_anime:
                        local_match_id = matched_anime

                role_key = local_match_id or f"ani_{node_id or a_title}"
                if role_key not in roles_dict:
                    score_val = (node.get("averageScore") / 10.0) if node.get("averageScore") else None
                    roles_dict[role_key] = VoiceActorRoleItem(
                        anime_id=local_match_id,
                        anilist_id=node_id,
                        anime_title=a_title,
                        anime_cover=a_cover,
                        character_name=c_name or "Voiced Character",
                        character_image=c_img,
                        role_type=edge.get("characterRole") or "MAIN",
                        format=node.get("format"),
                        year=node.get("seasonYear"),
                        score=score_val,
                    )

        # Fallback empty social links if none
        if not social_links and local_va:
            social_links.append(
                VoiceActorSocialLink(
                    site="AniTrack Cast Record",
                    url=f"https://anilist.co/search/staff?search={target_name}",
                    icon="person",
                )
            )

        return VoiceActorDetailResponse(
            id=va_id,
            name_full=name_full,
            name_native=name_native,
            image_url=image_url,
            language=language,
            bio=bio,
            age=age,
            date_of_birth=date_of_birth,
            hometown=hometown,
            gender=gender,
            years_active=years_active,
            favorites=favorites,
            social_links=social_links,
            roles=list(roles_dict.values()),
        )
