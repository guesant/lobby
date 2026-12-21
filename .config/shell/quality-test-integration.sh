#!/usr/bin/env bash

set -euo pipefail

fixture=$(mktemp -d)

trap 'find -P "$fixture" -depth -delete' EXIT

checkout="$fixture/checkout"

export GITHUB_STEP_SUMMARY="$fixture/summary.md"

CI_EVENT=pull_request TASKS_RESULT=success DEPENDENCY_RESULT=success bash .config/github/ci-report.sh

CI_EVENT=merge_group TASKS_RESULT=success DEPENDENCY_RESULT=skipped bash .config/github/ci-report.sh

if CI_EVENT=pull_request TASKS_RESULT=success DEPENDENCY_RESULT=skipped bash .config/github/ci-report.sh >"$fixture/gate.log"; then

  printf '%s\n' 'Expected the CI gate to reject a PR with skipped dependency review.' >&2

  exit 1

fi

if CI_EVENT=push TASKS_RESULT=failure DEPENDENCY_RESULT=skipped bash .config/github/ci-report.sh >>"$fixture/gate.log"; then

  printf '%s\n' 'Expected the CI gate to reject a failed check.' >&2

  exit 1

fi

grep -Fq 'Dependency review ended with skipped, expected success.' "$fixture/gate.log"

grep -Fq 'CI tasks ended with failure.' "$fixture/gate.log"

cat >"$fixture/valid-case.sh" <<'BASH'
invoke() { printf '%s\n' "$1"; }
case "$1" in
  release) invoke "$1" ;;
  provenance) invoke "$1" ;;
esac
BASH

cat >"$fixture/invalid-case.sh" <<'BASH'
invoke() { printf '%s\n' "$1"; }
case "$1" in
  release | provenance) invoke "$1" ;;
  docs) printf '%s\n' "$1" ;;
  empty) ;;
  other) invoke "$(date)" ;;
esac
BASH

python .config/quality/check-bash-cases.py "$fixture/valid-case.sh"

if python .config/quality/check-bash-cases.py "$fixture/invalid-case.sh" 2>"$fixture/case-lint.log"; then

  printf '%s\n' 'Expected the Bash case linter to reject invalid arms.' >&2

  exit 1

fi

grep -Fq 'invalid-case.sh:3:3: case arm must have exactly one pattern' "$fixture/case-lint.log"

test "$(grep -c 'case arm must only call one function' "$fixture/case-lint.log")" -eq 3

cat >"$fixture/spacing.sh" <<'BASH'
#!/usr/bin/env bash
printf '%s\n' begin
cat <<'DATA' | tr a-z A-Z
one
two
DATA
printf '%s\n' end
BASH

bash "$fixture/spacing.sh" >"$fixture/spacing-before"

if python .config/quality/check-bash-spacing.py "$fixture/spacing.sh" 2>"$fixture/spacing.log"; then

  printf '%s\n' 'Expected the Bash spacing linter to reject adjacent commands.' >&2

  exit 1

fi

grep -Fq 'spacing.sh:2:1: expected a blank line before the command' "$fixture/spacing.log"

python .config/quality/check-bash-spacing.py --fix "$fixture/spacing.sh"

python .config/quality/check-bash-spacing.py "$fixture/spacing.sh"

bash "$fixture/spacing.sh" >"$fixture/spacing-after"

cmp "$fixture/spacing-before" "$fixture/spacing-after"

cat >"$fixture/options.sh" <<'BASH'
#!/usr/bin/env bash

printf '%s\n' --author 'Example Author' \
  --license GPL-3.0-or-later --skip-existing -- --path
BASH

bash "$fixture/options.sh" >"$fixture/options-before"

if python .config/quality/check-bash-spacing.py "$fixture/options.sh" 2>"$fixture/options.log"; then

  printf '%s\n' 'Expected the Bash linter to reject grouped long options.' >&2

  exit 1

fi

grep -Fq 'put the long option on its own continuation line' "$fixture/options.log"

python .config/quality/check-bash-spacing.py --fix "$fixture/options.sh"

python .config/quality/check-bash-spacing.py "$fixture/options.sh"

bash "$fixture/options.sh" >"$fixture/options-after"

cmp "$fixture/options-before" "$fixture/options-after"

cat >"$fixture/spacing.yml" <<'YAML'
steps:
  - name: Example
    # Keep the comment with its property.
    run: |+
      printf '%s' content
    timeout: 2
    env:
      FIRST: one
      SECOND: two
YAML

cat >"$fixture/expected.yml" <<'YAML'
steps:

  - name: Example

    # Keep the comment with its property.
    run: |+
      printf '%s' content
    timeout: 2

    env:

      FIRST: one

      SECOND: two
YAML

if uv run --locked --script .config/quality/check-yaml-spacing.py "$fixture/spacing.yml" 2>"$fixture/yaml-spacing.log"; then

  printf '%s\n' 'Expected the YAML spacing linter to reject adjacent properties.' >&2

  exit 1

fi

grep -Fq 'expected a blank line between YAML properties' "$fixture/yaml-spacing.log"

uv run --locked --script .config/quality/check-yaml-spacing.py --fix "$fixture/spacing.yml"

cmp "$fixture/expected.yml" "$fixture/spacing.yml"

uv run --locked --script .config/quality/check-yaml-spacing.py --format --fix "$fixture/spacing.yml"

uv run --locked --script .config/quality/check-yaml-spacing.py --format "$fixture/spacing.yml"

mkdir -p "$checkout/.config/tasks" "$checkout/.build/reports" "$fixture/outside" "$checkout/tools/release"

cp .config/tasks/guest-clean.sh "$checkout/.config/tasks/"

cp tools/release/run.sh "$checkout/tools/release/"

touch "$checkout/.build/reports/check.log" "$fixture/outside/keep"

ln -s "$fixture/outside" "$checkout/.cache"

cd "$checkout"

result=$(bash tools/release/run.sh release)

[[ $result == 'release: skipped'* ]]

bash .config/tasks/guest-clean.sh

bash .config/tasks/guest-clean.sh

test ! -e .build

test ! -L .cache

test -f "$fixture/outside/keep"
