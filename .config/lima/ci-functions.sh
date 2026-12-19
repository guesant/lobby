#!/usr/bin/env bash

install_lima() {
  local stage=$1 archive=$2 url=$3
  curl --fail --silent --show-error --location --retry 3 --output "$archive" "$url"
  printf '%s  %s\n' "$LIMA_SHA256" "$archive" | sha256sum --check
  tar -xzf "$archive" -C "$stage"
}
