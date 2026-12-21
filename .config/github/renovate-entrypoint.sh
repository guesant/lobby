#!/usr/bin/env bash

set -euo pipefail

bootstrap() (

  unset RENOVATE_TOKEN RENOVATE_GITHUB_TOKEN GITHUB_COM_TOKEN GITHUB_TOKEN GH_TOKEN INPUT_TOKEN

  local staging

  staging=$(mktemp -d)

  trap 'find -P "$staging" -depth -delete' EXIT

  mkdir -p "$staging/.config"

  cp -R /unified-bootstrap/mise "$staging/.config/mise"

  bash /unified-bootstrap/install-mise.sh /unified-bootstrap/toolchain.env "$staging/mise"

  cd "$staging"

  ./mise trust --yes .config/mise/config.toml

  ./mise install --locked python uv

)

bootstrap

if (($#)); then

  exec "$@"

fi

exec renovate
