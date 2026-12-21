#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Gabriel R. Antunes
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

checkout=$(pwd -P)

instance=net.guesant.webpage.dev.vm

start_vm() {

  local instances

  instances=$(limactl list --quiet)

  if grep -Fxq -- "$instance" <<<"$instances"; then

    limactl start --tty=false "$instance"

    return

  fi

  limactl start \
    --tty=false \
    --name="$instance" \
    --mount-only="$checkout:w" "$checkout/.config/lima/debian.yaml"

}

run_guest() {

  start_vm

  exec limactl shell --workdir="$checkout" "$instance" -- "$@"

}

manage_vm() {

  exec limactl "$1" "$instance"

}

validate_vm() {

  exec limactl validate "$checkout/.config/lima/debian.yaml"

}

exec_guest() {

  if [[ ${1:-} != -- ]] || (($# < 2)); then

    printf '%s\n' 'Usage: tatu vm exec -- COMMAND [ARGS...]' >&2

    return 2

  fi

  shift

  run_guest "$@"

}

show_logs() {

  if (($# > 1)) || [[ ${1:---follow} != --follow ]]; then

    printf '%s\n' 'Usage: tatu vm logs [--follow]' >&2

    return 2

  fi

  local directory path

  local -a files=()

  directory=$(limactl list "$instance" --format '{{.Dir}}')

  for path in "$directory"/ha.{stdout,stderr}.log "$directory"/serial*.log; do

    if [[ -f $path ]]; then

      files+=("$path")

    fi

  done

  if ((${#files[@]} == 0)); then

    printf 'No Lima logs found for %s\n' "$instance" >&2

    return 1

  fi

  exec tail -n 100 "$@" -- "${files[@]}"

}

show_help() {

  printf '%s\n' 'Usage: tatu vm {start|setup|stop|restart|validate|shell|logs|exec}' \
    'Use logs [--follow] or exec -- COMMAND [ARGS...].'

}

reject_command() {

  printf 'Unknown VM command: %s\n' "$1" >&2

  return 2

}

main() {

  if [[ ${GITHUB_ACTIONS:-} == true ]]; then

    printf '%s\n' 'tatu vm is unavailable in GitHub Actions. Use tatu tasks on the runner.' >&2

    return 1

  fi

  if [[ -e /run/lima-boot-done || -S /run/lima-guestagent.sock ]]; then

    printf '%s\n' 'tatu vm runs on the host.' \
      'Run development commands directly inside the Lima guest.' >&2

    return 1

  fi

  local command=${1:-help}

  if (($#)); then

    shift

  fi

  if [[ $command == help || $command == --help || $command == -h ]]; then

    show_help

    return

  fi

  if ! command -v limactl >/dev/null; then

    printf '%s\n' 'Install Lima and ensure limactl is on PATH.' >&2

    return 127

  fi

  if [[ $command != logs && $command != exec ]] && (($#)); then

    printf 'Unexpected arguments for tatu vm %s.\n' "$command" >&2

    return 2

  fi

  case $command in

    start) start_vm ;;

    setup) start_vm ;;

    stop) manage_vm stop ;;

    restart) manage_vm restart ;;

    validate) validate_vm ;;

    shell) run_guest /bin/bash -il ;;

    logs) show_logs "$@" ;;

    exec) exec_guest "$@" ;;

    *) reject_command "$command" ;;

  esac

}

main "$@"
