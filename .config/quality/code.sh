#!/usr/bin/env bash

set -euo pipefail

list_files() {

  git ls-files -z --cached --others --exclude-standard --deduplicate -- "$@" |
    while IFS= read -r -d '' file; do

      if [[ -f $file && ! -L $file ]]; then

        printf '%s\0' "$file"

      fi

    done

}

mapfile -d '' shell_files < <(list_files '*.sh' '*.bash' tatu)

mapfile -d '' data_files < <(

  list_files '*.json' '*.md' ':(exclude).config/mise/locks/**'

)

mapfile -d '' yaml_files < <(list_files '*.yml' '*.yaml' ':(exclude).config/mise/locks/**')

mapfile -d '' python_files < <(list_files '*.py')

mapfile -d '' markdown_files < <(list_files '*.md')

mapfile -d '' hcl_files < <(list_files '*.hcl')

mapfile -d '' toml_files < <(list_files '*.toml')

mapfile -d '' editable_toml < <(list_files '*.toml' ':(exclude).config/mise/locks/**')

generated_toml=()

if [[ -d .config/mise/locks ]]; then

  mapfile -d '' generated_toml < <(list_files ':(glob).config/mise/locks/**/*.toml')

fi

toolchain=.config/lima/toolchain.env

php_checks=${2:-}

workflow_lint_mode=${3:-}

hcl() (

  local mode=$1 path status=0

  local formatted

  formatted=$(mktemp) || return

  trap 'unlink -- "$formatted"' EXIT

  for path in "${hcl_files[@]}"; do

    if ! CHECKPOINT_DISABLE=1 packer fmt - <"$path" >"$formatted"; then

      printf '%s: invalid HCL\n' "$path" >&2

      status=1

    elif [[ $mode == fix ]]; then

      if ! cmp -s -- "$path" "$formatted"; then

        cat -- "$formatted" >"$path" || status=1

      fi

    elif [[ $mode == check ]]; then

      diff -u --label "$path" --label "$path (formatted)" "$path" "$formatted" || status=1

    fi

  done

  return "$status"

)

lint_languages() {

  local status=0

  local -a containerfiles javascript

  mapfile -d '' containerfiles < <(list_files Dockerfile 'Dockerfile.*' '*.Dockerfile' Containerfile 'Containerfile.*')

  mapfile -d '' javascript < <(list_files '*.js' '*.mjs' '*.cjs' '*.jsx' '*.ts' '*.tsx' '*.mts' '*.cts')

  if ((${#python_files[@]})); then

    pyflakes "${python_files[@]}" || status=1

    ruff check --config .config/quality/ruff.toml -- "${python_files[@]}" || status=1

  fi

  if ((${#containerfiles[@]})); then

    hadolint "${containerfiles[@]}" || status=1

  fi

  if ((${#javascript[@]})); then

    biome lint -- "${javascript[@]}" || status=1

    ast-grep scan --rule .config/quality/ast-grep.yml -- "${javascript[@]}" || status=1

  fi

  if [[ -f package.json ]]; then

    knip || status=1

  fi

  return "$status"

}

format() {

  local status=0

  if ((${#shell_files[@]})); then

    shfmt -ci -i 2 "$1" -- "${shell_files[@]}" || status=1

  fi

  if ((${#data_files[@]})); then

    prettier "$2" -- "${data_files[@]}" || status=1

  fi

  if [[ $1 == -w ]]; then

    yaml_spacing --format --fix || status=1

  else

    yaml_spacing --format || status=1

  fi

  local mode=check

  local -a check_flag=(--check)

  if [[ $1 == -w ]]; then

    mode=fix

    check_flag=()

  fi

  if ((${#python_files[@]})); then

    ruff format --config .config/quality/ruff.toml "${check_flag[@]}" -- "${python_files[@]}" || status=1

  fi

  if ((${#editable_toml[@]})); then

    taplo fmt "${check_flag[@]}" "${editable_toml[@]}" || status=1

  fi

  if ((${#generated_toml[@]})); then

    # Mise verifies these generated files by digest. Check them without editing.
    taplo fmt --check "${generated_toml[@]}" || status=1

  fi

  if [[ -f $toolchain ]]; then

    shfmt -ln posix -i 2 "$1" -- "$toolchain" || status=1

  fi

  hcl "$mode" || status=1

  if [[ $php_checks != --without-php && -f src/composer.json ]]; then

    bash .config/tasks/yii.sh "format:$mode" || status=1

  fi

  python .config/quality/metadata.py "$mode" || status=1

  python .config/quality/format-text.py "$mode" || status=1

  return "$status"

}

yaml_spacing() {

  if ((${#yaml_files[@]})); then

    uv run --locked --script .config/quality/check-yaml-spacing.py "$@" "${yaml_files[@]}"

  fi

}

lint() {

  local status=0

  shellcheck -x -- "${shell_files[@]}" || status=1

  python .config/quality/check-bash-cases.py "${shell_files[@]}" || status=1

  python .config/quality/check-bash-spacing.py "${shell_files[@]}" || status=1

  if [[ -f $toolchain ]]; then

    # These variables are consumed by the scripts that source the file.
    shellcheck -s sh --exclude=SC2034 -- "$toolchain" || status=1

  fi

  hcl lint || status=1

  if ((${#toml_files[@]})); then

    taplo check "${toml_files[@]}" || status=1

  fi

  python .config/quality/metadata.py lint || status=1

  lint_languages || status=1

  if [[ -f src/composer.json ]]; then

    python .config/quality/php_version.py || status=1

  fi

  if [[ $php_checks != --without-php && -f src/composer.json ]]; then

    bash .config/tasks/yii.sh lint || status=1

  fi

  yamllint -c .config/quality/yamllint.yml . || status=1

  yaml_spacing || status=1

  bash .config/github/workflow-lint.sh "$workflow_lint_mode" || status=1

  if ((${#markdown_files[@]})); then

    markdownlint-cli2 --config .config/quality/markdownlint.yaml "${markdown_files[@]}" || status=1

  fi

  python .config/quality/check-markdown-shell.py || status=1

  local -a stylesheets

  mapfile -d '' stylesheets < <(list_files '*.css')

  if ((${#stylesheets[@]})); then

    stylelint --config .config/quality/stylelint.json -- "${stylesheets[@]}" || status=1

  fi

  # Codeception's suite actors repeat framework boilerplate.
  jscpd \
    --exit-code=1 \
    --ignore '**/mise/locks/**,**/tests/Support/**,**/tests/_output/**' \
    --reporters console,sarif \
    --output .build/reports/ci tatu .config .github \
    src/src src/config src/tests src/public/index.php || status=1

  return "$status"

}

apply_lint_fixes() {

  if ((${#python_files[@]})); then

    ruff check --config .config/quality/ruff.toml --fix -- "${python_files[@]}" || return

  fi

  local patch shellcheck_status=0

  patch=$(shellcheck -x --format=diff -- "${shell_files[@]}") || shellcheck_status=$?

  if ((shellcheck_status > 1)); then

    return "$shellcheck_status"

  fi

  if [[ -n $patch ]]; then

    git apply --check <<<"$patch" || return

    git apply <<<"$patch" || return

  fi

  python .config/quality/check-bash-spacing.py --fix "${shell_files[@]}" || return

  yaml_spacing --fix

}

check_format() {

  format -d --check

}

fix_format() {

  format -w --write

}

fix_lint() {

  apply_lint_fixes && lint

}

check_code() {

  local status=0

  check_format || status=1

  lint || status=1

  return "$status"

}

fix_code() {

  local status=0

  apply_lint_fixes || status=1

  fix_format || status=1

  lint || status=1

  return "$status"

}

reject_code_task() {

  exit 2

}

case ${1:?task required} in

  format:check) check_format ;;

  format:fix) fix_format ;;

  lint:check) lint ;;

  lint:fix) fix_lint ;;

  code:check) check_code ;;

  code:fix) fix_code ;;

  *) reject_code_task ;;

esac
