#!/usr/bin/env python3
"""
Captures a real GPU screenshot of every entry under entries/*/main.tscn
using the shared `agentic_asset_pipeline.qa` module.

Usage:
  python3 tools/capture_gallery.py [output_dir] [wait_sec]
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
_PKG_ROOT = PROJECT_ROOT.parents[4] / "packages" / "python" / "pypi-agentic-asset-pipeline"
if _PKG_ROOT.is_dir() and str(_PKG_ROOT) not in sys.path:
    sys.path.insert(0, str(_PKG_ROOT))

from agentic_asset_pipeline.qa import capture_gallery  # noqa: E402


def main() -> int:
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else PROJECT_ROOT / "gallery_shots"
    wait_sec = float(sys.argv[2]) if len(sys.argv) > 2 else 2.0
    godot_bin = os.environ.get("GODOT_BIN", "godot")

    results = capture_gallery(
        project_dir=PROJECT_ROOT,
        out_dir=out_dir,
        wait_sec=wait_sec,
        godot_bin=godot_bin,
    )
    print(f"Captured {len(results)} entries into {out_dir} (wait={wait_sec}s):")
    for slug, out_png, ok in results:
        print(f"  [{'OK' if ok else 'ERR'}] {slug} -> {out_png.name}")
    return 0 if all(ok for _, _, ok in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
