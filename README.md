# Devbox Kit

Prepare one Ubuntu server for development over SSH. Use Alchemy to set up the host, register GitHub projects on your laptop, then clone each one on the server when you grant access.

Designed for one operator and mutually trusted projects. All checkouts run as the same Linux user. Read the [security model](SECURITY.md) before sharing private code.

## Try it without a server

Use a Mac or Linux machine with Bash, Git, OpenSSH and Bun. CI uses Bun 1.4.5. Run commands from the root of this repository.

```sh
bun install --frozen-lockfile --ignore-scripts
bun run test
DEVBOX_SSH=ubuntu@192.0.2.10 bun run plan --detailed
```

Tests use a temporary home, a fake SSH client and a local Git repository. The plan prints the proposed target without contacting it. Tests disable Alchemy telemetry. Its CLI can still check npm for version updates. The example addresses in this guide are placeholders.

## Register a project locally

Replace the example with your GitHub repository and a short lowercase name.

```sh
bun run add-project example/Example-App sample
bun run projects
```

The name defaults to the repository name when omitted. Use 1–63 lowercase letters, digits, underscores or hyphens, starting with a letter or digit. Registration stores only the owner and repository in `~/.config/devbox/projects/sample/repo`. If you set `XDG_CONFIG_HOME`, use an absolute path outside the checkout. Nothing is cloned or uploaded during registration.

## Prepare the server

Start with a dedicated x86-64 Ubuntu 24.04 LTS server with systemd and an IPv4 address. Keep its recovery console available. Block inbound public traffic over IPv4 and IPv6 except for temporary SSH from your trusted address. You control provisioning, billing, firewall rules and cancellation through your provider.

1. Register your laptop's public `~/.ssh/id_ed25519.pub` with the administrator account. Use root or a passwordless sudo administrator. Reserve `devbox` for the new unprivileged account.
2. In the provider console, run `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`. Compare its SHA256 fingerprint with the SSH prompt below. Stop on a mismatch.
3. Replace the login in this Bash or zsh session on your laptop.

```bash
export DEVBOX_SSH=ubuntu@192.0.2.10
devbox_ssh_args=(-F /dev/null -o IdentitiesOnly=yes -o ForwardAgent=no
  -o HostKeyAlgorithms=ssh-ed25519 -o GlobalKnownHostsFile=/dev/null
  -o UserKnownHostsFile="$HOME/.ssh/devbox-known-hosts"
  -i "$HOME/.ssh/id_ed25519")
ssh "${devbox_ssh_args[@]}" "$DEVBOX_SSH" 'id && cat /etc/os-release'
bun run plan --detailed
```

Review the target and [bootstrap script](bootstrap.sh) before running **`bun run deploy`**. Each deployment runs the script as root over verified SSH. It checks the operating system, creates or verifies the development account, installs development tools, starts the Tailscale daemon and enables user services after logout. It leaves SSH and firewall rules unchanged. Local Alchemy state and logs live in `.alchemy/`. Destroying that state cannot undo host changes or stop provider billing.

## Switch to private access

In an interactive administrator session, run `sudo tailscale up`. Limit tailnet access to your approved devices. Authorize the laptop's public key in the server's `/home/devbox/.ssh/authorized_keys` as the development user. Use permissions 700 for the directory and 600 for the file.

On the laptop, set the server's Tailscale IPv4 address. Verify its fingerprint again. Keep the recovery console open until both logins work, then close public SSH.

```bash
export DEVBOX_SSH=ubuntu@100.64.0.10
ssh "${devbox_ssh_args[@]}" "$DEVBOX_SSH" id
ssh "${devbox_ssh_args[@]}" "devbox@${DEVBOX_SSH#*@}"
```

Run editors and coding agents as `devbox`. For optional phone access, bind a tool such as [T3 Code](https://t3.codes/) to loopback and use [Tailscale Serve](https://tailscale.com/kb/1312/serve) with restricted tailnet access. Keep pairing links private. Test a disposable task over cellular before granting source access.

## Clone one approved project

For each project, generate a separate [read-only deploy key](https://docs.github.com/en/authentication/connecting-to-github-with-ssh/managing-deploy-keys#deploy-keys) in the server's `devbox` session. Replace `sample` with the registered name. Never overwrite an existing key. The checkout command needs a key that works without a prompt.

```sh
umask 077
mkdir -p ~/.ssh
ssh-keygen -t ed25519 -f ~/.ssh/devbox-sample -C devbox-sample
cat ~/.ssh/devbox-sample.pub
```

Add only the public key to the target repository under **Settings → Deploy keys**. Leave write access unchecked. On the server, run `ssh -F /dev/null -o IdentitiesOnly=yes -i ~/.ssh/devbox-sample -T git@github.com`. Verify the host key against [GitHub's fingerprints](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints) before accepting. A successful GitHub authentication message can exit with status 1.

Back on your laptop, run `bun run checkout sample`. The command connects as `devbox` and clones into `~/src/sample` on the server. Repeat runs leave work intact and refuse conflicting origins or SSH settings. Install project dependencies separately after reviewing the code.

To retire a project, revoke the key on GitHub and review the server checkout for unsaved work. Removing a local registration leaves keys, server files and billing in place.

## License

[MIT](LICENSE)
