#!/usr/bin/env bash

set -euo pipefail

# shellcheck source=.config/lima/toolchain.env
. .config/lima/toolchain.env

mkdir -p .build/reports/ci

lint_workflows() (

  mkdir -p .build/tmp || return

  local directory workflow

  directory=$(mktemp -d .build/tmp/actionlint.XXXXXX) || return

  trap 'find -P "$directory" -depth -delete' EXIT

  # actionlint 1.7.12 only parses the legacy spelling of same-repository calls.
  for workflow in .github/workflows/*.y*ml; do

    sed -E 's@^([[:space:]]*uses: )\$/([.]github/(workflows/[a-zA-Z0-9_.-]+[.]ya?ml|actions/[a-zA-Z0-9_.-]+))$@\1./\2@' \
      "$workflow" >"$directory/${workflow##*/}" || return

  done

  mise exec -- actionlint -config-file .github/actionlint.yaml "$directory"/*.y*ml

)

validate_renovate() {

  sudo -n "$CONTAINER_RUNTIME" run \
    --rm \
    --network=none \
    --mount "type=bind,src=$PWD/.github/renovate.json,dst=/tmp/renovate.json,readonly" \
    --entrypoint renovate-config-validator \
    ghcr.io/renovatebot/renovate:45.38.0@sha256:a1ea1f30a26c3d3ae6fdfcaa1698d715a7c6edb11a20da25f72b29ad39475979 \
    --strict /tmp/renovate.json

}

if [[ ${1:-} == --renovate-only ]]; then

  validate_renovate

  exit

fi

status=0

lint_workflows || status=1

mise exec -- zizmor --offline --config .github/zizmor.yml --persona=auditor \
  --strict-collection --format=sarif .github/workflows \
  >.build/reports/ci/zizmor.sarif || status=1

if [[ ${1:-} != --skip-renovate ]]; then

  validate_renovate || status=1

fi

exit "$status"
