#!/usr/bin/env bash
set -euo pipefail

case ${1:?expected check or apply} in
  check) exec reuse lint ;;
  apply)
    shift
    if (($# == 0)); then
      printf '%s\n' 'Pass the paths of new GPL-3.0-or-later files to annotate.' >&2
      exit 2
    fi
    exec reuse annotate --copyright '2026 Gabriel R. Antunes' \
      --license GPL-3.0-or-later --skip-existing --skip-global --skip-unrecognised "$@"
    ;;
  *) exit 2 ;;
esac
