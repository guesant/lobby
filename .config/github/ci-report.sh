#!/usr/bin/env bash

set -euo pipefail

{

  printf '## CI results\n\n'

  printf -- '- Tasks: **%s**\n' "${TASKS_RESULT:?}"

  printf -- '- Dependency review: **%s**\n' "${DEPENDENCY_RESULT:?}"

} >>"${GITHUB_STEP_SUMMARY:?}"

if [[ $TASKS_RESULT != success ]]; then

  printf '::error::CI tasks ended with %s.\n' "$TASKS_RESULT"

  exit 1

fi

expected=skipped

if [[ ${CI_EVENT:?} == pull_request ]]; then

  expected=success

fi

if [[ $DEPENDENCY_RESULT != "$expected" ]]; then

  printf '::error::Dependency review ended with %s, expected %s.\n' "$DEPENDENCY_RESULT" "$expected"

  exit 1

fi
