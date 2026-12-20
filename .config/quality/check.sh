#!/usr/bin/env bash
set -euo pipefail

mise trust --yes .config/mise/config.toml
mise install --locked --yes
mkdir -p .build/reports/ci

run_moon() {
  mkdir -p .cache/moon
  exec mise exec -- moon "$@"
}

run_infrastructure_code_check() {
  exec mise exec -- bash .config/quality/code.sh code:check --without-php --skip-renovate
}

run_workflow_lint() {
  exec mise exec -- bash .config/github/workflow-lint.sh
}

run_security_check() {
  exec mise exec -- bash .config/quality/security.sh
}

verify_infrastructure() {
  exec mise exec -- bash .config/shell/quality-test.sh
}

run_license_task() {
  local task=$1
  shift
  exec mise exec -- bash .config/license/headers.sh "${task#license:}" "$@"
}

run_code_task() {
  exec mise exec -- bash .config/quality/code.sh "$1"
}

run_checks() {
  local status=0
  mise exec -- bash .config/quality/code.sh code:check || status=1
  mise exec -- bash .config/license/headers.sh check || status=1
  mise exec -- bash .config/shell/quality-test.sh || status=1
  if [[ ${1:-} != quality-check ]]; then
    mise exec -- bash .config/quality/security.sh || status=1
  fi
  return "$status"
}

case ${1:-} in
  moon) run_moon "${@:2}" ;;
  infrastructure-code-check) run_infrastructure_code_check ;;
  workflow-lint) run_workflow_lint ;;
  security:check) run_security_check ;;
  verify) verify_infrastructure ;;
  license:*) run_license_task "$@" ;;
  '') run_checks ;;
  quality-check) run_checks "$1" ;;
  *) run_code_task "$1" ;;
esac
