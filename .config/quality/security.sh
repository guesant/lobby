#!/usr/bin/env bash

set -euo pipefail

report_dir=.build/reports/ci

mkdir -p "$report_dir"

scan_secrets() (

  snapshot=$(mktemp -d)

  trap 'find -P "$snapshot" -depth -delete' EXIT

  git ls-files -z --cached --others --exclude-standard --deduplicate |
    while IFS= read -r -d '' path; do

      if [[ -f $path && ! -L $path ]]; then

        printf '%s\0' "$path"

      fi

    done |
    tar --null --verbatim-files-from --no-recursion -cf - -T - |
    tar -xf - -C "$snapshot" || return

  gitleaks dir \
    --redact \
    --report-format sarif \
    --report-path "$report_dir/gitleaks.sarif" "$snapshot"

)

differential_scan() {

  [[ ${GITHUB_ACTIONS:-} == true && (${GITHUB_EVENT_NAME:-} == pull_request || ${GITHUB_EVENT_NAME:-} == merge_group) ]]

}

scan_osv() {

  if differential_scan; then

    # shellcheck source=.config/lima/toolchain.env
    . .config/lima/toolchain.env

    CONTAINER_RUNTIME="$CONTAINER_RUNTIME" python .config/quality/dependency_regression.py osv

    return

  fi

  local result=0

  osv-scanner scan source \
    --recursive \
    --format sarif \
    --output-file "$report_dir/osv.sarif" . || result=$?

  if ((result == 128)); then

    printf '%s\n' 'OSV-Scanner skipped: no supported dependency packages found.'

    return 0

  fi

  return "$result"

}

scan_trivy() (

  if differential_scan; then

    python .config/quality/dependency_regression.py trivy

    return

  fi

  local inventory result=0

  inventory=$(mktemp) || return

  trap 'rm -f -- "$inventory"' EXIT

  trivy fs \
    --cache-dir .cache/trivy \
    --no-progress \
    --scanners vuln \
    --list-all-pkgs \
    --skip-dirs .git \
    --skip-dirs .build \
    --skip-dirs .cache \
    --skip-dirs .local \
    --skip-dirs src/vendor \
    --format json \
    --output "$inventory" . || return

  trivy convert \
    --severity HIGH,CRITICAL \
    --exit-code 1 \
    --format sarif \
    --output "$report_dir/trivy.sarif" "$inventory" || result=1

  trivy convert --format cyclonedx --output "$report_dir/dependencies.cdx.json" "$inventory" || result=1

  trivy convert --format spdx-json --output "$report_dir/dependencies.spdx.json" "$inventory" || result=1

  return "$result"

)

scan_semgrep() {

  UV_PROJECT_ENVIRONMENT="$PWD/.cache/semgrep/venv" \
    uv run \
    --project .config/quality/semgrep \
    --locked \
    --link-mode copy semgrep scan \
    --metrics off \
    --error \
    --config .config/quality/semgrep.yaml \
    --sarif-output "$report_dir/semgrep.sarif" .

}

scan_all() {

  local status=0

  scan_secrets || status=1

  scan_osv || status=1

  scan_trivy || status=1

  scan_semgrep || status=1

  return "$status"

}

reject_scan() {

  exit 2

}

case ${1:-} in

  gitleaks) scan_secrets ;;

  osv) scan_osv ;;

  trivy) scan_trivy ;;

  semgrep) scan_semgrep ;;

  '') scan_all ;;

  *) reject_scan ;;

esac
