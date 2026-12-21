#!/usr/bin/env bash

set -euo pipefail

group=$2

shift 2

if [[ $group == vm ]] && (($# == 0)); then

  printf '%s\n' exec help logs restart setup shell start stop validate

  exit

fi

if [[ $group != tasks ]]; then

  exit 0

fi

if (($# == 0)); then

  printf '%s\n' activate artifact-sbom build check clean code dependency-snapshot docs \
    exec help license moon package provenance quality-check release reproducibility \
    run scan-artifact security stop test verify verify-artifact workflow-lint

  exit

fi

if [[ $1 == activate ]] && (($# == 1)); then

  printf '%s\n' bash fish zsh

elif [[ $1 == code ]] && (($# == 1)); then

  printf '%s\n' check fix format lint

elif [[ $1 == code && (${2:-} == format || ${2:-} == lint) ]] && (($# == 2)); then

  printf '%s\n' check fix

elif [[ $1 == license ]] && (($# == 1)); then

  printf '%s\n' apply check

elif [[ $1 == security ]] && (($# == 1)); then

  printf '%s\n' check

fi
