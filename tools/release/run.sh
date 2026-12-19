#!/usr/bin/env bash
set -euo pipefail

case ${1:-} in
  release | reproducibility | artifact-sbom | provenance | scan-artifact | verify-artifact)
    printf '%s: skipped until a release artifact exists.\n' "$1"
    ;;
  *)
    printf '%s\n' 'Use release, reproducibility, artifact-sbom, provenance, scan-artifact or verify-artifact.' >&2
    exit 2
    ;;
esac
