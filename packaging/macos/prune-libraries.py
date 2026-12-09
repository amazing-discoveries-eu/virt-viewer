#!/usr/bin/env python3
import os
import pathlib
import subprocess
import sys

app = pathlib.Path(sys.argv[1]).resolve()
macos = app / "Contents" / "MacOS"
resources = app / "Contents" / "Resources"
plugins = resources / "opt" / "gstreamer" / "lib" / "gstreamer-1.0"


def dependencies(path):
    output = subprocess.run(
        ["otool", "-L", str(path)], check=True, capture_output=True, text=True
    ).stdout.splitlines()
    for line in output[1:]:
        dependency = line.strip().split(" (compatibility", 1)[0]
        if dependency.startswith("@executable_path/"):
            yield macos / dependency.removeprefix("@executable_path/")
        elif dependency.startswith("@loader_path/"):
            yield path.parent / dependency.removeprefix("@loader_path/")


# Everything loaded without a link-time reference is a root.
roots = [p for p in macos.iterdir() if p.is_file()]
libraries = []
for root, _, files in os.walk(resources):
    for name in files:
        path = pathlib.Path(root) / name
        if path.is_symlink() or path.suffix not in (".dylib", ".so"):
            continue
        if path.suffix == ".so" or path.parent == plugins:
            roots.append(path)
        else:
            libraries.append(path)

reachable = set()
queue = [p.resolve() for p in roots]
while queue:
    path = queue.pop()
    if path in reachable:
        continue
    reachable.add(path)
    for dependency in dependencies(path):
        if dependency.exists():
            queue.append(dependency.resolve())

removed = 0
for path in libraries:
    if path.resolve() not in reachable:
        print(f"Removing unused library {path.relative_to(resources)}")
        path.unlink()
        removed += 1
for root, _, files in os.walk(resources):
    for name in files:
        path = pathlib.Path(root) / name
        if path.is_symlink() and not path.exists():
            path.unlink()
print(f"Removed {removed} unused libraries")
