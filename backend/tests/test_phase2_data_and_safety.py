import asyncio
import json
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import event, func, select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

import app.db.database as db_module
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory, get_read_db
from app.main import app
from app.models.anime import Anime, AnimeGenre
from app.models.community import CommunityPoll, CommunityPollVote, FeedPost, PostComment
from app.models.source_log import ExternalSourceLog
from app.models.user import User
from app.services.goblin_service import GoblinService
from app.services.sync.source_logger import SourceLogger
from tests.conftest import TEST_DB_PATH, _override_get_db


@pytest.mark.asyncio
async def test_get_read_db_read_only_sqlite_uri_endpoints_succeed():
    """Verify get_read_db endpoints never execute SQLite INSERT/UPDATE/COMMIT even under ?mode=ro."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        user = User(
            email=f"ro_{uid}@example.com",
            username=f"ro_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        anime = Anime(
            anilist_id=int(uid[:6], 16) % 900000 + 410000,
            title_romaji=f"ReadOnly Safe Anime {uid}",
            format="TV",
            status="RELEASING",
            avg_score=8.5,
            popularity=50000,
            trending=900,
            age_rating=None,
            is_deleted=False,
        )
        db.add_all([user, anime])
        await db.commit()
        await db.refresh(user)
        tok = create_access_token({"sub": str(user.id), "role": "user"})

    ro_url = f"sqlite+aiosqlite:///{TEST_DB_PATH.as_posix()}"
    ro_engine = db_module._build_engine(ro_url)

    @event.listens_for(ro_engine.sync_engine, "do_connect")
    def _force_ro_uri(dialect, conn_rec, cargs, cparams):
        cargs[:] = [f"{TEST_DB_PATH.as_uri()}?mode=ro"]
        cparams["uri"] = True

    @event.listens_for(ro_engine.sync_engine, "connect")
    def _force_query_only(dbapi_conn, _conn_record):
        dbapi_conn.execute("PRAGMA query_only = ON")

    ro_factory = async_sessionmaker(
        bind=ro_engine,
        class_=AsyncSession,
        expire_on_commit=False,
        autocommit=False,
        autoflush=False,
    )

    async def _ro_get_read_db():
        async with ro_factory() as session:
            try:
                yield session
            except Exception:
                await session.rollback()
                raise
            finally:
                await session.close()

    headers = {"Authorization": f"Bearer {tok}"}
    app.dependency_overrides[get_read_db] = _ro_get_read_db
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            for path in (
                "/api/v1/notifications",
                "/api/v1/notifications/subscriptions",
                "/api/v1/anime?per_page=5",
                "/api/v1/anime/trending?local_only=true",
                "/api/v1/anime/featured",
                "/api/v1/anime/schedule?day_offset=0",
                "/api/v1/anime/new-episodes?per_page=5",
                "/api/v1/search/quick-index?limit=100",
                "/api/v1/search/discovery",
                "/api/v1/community/posts?per_page=5",
            ):
                res = await client.get(path, headers=headers)
                assert res.status_code == 200, f"{path} failed under ?mode=ro: {res.status_code} {res.text}"
    finally:
        app.dependency_overrides[get_read_db] = _override_get_db
        await ro_engine.dispose()


@pytest.mark.asyncio
async def test_search_and_vibe_filter_18_plus_and_soft_deleted_hidden():
    uid = uuid.uuid4().hex[:8]
    marker = f"Ph2Filter{uid}"
    async with async_session_factory() as db:
        safe = Anime(
            anilist_id=int(uid[:6], 16) % 900000 + 420000,
            title_romaji=f"{marker} Safe",
            format="TV",
            avg_score=8.9,
            popularity=40000,
            trending=999999,
            age_rating=None,
            is_deleted=False,
        )
        adult = Anime(
            anilist_id=int(uid[:6], 16) % 900000 + 430000,
            title_romaji=f"{marker} AdultFlag",
            format="OVA",
            avg_score=9.5,
            popularity=60000,
            trending=999998,
            age_rating="R18+",
            is_deleted=False,
        )
        hentai = Anime(
            anilist_id=int(uid[:6], 16) % 900000 + 440000,
            title_romaji=f"{marker} HentaiGenre",
            format="OVA",
            avg_score=9.4,
            popularity=55000,
            trending=999997,
            age_rating=None,
            is_deleted=False,
        )
        deleted = Anime(
            anilist_id=int(uid[:6], 16) % 900000 + 450000,
            title_romaji=f"{marker} Deleted",
            format="TV",
            avg_score=9.9,
            popularity=90000,
            trending=9999999,
            age_rating=None,
            is_deleted=True,
        )
        db.add_all([safe, adult, hentai, deleted])
        await db.commit()
        for a in (safe, adult, hentai, deleted):
            await db.refresh(a)
        db.add(AnimeGenre(anime_id=hentai.id, genre="Hentai"))
        db.add(AnimeGenre(anime_id=safe.id, genre="Action"))
        db.add(AnimeGenre(anime_id=adult.id, genre="Action"))
        await db.commit()

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Search with filter_18_plus=True excludes adult, hentai, and soft-deleted
        s_on = await client.get("/api/v1/search", params={"q": marker, "filter_18_plus": True})
        assert s_on.status_code == 200
        ids_on = {item["id"] for item in s_on.json()["items"]}
        assert safe.id in ids_on
        assert adult.id not in ids_on
        assert hentai.id not in ids_on
        assert deleted.id not in ids_on

        # 2. Search with filter_18_plus=False reveals 18+ titles, NEVER soft-deleted
        s_off = await client.get("/api/v1/search", params={"q": marker, "filter_18_plus": False})
        assert s_off.status_code == 200
        ids_off = {item["id"] for item in s_off.json()["items"]}
        assert safe.id in ids_off
        assert adult.id in ids_off
        assert hentai.id in ids_off
        assert deleted.id not in ids_off

        # 3. Suggestions obey filter_18_plus
        sug_on = await client.get(
            "/api/v1/search/suggestions",
            params={"q": marker, "limit": 10, "filter_18_plus": True},
        )
        assert sug_on.status_code == 200
        sug_ids = {item["id"] for item in sug_on.json()}
        assert adult.id not in sug_ids
        assert hentai.id not in sug_ids
        assert deleted.id not in sug_ids

        # 4. Vibe search excludes 18+ & soft-deleted when filter_18_plus=True
        vibe_res = await client.post(
            "/api/v1/search/vibe",
            json={"vibe": "action hype fight", "limit": 15, "filter_18_plus": True},
        )
        assert vibe_res.status_code == 200
        vibe_ids = {r["anime"]["id"] for r in vibe_res.json()["results"]}
        assert adult.id not in vibe_ids
        assert hentai.id not in vibe_ids
        assert deleted.id not in vibe_ids

        # 5. Featured hero never returns soft-deleted anime
        feat = await client.get("/api/v1/anime/featured")
        assert feat.status_code == 200
        assert all(slide["id"] != deleted.id for slide in feat.json())


@pytest.mark.asyncio
async def test_cached_search_writes_zero_source_logs_and_batches_local_logs():
    uid = uuid.uuid4().hex[:8]
    q = f"Ph2NoWrite{uid}"
    async with async_session_factory() as db:
        db.add(
            Anime(
                anilist_id=int(uid[:6], 16) % 900000 + 460000,
                title_romaji=f"{q} Local Hit",
                format="TV",
                popularity=50000,
                is_deleted=False,
            )
        )
        await db.commit()
        before = int(
            (
                await db.execute(
                    select(func.count(ExternalSourceLog.id)).where(
                        ExternalSourceLog.source == "local_db"
                    )
                )
            ).scalar()
            or 0
        )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        for _ in range(10):
            r = await client.get("/api/v1/search", params={"q": q})
            assert r.status_code == 200
    await asyncio.sleep(0.05)

    async with async_session_factory() as db:
        after_search = int(
            (
                await db.execute(
                    select(func.count(ExternalSourceLog.id)).where(
                        ExternalSourceLog.source == "local_db"
                    )
                )
            ).scalar()
            or 0
        )
    assert after_search == before

    # Explicit SourceLogger.log_local_query batching flushes in one batched transaction cleanly
    for i in range(5):
        SourceLogger.log_local_query(
            action="batch_probe",
            item_identifier=f"probe:{i}",
            latency_ms=1.0,
        )
    await asyncio.sleep(0.06)
    async with async_session_factory() as db:
        probe_count = int(
            (
                await db.execute(
                    select(func.count(ExternalSourceLog.id)).where(
                        ExternalSourceLog.action == "batch_probe"
                    )
                )
            ).scalar()
            or 0
        )
    assert probe_count == 5


@pytest.mark.asyncio
async def test_concurrent_single_choice_poll_and_counter_atomicity():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        author = User(
            email=f"poll_a_{uid}@example.com",
            username=f"poll_a_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        voter = User(
            email=f"poll_v_{uid}@example.com",
            username=f"poll_v_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        db.add_all([author, voter])
        await db.commit()
        await db.refresh(author)
        await db.refresh(voter)
        a_tok = create_access_token({"sub": str(author.id), "role": "user"})
        v_tok = create_access_token({"sub": str(voter.id), "role": "user"})

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        post_res = await client.post(
            "/api/v1/community/posts",
            headers={"Authorization": f"Bearer {a_tok}"},
            json={
                "post_type": "social",
                "status": "published",
                "title": "Single Choice Race",
                "body": "Pick A or B",
                "content_blocks": [{"id": "b1", "type": "paragraph", "text": "Vote"}],
                "poll": {
                    "question": "Pick one",
                    "allow_multiple": False,
                    "options": [{"label": "Opt A"}, {"label": "Opt B"}],
                },
            },
        )
        assert post_res.status_code == 201, post_res.text
        post_data = post_res.json()
        post_id = post_data["id"]
        poll_id = post_data["polls"][0]["id"]
        opt_a = post_data["polls"][0]["options"][0]["id"]
        opt_b = post_data["polls"][0]["options"][1]["id"]

        # Concurrent single-choice votes across different options by same user
        r1, r2 = await asyncio.gather(
            client.post(
                f"/api/v1/community/polls/{poll_id}/vote",
                headers={"Authorization": f"Bearer {v_tok}"},
                json={"option_ids": [opt_a]},
            ),
            client.post(
                f"/api/v1/community/polls/{poll_id}/vote",
                headers={"Authorization": f"Bearer {v_tok}"},
                json={"option_ids": [opt_b]},
            ),
        )
        assert r1.status_code == 200 and r2.status_code == 200

        async with async_session_factory() as db:
            votes = (
                await db.execute(
                    select(CommunityPollVote).where(
                        CommunityPollVote.poll_id == poll_id,
                        CommunityPollVote.user_id == voter.id,
                    )
                )
            ).scalars().all()
            poll_row = await db.get(CommunityPoll, poll_id)
            assert len(votes) == 1
            assert poll_row.total_votes == 1

        # Concurrent comment creates must increment comments_count atomically
        c_res = await asyncio.gather(
            *[
                client.post(
                    f"/api/v1/community/posts/{post_id}/comments",
                    headers={"Authorization": f"Bearer {v_tok}"},
                    json={"body": f"Concurrent comment {i}"},
                )
                for i in range(4)
            ]
        )
        assert all(c.status_code == 201 for c in c_res)
        async with async_session_factory() as db:
            p_row = await db.get(FeedPost, post_id)
            assert p_row.comments_count == 4


@pytest.mark.asyncio
async def test_goblin_score_tampering_rejected():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        user = User(
            email=f"gob_{uid}@example.com",
            username=f"gob_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)
        tok = create_access_token({"sub": str(user.id), "role": "user"})

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        consp_res = await client.get("/api/v1/goblin/conspiracy", headers={"Authorization": f"Bearer {tok}"})
        assert consp_res.status_code == 200, consp_res.text
        case_id = consp_res.json()["cases"][0]["id"]

        bad_combo = await client.post(
            f"/api/v1/goblin/conspiracy/cases/{case_id}/score",
            headers={"Authorization": f"Bearer {tok}"},
            json={"score": 500, "elapsed_seconds": 30, "max_combo": 99},
        )
        assert bad_combo.status_code == 422

        bad_score = await client.post(
            f"/api/v1/goblin/conspiracy/cases/{case_id}/score",
            headers={"Authorization": f"Bearer {tok}"},
            json={"score": 99999, "elapsed_seconds": 30, "max_combo": 1},
        )
        assert bad_score.status_code == 422

        ok_score = await client.post(
            f"/api/v1/goblin/conspiracy/cases/{case_id}/score",
            headers={"Authorization": f"Bearer {tok}"},
            json={"score": 650, "elapsed_seconds": 30, "max_combo": 2},
        )
        assert ok_score.status_code == 200, ok_score.text


@pytest.mark.asyncio
async def test_create_post_poll_rollback_and_delete_clears_pinned_post_and_bidirectional_block():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        adm = User(
            email=f"ph2adm_{uid}@example.com",
            username=f"ph2adm_{uid}",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        alice = User(
            email=f"ph2alice_{uid}@example.com",
            username=f"ph2alice_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        bob = User(
            email=f"ph2bob_{uid}@example.com",
            username=f"ph2bob_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        db.add_all([adm, alice, bob])
        await db.commit()
        for u in (adm, alice, bob):
            await db.refresh(u)
        adm_tok = create_access_token({"sub": str(adm.id), "role": "super_admin"})
        alice_tok = create_access_token({"sub": str(alice.id), "role": "user"})
        bob_tok = create_access_token({"sub": str(bob.id), "role": "user"})

    alice_h = {"Authorization": f"Bearer {alice_tok}"}
    bob_h = {"Authorization": f"Bearer {bob_tok}"}
    adm_h = {"Authorization": f"Bearer {adm_tok}"}
    orphan_title = f"OrphanCheck_{uid}"

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Configure blocked term for poll failure rollback check
        pol = await client.put(
            "/api/v1/admin/community/moderation-policy",
            headers=adm_h,
            json={"social_post_review_required": False, "blocked_post_terms": ["blocked_poll_word"]},
        )
        assert pol.status_code == 200

        bad_post = await client.post(
            "/api/v1/community/posts",
            headers=alice_h,
            json={
                "post_type": "social",
                "status": "published",
                "title": orphan_title,
                "body": "Clean post body",
                "poll": {
                    "question": "Contains blocked_poll_word",
                    "options": [{"label": "Yes"}, {"label": "No"}],
                },
            },
        )
        assert bad_post.status_code == 422

        async with async_session_factory() as db:
            orphan = (
                await db.execute(select(FeedPost).where(FeedPost.title == orphan_title))
            ).scalar_one_or_none()
            assert orphan is None

        # Create clean post + bidirectional block enforcement
        good_post = await client.post(
            "/api/v1/community/posts",
            headers=alice_h,
            json={
                "post_type": "social",
                "status": "published",
                "title": f"AlicePost_{uid}",
                "body": "Hello world",
            },
        )
        assert good_post.status_code == 201
        post_id = good_post.json()["id"]

        # Pin post to Alice profile then delete it -> pinned_post_id must clear
        pin_res = await client.post(
            f"/api/v1/community/posts/{post_id}/pin-to-profile",
            headers=alice_h,
            json={"pin": True},
        )
        assert pin_res.status_code == 200, pin_res.text

        # Alice blocks Bob -> Bob (blocked target) cannot read or interact with Alice's post
        blk = await client.post(f"/api/v1/community/users/{bob.id}/block", headers=alice_h)
        assert blk.status_code == 200 and blk.json()["blocked"] is True
        assert (await client.get(f"/api/v1/community/posts/{post_id}", headers=bob_h)).status_code == 404
        assert (
            await client.post(
                f"/api/v1/community/posts/{post_id}/comments",
                headers=bob_h,
                json={"body": "Blocked user comment"},
            )
        ).status_code == 403
        assert (
            await client.post(
                f"/api/v1/community/posts/{post_id}/interact",
                headers=bob_h,
                json={"kind": "like"},
            )
        ).status_code == 403

        # Delete pinned post -> users.pinned_post_id cleared
        del_res = await client.delete(f"/api/v1/community/posts/{post_id}", headers=alice_h)
        assert del_res.status_code == 204
        async with async_session_factory() as db:
            alice_row = await db.get(User, alice.id)
            assert alice_row.pinned_post_id is None
