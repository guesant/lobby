#!/usr/bin/env bash

set -euo pipefail

log=$1

shift

mkdir -p .build/reports/ci

"$@" 2>&1 | tee ".build/reports/ci/$log"
