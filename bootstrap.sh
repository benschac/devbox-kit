#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "$*" >&2
  exit 1
}

prepare_account() {
  local marker=$1
  if ! id devbox >/dev/null 2>&1; then
    [[ ! -e /home/devbox && ! -L /home/devbox && ! -e $marker && ! -L $marker ]] ||
      fail "Unexpected previous devbox account data"
    useradd --create-home --user-group --shell /bin/bash devbox
    id -u devbox > "$marker"
  fi
  local uid
  uid=$(id -u devbox)
  [[ -f $marker && ! -L $marker && $(cat "$marker") == "$uid" &&
     $uid -ge 1000 && $(id -Gn devbox) == devbox &&
     $(getent passwd devbox | cut -d: -f6) == /home/devbox ]] ||
    fail "Unexpected existing devbox account"
  if command -v sudo >/dev/null; then
    # sudo -l can exit successfully even when it explicitly denies access.
    local policy status=0
    policy=$(LC_ALL=C sudo -n -l -U devbox 2>&1) || status=$?
    [[ $status -le 1 && $policy =~ ^"User devbox is not allowed to run sudo on "[a-zA-Z0-9_.-]+\.$ ]] ||
      fail "Could not verify that devbox has no sudo privileges"
  fi
}

main() {
  [[ $EUID == 0 && $(uname -m) == x86_64 && -d /run/systemd/system ]] ||
    fail "Expected root on a systemd x86-64 VPS"
  source /etc/os-release
  [[ $ID == ubuntu && $VERSION_ID == 24.04 ]] || fail "Expected Ubuntu 24.04 LTS"
  echo "$PRETTY_NAME, $(nproc) CPUs"
  free -h
  df -h /

  prepare_account /var/lib/devbox.uid
  work=$(mktemp -d)
  trap 'rm -rf -- "$work"' EXIT
  export DEBIAN_FRONTEND=noninteractive
  local apt=(apt-get -o DPkg::Lock::Timeout=120 -o APT::Update::Error-Mode=any)
  "${apt[@]}" update
  "${apt[@]}" install -y ca-certificates curl git tmux unzip build-essential jq ripgrep libdigest-sha-perl

  if ! command -v tailscale >/dev/null; then
    curl -fsSL https://pkgs.tailscale.com/stable/ubuntu/noble.noarmor.gpg -o "$work/tailscale.gpg"
    echo "3e03dacf222698c60b8e2f990b809ca1b3e104de127767864284e6c228f1fb39  $work/tailscale.gpg" | sha256sum -c -
    install -m 0644 "$work/tailscale.gpg" /usr/share/keyrings/tailscale-archive-keyring.gpg
    echo 'deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu noble main' > "$work/tailscale.list"
    install -m 0644 "$work/tailscale.list" /etc/apt/sources.list.d/tailscale.list
    "${apt[@]}" update
    "${apt[@]}" install -y tailscale
  fi
  systemctl enable --now tailscaled

  loginctl enable-linger devbox
  tailscale version
}

# Keep package managers from reading the SSH script stream.
if [[ ${BASH_SOURCE[0]:-$0} == "$0" ]]; then
  main </dev/null
fi
