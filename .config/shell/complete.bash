# shellcheck shell=bash
# shellcheck disable=SC2154 # The activation recipe defines _tatu_root.
_tatu_complete() {

  local recipes match

  COMPREPLY=()

  if ((COMP_CWORD == 1)); then

    recipes='vm tasks'

  elif ((COMP_CWORD >= 2)); then

    recipes=$(bash "$_tatu_root/.config/shell/recipes.sh" "$_tatu_root" \
      "${COMP_WORDS[1]}" "${COMP_WORDS[@]:2:COMP_CWORD-2}")

  else

    return 0

  fi

  while IFS= read -r match; do

    COMPREPLY+=("$match")

  done < <(compgen -W "$recipes" -- "${COMP_WORDS[COMP_CWORD]}")

}

complete -F _tatu_complete tatu
