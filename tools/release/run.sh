#!/usr/bin/env bash
set -euo pipefail

task=${1:-}

case $task in
  release | reproducibility | provenance)
    printf '%s: skipped until release automation is configured.\n' "$task"
    exit 0
    ;;
  artifact-sbom | scan-artifact | verify-artifact) ;;
  *)
    printf '%s\n' 'Use release, reproducibility, artifact-sbom, provenance, scan-artifact or verify-artifact.' >&2
    exit 2
    ;;
esac

output="$PWD/.build"
if [[ ! -f $output/yii3.tar.gz || ! -f $output/yii3.tar.gz.sha256 ]]; then
  printf '%s\n' 'Yii3 archive or checksum missing. Run ./tasks.sh package first.' >&2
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

app="$stage/app"
if [[ $task == verify-artifact ]]; then
  cd "$app"
  test -f public/index.php
  composer check-platform-reqs --no-dev
  APP_ENV=prod APP_DEBUG=false php yii hello
  exit
fi

mise trust --yes .config/mise/config.toml
mise install --locked --yes aqua:aquasecurity/trivy
trivy() {
  mise exec aqua:aquasecurity/trivy -- trivy fs --cache-dir .cache/trivy --no-progress "$@"
}

case $task in
  artifact-sbom)
    trivy --format cyclonedx --output "$output/yii3-sbom.cdx.json" "$app"
    ;;
  scan-artifact)
    trivy --scanners vuln --severity HIGH,CRITICAL --exit-code 1 \
      --format json --output "$output/yii3-scan.json" "$app"
    ;;
esac
