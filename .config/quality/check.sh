#!/usr/bin/env bash

set -euo pipefail

status=0

bash .config/quality/code.sh code:check || status=1

bash .config/license/headers.sh check || status=1

bash .config/shell/quality-test.sh || status=1

bash .config/quality/security.sh || status=1

exit "$status"
