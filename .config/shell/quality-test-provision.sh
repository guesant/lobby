#!/usr/bin/env bash

set -euo pipefail

fixture=$(mktemp -d)

trap 'find -P "$fixture" -depth -delete' EXIT

mkdir -p "$fixture/bin" "$fixture/tmp"

export TMPDIR="$fixture/tmp"

export CALLS="$fixture/calls"

export PATH="$fixture/bin:$PATH"

cat >"$fixture/bin/curl" <<'SH'
#!/bin/sh
exit 0
SH

cat >"$fixture/bin/sha256sum" <<'SH'
#!/bin/sh
printf 'checksum\n' >> "$CALLS"
exit "${CHECKSUM_STATUS:-0}"
SH

cat >"$fixture/bin/tar" <<'SH'
#!/bin/sh
printf 'extract\n' >> "$CALLS"
SH

cat >"$fixture/bin/install" <<'SH'
#!/bin/sh
printf 'install\n' >> "$CALLS"
SH

chmod +x "$fixture/bin/"*

status=0

CHECKSUM_STATUS=42 sh .config/lima/provision/mise.sh .config/lima/toolchain.env || status=$?

test "$status" -eq 42

test "$(cat "$CALLS")" = checksum

test -z "$(find "$TMPDIR" -mindepth 1 -print -quit)"

: >"$CALLS"

sh .config/lima/provision/mise.sh .config/lima/toolchain.env

test "$(cat "$CALLS")" = $'checksum\nextract\ninstall'

test -z "$(find "$TMPDIR" -mindepth 1 -print -quit)"
