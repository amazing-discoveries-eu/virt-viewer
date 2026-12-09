#!/usr/bin/env python3
import os
import pathlib
import subprocess
import sys

app = pathlib.Path(sys.argv[1]).resolve()
macos = app / "Contents" / "MacOS"
errors = []
for root, _, files in os.walk(app):
    for name in files:
        path = pathlib.Path(root) / name
        if not (path.suffix in (".dylib", ".so") or path.parent == macos):
            continue
        output = subprocess.run(
            ["otool", "-L", str(path)], check=True, capture_output=True, text=True
        ).stdout
        for line in output.splitlines()[1:]:
            dependency = line.strip().split(" (compatibility", 1)[0]
            if dependency.startswith(("/usr/lib/", "/System/Library/")):
                continue
            if dependency.startswith("@executable_path/"):
                target = macos / dependency.removeprefix("@executable_path/")
            elif dependency.startswith("@loader_path/"):
                target = path.parent / dependency.removeprefix("@loader_path/")
            else:
                errors.append(f"{path}: unsupported external dependency {dependency}")
                continue
            if not target.exists():
                errors.append(f"{path}: missing dependency {dependency}")

if errors:
    print("\n".join(errors), file=sys.stderr)
    sys.exit(1)
