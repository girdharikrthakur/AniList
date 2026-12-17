from pathlib import Path
import pytest

from companion.anitrack_watcher.filename_parser import parse_anime_filename
from companion.anitrack_watcher.players import PlayerSnapshot
from companion.anitrack_watcher.watcher import DesktopScrobbleClient, is_allowed_api_url


@pytest.mark.parametrize(
    ("filename", "expected_title", "expected_ep", "expected_season"),
    [
        ("[SubsPlease] Sousou no Frieren - 08 (1080p) [ABC12345].mkv", "Sousou no Frieren", 8, None),
        ("Attack on Titan S03E14 1080p BluRay.mkv", "Attack on Titan", 14, 3),
        ("[Judas] Mob Psycho 100 II - 05v2.mkv", "Mob Psycho 100 II", 5, None),
        ("Jujutsu Kaisen - Episode 12 (1080p).mp4", "Jujutsu Kaisen", 12, None),
        ("86 Eighty-Six - 23 [WEB-DL 1080p HEVC].mkv", "86 Eighty-Six", 23, None),
        ("Solo.Leveling.S02E03.1080p.WEB-DL.mkv", "Solo.Leveling", 3, 2),
        ("Dungeon Meshi Ep 19.mkv", "Dungeon Meshi", 19, None),
    ],
)
def test_parse_anime_filename(filename, expected_title, expected_ep, expected_season):
    parsed = parse_anime_filename(filename)
    assert parsed is not None
    assert parsed.raw_title == expected_title
    assert parsed.episode_number == expected_ep
    assert parsed.season_number == expected_season


def test_desktop_watcher_anti_seek_and_offline_queue(tmp_path: Path):
    assert is_allowed_api_url("https://anitrack.app/api/v1") is True
    assert is_allowed_api_url("http://127.0.0.1:8000/api/v1") is True
    assert is_allowed_api_url("http://evil.com/api/v1") is False

    queue_file = tmp_path / "queue.json"
    calls = []
    should_fail = {"flag": True}

    def fake_post(url: str, body: dict, headers: dict) -> int:
        calls.append((url, body, headers))
        if should_fail["flag"]:
            raise ConnectionError("offline")
        return 200

    client = DesktopScrobbleClient(
        api_base_url="http://127.0.0.1:8000/api/v1",
        scrobble_token="at_scr_test_desktop_token_123456",
        threshold_percent=80.0,
        queue_path=queue_file,
        http_post=fake_post,
    )

    # Seeking directly to 90% in 1 tick (0s watched) must NOT trigger
    snap_seek = PlayerSnapshot(
        provider="mpv",
        media_name="[SubsPlease] Sousou no Frieren - 08 (1080p).mkv",
        position_seconds=1300,
        duration_seconds=1440,
        paused=False,
    )
    assert client.process_snapshot(snap_seek, now_sec=1000.0) is None
    assert client.process_snapshot(snap_seek, now_sec=1002.0) is None

    # Accumulate real playback time (>= 600s) then cross 80%
    t = 1002.0
    for _ in range(155):
        t += 4.0
        client.process_snapshot(
            PlayerSnapshot(
                provider="mpv",
                media_name="[SubsPlease] Sousou no Frieren - 08 (1080p).mkv",
                position_seconds=700,
                duration_seconds=1440,
                paused=False,
            ),
            now_sec=t,
        )

    outcome = client.process_snapshot(snap_seek, now_sec=t + 3.0)
    assert outcome == "QUEUED"
    assert queue_file.exists()

    # Recover network and flush queue
    should_fail["flag"] = False
    flushed = client.flush_queue()
    assert flushed == 1
    assert calls[-1][1]["episode_number"] == 8
    assert calls[-1][2]["X-Scrobble-Token"] == "at_scr_test_desktop_token_123456"


def test_single_watcher_lock_prevents_concurrent_instances(tmp_path: Path):
    from companion.anitrack_watcher.__main__ import _single_watcher_lock

    lock_file = tmp_path / "watcher.lock"
    with _single_watcher_lock(lock_file) as first_acquired:
        assert first_acquired is True
        with _single_watcher_lock(lock_file) as second_acquired:
            assert second_acquired is False

    # Re-acquiring succeeds after the first instance releases the lock.
    with _single_watcher_lock(lock_file) as reacquired:
        assert reacquired is True
