import uuid
import pytest
from httpx import ASGITransport, AsyncClient

from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.character import Character, VoiceActor
from app.services.voice_actor_service import VoiceActorService


def test_voice_actor_bio_cleaning_removes_link_rows_and_no_dollar1():
    # 1. Pure link row bio (Masayuki Katou / Hiroshi Shirokuma case)
    pure_link_raw = "[Profile](http://www.kenproduction.co.jp/member.php?mem=m49) | [Twitter](https://twitter.com/actkatokichi) | [Blog](https://ameblo.jp/actkatokichi-1972/)"
    cleaned_pure = VoiceActorService._clean_bio(pure_link_raw)
    assert cleaned_pure is None, "Bio consisting purely of external links should be cleaned to None"

    # 2. Mixed bio with standalone link bar, in-text link, and markdown (Satoshi Hino case)
    mixed_raw = """**Height:** 170 cm
**Skills:** English, kendo (1st dan)
**Agency:** Axl-One

[Blog](http://ameblo.jp/satoshi-hino) | [Profile](http://www.axl-one.com/talent/hino.html) | [Twitter](https://twitter.com/Hino_Satoshi_84) | [Instagram](https://www.instagram.com/hino_satoshi_84)

Married to voice actress [Saki Nakajima](https://anilist.co/staff/95329/Saki-Nakajima). He has also voiced many non-anime roles.

**Non-anime roles:**
-Phainon (Honkai: Star Rail)
"""
    cleaned_mixed = VoiceActorService._clean_bio(mixed_raw)
    assert cleaned_mixed is not None
    assert "$1" not in cleaned_mixed, "Cleaned bio MUST NOT contain literal '$1' regex artifacts"
    assert "Saki Nakajima" in cleaned_mixed, "In-text markdown link should be replaced with link label text"
    assert "[Saki Nakajima]" not in cleaned_mixed
    assert "https://anilist.co" not in cleaned_mixed
    assert "Profile | Twitter" not in cleaned_mixed, "Pure link row should be stripped"
    assert "Height: 170 cm" in cleaned_mixed


def test_voice_actor_social_links_extraction_full_coverage():
    desc = """
    [Agency Profile](http://www.axl-one.com/talent/hino.html)
    [Blog](http://ameblo.jp/satoshi-hino)
    https://twitter.com/Hino_Satoshi_84
    https://instagram.com/hino_satoshi_84
    https://www.youtube.com/@HinoChannel
    """
    links = VoiceActorService._extract_social_links("https://anilist.co/staff/95328", desc)
    sites = {l.site: l for l in links}

    assert "AniList Profile" in sites
    assert "Twitter / X" in sites
    assert sites["Twitter / X"].url == "https://x.com/Hino_Satoshi_84"
    assert "Instagram" in sites
    assert "YouTube" in sites
    assert "Blog" in sites
    assert sites["Blog"].icon == "article"
    assert "Official Site" in sites


@pytest.mark.asyncio
async def test_voice_actor_api_endpoint_integration():
    uid = uuid.uuid4().hex[:8]
    va_name = f"Granular VA {uid}"

    async with async_session_factory() as db:
        anime = Anime(
            title_romaji=f"VA Test {uid}",
            title_english=f"VA Test {uid}",
            episodes=24,
            status="FINISHED",
            format="TV",
            is_custom=True,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(anime)

        character = Character(
            anime_id=anime.id,
            name_full=f"Role {uid}",
            role="MAIN",
        )
        db.add(character)
        await db.commit()
        await db.refresh(character)

        va = VoiceActor(
            character_id=character.id,
            name_full=va_name,
            language="Japanese",
        )
        db.add(va)
        await db.commit()
        await db.refresh(va)

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        res = await client.get(f"/api/v1/voice-actors/{va.id}")
        assert res.status_code == 200
        data = res.json()
        assert data["name_full"] == va_name
        assert len(data["roles"]) == 1
        assert data["roles"][0]["character_name"] == f"Role {uid}"
