#!/usr/bin/env python3
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import urllib.error
import urllib.request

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
            "license": "LGPL-2.1-or-later" if name == "ffmpeg" else formula["license"],
            "source": source,
            "installed_recipe": f"licenses/{name}/{version}.rb",
        })

if packages:
    raise RuntimeError(f"Missing Homebrew package metadata: {sorted(packages)}")

spdx = licenses / "spdx"
spdx.mkdir()
identifiers = set()
for entry in sources:
    for identifier in re.findall(r"[A-Za-z0-9][A-Za-z0-9.+-]*", entry["license"]):
        if identifier not in ("AND", "OR", "WITH") and not identifier.startswith("LicenseRef-"):
            identifiers.add(identifier)
for identifier in sorted(identifiers):
    url = f"https://raw.githubusercontent.com/spdx/license-list-data/main/text/{identifier}.txt"
    try:
        with urllib.request.urlopen(url, timeout=60) as response:
            (spdx / f"{identifier}.txt").write_bytes(response.read())
    except urllib.error.HTTPError as error:
        if error.code != 404:
            raise
        # Version suffixes such as "+" are not part of the SPDX text names.
        if not identifier.endswith("+"):
            raise RuntimeError(f"No SPDX license text for {identifier}") from error

(licenses / "README.txt").write_text(
    "Remote Viewer is licensed under the GNU General Public License, version 3 or\n"
    "later (licenses/virt-viewer/COPYING). The bundled libraries are distributed\n"
    "under their own licenses: see ThirdPartySources.json for each package's\n"
    "license, source URL and checksum, licenses/<package> for the installed Homebrew\n"
    "recipe and license files shipped by the package, and licenses/spdx for the\n"
    "license texts.\n\n"
    "The corresponding source code of Remote Viewer is available at\n"
    "https://github.com/amazing-discoveries-eu/virt-viewer under the release tag.\n"
    "For three years after a release, source code for any bundled GPL or LGPL\n"
    "component can also be requested by opening an issue in that repository.\n\n"
    "This software is based in part on the work of the Independent JPEG Group, and\n"
    "contains portions copyright The FreeType Project (www.freetype.org).\n",
    encoding="utf-8",
)

(resources / "ThirdPartySources.json").write_text(
    json.dumps(sources, indent=2, sort_keys=True) + "\n", encoding="utf-8"
)
