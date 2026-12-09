#!/bin/bash
set -euo pipefail

app="${1:?app path required}"
version="${2:?version required}"
temp="${RUNNER_TEMP:?RUNNER_TEMP required}"
: "${APPLE_CERTIFICATE:?APPLE_CERTIFICATE is required}"
: "${APPLE_CERTIFICATE_PASSWORD:?APPLE_CERTIFICATE_PASSWORD is required}"
: "${APPLE_SIGNING_IDENTITY:?APPLE_SIGNING_IDENTITY is required}"
: "${APPLE_API_KEY_ID:?APPLE_API_KEY_ID is required}"
: "${APPLE_API_PRIVATE_KEY:?APPLE_API_PRIVATE_KEY is required}"
: "${APPLE_ISSUER_ID:?APPLE_ISSUER_ID is required}"

certificate="$temp/signing-certificate.p12"
key="$temp/AuthKey_${APPLE_API_KEY_ID}.p8"
keychain="$temp/release-signing.keychain-db"
password="$(openssl rand -hex 32)"
echo "::add-mask::$password"
trap 'rm -f "$certificate" "$key"; security delete-keychain "$keychain" >/dev/null 2>&1 || true' EXIT
umask 077
printf '%s' "$APPLE_CERTIFICATE" | base64 -D > "$certificate"
if [[ "$APPLE_API_PRIVATE_KEY" == *"-----BEGIN PRIVATE KEY-----"* ]]; then
  printf '%s\n' "$APPLE_API_PRIVATE_KEY" > "$key"
else
  printf '%s' "$APPLE_API_PRIVATE_KEY" | base64 -D > "$key"
fi
openssl pkey -in "$key" -noout

security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$certificate" -k "$keychain" -P "$APPLE_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"

while IFS= read -r -d '' binary; do
  codesign --force --timestamp --options runtime --sign "$APPLE_SIGNING_IDENTITY" "$binary"
done < <(find "$app/Contents/Resources" -type f \( -name '*.dylib' -o -name '*.so' \) -print0)
for binary in "$app/Contents/MacOS/"*; do
  codesign --force --timestamp --options runtime --sign "$APPLE_SIGNING_IDENTITY" "$binary"
done
profile='(version 1) (allow default) (deny file-read* (subpath "/opt/homebrew"))'
for plugin in appsrc appsink h264parse avdec_h264 avdec_vp8 avdec_vp9 \
  jpegdec vp8dec vp9dec autoaudiosink autoaudiosrc osxaudiosink osxaudiosrc \
  audioconvert audioresample; do
  sandbox-exec -p "$profile" /usr/bin/env -i HOME="$HOME" PATH=/usr/bin:/bin \
    GST_PLUGIN_SYSTEM_PATH_1_0="$app/Contents/Resources/opt/gstreamer/lib/gstreamer-1.0" \
    GST_PLUGIN_PATH_1_0="" GST_PLUGIN_SCANNER_1_0="$app/Contents/MacOS/gst-plugin-scanner" \
    GST_REGISTRY_1_0="$temp/signed-gst-registry.bin" \
    "$app/Contents/MacOS/gst-inspect" "$plugin" >/dev/null
done

rm "$app/Contents/MacOS/"{gdk-pixbuf-query,gtk-immodules-query,gst-inspect}
codesign --force --timestamp --options runtime --sign "$APPLE_SIGNING_IDENTITY" "$app"
codesign --verify --deep --strict --verbose=2 "$app"
sandbox-exec -p "$profile" /usr/bin/env -i HOME="$HOME" PATH=/usr/bin:/bin \
  "$app/Contents/MacOS/RemoteViewer" --version

notarize() {
  local artifact="$1"
  local response="$temp/notary-response.json"
  xcrun notarytool submit "$artifact" --key "$key" --key-id "$APPLE_API_KEY_ID" \
    --issuer "$APPLE_ISSUER_ID" --wait --output-format json > "$response"
  if [[ "$(jq -r '.status' "$response")" != Accepted ]]; then
    xcrun notarytool log "$(jq -r '.id' "$response")" --key "$key" \
      --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_ISSUER_ID"
    return 1
  fi
}

ditto -c -k --keepParent "$app" "$temp/RemoteViewer.zip"
notarize "$temp/RemoteViewer.zip"
xcrun stapler staple "$app"
xcrun stapler validate "$app"

mkdir "$temp/dmg-content"
ditto "$app" "$temp/dmg-content/RemoteViewer.app"
ln -s /Applications "$temp/dmg-content/Applications"
dmg="$temp/RemoteViewer-$version-arm64.dmg"
hdiutil create -volname "Remote Viewer" -srcfolder "$temp/dmg-content" -format UDZO "$dmg"
codesign --force --timestamp --sign "$APPLE_SIGNING_IDENTITY" "$dmg"
notarize "$dmg"
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
