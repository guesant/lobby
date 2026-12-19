#!/bin/sh
set -eu

export DEBIAN_FRONTEND=noninteractive

apt-get install -y --no-install-recommends \
  composer php8.4-cli php8.4-curl php8.4-intl php8.4-mbstring php8.4-xml php8.4-zip unzip
