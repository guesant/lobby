#!/usr/bin/env bash

set -euo pipefail

skip_release_task() {

  printf '%s: skipped until release automation is configured.\n' "$1"

}

reject_task() {

  printf '%s\n' 'Use release, reproducibility, artifact-sbom, provenance, scan-artifact or verify-artifact.' >&2

  exit 2

}

with_artifact() (

  local action=$1 output="$PWD/.build" stage

  if [[ ! -f $output/yii3.tar.gz || ! -f $output/yii3.tar.gz.sha256 ]]; then

    printf '%s\n' 'Yii3 archive or checksum missing. Run ./tatu tasks package first.' >&2

    exit 1

  fi

  stage=$(mktemp -d)

  trap 'rm -rf -- "$stage"' EXIT

  {

    flock -s 9

    cp -- "$output/yii3.tar.gz" "$output/yii3.tar.gz.sha256" "$stage/"

  } 9>"$output/.yii3.lock"

  (

    cd "$stage"

    if [[ $(sha256sum yii3.tar.gz) != "$(<yii3.tar.gz.sha256)" ]]; then

      printf '%s\n' 'Yii3 archive checksum mismatch.' >&2

      exit 1

    fi

  )

  python3 - "$stage" <<'PYTHON'
import sys
import tarfile
from pathlib import Path

stage = Path(sys.argv[1])
with tarfile.open(stage / "yii3.tar.gz", "r:gz") as archive:
    archive.extractall(stage / "app", filter="data")

PYTHON

  "$action" "$stage/app" "$output"

)

verify_artifact() {

  # shellcheck source=.config/container/php.sh
  . .config/container/php.sh

  cd "$1"

  test -f public/index.php

  run_composer check-platform-reqs --no-dev

  APP_ENV=prod APP_DEBUG=false run_php_container php yii hello

}

trivy() {

  mise trust --yes .config/mise/config.toml

  mise install --locked --yes aqua:aquasecurity/trivy

  mise exec aqua:aquasecurity/trivy -- trivy fs --cache-dir .cache/trivy --no-progress "$@"

}

generate_sbom() {

  trivy --format cyclonedx --output "$2/yii3-sbom.cdx.json" "$1"

}

scan_artifact() {

  trivy \
    --scanners vuln \
    --severity HIGH,CRITICAL \
    --exit-code 1 \
    --format json \
    --output "$2/yii3-scan.json" "$1"

}

case ${1:-} in

  release) skip_release_task "$1" ;;

  reproducibility) skip_release_task "$1" ;;

  provenance) skip_release_task "$1" ;;

  artifact-sbom) with_artifact generate_sbom ;;

  scan-artifact) with_artifact scan_artifact ;;

  verify-artifact) with_artifact verify_artifact ;;

  *) reject_task ;;

esac
