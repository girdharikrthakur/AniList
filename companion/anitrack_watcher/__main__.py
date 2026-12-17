import argparse
from contextlib import contextmanager
import os
from pathlib import Path
import sys
import time
from typing import Iterator

from companion.anitrack_watcher.players import MpvIpcPlayerSource, VlcHttpPlayerSource
from companion.anitrack_watcher.watcher import DesktopScrobbleClient, run_once


@contextmanager
def _single_watcher_lock(lock_path: Path) -> Iterator[bool]:
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    fh = open(lock_path, "a+")
    locked = False
    try:
        if os.name == "nt":
            import msvcrt

            try:
                fh.seek(0)
                msvcrt.locking(fh.fileno(), msvcrt.LK_NBLCK, 1)
                locked = True
            except OSError:
                locked = False
        else:
            import fcntl

            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                locked = True
            except OSError:
                locked = False
        yield locked
    finally:
        if locked:
            try:
                if os.name == "nt":
                    import msvcrt

                    fh.seek(0)
                    msvcrt.locking(fh.fileno(), msvcrt.LK_UNLCK, 1)
                else:
                    import fcntl

                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
        fh.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="AniTrack Desktop Media Watcher")
    parser.add_argument("--api-url", default=os.getenv("ANITRACK_API_URL", "http://127.0.0.1:8000/api/v1"))
    parser.add_argument("--token", default=os.getenv("ANITRACK_SCROBBLE_TOKEN", ""))
    parser.add_argument("--threshold", type=float, default=80.0)
    parser.add_argument("--interval", type=float, default=3.0)
    parser.add_argument("--vlc-port", type=int, default=8080)
    parser.add_argument("--vlc-password", default=os.getenv("VLC_HTTP_PASSWORD", ""))
    parser.add_argument("--once", action="store_true")
    args = parser.parse_args()

    if not args.token:
        print("Error: --token or ANITRACK_SCROBBLE_TOKEN is required.", file=sys.stderr)
        return 1

    lock_path = Path.home() / ".anitrack_watcher" / "watcher.lock"
    with _single_watcher_lock(lock_path) as acquired:
        if not acquired:
            print("Error: AniTrack Desktop Media Watcher is already running.", file=sys.stderr)
            return 2

        client = DesktopScrobbleClient(
            api_base_url=args.api_url,
            scrobble_token=args.token,
            threshold_percent=args.threshold,
        )
        sources = [
            MpvIpcPlayerSource(),
            VlcHttpPlayerSource(port=args.vlc_port, password=args.vlc_password),
        ]

        if args.once:
            run_once(sources, client)
            return 0

        try:
            while True:
                run_once(sources, client)
                time.sleep(max(1.0, args.interval))
        except KeyboardInterrupt:
            return 0


if __name__ == "__main__":
    raise SystemExit(main())
