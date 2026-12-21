#!/usr/bin/env python3
"""Refresh the gallery's list of artwork.

Scans docs/art/ for images, makes a small web-friendly thumbnail of each
(docs/art/thumbs/), and writes docs/art/manifest.json, which the site reads.
Newest art comes first, by when it was added to git (or the file's date if
it isn't committed yet).

The GitHub Action in .github/workflows/update-gallery.yml runs this for you
whenever you push new art, so you normally never need to run it by hand.
To run it locally:  pip install pillow && python3 tools/update_gallery.py
"""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "docs" / "art"
THUMBS = ART / "thumbs"
MANIFEST = ART / "manifest.json"
THUMB_SIZE = 768
EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp"}


def added_time(path: Path) -> float:
    """When the file was first committed, falling back to its mtime."""
    try:
        out = subprocess.run(
            ["git", "log", "--diff-filter=A", "--follow", "--format=%ct", "--", str(path)],
            cwd=ROOT, capture_output=True, text=True, check=True,
        ).stdout.split()
        if out:
            return float(out[-1])
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass
    return path.stat().st_mtime


def make_thumb(src: Path, dst: Path) -> None:
    if dst.exists() and dst.stat().st_mtime >= src.stat().st_mtime:
        return
    with Image.open(src) as im:
        im = im.convert("RGBA") if im.mode in ("P", "LA") else im
        im.thumbnail((THUMB_SIZE, THUMB_SIZE), Image.LANCZOS)
        im.save(dst, "WEBP", quality=88, method=6)


def main() -> int:
    ART.mkdir(parents=True, exist_ok=True)
    THUMBS.mkdir(exist_ok=True)

    images = [p for p in ART.iterdir() if p.is_file() and p.suffix.lower() in EXTENSIONS]
    images.sort(key=lambda p: (added_time(p), p.name), reverse=True)

    entries = []
    wanted = set()
    for img in images:
        thumb_name = img.name + ".webp"
        wanted.add(thumb_name)
        make_thumb(img, THUMBS / thumb_name)
        entries.append({"file": img.name, "thumb": f"thumbs/{thumb_name}"})

    # Remove thumbnails whose art was deleted.
    for t in THUMBS.glob("*.webp"):
        if t.name not in wanted:
            t.unlink()

    MANIFEST.write_text(json.dumps({"images": entries}, indent=2) + "\n")
    print(f"{len(entries)} artworks in the gallery")
    return 0


if __name__ == "__main__":
    sys.exit(main())
