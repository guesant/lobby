#!/usr/bin/env bash

set -euo pipefail

bin_dir="$RUNNER_TEMP/unified-bin"

mkdir -p -- "$bin_dir"

sh .config/lima/provision/mise.sh .config/lima/toolchain.env "$bin_dir/mise"

printf '%s\n' "$bin_dir" >>"${GITHUB_PATH:?}"
