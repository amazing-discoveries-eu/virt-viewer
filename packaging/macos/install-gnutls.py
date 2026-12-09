#!/usr/bin/env python3
import os
import pathlib
import shutil
import subprocess
import sys

app = pathlib.Path(sys.argv[1]).resolve()
source = pathlib.Path(sys.argv[2]).resolve()
prefix = pathlib.Path(sys.argv[3]).resolve()
resources = app / "Contents" / "Resources"
alias = pathlib.Path("opt/gnutls/lib/libgnutls.30.dylib")
target = (resources / alias).resolve(strict=True)
if not target.is_relative_to(resources):
    raise RuntimeError("Bundled GnuTLS resolves outside the application")

output = subprocess.run(
    ["otool", "-L", str(source)], check=True, capture_output=True, text=True
).stdout.splitlines()
args = ["install_name_tool", "-id", "@executable_path/../Resources/" + str(alias)]
for line in output[2:]:
    dependency = line.strip().split(" (compatibility", 1)[0]
    if dependency.startswith(("/usr/lib/", "/System/Library/")):
        continue
    path = pathlib.Path(dependency)
    if not path.is_relative_to(prefix):
        raise RuntimeError(f"Unexpected GnuTLS dependency: {dependency}")
    relative = path.relative_to(prefix)
    if not (resources / relative).exists():
        raise RuntimeError(f"Missing GnuTLS dependency: {dependency}")
    args.extend(["-change", dependency, "@executable_path/../Resources/" + str(relative)])
shutil.copy2(source, target)
target.chmod(target.stat().st_mode | 0o200)
subprocess.run(args + [str(target)], check=True)
