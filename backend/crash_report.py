#!/usr/bin/env python3
"""AniTrack Emergency Crash & Post-Mortem Diagnostics Tool.

Use this standalone script to inspect server logs and tracebacks whenever
the FastAPI/Uvicorn backend fails, crashes, or refuses to start.

Usage:
    python crash_report.py                # View latest errors & stack traces in console
    python crash_report.py --tail 100     # Show last 100 error entries
    python crash_report.py --all          # Inspect all log levels (app.log)
    python crash_report.py --html         # Generate standalone offline HTML viewer
"""

import argparse
import html
import os
from pathlib import Path
import re
import sys
import time
import webbrowser

BACKEND_DIR = Path(__file__).resolve().parent
LOG_DIR = BACKEND_DIR / "logs"
APP_LOG_PATH = LOG_DIR / "app.log"
ERROR_LOG_PATH = LOG_DIR / "error.log"

LOG_REGEX = re.compile(
    r"^(\d{4}-\d{2}-\d{2}\s\d{2}:\d{2}:\d{2})\s+\[([A-Z]+)\]\s+\[(.*?)\]\s+(.*)$"
)


def parse_log_file(file_path: Path, max_lines: int = 2000):
    if not file_path.exists():
        return []

    try:
        with open(file_path, "r", encoding="utf-8", errors="replace") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            read_size = min(size, 500_000)  # max ~500KB
            f.seek(size - read_size, os.SEEK_SET)
            lines = f.read().splitlines()
    except Exception as e:
        print(f"[!] Error reading {file_path.name}: {e}", file=sys.stderr)
        return []

    entries = []
    current = None
    tb_lines = []

    for line in lines:
        m = LOG_REGEX.match(line)
        if m:
            if current:
                if tb_lines:
                    current["traceback"] = "\n".join(tb_lines)
                entries.append(current)
                tb_lines = []
            ts, lvl, lgr, msg = m.groups()
            current = {
                "timestamp": ts,
                "level": lvl,
                "logger": lgr,
                "message": msg,
                "traceback": None,
            }
        else:
            if current is not None:
                tb_lines.append(line)

    if current:
        if tb_lines:
            current["traceback"] = "\n".join(tb_lines)
        entries.append(current)

    return entries


def render_html_report(entries, target_path: Path):
    rows = []
    for e in reversed(entries):
        lvl = html.escape(e["level"])
        ts = html.escape(e["timestamp"])
        lgr = html.escape(e["logger"])
        msg = html.escape(e["message"])
        tb = e.get("traceback")

        badge_color = (
            "#ef4444"
            if lvl in ("ERROR", "CRITICAL")
            else "#f59e0b"
            if lvl == "WARNING"
            else "#3b82f6"
        )
        tb_html = ""
        if tb:
            tb_escaped = html.escape(tb)
            tb_html = f"""
            <details style="margin-top: 8px;">
                <summary style="cursor: pointer; color: #f87171; font-weight: 600; font-size: 11px;">
                    ▶ View Full Stack Trace / Traceback
                </summary>
                <pre style="background: #0f172a; color: #fca5a5; padding: 12px; border-radius: 6px; overflow-x: auto; font-size: 11px; margin-top: 6px; line-height: 1.4;">{tb_escaped}</pre>
            </details>
            """

        rows.append(f"""
        <div style="background: #1e293b; border: 1px solid #334155; border-radius: 8px; padding: 12px 16px; margin-bottom: 12px;">
            <div style="display: flex; align-items: center; justify-content: space-between; margin-bottom: 6px;">
                <div style="display: flex; align-items: center; gap: 8px;">
                    <span style="background: {badge_color}; color: #ffffff; padding: 2px 8px; border-radius: 4px; font-weight: 700; font-size: 11px;">
                        {lvl}
                    </span>
                    <span style="color: #94a3b8; font-size: 12px; font-family: monospace;">{lgr}</span>
                </div>
                <span style="color: #64748b; font-size: 11px; font-family: monospace;">{ts}</span>
            </div>
            <div style="color: #f1f5f9; font-size: 13px; font-family: sans-serif; word-break: break-word;">{msg}</div>
            {tb_html}
        </div>
        """)

    html_content = f"""<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>AniTrack Emergency Post-Mortem Crash Report</title>
    <style>
        body {{
            background: #0f172a;
            color: #f8fafc;
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
            margin: 0;
            padding: 32px 16px;
        }}
        .container {{
            max-width: 1000px;
            margin: 0 auto;
        }}
        h1 {{
            font-size: 20px;
            font-weight: 700;
            margin-bottom: 4px;
        }}
        .sub {{
            color: #94a3b8;
            font-size: 12px;
            margin-bottom: 24px;
        }}
    </style>
</head>
<body>
    <div class="container">
        <h1>🚨 AniTrack Emergency Post-Mortem Crash Report</h1>
        <div class="sub">Generated at {time.strftime('%Y-%m-%d %H:%M:%S')} (Offline Mode — Independent of FastAPI)</div>
        {''.join(rows) if rows else '<div style="color: #94a3b8; padding: 32px; text-align: center;">No error records found in log file.</div>'}
    </div>
</body>
</html>
"""
    with open(target_path, "w", encoding="utf-8") as f:
        f.write(html_content)


def main():
    parser = argparse.ArgumentParser(description="AniTrack Emergency Server Crash Diagnostics")
    parser.add_argument("--tail", type=int, default=50, help="Number of records to display")
    parser.add_argument("--all", action="store_true", help="Inspect all application logs instead of error log only")
    parser.add_argument("--html", action="store_true", help="Generate and open standalone HTML crash report")
    args = parser.parse_args()

    target_file = APP_LOG_PATH if args.all else ERROR_LOG_PATH
    if not target_file.exists():
        print(f"[!] Log file '{target_file.name}' not found at {LOG_DIR}.")
        print("[i] If the server has never run or no errors occurred, logs may not have been created yet.")
        return

    entries = parse_log_file(target_file)
    if not entries:
        print(f"[i] No entries found in {target_file.name}.")
        return

    displayed = entries[-args.tail :]

    if args.html:
        report_path = LOG_DIR / "crash_report.html"
        render_html_report(displayed, report_path)
        print(f"[+] Standalone offline HTML crash report generated at:\n    {report_path}")
        try:
            webbrowser.open(f"file://{report_path.resolve().as_posix()}")
        except Exception:
            pass
        return

    # Console display with colors
    print("=" * 80)
    print(f" AniTrack Offline Crash Diagnostics — {target_file.name} (Last {len(displayed)} events)")
    print("=" * 80)

    for e in displayed:
        lvl = e["level"]
        color = "\033[91m" if lvl in ("ERROR", "CRITICAL") else "\033[93m" if lvl == "WARNING" else "\033[94m"
        reset = "\033[0m"
        print(f"{color}[{lvl}]{reset} {e['timestamp']} [{e['logger']}]: {e['message']}")
        if e.get("traceback"):
            print(f"  \033[31m--- TRACEBACK ---{reset}")
            for tb_line in e["traceback"].splitlines():
                print(f"  {tb_line}")
            print(f"  \033[31m-----------------{reset}")

    print("=" * 80)
    print("Tip: Run `python crash_report.py --html` to open an interactive offline report in your browser.")


if __name__ == "__main__":
    main()
