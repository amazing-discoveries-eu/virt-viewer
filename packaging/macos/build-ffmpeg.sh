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

# Rebuild the GStreamer libav plugin: the Homebrew plugin binds FFmpeg symbols to
# specific Homebrew libraries and cannot be pointed at a different FFmpeg build.
cd "$work"
gst_version="$(brew info --json=v2 gstreamer | jq -er '.formulae[0].versions.stable')"
gst_url="$(brew info --json=v2 gstreamer | jq -er '.formulae[0].urls.stable.url')"
gst_checksum="$(brew info --json=v2 gstreamer | jq -er '.formulae[0].urls.stable.checksum')"
[[ "$(pkg-config --modversion gstreamer-1.0)" == "$gst_version" ]]
curl --fail --location --silent --show-error "$gst_url" -o "$work/gstreamer.tar.bz2"
printf '%s  %s\n' "$gst_checksum" "$work/gstreamer.tar.bz2" | shasum -a 256 -c
tar -xjf "$work/gstreamer.tar.bz2" -C "$work"
PKG_CONFIG_PATH="$work/install/lib/pkgconfig" meson setup "$work/gst-libav-build" \
  "$work/gstreamer-$gst_version/subprojects/gst-libav" --buildtype=release \
  -Dtests=disabled -Ddoc=disabled
meson compile -C "$work/gst-libav-build"
cp "$(find "$work/gst-libav-build" -name libgstlibav.dylib -print -quit)" "$work/libgstlibav.dylib"
