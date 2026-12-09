#!/usr/bin/env python3
import pathlib
import re
import shutil
import sys

theme = pathlib.Path(sys.argv[1]).resolve() / "Contents" / "Resources" / "share" / "icons" / "Adwaita"
if not theme.is_dir():
    raise RuntimeError(f"Missing icon theme: {theme}")

shutil.rmtree(theme / "cursors", ignore_errors=True)
for cache in theme.glob("icon-theme.cache"):
    cache.unlink()

vector = {p.stem for p in theme.rglob("*.svg")}
removed = 0
for directory in theme.iterdir():
    if directory.is_dir() and re.fullmatch(r"\d+x\d+(@\d+)?", directory.name):
        for png in directory.rglob("*.png"):
            if png.stem in vector:
                png.unlink()
                removed += 1
print(f"Removed {removed} raster icons with a vector replacement")
