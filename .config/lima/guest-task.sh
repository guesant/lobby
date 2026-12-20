#!/usr/bin/env bash
set -euo pipefail

record_check() {
  local log=$1
  shift
  mkdir -p .build/reports/ci
  bash .config/quality/check.sh "$@" 2>&1 | tee ".build/reports/ci/$log"
}

run_check() {
  exec bash .config/quality/check.sh "$@"
}

clean_guest() {
  exec bash .config/lima/guest-clean.sh
}

package_application() {
  exec bash tools/package/common/build.sh
}

run_release_task() {
  exec bash tools/release/run.sh "$1"
}

run_yii_task() {
  exec bash .config/lima/yii.sh "$1"
}

skip_docs() {
  printf '%s: skipped until the application exists.\n' "$1"
}

reject_task() {
  printf 'Unknown task: %s\n' "$1" >&2
  exit 2
}

case ${1:?task required} in
  check)
    record_check check.log
    ;;
  infrastructure-code-check)
    record_check check.log "$@"
    ;;
  quality-check)
    record_check check.log "$@"
    ;;
  security:check)
    record_check security.log "$@"
    ;;
  moon)
    run_check "$@"
    ;;
  workflow-lint)
    run_check "$@"
    ;;
  verify)
    run_check "$@"
    ;;
  license:check)
    run_check "$@"
    ;;
  license:apply)
    run_check "$@"
    ;;
  code:check)
    run_check "$@"
    ;;
  code:fix)
    run_check "$@"
    ;;
  format:check)
    run_check "$@"
    ;;
  format:fix)
    run_check "$@"
    ;;
  lint:check)
    run_check "$@"
    ;;
  lint:fix)
    run_check "$@"
    ;;
  clean)
    clean_guest
    ;;
  package)
    package_application
    ;;
  release)
    run_release_task "$1"
    ;;
  reproducibility)
    run_release_task "$1"
    ;;
  artifact-sbom)
    run_release_task "$1"
    ;;
  provenance)
    run_release_task "$1"
    ;;
  scan-artifact)
    run_release_task "$1"
    ;;
  verify-artifact)
    run_release_task "$1"
    ;;
  build)
    run_yii_task "$1"
    ;;
  test)
    run_yii_task "$1"
    ;;
  run)
    run_yii_task "$1"
    ;;
  dependency-snapshot)
    run_yii_task "$1"
    ;;
  docs)
    skip_docs "$1"
    ;;
  *)
    reject_task "$1"
    ;;
esac
