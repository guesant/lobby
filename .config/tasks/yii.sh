#!/usr/bin/env bash

set -euo pipefail

# shellcheck source=.config/container/php.sh
. .config/container/php.sh

task=${1:?Yii task required}

version_check() {

  run_composer validate --strict --no-check-all --check-lock --no-check-publish || return

  run_composer check-platform-reqs --lock

}

install_dependencies() {

  version_check || return

  run_composer install --no-interaction --no-progress --prefer-dist "$@"

}

build() (

  mkdir -p .build

  stage=$(mktemp -d "$PWD/.build/yii3.XXXXXX")

  trap 'rm -rf -- "$stage"' EXIT

  mkdir "$stage/app"

  tar -C src \
    --exclude=config/.merge-plan.php \
    --exclude=public/assets \
    -cf - composer.json composer.lock config public src yii |
    tar -xf - -C "$stage/app"

  cp LICENSES/BSD-3-Clause.txt "$stage/app/LICENSE"

  cd "$stage/app"

  mkdir -p public/assets runtime

  install_dependencies --no-dev --optimize-autoloader

  run_composer check-platform-reqs --no-dev

  APP_ENV=prod APP_DEBUG=false run_php_container php yii hello

  tar -czf "$stage/yii3.tar.gz" .

  (cd "$stage" && sha256sum yii3.tar.gz >yii3.tar.gz.sha256)

  {

    flock -x 9

    mv -f -- "$stage/yii3.tar.gz" "$stage/yii3.tar.gz.sha256" "$stage/../"

  } 9>"$stage/../.yii3.lock"

)

if [[ $task == build ]]; then

  build

  exit

fi

if [[ $task == dependency-snapshot ]]; then

  mkdir -p .build

  snapshot=$(mktemp .build/yii3-dependencies.XXXXXX)

  trap 'rm -f -- "$snapshot"' EXIT

  (cd src && run_composer show --locked --format=json) >"$snapshot"

  mv -f -- "$snapshot" .build/yii3-dependencies.json

  exit

fi

dev_compose() {

  sudo -n env UID="$(id -u)" GID="$(id -g)" \
    DEV_HOST=127.0.0.1 DEV_PORT=8080 \
    "$CONTAINER_RUNTIME" compose \
    --project-name unified-dev \
    -f container/compose.yml -f container/dev/compose.yml "$@"

}

serve_application() {

  install_dependencies

  dev_compose up --build --wait

  printf 'Yii3: http://localhost:8080\n'

}

stop_application() {

  dev_compose down

}

lint_php() {

  local file

  git ls-files -z --cached --others --exclude-standard --deduplicate -- '*.php' |
    while IFS= read -r -d '' file; do

      if [[ -f $file ]]; then

        printf '%s\0' "$file"

      fi

    done |
    run_php_container xargs -0 -r -n 1 php -l

  run_php_container php -l yii

  prepare_php_checks "$@"

  run_php_container php vendor/bin/psalm --no-cache --no-progress

}

prepare_php_checks() {

  if [[ ${1:-} != --use-installed ]]; then

    install_dependencies

  fi

}

check_php_format() {

  prepare_php_checks "$@"

  run_php_container php vendor/bin/php-cs-fixer check --using-cache=no

}

fix_php_format() {

  prepare_php_checks "$@"

  run_php_container php vendor/bin/php-cs-fixer fix --using-cache=no

}

test_application() {

  install_dependencies

  APP_ENV=test APP_DEBUG=false APP_C3=false run_composer test

}

reject_task() {

  exit 2

}

cd src

case $task in

  install) install_dependencies ;;

  version:check) version_check ;;

  run) serve_application ;;

  stop) stop_application ;;

  lint) lint_php "${@:2}" ;;

  format:check) check_php_format "${@:2}" ;;

  format:fix) fix_php_format "${@:2}" ;;

  test) test_application ;;

  *) reject_task ;;

esac
