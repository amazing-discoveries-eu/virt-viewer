#!/usr/bin/env python3
import os
import pathlib
import re
import subprocess
import sys

app = pathlib.Path(sys.argv[1]).resolve()
macos = app / "Contents" / "MacOS"
resources = app / "Contents" / "Resources"
env = os.environ.copy()
env.update({
    "GTK_EXE_PREFIX": str(resources),
    "GTK_PATH": str(resources),
    "GDK_PIXBUF_MODULEDIR": str(resources / "lib/gdk-pixbuf-2.0/2.10.0/loaders"),
})

for executable, cache in (
    ("gtk-immodules-query", "lib/gtk-3.0/3.0.0/immodules.cache"),
    ("gdk-pixbuf-query", "lib/gdk-pixbuf-2.0/2.10.0/loaders.cache"),
):
    result = subprocess.run(
        [str(macos / executable)], env=env, check=True, capture_output=True, text=True
    )
    if not result.stdout.strip():
        raise RuntimeError(f"{executable} produced an empty module cache: {result.stderr}")
    contents = "\n".join(line for line in result.stdout.splitlines() if not line.startswith("#"))
    contents = contents.replace(str(resources), "@executable_path/../Resources")
    prefix = os.environ["HOMEBREW_PREFIX"]
    contents = re.sub(re.escape(prefix) + r'/[^"]*/share/locale(?=")', "/usr/share/locale", contents)
    if prefix + "/" in contents:
        raise RuntimeError(f"{executable} returned a Homebrew path")
    (resources / cache).write_text(contents, encoding="utf-8")
