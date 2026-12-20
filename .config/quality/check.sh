#!/usr/bin/env bash
set -euo pipefail

mise trust --yes .config/mise/config.toml
mise install --locked --yes
mkdir -p .build/reports/ci
case ${1:-} in
  moon)
    shift
    mkdir -p .cache/moon
    exec mise exec -- moon "$@"
    ;;
  infrastructure-code-check) exec mise exec -- bash .config/quality/code.sh code:check --without-php ;;
  workflow-lint) exec mise exec -- bash .config/github/workflow-lint.sh ;;
  security:check) exec mise exec -- bash .config/quality/security.sh ;;
  verify) exec mise exec -- bash .config/shell/quality-test.sh ;;
  license:*) exec mise exec -- bash .config/license/headers.sh "${1#license:}" "${@:2}" ;;
  '' | quality-check) ;;
  *) exec mise exec -- bash .config/quality/code.sh "$1" ;;
esac

status=0
mise exec -- bash .config/quality/code.sh code:check || status=1
mise exec -- bash .config/license/headers.sh check || status=1
mise exec -- bash .config/shell/quality-test.sh || status=1
if [[ ${1:-} != quality-check ]]; then
  mise exec -- bash .config/quality/security.sh || status=1
fi
exit "$status"
