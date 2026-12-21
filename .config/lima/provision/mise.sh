#!/bin/sh

set -eu

# shellcheck source=.config/lima/toolchain.env
. "${1:-/usr/local/share/unified/toolchain.env}"

staging=$(mktemp -d)

trap 'rm -r -- "$staging"' EXIT

url="https://github.com/$MISE_REPOSITORY/releases/download/$MISE_VERSION/mise-$MISE_VERSION-linux-x64.tar.gz"

curl --fail --silent --show-error --location --retry 3 --output "$staging/mise.tar.gz" "$url"

printf '%s  %s\n' "$MISE_SHA256" "$staging/mise.tar.gz" | sha256sum --check

tar -xzf "$staging/mise.tar.gz" -C "$staging"

install -m 0755 "$staging/mise/bin/mise" "${2:-/usr/local/bin/mise}"
