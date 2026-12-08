#!/usr/bin/env python3
"""
Captures a real GPU screenshot of every entry under entries/*/main.tscn
without modifying any entry folder.
Usage:
  python3 tools/capture_gallery.py [output_dir] [wait_sec]
"""

import os
import subprocess
import sys

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENTRIES_DIR = os.path.join(PROJECT_ROOT, "entries")
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else os.path.join(PROJECT_ROOT, "gallery_shots")
WAIT_SEC = sys.argv[2] if len(sys.argv) > 2 else "2.0"


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    slugs = sorted(
        d
        for d in os.listdir(ENTRIES_DIR)
        if os.path.isdir(os.path.join(ENTRIES_DIR, d))
        and not d.startswith(".")
        and os.path.exists(os.path.join(ENTRIES_DIR, d, "main.tscn"))
    )
    print(f"Capturing {len(slugs)} entries into {OUT_DIR} (wait={WAIT_SEC}s)...")
    for slug in slugs:
        safe_name = slug.replace(" ", "_") + ".png"
        out_png = os.path.join(OUT_DIR, safe_name)
        cmd = [
            "godot",
            "--path",
            PROJECT_ROOT,
            "res://tools/capture_host.tscn",
            "--",
            f"--entry-scene=res://entries/{slug}/main.tscn",
            f"--shot={out_png}",
            f"--wait={WAIT_SEC}",
        ]
        res = subprocess.run(cmd, capture_output=True, text=True)
        status = "OK" if res.returncode == 0 and os.path.exists(out_png) else f"ERR({res.returncode})"
        print(f"  [{status}] {slug} -> {safe_name}")


if __name__ == "__main__":
    main()
