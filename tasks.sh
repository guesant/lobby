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

case ${1:---help} in
  -h | --help)
    usage
    ;;
  moon | license:apply)
    command=$1
    shift
    directory=$(dirname -- "${BASH_SOURCE[0]}")
    exec "${directory}/host.sh" exec -- bash .config/lima/guest-task.sh "$command" "$@"
    ;;
  check | quality-check | test | build | clean | run | package | release | reproducibility | docs | dependency-snapshot | artifact-sbom | provenance | scan-artifact | verify-artifact | workflow-lint | security:check | verify | license:check | code:check | code:fix | format:check | format:fix | lint:check | lint:fix)
    if [[ $# -ne 1 ]]; then
      usage >&2
      exit 2
    fi
    directory=$(dirname -- "${BASH_SOURCE[0]}")
    exec "${directory}/host.sh" exec -- bash .config/lima/guest-task.sh "$1"
    ;;
  exec)
    if [[ $# -ne 2 || -z ${2:-} ]]; then
      usage >&2
      exit 2
    fi

    directory=$(dirname -- "${BASH_SOURCE[0]}")
    exec "${directory}/host.sh" exec -- /bin/bash -c "$2"
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac
