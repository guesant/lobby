#!/bin/bash

set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

apt-get update

apt-get satisfy -y \
  --no-install-recommends \
  'curl (>= 8.14.1-2+deb13u7)' \
  'git (>= 1:2.47.3-0+deb13u1)' \
  'docker.io (>= 26.1.5+dfsg1-9+deb13u1+b1)' \
  'docker-cli (>= 26.1.5+dfsg1-9+deb13u1+b1)' \
  'docker-buildx (>= 0.13.1+ds1-3)' \
  'docker-compose (>= 2.26.1-4)'

systemctl enable --now docker.service
