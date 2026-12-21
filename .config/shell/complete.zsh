if (( ! $+functions[compdef] )); then
  autoload -Uz compinit
  compinit -D
fi

_tatu_complete() {
  local recipes
  local -a modules
  if (( CURRENT == 2 )); then
    compadd -- vm tasks
  elif (( CURRENT >= 3 )); then
    if (( CURRENT > 3 )); then
      modules=("${(@)words[3,CURRENT-1]}")
    fi
    recipes=$(bash "$_tatu_root/.config/shell/recipes.sh" "$_tatu_root" "${words[2]}" "${modules[@]}")
    compadd -- ${=recipes}
  fi
}

compdef _tatu_complete tatu
