#!/bin/bash
set -euo pipefail

work="${1:?working directory required}"
mkdir -p "$work"
work="$(cd "$work" && pwd)"
brew info --json=v2 ffmpeg > "$work/formula.json"
version="$(jq -er '.formulae[0].versions.stable' "$work/formula.json")"
url="$(jq -er '.formulae[0].urls.stable.url' "$work/formula.json")"
checksum="$(jq -er '.formulae[0].urls.stable.checksum' "$work/formula.json")"
[[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]]
curl --fail --location --silent --show-error "$url" -o "$work/ffmpeg.tar.xz"
printf '%s  %s\n' "$checksum" "$work/ffmpeg.tar.xz" | shasum -a 256 -c
tar -xJf "$work/ffmpeg.tar.xz" -C "$work"
cd "$work/ffmpeg-$version"
# Decoder-only LGPL build: SPICE needs H.264, VP8, VP9 and MJPEG decoding.
./configure --prefix="$work/install" --enable-shared --disable-static --enable-pic \
  --disable-programs --disable-doc --disable-everything --disable-autodetect \
  --enable-decoder=h264,vp8,vp9,mjpeg --enable-parser=h264,vp8,vp9,mjpeg \
  --extra-ldflags=-Wl,-headerpad_max_install_names
make -j4
make install
