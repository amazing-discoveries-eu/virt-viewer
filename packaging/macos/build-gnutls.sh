#!/bin/bash
set -euo pipefail

work="${1:?working directory required}"
mkdir -p "$work"
work="$(cd "$work" && pwd)"
prefix="$(brew --prefix)"
brew info --json=v2 gnutls > "$work/formula.json"
version="$(jq -er '.formulae[0].versions.stable' "$work/formula.json")"
url="$(jq -er '.formulae[0].urls.stable.url' "$work/formula.json")"
checksum="$(jq -er '.formulae[0].urls.stable.checksum' "$work/formula.json")"
[[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]]
[[ "$(pkg-config --modversion gnutls)" == "$version" ]] || {
  echo "Installed GnuTLS does not match the Homebrew source version." >&2
  exit 1
}
curl --fail --location --silent --show-error "$url" -o "$work/gnutls.tar.xz"
printf '%s  %s\n' "$checksum" "$work/gnutls.tar.xz" | shasum -a 256 -c
tar -xJf "$work/gnutls.tar.xz" -C "$work"
cd "$work/gnutls-$version"
CPPFLAGS="-I$prefix/include" LDFLAGS="-L$prefix/lib -Wl,-headerpad_max_install_names" \
  ./configure --prefix="$work/install" --disable-libdane --disable-static \
  --disable-doc --disable-tools --disable-tests --disable-cxx --disable-guile \
  --without-brotli --without-zstd --with-p11-kit \
  --with-default-trust-store-file=/etc/ssl/cert.pem
make -j4
make install
