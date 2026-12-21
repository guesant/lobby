#!/usr/bin/env bash

set -euo pipefail

checkout=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)

for directory in "$checkout/.build" "$checkout/.cache"; do

  if [[ -e $directory || -L $directory ]]; then

    find -P "$directory" -depth -delete

  fi

done
