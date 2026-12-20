#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Gabriel R. Antunes
# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

set -euo pipefail

usage() {
  printf '%s\n' \
    "Usage: ./tasks.sh {check|test|build|clean|{code,format,lint}:{check,fix}|exec 'COMMAND'}" \
    'Moon: moon TASK [ARGS...]' \
    'Checks: quality-check, workflow-lint, security:check, verify, license:check, license:apply PATH...' \
    'Yii3: run, package, dependency-snapshot, artifact-sbom, scan-artifact, verify-artifact' \
    'Stubs: release, reproducibility, docs, provenance'
}

dispatch_guest_task() {
  local directory
  directory=$(dirname -- "${BASH_SOURCE[0]}")
  exec "${directory}/host.sh" exec -- bash .config/lima/guest-task.sh "$@"
}

dispatch_single_task() {
  if [[ $# -ne 1 ]]; then
    reject_usage
  fi
  dispatch_guest_task "$1"
}

dispatch_shell_command() {
  if [[ $# -ne 2 || -z ${2:-} ]]; then
    reject_usage
  fi

  local directory
  directory=$(dirname -- "${BASH_SOURCE[0]}")
  exec "${directory}/host.sh" exec -- /bin/bash -c "$2"
}

reject_usage() {
  usage >&2
  exit 2
}

case ${1:---help} in
  -h)
    usage
    ;;
  --help)
    usage
    ;;
  moon)
    dispatch_guest_task "$@"
    ;;
  license:apply)
    dispatch_guest_task "$@"
    ;;
  check)
    dispatch_single_task "$@"
    ;;
  quality-check)
    dispatch_single_task "$@"
    ;;
  test)
    dispatch_single_task "$@"
    ;;
  build)
    dispatch_single_task "$@"
    ;;
  clean)
    dispatch_single_task "$@"
    ;;
  run)
    dispatch_single_task "$@"
    ;;
  package)
    dispatch_single_task "$@"
    ;;
  release)
    dispatch_single_task "$@"
    ;;
  reproducibility)
    dispatch_single_task "$@"
    ;;
  docs)
    dispatch_single_task "$@"
    ;;
  dependency-snapshot)
    dispatch_single_task "$@"
    ;;
  artifact-sbom)
    dispatch_single_task "$@"
    ;;
  provenance)
    dispatch_single_task "$@"
    ;;
  scan-artifact)
    dispatch_single_task "$@"
    ;;
  verify-artifact)
    dispatch_single_task "$@"
    ;;
  workflow-lint)
    dispatch_single_task "$@"
    ;;
  security:check)
    dispatch_single_task "$@"
    ;;
  verify)
    dispatch_single_task "$@"
    ;;
  license:check)
    dispatch_single_task "$@"
    ;;
  code:check)
    dispatch_single_task "$@"
    ;;
  code:fix)
    dispatch_single_task "$@"
    ;;
  format:check)
    dispatch_single_task "$@"
    ;;
  format:fix)
    dispatch_single_task "$@"
    ;;
  lint:check)
    dispatch_single_task "$@"
    ;;
  lint:fix)
    dispatch_single_task "$@"
    ;;
  exec)
    dispatch_shell_command "$@"
    ;;
  *)
    reject_usage
    ;;
esac
