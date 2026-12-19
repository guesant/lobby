#!/bin/sh
set -eu
sudo -n docker info >/dev/null
docker compose version
mise --version
