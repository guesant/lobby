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

mkdir -p "$checkout/.config/lima" "$checkout/.build/reports" "$fixture/outside" "$checkout/tools/package/common" "$checkout/tools/release"
cp .config/lima/guest-{clean,task}.sh "$checkout/.config/lima/"
cp tools/package/common/build.sh "$checkout/tools/package/common/"
cp tools/release/run.sh "$checkout/tools/release/"
touch "$checkout/.build/reports/check.log" "$fixture/outside/keep"
ln -s "$fixture/outside" "$checkout/.cache"

cd "$checkout"
status=0
bash .config/lima/guest-task.sh unknown || status=$?
test "$status" -eq 2
for task in docs release; do
  result=$(bash .config/lima/guest-task.sh "$task")
  [[ $result == "$task: skipped"* ]]
done
bash .config/lima/guest-task.sh clean
bash .config/lima/guest-task.sh clean
test ! -e .build
test ! -L .cache
test -f "$fixture/outside/keep"
