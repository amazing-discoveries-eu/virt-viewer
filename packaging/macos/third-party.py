#!/usr/bin/env python3
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

app = pathlib.Path(sys.argv[1]).resolve()
prefix = pathlib.Path(sys.argv[2]).resolve()
project = pathlib.Path(sys.argv[3]).resolve()
resources = app / "Contents" / "Resources"
cellar = prefix / "Cellar"
packages = {}

for root, _, files in os.walk(resources):
    for name in files:
        path = pathlib.Path(root) / name
        if path.suffix not in (".dylib", ".so"):
            continue
        source = prefix / path.relative_to(resources)
        if source.exists() and source.resolve().is_relative_to(cellar):
            parts = source.resolve().relative_to(cellar).parts
            packages.setdefault(parts[0], set()).add(parts[1])

for name in ("adwaita-icon-theme", "hicolor-icon-theme", "gstreamer"):
    source = (prefix / "opt" / name).resolve(strict=True)
    if not source.is_relative_to(cellar):
        raise RuntimeError(f"Unexpected Homebrew package path: {source}")
    parts = source.relative_to(cellar).parts
    packages.setdefault(parts[0], set()).add(parts[1])

result = subprocess.run(
    ["brew", "info", "--json=v2", *sorted(packages)],
    check=True, capture_output=True, text=True,
)
formulae = json.loads(result.stdout)["formulae"]
licenses = resources / "licenses"
licenses.mkdir()
(licenses / "virt-viewer").mkdir()
shutil.copy2(project / "COPYING", licenses / "virt-viewer" / "COPYING")
sources = []

for formula in formulae:
    name = formula["name"]
    versions = sorted(packages.pop(name))
    stable = formula["versions"]["stable"]
    if not formula.get("license"):
        raise RuntimeError(f"License metadata missing for {name}")
    package_dir = licenses / name
    package_dir.mkdir()
    for version in versions:
        installed = cellar / name / version
        recipe = installed / ".brew" / f"{name}.rb"
        if not recipe.is_file():
            raise RuntimeError(f"Installed Homebrew recipe is missing: {recipe}")
        shutil.copy2(recipe, package_dir / f"{version}.rb")
        if version.split("_", 1)[0] == stable:
            source = formula["urls"]["stable"]
        else:
            text = recipe.read_text(encoding="utf-8")
            url = re.search(r'^\s*url\s+"([^"]+)"', text, re.MULTILINE)
            checksum = re.search(r'^\s*sha256\s+"([0-9a-f]{64})"', text, re.MULTILINE)
            if not url or not checksum or "#{" in url.group(1):
                raise RuntimeError(f"Unable to determine installed source for {name} {version}")
            source = {"url": url.group(1), "checksum": checksum.group(1)}
        if not source.get("url"):
            raise RuntimeError(f"Source metadata missing for {name} {version}")
        for pattern in ("COPYING*", "LICENSE*", "LICENCE*"):
            for file in installed.glob(pattern):
                if file.is_file():
                    shutil.copy2(file, package_dir / file.name)
        sources.append({
            "name": name,
            "installed_version": version,
            "license": formula["license"],
            "source": source,
            "installed_recipe": f"licenses/{name}/{version}.rb",
        })

if packages:
    raise RuntimeError(f"Missing Homebrew package metadata: {sorted(packages)}")

(resources / "ThirdPartySources.json").write_text(
    json.dumps(sources, indent=2, sort_keys=True) + "\n", encoding="utf-8"
)
