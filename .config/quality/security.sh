#!/usr/bin/env bash
set -euo pipefail

report_dir=.build/reports/ci
mkdir -p "$report_dir"

status=0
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
  gitleaks dir --redact --report-format sarif \
    --report-path "$report_dir/gitleaks.sarif" "$snapshot"
)

scan_osv() {
  local result=0
  osv-scanner scan source --recursive --format sarif \
    --output-file "$report_dir/osv.sarif" . || result=$?
  if ((result == 128)); then
    printf '%s\n' 'OSV-Scanner skipped: no supported dependency packages found.'
    return 0
  fi
  return "$result"
}

scan_trivy() {
  trivy fs --no-progress --scanners vuln --severity HIGH,CRITICAL --exit-code 1 \
    --format sarif --output "$report_dir/trivy.sarif" .
}

trivy() {
  command trivy --cache-dir .cache/trivy "$@" \
    --skip-dirs .git --skip-dirs .build --skip-dirs .cache --skip-dirs .local --skip-dirs src/vendor
}

scan_secrets || status=1
scan_osv || status=1
scan_trivy || status=1
UV_PROJECT_ENVIRONMENT="$PWD/.cache/semgrep/venv" \
  uv run --project .config/quality/semgrep --locked --link-mode copy semgrep scan --metrics off --error --config .config/quality/semgrep.yaml \
  --sarif-output "$report_dir/semgrep.sarif" . || status=1
trivy fs --format cyclonedx --output "$report_dir/dependencies.cdx.json" . || status=1
trivy fs --format spdx-json --output "$report_dir/dependencies.spdx.json" . || status=1

exit "$status"
