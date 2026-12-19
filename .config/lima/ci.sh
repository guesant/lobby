#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=.config/lima/toolchain.env
. .config/lima/toolchain.env

stage=$(mktemp -d "${RUNNER_TEMP:?}/unified-lima.XXXXXX")
archive="$stage/lima.tar.gz"
url="https://github.com/$LIMA_REPOSITORY/releases/download/$LIMA_VERSION/lima-${LIMA_VERSION#v}-Linux-x86_64.tar.gz"

sudo apt-get update
sudo apt-get satisfy -y --no-install-recommends \
  'acl (>= 2.3.2-1build1.1)' \
  'qemu-system-x86 (>= 1:8.2.2+ds-0ubuntu1.16)' \
  'qemu-utils (>= 1:8.2.2+ds-0ubuntu1.16)' \
  'ovmf (>= 2024.02-2ubuntu0.10)'
# Lima selects KVM when the device exists, so give the runner access if needed.
if [[ -c /dev/kvm && (! -r /dev/kvm || ! -w /dev/kvm) ]]; then
  sudo setfacl -m "u:${EUID}:rw" /dev/kvm
fi

# shellcheck source=.config/lima/ci-functions.sh
. .config/lima/ci-functions.sh
install_lima "$stage" "$archive" "$url"
printf '%s\n' "$stage/bin" >>"${GITHUB_PATH:?}"
