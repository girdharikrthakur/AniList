import pytest
import json
from unittest.mock import AsyncMock, patch
from sqlalchemy import select
from app.db.database import async_session_factory
from app.models.anime import Anime
from app.services.anime_service import AnimeService
from app.services.search_service import SearchService


@pytest.mark.asyncio
async def test_upsert_from_anilist_catches_all_fields():
    """Verify that upsert_from_anilist catches trailers, staff, synonyms, country, and age ratings."""
    sample_payload = {
        "id": 999901,
        "idMal": 888801,
        "title": {
            "romaji": "Test Shingeki no Hero",
            "english": "Attack on Hero",
            "native": "テスト進撃",
        },
        "description": "A battle for humanity.",
        "coverImage": {"large": "https://img.test/large.jpg", "medium": "https://img.test/med.jpg"},
        "bannerImage": "https://img.test/banner.jpg",
        "status": "RELEASING",
        "format": "TV",
        "episodes": 24,
        "duration": 24,
        "season": "FALL",
        "seasonYear": 2026,
        "startDate": {"year": 2026, "month": 10, "day": 1},
        "endDate": None,
        "averageScore": 88,
        "popularity": 150000,
        "trending": 12,
        "genres": ["Action", "Fantasy"],
        "tags": [{"name": "Super Power", "rank": 95, "isMediaSpoiler": False}],
        "source": "MANGA",
        "countryOfOrigin": "JP",
        "isAdult": False,
        "synonyms": ["AoH", "SnH", "Attack Hero"],
        "trailer": {
            "id": "dQw4w9WgXcQ",
            "site": "youtube",
            "thumbnail": "https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
        },
        "nextAiringEpisode": {
            "episode": 8,
            "airingAt": 1795400000,
            "timeUntilAiring": 3600,
        },
        "staff": {
            "edges": [
                {
                    "role": "Director",
                    "node": {
                        "id": 1234,
                        "name": {"full": "Tetsuro Shinkai", "native": "新海 哲朗"},
                        "image": {"large": "https://img.test/director.jpg"},
                    },
                },
                {
                    "role": "Music",
                    "node": {
                        "id": 5678,
                        "name": {"full": "Hiroyuki Sawano", "native": "澤野 弘之"},
                        "image": {"large": "https://img.test/sawano.jpg"},
                    },
                },
            ]
        },
        "characters": {
            "edges": [
                {
                    "role": "MAIN",
                    "node": {
                        "id": 101,
                        "name": {"full": "Eren Midoriya", "native": "エレン"},
                        "image": {"large": "https://img.test/eren.jpg"},
                        "favourites": 9999,
                    },
                    "voiceActors": [
                        {
                            "id": 201,
                            "name": {"full": "Yuki Kaji"},
                            "image": {"large": "https://img.test/kaji.jpg"},
                            "languageV2": "Japanese",
                        }
                    ],
                }
            ]
        },
        "studios": {
            "edges": [
                {
                    "isMain": True,
                    "node": {"id": 10, "name": "MAPPA Bones", "isAnimationStudio": True},
                }
            ]
        },
        "externalLinks": [
            {
                "site": "Crunchyroll",
                "url": "https://crunchyroll.com/series/attack-on-hero",
                "color": "#F47521",
                "type": "STREAMING",
            }
        ],
    }

    async with async_session_factory() as db:
        anime = await AnimeService.upsert_from_anilist(db, sample_payload, commit=True)
        assert anime.id is not None
        assert anime.anilist_id == 999901
        assert anime.title_english == "Attack on Hero"

        # Verify new media & metadata fields
        assert anime.trailer_url == "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
        assert anime.trailer_site == "youtube"
        assert anime.trailer_thumbnail == "https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg"
        assert anime.country_of_origin == "JP"
        assert anime.original_source == "MANGA"

        # Verify synonyms
        assert anime.synonyms_json is not None
        syns = json.loads(anime.synonyms_json)
        assert "AoH" in syns
        assert "SnH" in syns

        # Verify staff
        assert anime.staff_json is not None
        staff = json.loads(anime.staff_json)
        assert len(staff) == 2
        assert staff[0]["role"] == "Director"
        assert staff[0]["name"] == "Tetsuro Shinkai"
        assert staff[1]["role"] == "Music"
        assert staff[1]["name"] == "Hiroyuki Sawano"

        # Verify next airing episode
        assert anime.next_airing_episode_json is not None
        next_air = json.loads(anime.next_airing_episode_json)
        assert next_air["episode"] == 8

        # Verify search by synonym
        search_res = await SearchService.search(db=db, query="AoH")
        found_ids = [item.id for item in search_res.items]
        assert anime.id in found_ids

        # Verify shared relation serializer preserves MANGA adaptation relations
        manga_payload = {
            **sample_payload,
            "id": 999902,
            "relations": {
                "edges": [
                    {
                        "relationType": "ADAPTATION",
                        "node": {
                            "id": 55501,
                            "idMal": 55502,
                            "type": "MANGA",
                            "format": "MANGA",
                            "status": "FINISHED",
                            "title": {"english": "Attack on Hero Manga", "romaji": "Shingeki no Hero"},
                            "coverImage": {"large": "https://cdn.example.com/manga.jpg"},
                            "averageScore": 88,
                        },
                    }
                ]
            },
        }
        anime_manga = await AnimeService.upsert_from_anilist(db, manga_payload, commit=True)
        assert anime_manga.relations_json is not None
        parsed_rels = json.loads(anime_manga.relations_json)
        assert len(parsed_rels) == 1
        assert parsed_rels[0]["media_type"] == "MANGA"
        assert parsed_rels[0]["url"] == "https://anilist.co/manga/55501"
        await db.delete(anime_manga)

        # Verify _to_list_item includes start_date, end_date, aired_string
        from datetime import date as _date
        anime.start_date = _date(2024, 1, 10)
        anime.end_date = _date(2024, 3, 28)
        list_item = AnimeService._to_list_item(anime)
        assert list_item.start_date == _date(2024, 1, 10)
        assert list_item.end_date == _date(2024, 3, 28)
        assert list_item.aired_string == "Jan 2024 – Mar 2024"

        # Verify AnimeDetailResponse exposes trailer_site & normalized trailer_thumbnail
        from app.api.anime import _format_anime_detail_response
        anime.trailer_thumbnail = "/media/cached/trailers/999901.jpg"
        detail_res = await _format_anime_detail_response(anime, db)
        assert detail_res.trailer_site == "youtube"
        assert detail_res.trailer_thumbnail == "http://localhost:8000/media/cached/trailers/999901.jpg"

        # Clean up test entry
        await db.delete(anime)
        await db.commit()
