#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export LC_ALL=C
umask 077

fail() { echo "$*" >&2; exit 2; }

# Keep each operator's project list outside the checkout.
config=${XDG_CONFIG_HOME:-$HOME/.config}/devbox
[[ $config == /* && ! -L $config && ! -L $config/projects ]] ||
  fail "Use an absolute config path without linked devbox directories"
projects=$config/projects

check_name() {
  [[ $1 =~ ^[a-z0-9][a-z0-9_-]{0,62}$ ]] || fail "Use a lowercase project name with letters, digits, - or _"
}

check_repo() {
  [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_][A-Za-z0-9._-]*$ && $1 != *.git ]] ||
    fail "Expected a GitHub owner/repository"
}

read_project() {
  check_name "$1"
  local path="$projects/$1/repo"
  [[ -f $path && ! -L $path && ! -L $projects/$1 ]] || fail "Unknown project: $1"
  repo=$(cat "$path")
  check_repo "$repo"
}

connect() {
  local octet='(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])'
  [[ ${DEVBOX_SSH:-} =~ ^[a-z_][a-z0-9_-]{0,31}@($octet\.){3}$octet$ && $DEVBOX_SSH != devbox@* ]] ||
    fail "Expected DEVBOX_SSH like ubuntu@192.0.2.10"
  exec ssh -F /dev/null -T -o BatchMode=yes -o ConnectTimeout=10 \
    -o IdentitiesOnly=yes -o ForwardAgent=no -o StrictHostKeyChecking=yes \
    -o HostKeyAlgorithms=ssh-ed25519 -o GlobalKnownHostsFile=/dev/null \
    -o UserKnownHostsFile="$HOME/.ssh/devbox-known-hosts" \
    -i "$HOME/.ssh/id_ed25519" "$1@${DEVBOX_SSH#*@}" "$2"
}

case ${1:-} in
  bootstrap)
    [[ $# == 1 ]] || fail "Unexpected bootstrap arguments"
    [[ -n ${DEVBOX_SSH:-} ]] || fail "Set DEVBOX_SSH to the SSH administrator and IPv4 address"
    connect "${DEVBOX_SSH%%@*}" \
      'if [ "$(id -u)" = 0 ]; then exec /bin/bash -se; else exec sudo -n /bin/bash -se; fi' < bootstrap.sh
    ;;
  list)
    shopt -s nullglob
    for path in "$projects"/*/repo; do
      name=$(basename "$(dirname "$path")")
      read_project "$name"
      printf '%s\t%s\n' "$name" "$repo"
    done
    ;;
  add)
    [[ $# == 2 || $# == 3 ]] || fail "Usage: bun run add-project OWNER/REPO [name]"
    check_repo "$2"
    name=${3:-${2#*/}}
    check_name "$name"
    mkdir -p "$projects"
    registry=$(cd -P "$projects" && pwd -P)
    [[ $registry/ != "$(pwd -P)/"* ]] ||
      fail "Keep project registrations outside the Devbox Kit checkout"
    mkdir "$projects/$name"
    printf '%s\n' "$2" > "$projects/$name/repo"
    ;;
  checkout)
    [[ $# == 2 ]] || fail "Usage: bun run checkout NAME"
    read_project "$2"
    # Both values have restricted alphabets before entering the remote shell.
    connect devbox "exec /bin/bash -se -- $2 $repo" < checkout.sh
    ;;
  *) fail "Expected bootstrap, list, add or checkout" ;;
esac
