#!/usr/bin/env bash

set -euo pipefail

mise trust --yes .config/mise/config.toml

mise install --locked --yes

mkdir -p .build/reports/ci .cache/moon

exec mise exec -- moon "$@"
