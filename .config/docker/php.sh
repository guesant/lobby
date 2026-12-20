#!/usr/bin/env bash

php_image=yiisoftware/yii-php:8.4-fpm@sha256:9adc118d2fe51e1dfe4cf3bd01c521961ba0bdfd9e94f02f7624308eb63a91b0
php_cache_dir=${COMPOSER_CACHE_DIR:-"$PWD/.cache/composer"}

php_container() {
  local command=$1 publish=$2 variable
  shift 2
  local -a docker_options=()
  if [[ -n $publish ]]; then
    docker_options+=(--publish "$publish")
  fi
  for variable in APP_ENV APP_DEBUG APP_C3 APP_HOST_PATH; do
    if [[ -v $variable ]]; then
      docker_options+=(--env "$variable=${!variable}")
    fi
  done

  mkdir -p -- "$php_cache_dir"
  sudo -n docker "$command" --rm --init --interactive \
    --user "$(id -u):$(id -g)" \
    --mount "type=bind,src=$PWD,dst=/app" \
    --mount "type=bind,src=$(cd "$php_cache_dir" && pwd -P),dst=/composer-cache" \
    --workdir /app \
    --env COMPOSER_HOME=/tmp/composer \
    --env COMPOSER_CACHE_DIR=/composer-cache \
    "${docker_options[@]}" \
    --entrypoint /usr/bin/env "$php_image" "$@"
}

run_php_container() {
  php_container run "" "$@"
}

run_composer() {
  run_php_container composer.phar "$@"
}

serve_php_container() {
  container=$(php_container create 127.0.0.1:8080:8080 php yii serve 0.0.0.0)
  trap 'sudo -n docker rm -f "$container" >/dev/null 2>&1 || true' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  sudo -n docker start --attach "$container" &
  wait "$!"
}
