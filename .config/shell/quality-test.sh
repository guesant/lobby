#!/usr/bin/env bash

set -euo pipefail

python -B .config/quality/dependency_regression_test.py

python -B .config/quality/php_version_test.py

python -B .config/quality/php_version_integration_test.py

for test_name in format integration provision; do

  bash ".config/shell/quality-test-$test_name.sh"

  printf '%s infrastructure test passed.\n' "$test_name"

done
