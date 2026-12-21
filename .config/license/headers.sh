#!/usr/bin/env bash

set -euo pipefail

check_license() {

  exec reuse lint

}

apply_license() {

  if (($# == 0)); then

    printf '%s\n' 'Pass the paths of new GPL-3.0-or-later files to annotate.' >&2

    exit 2

  fi

  exec reuse annotate \
    --copyright '2026 Gabriel R. Antunes' \
    --license GPL-3.0-or-later \
    --skip-existing \
    --skip-global \
    --skip-unrecognised "$@"

}

reject_action() {

  exit 2

}

case ${1:?expected check or apply} in
  check)

    check_license

    ;;
  apply)

    apply_license "${@:2}"

    ;;
  *)

    reject_action

    ;;
esac
