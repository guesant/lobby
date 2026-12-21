#!/usr/bin/env bash

set -euo pipefail

for test_name in format integration provision; do

  bash ".config/shell/quality-test-$test_name.sh"

  printf '%s infrastructure test passed.\n' "$test_name"

done
