import asyncio
import logging
import sys
import os

sys.path.insert(0, os.path.abspath("backend"))

from sqlalchemy import delete, select, text, update
from app.db.database import async_session_factory
from app.models.admin import EditorialCuration
from app.models.anime import Anime, AnimeGenre, AnimeImage, AnimeTag
from app.models.character import Character
from app.models.episode import Episode, EpisodeNote
from app.models.rating import AnimeRating
from app.models.streaming import StreamingLink
from app.models.watchlist import Watchlist

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("anitrack.merge_duplicates")


async def merge_orphan(db, orphan_id: int, canonical_id: int):
    logger.info("Merging orphan Anime #%d into canonical Anime #%d", orphan_id, canonical_id)

    # 1. Characters: delete duplicates or re-point
    res = await db.execute(select(Character).where(Character.anime_id == orphan_id))
    orphan_chars = res.scalars().all()
    res_canon_c = await db.execute(select(Character.name_full).where(Character.anime_id == canonical_id))
    canon_char_names = set(res_canon_c.scalars().all())

    for char in orphan_chars:
        if char.name_full in canon_char_names:
            await db.delete(char)
        else:
            char.anime_id = canonical_id

    # 2. Episodes: delete duplicates or re-point
    res = await db.execute(select(Episode).where(Episode.anime_id == orphan_id))
    orphan_eps = res.scalars().all()
    res_canon_e = await db.execute(select(Episode.number).where(Episode.anime_id == canonical_id))
    canon_ep_nums = set(res_canon_e.scalars().all())

    for ep in orphan_eps:
        if ep.number in canon_ep_nums:
            await db.delete(ep)
        else:
            ep.anime_id = canonical_id

    # 3. Genres: delete duplicates or insert missing for canonical
    res = await db.execute(select(AnimeGenre).where(AnimeGenre.anime_id == orphan_id))
    orphan_genres = res.scalars().all()
    res_canon_g = await db.execute(select(AnimeGenre.genre).where(AnimeGenre.anime_id == canonical_id))
    canon_genres = set(res_canon_g.scalars().all())

    for g in orphan_genres:
        if g.genre not in canon_genres:
            db.add(AnimeGenre(anime_id=canonical_id, genre=g.genre))
        await db.delete(g)

    # 4. Tags: delete duplicates or insert missing for canonical
    res = await db.execute(select(AnimeTag).where(AnimeTag.anime_id == orphan_id))
    orphan_tags = res.scalars().all()
    res_canon_t = await db.execute(select(AnimeTag.name).where(AnimeTag.anime_id == canonical_id))
    canon_tags = set(res_canon_t.scalars().all())

    for t in orphan_tags:
        if t.name not in canon_tags:
            db.add(AnimeTag(anime_id=canonical_id, name=t.name))
        await db.delete(t)

    # 5. Watchlist: re-point user watchlists or drop duplicate
    res_w = await db.execute(select(Watchlist).where(Watchlist.anime_id == orphan_id))
    orphan_watchlists = res_w.scalars().all()
    res_cw = await db.execute(select(Watchlist.user_id).where(Watchlist.anime_id == canonical_id))
    canon_user_ids = set(res_cw.scalars().all())

    for w in orphan_watchlists:
        if w.user_id in canon_user_ids:
            await db.delete(w)
        else:
            w.anime_id = canonical_id

    # 6. Ratings: re-point user ratings or drop duplicate
    res_r = await db.execute(select(AnimeRating).where(AnimeRating.anime_id == orphan_id))
    orphan_ratings = res_r.scalars().all()
    res_cr = await db.execute(select(AnimeRating.user_id).where(AnimeRating.anime_id == canonical_id))
    canon_rated_user_ids = set(res_cr.scalars().all())

    for r in orphan_ratings:
        if r.user_id in canon_rated_user_ids:
            await db.delete(r)
        else:
            r.anime_id = canonical_id

    # 7. Episode notes, Images, Curations, Streaming links: re-point to canonical
    await db.execute(update(EpisodeNote).where(EpisodeNote.anime_id == orphan_id).values(anime_id=canonical_id))
    await db.execute(update(AnimeImage).where(AnimeImage.anime_id == orphan_id).values(anime_id=canonical_id))
    await db.execute(update(EditorialCuration).where(EditorialCuration.anime_id == orphan_id).values(anime_id=canonical_id))
    await db.execute(update(StreamingLink).where(StreamingLink.anime_id == orphan_id).values(anime_id=canonical_id))

    # 8. Flush child entities
    await db.flush()

    # 9. Delete orphan Anime row
    await db.execute(delete(Anime).where(Anime.id == orphan_id))
    await db.flush()
    logger.info("Successfully merged orphan Anime #%d into canonical Anime #%d", orphan_id, canonical_id)


async def main():
    async with async_session_factory() as db:
        # Known legacy duplicate pairs (orphan_id, canonical_id)
        pairs = [
            (1437, 1796),  # Ao Haru Ride
            (1441, 1689),  # Blue Lock: Episode Nagi
            (1933, 1936),  # Chibikko Kaijuu Yadamon
            (1531, 1633),  # Shouwa Genroku Rakugo Shinjuu
        ]

        for orphan_id, canonical_id in pairs:
            # Verify both exist
            orphan = (await db.execute(select(Anime).where(Anime.id == orphan_id))).scalar_one_or_none()
            canonical = (await db.execute(select(Anime).where(Anime.id == canonical_id))).scalar_one_or_none()

            if orphan and canonical:
                await merge_orphan(db, orphan_id, canonical_id)
            else:
                logger.warning("Pair (%s, %s) skipped (orphan=%s, canonical=%s)", orphan_id, canonical_id, bool(orphan), bool(canonical))

        await db.commit()
        logger.info("All duplicate pairs successfully merged and committed.")


if __name__ == "__main__":
    asyncio.run(main())
