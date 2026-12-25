#!/usr/bin/env bash

# shellcheck source=.config/lima/toolchain.env
. .config/lima/toolchain.env

php_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)

php_image=

php_cache_dir=${COMPOSER_CACHE_DIR:-"$PWD/.cache/composer"}

ensure_php_image() {

  if [[ -n $php_image ]]; then

    return 0

  fi

  local expected actual embedded image

  expected=$(python "$php_root/.config/quality/php_version.py") || return

  image=$(sudo -n "$CONTAINER_RUNTIME" build \
    --quiet \
    --target toolchain \
    --file "$php_root/src/container/Containerfile" "$php_root/src") || return

  actual=$(sudo -n "$CONTAINER_RUNTIME" run \
    --rm \
    --network=none \
    --entrypoint php "$image" -r 'echo PHP_VERSION;') || return

  embedded=$(sudo -n "$CONTAINER_RUNTIME" run \
    --rm \
    --network=none \
    --entrypoint frankenphp "$image" php-cli -r 'echo PHP_VERSION;') || return

  if [[ $actual != "$expected" || $embedded != "$expected" ]]; then

    printf 'PHP version mismatch: expected %s, CLI %s, FrankenPHP %s\n' "$expected" "$actual" "$embedded" >&2

    return 1

  fi

  php_image=$image

}

run_php_container() {

  ensure_php_image || return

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

  run_php_container composer "$@"

}
