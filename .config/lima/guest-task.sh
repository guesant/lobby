#!/usr/bin/env bash
set -euo pipefail

case ${1:?task required} in
  check)
    mkdir -p .build/reports/ci
    bash .config/quality/check.sh 2>&1 | tee .build/reports/ci/check.log
    ;;
  moon | workflow-lint | security:check | verify | license:check | license:apply | code:check | code:fix | format:check | format:fix | lint:check | lint:fix)
    exec bash .config/quality/check.sh "$@"
    ;;
  clean)
    exec bash .config/lima/guest-clean.sh
    ;;
  package)
    exec bash tools/package/common/build.sh
    ;;
  release | reproducibility | artifact-sbom | provenance | scan-artifact | verify-artifact)
    exec bash tools/release/run.sh "$1"
    ;;
  build | test | run | dependency-snapshot)
    exec bash .config/lima/yii.sh "$1"
    ;;
  docs)
    printf '%s: skipped until the application exists.\n' "$1"
    ;;
  *)
    printf 'Unknown task: %s\n' "$1" >&2
    exit 2
    ;;
esac
