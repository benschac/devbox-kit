#!/usr/bin/env bash
# Exercise Alchemy and the SSH boundary locally with a fake SSH client.
set -euo pipefail
cd "$(dirname "$0")"
bash -n devbox.sh
bash -n checkout.sh
bash -n bootstrap.sh
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
mkdir "$sandbox/kit"
cp alchemy.run.ts devbox.sh bootstrap.sh checkout.sh package.json "$sandbox/kit/"
ln -s "$PWD/node_modules" "$sandbox/kit/node_modules"
cd "$sandbox/kit"
export HOME="$sandbox/home" XDG_CONFIG_HOME="$sandbox/config with spaces"
mkdir -p "$HOME"

(
  source ./bootstrap.sh
  id() {
    case "$1" in
      -u) echo 1001 ;;
      -Gn) echo devbox ;;
      devbox) return 0 ;;
    esac
  }
  getent() { echo 'devbox:x:1001:1001::/home/devbox:/bin/bash'; }
  sudo() {
    [[ $* == "-n -l -U devbox" ]] || return 2
    echo "$mock_policy"
    return "$mock_status"
  }
  mock_policy='User devbox is not allowed to run sudo on devbox.'
  mock_status=1
  if (prepare_account marker) 2>unexpected.log; then exit 1; fi
  echo 1001 > marker
  prepare_account marker
  mock_status=0
  prepare_account marker
  mock_policy='User devbox may run the following commands on devbox: (ALL) ALL'
  if (prepare_account marker) 2>privileged.log; then exit 1; fi
  grep -q 'sudo privileges' privileged.log
  mock_status=1
  mock_policy='sudo: unable to initialize policy plugin'
  if (prepare_account marker) 2>policy-error.log; then exit 1; fi
)
cat > ssh <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
# Serve a real Git upload-pack locally in place of GitHub.
if [[ " $* " == *" git@github.com git-upload-pack 'demo/sample.git' " ]]; then
  [[ " $* " == *" -i $HOME/.ssh/devbox-sample "* ]]
  [[ " $* " == *" StrictHostKeyChecking=yes "* ]]
  exec git upload-pack "$HOME/fixture"
fi
echo invoked >> "$HOME/calls"
[[ " $* " == *" StrictHostKeyChecking=yes "* ]]
[[ " $* " == *" ForwardAgent=no "* ]]
[[ " $* " == *" UserKnownHostsFile=$HOME/.ssh/devbox-known-hosts "* ]]
case " $* " in
  *" ubuntu@192.0.2.10 "*) cmp - bootstrap.sh ;;
  *" devbox@192.0.2.10 exec /bin/bash -se -- sample demo/sample ")
    cmp - checkout.sh
    id() { echo devbox; }
    export -f id
    /bin/bash -se -- sample demo/sample < checkout.sh
    ;;
  *) exit 99 ;;
esac
exit "${SSH_RESULT:-0}"
MOCK
chmod +x ssh
export ALCHEMY_TELEMETRY_DISABLED=1
export PATH="$PWD:$PATH" DEVBOX_SSH=ubuntu@192.0.2.10
if [[ ! -x ./ssh || $(command -v ssh) != "$PWD/ssh" ]]; then
  echo "Refusing to run without the SSH fixture" >&2
  exit 1
fi
for target in -bad@192.0.2.10 ubuntu@999.0.2.10 ubuntu@192.0.2.010 devbox@192.0.2.10; do
  if DEVBOX_SSH=$target bun run plan --no-input >bad-target.log 2>&1; then exit 1; fi
  grep -q 'Set DEVBOX_SSH' bad-target.log
  if DEVBOX_SSH=$target bash devbox.sh bootstrap 2>bad-address.log; then exit 1; else [[ $? == 2 ]]; fi
done
bun run plan --no-input
[[ ! -e $HOME/calls ]]
bun run deploy --yes --no-input
[[ $(wc -l < "$HOME/calls") -eq 1 ]]
if SSH_RESULT=42 bun run deploy --yes --no-input >failed.log 2>&1; then exit 1; fi
[[ $(wc -l < "$HOME/calls") -eq 2 ]]
echo "Local SSH boundary checks passed"

# Exercise project registration and a real Git clone against a local fixture only.
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ALLOW_PROTOCOL=ssh
[[ -z $(bun run projects) ]]
if XDG_CONFIG_HOME=relative bash devbox.sh add demo/rejected 2>/dev/null; then exit 1; fi
if XDG_CONFIG_HOME=$PWD bash devbox.sh add demo/rejected 2>inside.log; then exit 1; fi
grep -q 'outside' inside.log
[[ ! -e devbox/projects/rejected ]]
XDG_CONFIG_HOME= bash devbox.sh add demo/default
[[ -f $HOME/.config/devbox/projects/default/repo ]]
bun run add-project demo/Example example
bun run add-project demo/sample
[[ $(bun run projects) == $'example\tdemo/Example\nsample\tdemo/sample' ]]
if bash devbox.sh add other/sample 2>/dev/null; then exit 1; fi
if bash devbox.sh add demo/sample ../escape 2>/dev/null; then exit 1; fi
if bash devbox.sh checkout ../sample 2>/dev/null; then exit 1; fi
registry="$XDG_CONFIG_HOME/devbox/projects"
[[ ! -e projects && -f $registry/sample/repo ]]
ln -s "$registry/sample" "$registry/linked"
if bash devbox.sh checkout linked 2>/dev/null; then exit 1; fi
unlink "$registry/linked"
echo 'demo/sample;exit' > "$registry/sample/repo"
if bash devbox.sh checkout sample 2>/dev/null; then exit 1; fi
echo demo/sample > "$registry/sample/repo"
[[ $(wc -l < "$HOME/calls") -eq 2 ]]

if bash devbox.sh checkout sample 2>missing.log; then exit 1; fi
grep -q 'Missing project deploy key' missing.log
mkdir -p "$HOME/.ssh"
touch "$HOME/.ssh/devbox-sample"
git init -q -b main "$HOME/fixture"
echo initial > "$HOME/fixture/file"
git -C "$HOME/fixture" add file
git -C "$HOME/fixture" -c user.name=Test -c user.email=test@example.invalid commit -qm initial
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.file://$HOME/fixture.insteadOf"
export GIT_CONFIG_VALUE_0=git@github.com:demo/sample.git
if bash devbox.sh checkout sample 2>rewrite.log; then exit 1; fi
grep -q 'Refusing a Git URL rewrite' rewrite.log
[[ ! -e $HOME/src/sample ]]
unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0
GIT_SSH_COMMAND=false bun run checkout sample
[[ $(cat "$HOME/src/sample/file") == initial ]]
[[ $(git -C "$HOME/src/sample" config --local --get core.sshCommand) == *'/.ssh/devbox-sample' ]]
echo local > "$HOME/src/sample/file"
bun run checkout sample
[[ $(cat "$HOME/src/sample/file") == local ]]
git -C "$HOME/src/sample" config url.https://example.invalid/.insteadOf git@github.com:
if bash devbox.sh checkout sample 2>rewrite.log; then exit 1; fi
grep -q 'unexpected checkout' rewrite.log
git -C "$HOME/src/sample" config --unset url.https://example.invalid/.insteadOf
git -C "$HOME/src/sample" remote set-url origin git@github.com:other/sample.git
if bash devbox.sh checkout sample 2>wrong.log; then exit 1; fi
grep -q 'unexpected checkout' wrong.log
[[ $(cat "$HOME/src/sample/file") == local ]]
echo "Project checkout checks passed"
