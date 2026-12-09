#!/usr/bin/env python3
import os
import pathlib
import sys

resources = pathlib.Path(sys.argv[1]).resolve() / "Contents" / "Resources"
prefix = pathlib.Path(sys.argv[2]).resolve()
groups = {}

for root, _, files in os.walk(resources):
    for name in files:
        path = pathlib.Path(root) / name
        if path.is_symlink() or path.suffix not in (".dylib", ".so"):
            continue
        source = prefix / path.relative_to(resources)
        if not source.exists():
            continue
        groups.setdefault(source.resolve(), []).append(path)

for paths in groups.values():
    if len(paths) < 2:
        continue
    canonical = min(paths, key=lambda path: (len(str(path)), str(path)))
    for path in paths:
        if path != canonical:
            path.unlink()
            path.symlink_to(os.path.relpath(canonical, path.parent))
