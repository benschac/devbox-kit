#!/usr/bin/env bash
# Sent over SSH after the owner grants access to one repository.
set -euo pipefail
umask 077

checkout() {
  [[ $(id -un) == devbox && $EUID != 0 ]] || { echo "Run as devbox" >&2; exit 1; }
  local name=$1 url="git@github.com:$2.git"
  local dest="$HOME/src/$name" key="$HOME/.ssh/devbox-$name"
  local transport="ssh -F /dev/null -o BatchMode=yes -o IdentitiesOnly=yes -o ForwardAgent=no -o StrictHostKeyChecking=yes -i $key"

  unset GIT_SSH_COMMAND
  if [[ -e $dest || -L $dest ]]; then
    [[ ! -L $dest && -d $dest/.git && $(git -C "$dest" config --local --get remote.origin.url) == "$url" &&
       $(git -C "$dest" remote get-url origin) == "$url" &&
       $(git -C "$dest" config --local --get core.sshCommand) == "$transport" ]] ||
      { echo "Refusing to change an unexpected checkout at $dest" >&2; exit 1; }
    echo "Existing checkout at $dest left unchanged"
    return
  fi
  [[ -f $key && ! -L $key ]] || { echo "Missing project deploy key at $key" >&2; exit 1; }
  mkdir -p "$HOME/src"
  [[ $(git ls-remote --get-url "$url") == "$url" ]] ||
    { echo "Refusing a Git URL rewrite for $url" >&2; exit 1; }
  git clone --config "core.sshCommand=$transport" -- "$url" "$dest"
}

checkout "$@" </dev/null
