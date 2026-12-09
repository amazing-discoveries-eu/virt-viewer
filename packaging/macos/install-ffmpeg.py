#!/usr/bin/env python3
import pathlib
import re
import shutil
import subprocess
import sys

app = pathlib.Path(sys.argv[1]).resolve()
custom_lib = pathlib.Path(sys.argv[2]).resolve()
plugin = pathlib.Path(sys.argv[3]).resolve(strict=True)
prefix = pathlib.Path(sys.argv[4]).resolve()
resources = app / "Contents" / "Resources"
soname = re.compile(r"^lib[a-z]+\.\d+\.dylib$")
custom = {p.name: p.resolve(strict=True) for p in custom_lib.iterdir() if soname.match(p.name)}
if not custom:
    raise RuntimeError("No custom FFmpeg libraries found")

bundled = {}
for path in resources.rglob("*.dylib"):
    if soname.match(path.name) and path.name.startswith(
        ("libavcodec", "libavdevice", "libavfilter", "libavformat", "libavutil",
         "libpostproc", "libswresample", "libswscale")
    ):
        bundled.setdefault(path.name, []).append(path)
unexpected = set(bundled) - set(custom)
if unexpected:
    raise RuntimeError(f"Bundled FFmpeg libraries without a custom build: {sorted(unexpected)}")

def bundle_name(path):
    return "@executable_path/../Resources/" + str(path.relative_to(resources))

locations = {}
for name, paths in bundled.items():
    # The shortest path is the Homebrew "opt" alias that other libraries reference.
    locations[name] = min(paths, key=lambda p: len(str(p)))

for name, paths in bundled.items():
    for target in {p.resolve(strict=True) for p in paths}:
        if not target.is_relative_to(resources):
            raise RuntimeError("Bundled FFmpeg resolves outside the application")
        shutil.copy2(custom[name], target)
        target.chmod(target.stat().st_mode | 0o200)
        args = ["install_name_tool", "-id", bundle_name(locations[name])]
        output = subprocess.run(
            ["otool", "-L", str(custom[name])], check=True, capture_output=True, text=True
        ).stdout.splitlines()
        for line in output[2:]:
            dependency = line.strip().split(" (compatibility", 1)[0]
            if dependency.startswith(("/usr/lib/", "/System/Library/")):
                continue
            dependency_name = pathlib.Path(dependency).name
            if dependency_name not in locations:
                raise RuntimeError(f"Unexpected FFmpeg dependency: {dependency}")
            args.extend(["-change", dependency, bundle_name(locations[dependency_name])])
        subprocess.run(args + [str(target)], check=True)

target = (resources / "opt/gstreamer/lib/gstreamer-1.0/libgstlibav.dylib").resolve(strict=True)
if not target.is_relative_to(resources):
    raise RuntimeError("Bundled libav plugin resolves outside the application")
shutil.copy2(plugin, target)
target.chmod(target.stat().st_mode | 0o200)
args = ["install_name_tool", "-id", bundle_name(target)]
output = subprocess.run(
    ["otool", "-L", str(target)], check=True, capture_output=True, text=True
).stdout.splitlines()
for line in output[2:]:
    dependency = line.strip().split(" (compatibility", 1)[0]
    if dependency.startswith(("/usr/lib/", "/System/Library/")):
        continue
    path = pathlib.Path(dependency)
    if path.name in locations:
        replacement = bundle_name(locations[path.name])
    elif path.is_relative_to(prefix) and (resources / path.relative_to(prefix)).exists():
        replacement = bundle_name(resources / path.relative_to(prefix))
    else:
        raise RuntimeError(f"Unexpected libav plugin dependency: {dependency}")
    args.extend(["-change", dependency, replacement])
subprocess.run(args + [str(target)], check=True)
