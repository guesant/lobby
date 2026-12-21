#!/usr/bin/env bash

set -euo pipefail

project=$PWD

fixture=$(mktemp -d)

trap 'find -P "$fixture" -depth -delete' EXIT

cd "$fixture"

git init -q

mkdir -p .config/quality .config/lima .github 'nested scripts'

cp "$project/.config/quality/"{format-text.py,metadata.py,ruff.toml} .config/quality/

printf '#!/bin/bash\nif true;then echo ok;fi\n' >'nested scripts/example.sh'

printf '{"key":[1,2]}' >example.json

printf 'answer=42\n' >sample.hcl

printf 'answer=42\n' >sample.py

printf 'answer=42\n' >sample.toml

printf '# Example\n\n* list item\n' >'nested scripts/example.md'

printf 'VALUE=1  \n' >.config/lima/toolchain.env

printf 'root=true\n' >.editorconfig

printf '*    @guesant\n' >.github/CODEOWNERS

printf '%s\n' 'literal\ ' >.gitignore

cp 'nested scripts/example.sh' original

if bash "$project/.config/quality/code.sh" format:check >format.diff; then

  printf '%s\n' 'Expected unformatted files to fail format:check.' >&2

  exit 1

fi

cmp original 'nested scripts/example.sh'

bash "$project/.config/quality/code.sh" format:fix

printf '#!/bin/bash\nif true; then echo ok; fi\n' >expected

cmp expected 'nested scripts/example.sh'

for path in sample.hcl sample.py sample.toml; do

  grep -Fxq 'answer = 42' "$path"

done

grep -Fxq -- '- list item' 'nested scripts/example.md'

grep -Fxq 'VALUE=1' .config/lima/toolchain.env

grep -Fxq 'root = true' .editorconfig

grep -Fxq '* @guesant' .github/CODEOWNERS

grep -Fxq 'literal\ ' .gitignore

bash "$project/.config/quality/code.sh" format:check
