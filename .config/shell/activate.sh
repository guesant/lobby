#!/usr/bin/env bash

set -euo pipefail

shell=${1:?Pass bash, fish, or zsh}

root=$(pwd -P)

activate_bourne_shell() {

  printf '_tatu_root=%q\n' "$root"

  cat <<'SHELL'
if [ "${PATH%%:*}" != "$_tatu_root/.config/bin" ]; then
  export PATH="$_tatu_root/.config/bin${PATH:+:$PATH}"
fi
SHELL

  cat ".config/shell/complete.$1"

}

activate_fish() {

  local escaped=${root//\\/\\\\}

  escaped=${escaped//\'/\\\'}

  printf "set -g _tatu_root '%s'\n" "$escaped"

  cat .config/shell/complete.fish

}

invalid_shell() {

  printf 'Unsupported shell: %s. Use bash, fish, or zsh.\n' "$shell" >&2

  return 2

}

case $shell in

  bash) activate_bourne_shell bash ;;

  fish) activate_fish ;;

  zsh) activate_bourne_shell zsh ;;

  *) invalid_shell ;;

esac
