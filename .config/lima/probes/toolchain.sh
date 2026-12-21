#!/bin/sh

set -eu

# shellcheck source=.config/lima/toolchain.env
. /usr/local/share/unified/toolchain.env

sudo -n "$CONTAINER_RUNTIME" info >/dev/null

"$CONTAINER_RUNTIME" compose version

mise --version
