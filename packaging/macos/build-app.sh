#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
build_dir="${1:?build directory required}"
output_dir="${2:?output directory required}"
bundler_dir="${3:?gtk-mac-bundler directory required}"
version="${4:?version required}"
gnutls_library="${5:?custom GnuTLS library required}"
ffmpeg_directory="${6:?custom FFmpeg build directory required}"
build_number="${7:-$version}"

meson setup "$build_dir" "$root" \
  -Dgit_werror=disabled -Dvnc=enabled -Dspice=enabled \
  -Dlibvirt=disabled -Dovirt=disabled -Dvte=disabled -Dbash_completion=disabled
meson compile -C "$build_dir"

mkdir -p "$output_dir"
output_dir="$(cd "$output_dir" && pwd)"
build_dir="$(cd "$build_dir" && pwd)"
cp "$root/packaging/macos/Info.plist" "$output_dir/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$output_dir/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_number" "$output_dir/Info.plist"

export HOMEBREW_PREFIX
HOMEBREW_PREFIX="$(brew --prefix)"
export BUNDLE_OUTPUT="$output_dir"
export BUNDLE_PLIST="$output_dir/Info.plist"
export VIEWER_BINARY="$build_dir/src/remote-viewer"
export TLS_CHECK_BINARY="$build_dir/tls-check"
cc -Wall -Wextra -Werror -Wl,-headerpad_max_install_names \
  "$root/packaging/macos/tls-check.c" -o "$TLS_CHECK_BINARY" \
  $(pkg-config --cflags --libs gio-2.0 gnutls)
export PYTHONPATH="$bundler_dir"
python3 -c 'import bundler.main, sys; bundler.main.main(sys.argv[1:])' \
  "$root/packaging/macos/RemoteViewer.bundle"

app="$output_dir/RemoteViewer.app"
locale_dir="$app/Contents/Resources/share/locale"
# The bundler copies Homebrew's shared locale directory, including catalogs
# for programs that do not ship in this bundle.
find "$locale_dir" -type f \( -name git.mo -o -name gtk40.mo -o -name gnupg2.mo \
  -o -name wget.mo -o -name wget-gnulib.mo -o -name aria2.mo \) -delete
for catalog in "$build_dir"/po/*/LC_MESSAGES/virt-viewer.mo; do
  relative_path="${catalog#"$build_dir/po/"}"
  mkdir -p "$locale_dir/${relative_path%/*}"
  cp "$catalog" "$locale_dir/$relative_path"
done

iconset="$output_dir/RemoteViewer.iconset"
mkdir "$iconset"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    name="icon_${size}x${size}"
    if [[ "$scale" == 2 ]]; then name="${name}@2x"; fi
    sips -z "$((size * scale))" "$((size * scale))" \
      "$root/icons/256x256/virt-viewer.png" --out "$iconset/$name.png" >/dev/null
  done
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/RemoteViewer.icns"
mv "$app/Contents/MacOS/RemoteViewer" "$app/Contents/MacOS/RemoteViewer-bin"
cc -Wall -Wextra -Werror -fobjc-arc -framework Cocoa \
  -o "$app/Contents/MacOS/RemoteViewer" "$root/packaging/macos/launcher.m"
python3 "$root/packaging/macos/deduplicate-libraries.py" "$app" "$HOMEBREW_PREFIX"
python3 "$root/packaging/macos/install-gnutls.py" "$app" "$gnutls_library" "$HOMEBREW_PREFIX"
python3 "$root/packaging/macos/install-ffmpeg.py" "$app" "$ffmpeg_directory/install/lib" \
  "$ffmpeg_directory/libgstlibav.dylib" "$HOMEBREW_PREFIX"
python3 "$root/packaging/macos/prune-libraries.py" "$app"
python3 "$root/packaging/macos/trim-icons.py" "$app"
find "$app/Contents/Resources" -depth -type d -empty -delete
while IFS= read -r -d '' binary; do
  codesign --force --sign - "$binary"
done < <(find "$app/Contents/Resources" -type f \( -name '*.dylib' -o -name '*.so' \) -print0)
for binary in "$app/Contents/MacOS/"*; do
  codesign --force --sign - "$binary"
done
python3 "$root/packaging/macos/create-caches.py" "$app"
python3 "$root/packaging/macos/check-libraries.py" "$app"
GIO_EXTRA_MODULES="$app/Contents/Resources/lib/gio/modules" \
  sandbox-exec -p '(version 1) (allow default) (deny file-read* (subpath "/opt/homebrew"))' \
  "$app/Contents/MacOS/tls-check"
grep -q '"svg"' "$app/Contents/Resources/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache"
export GST_PLUGIN_SYSTEM_PATH_1_0="$app/Contents/Resources/opt/gstreamer/lib/gstreamer-1.0"
export GST_PLUGIN_PATH_1_0=""
export GST_PLUGIN_SCANNER_1_0="$app/Contents/MacOS/gst-plugin-scanner"
export GST_REGISTRY_1_0="$build_dir/gst-registry.bin"
for plugin in appsrc appsink h264parse avdec_h264 avdec_vp8 avdec_vp9 \
  jpegdec vp8dec vp9dec autoaudiosink autoaudiosrc osxaudiosink osxaudiosrc \
  audioconvert audioresample; do
  "$app/Contents/MacOS/gst-inspect" "$plugin" >/dev/null
done
env -i HOME="$HOME" PATH=/usr/bin:/bin "$app/Contents/MacOS/RemoteViewer" --version
rm "$app/Contents/MacOS/tls-check"
du -sk "$app" "$app/Contents/Resources/"* | sort -rn | head -n 15 || true
