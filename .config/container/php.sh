#!/usr/bin/env bash

# shellcheck source=.config/lima/toolchain.env
. .config/lima/toolchain.env

php_image=yiisoftware/yii-php:8.4-fpm@sha256:9adc118d2fe51e1dfe4cf3bd01c521961ba0bdfd9e94f02f7624308eb63a91b0

php_cache_dir=${COMPOSER_CACHE_DIR:-"$PWD/.cache/composer"}

run_php_container() {

  local variable

  local -a container_options=()

  for variable in APP_ENV APP_DEBUG APP_C3 APP_HOST_PATH; do

    if [[ -v $variable ]]; then

      container_options+=(--env "$variable=${!variable}")

    fi

  done

  mkdir -p -- "$php_cache_dir"

  sudo -n "$CONTAINER_RUNTIME" run \
    --rm \
    --init \
    --interactive \
    --user "$(id -u):$(id -g)" \
    --mount "type=bind,src=$PWD,dst=/app" \
    --mount "type=bind,src=$(cd "$php_cache_dir" && pwd -P),dst=/composer-cache" \
    --workdir /app \
    --env COMPOSER_HOME=/tmp/composer \
    --env COMPOSER_CACHE_DIR=/composer-cache \
    "${container_options[@]}" \
    --entrypoint /usr/bin/env "$php_image" "$@"

}

run_composer() {

  run_php_container composer.phar "$@"

}
