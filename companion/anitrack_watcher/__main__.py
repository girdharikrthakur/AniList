import argparse
import os
import sys
import time

from companion.anitrack_watcher.players import MpvIpcPlayerSource, VlcHttpPlayerSource
from companion.anitrack_watcher.watcher import DesktopScrobbleClient, run_once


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
