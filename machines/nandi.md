# Ubuntu development machine setup

This runbook follows Nandi's x86-64 Ubuntu Desktop 26.04 LTS setup. Follow
sections 1–9 for a Mad Labs development machine. The sections after that
cover optional storage, remote access, and games.

Have the reference Linux host or a backup of its Mad-Labs `.envrc` and
`sandbox-cc` available. You will also need the Mac's SSH key and the team
GitHub, Tailscale, and Mad Swarm credentials.

Use the same published `manjuraj/config` commit as the reference machine to
get the same Nix tools. Replace the example hostname `nandi`, user `manju`,
LAN IP `192.168.7.47`, and Tailscale IP `100.68.132.90` with the new machine's
values. Run commands as the Ubuntu login user unless a step names another
device.

## Contents

1. [Install Ubuntu and host tools](#1-install-ubuntu-and-host-tools)
2. [Set up key-only SSH](#2-set-up-key-only-ssh)
3. [Set up GitHub, Nix, and the shared config](#3-set-up-github-nix-and-the-shared-config)
4. [Create development workspaces](#4-create-development-workspaces)
   - [Verify Linux sandbox helpers](#verify-linux-sandbox-helpers)
5. [Install rootless Docker and Compose](#5-install-rootless-docker-and-compose)
6. [Join the team tailnet](#6-join-the-team-tailnet)
7. [Configure Mad Swarm](#7-configure-mad-swarm)
8. [Install Codex and Claude Code](#8-install-codex-and-claude-code)
9. [Verify after reboot](#9-verify-after-reboot)

- [Optional SSD-backed /tmp](#optional-ssd-backed-tmp)
- [Optional iPhone access](#optional-iphone-access)
- [Remote desktop from the Mac](#remote-desktop-from-the-mac)
- [Games](#games)
  - [Jill of the Jungle](#jill-of-the-jungle)

## 1. Install Ubuntu and host tools

Create an Ubuntu Desktop USB on the Mac, then boot from it and install
Ubuntu to the internal drive. Remove the USB when prompted, boot into the
installed system, and connect to the LAN. Run these commands at the Ubuntu
console. [Create a bootable USB](https://ubuntu.com/desktop/docs/en/26.04/how-to/create-a-bootable-usb-stick/) · [Install Ubuntu Desktop](https://ubuntu.com/os/docs/latest/tutorial/install-ubuntu/install-ubuntu-desktop/)

```bash
sudo hostnamectl set-hostname nandi
sudo apt update
sudo apt install binutils ca-certificates curl direnv git openssh-server \
  openssl rsync tmux vim zsh
sudo systemctl enable --now ssh.service
hostname -I
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

## 2. Set up key-only SSH

On the Mac, copy your public key to the new machine. If SSH prompts you to trust
the host, compare its fingerprint with the one printed at the Ubuntu console.

```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub manju@192.168.7.47
```

Add the host to the Mac's `~/.ssh/config`.

```sshconfig
Host nandi
    HostName 192.168.7.47
    User manju
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
```

Confirm key login from the Mac with `ssh -S none -o BatchMode=yes nandi hostname`.
Then open `ssh nandi` and leave it open while applying these settings in the
Ubuntu shell.

```bash
printf '%s\n' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' \
  | sudo tee /etc/ssh/sshd_config.d/00-key-only.conf >/dev/null
sudo sshd -t && sudo systemctl reload ssh.service
```

From a second Mac terminal, verify that key login succeeds and the connection
with the key disabled returns `Permission denied (publickey)`.

```bash
ssh -S none -o BatchMode=yes nandi hostname
ssh -S none -o BatchMode=yes -o PubkeyAuthentication=no nandi true
```

## 3. Set up GitHub, Nix, and the shared config

On Linux, create a GitHub key for this machine.

```bash
ssh-keygen -t ed25519 -C "$(hostname)"
cat ~/.ssh/id_ed25519.pub
```

Add the public key as an authentication key in GitHub. Run
`ssh -T git@github.com`, verify the host fingerprint if prompted, and check
for your GitHub username in the response.
[GitHub SSH keys](https://github.com/settings/keys) · [GitHub fingerprints](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints)

Clone the config and install Nix in multi-user mode. Enable the features the
shared flake needs before running the first `nix develop`.
[Nix installation guide](https://nixos.org/download/#nix-install-linux)

```bash
mkdir -p "$HOME/Development"
git clone git@github.com:manjuraj/config.git "$HOME/Development/config"
curl --proto '=https' --tlsv1.2 -fsSL https://nixos.org/nix/install | sh -s -- --daemon
printf '\n%s\n' 'extra-experimental-features = nix-command flakes' \
  | sudo tee -a /etc/nix/nix.conf >/dev/null
```

Review any existing files at the symlink destinations before linking the config.

```bash
for file in .zprofile .zshrc .gitconfig .tmux.conf .vimrc; do
  ln -sT "$HOME/Development/config/$file" "$HOME/$file"
done
chsh -s "$(command -v zsh)"
```

Add this to `~/.zshenv` for noninteractive SSH commands. It makes Nix and
user-installed CLIs available when zsh skips `.zprofile`.

```zsh
if [[ :$PATH: != *":$HOME/.local/bin:"* ]]; then
  export PATH="$HOME/.local/bin:$PATH"
fi

if [[ -n ${SSH_CONNECTION:-} && ! -o login && -r /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]]; then
  . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
fi
```

Reconnect over SSH. Compare the config commit with the output of the same Git
command on the reference machine. Use the same published commit on both.
Install Delta for the Git pager, fzf for Ctrl+R history search, and Universal
Ctags for Vim's Gutentags plugin.

```bash
git -C "$HOME/Development/config" rev-parse HEAD
nix profile add --inputs-from "$HOME/Development/config" \
  nixpkgs#delta nixpkgs#fzf nixpkgs#universal-ctags
ln -sT "$HOME/Development/config/fzf.zsh" "$HOME/.fzf.zsh"
nix develop "$HOME/Development/config#rust" -c rustc --version
```

Open a new shell and run `bindkey '^R'`. It should show `fzf-history-widget`.

Run `ctags --version` and open a new file in Vim from a Git checkout to
verify Gutentags. Plain `y` and `p` use Vim's own registers. Over SSH, paste
from the local clipboard using your terminal's paste shortcut in Insert mode.

## 4. Create development workspaces

Sign in to the GitHub CLI supplied by the shared flake. Use the device code
from the terminal to finish authorizing the login in your browser.

```bash
nix develop "$HOME/Development/config#rust" -c gh auth login \
  --hostname github.com --git-protocol ssh --web --skip-ssh-key
nix develop "$HOME/Development/config#rust" -c gh api user --jq .login
```

Create `~/Development/Mad-Labs` on the new host. From the Mac, copy the
parent `.envrc` and executable `sandbox-cc` from a working Linux host.
Replace `reference-linux` with that host's SSH alias.

```bash
ssh nandi 'mkdir -p "$HOME/Development/Mad-Labs"'
scp -3p reference-linux:Development/Mad-Labs/.envrc \
  reference-linux:Development/Mad-Labs/sandbox-cc nandi:Development/Mad-Labs/
```

Review both files on Ubuntu and run `direnv allow ~/Development/Mad-Labs`.
These stack files live outside the config repo. Each workspace inherits
them through `source_up`. Repeat the block below for `n1` through `n5`,
changing the workspace on the first line.

```bash
workspace="$HOME/Development/Mad-Labs/n1"
mkdir -p "$workspace"
git clone git@github.com:Mad-Labs-HQ/mad-scripts.git "$workspace/mad-scripts"
printf '%s\n' 'source_up' > "$workspace/.envrc"
direnv allow "$workspace/.envrc"
nix develop "$HOME/Development/config#rust" \
  -c env MAD_LABS_WORKSPACE_ROOT="$workspace" "$workspace/mad-scripts/mad-repos" \
  clone-missing --where mad_stack=true --where kind=rust
```

Match any additional published repos to the corresponding reference workspace
(`m1`–`m5` on the Mac). Keep their origins and checkout names so Cargo can resolve
sibling dependencies. If your builds need large temporary files, follow the
[SSD-backed /tmp steps](#optional-ssd-backed-tmp) first. Then test the workspace
with `cargo check --locked` in a Rust repo with a committed lockfile and direnv
loaded.

### Verify Linux sandbox helpers

On x86-64 Linux with Nix and the system loader, the stack `.envrc` selects
`sandbox-cc` as Cargo's GNU linker. It sends the listed workers, bridge
clients and restriction helper to Zig. Zig targets glibc 2.38 for the C23
functions in Script Agent's worker. The helpers use Ubuntu's loader and
libraries inside the sandbox. Other links still use `cc`.

When adding a helper, update `sandbox-cc`. After editing the script in
place, run `cargo clean -p PACKAGE` for each affected package to force a
relink. In the workspace's `mad-sandbox` checkout with direnv loaded, run
these checks.

```bash
cargo build --locked --workspace --bins
readelf -l target/debug/mad-sandbox-worker | grep interpreter
cargo test --locked -p mad-sandbox --test restrict_inside_sandbox -- --nocapture
```

Expect `/lib64/ld-linux-x86-64.so.2` and two passing tests on Nandi. If the
worker still names the Nix store, check
`CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNU_LINKER`. An existing environment
override wins. For a user namespace refusal, see the AppArmor note in
section 5.

## 5. Install rootless Docker and Compose

Add Docker's Ubuntu apt repository, then install the packages below. Confirm
the login user's entries have at least 65,536 IDs in the third field of
`/etc/subuid` and `/etc/subgid`.
[Docker's apt repository setup](https://docs.docker.com/engine/install/ubuntu/#install-using-the-apt-repository)

```bash
grep "^$(whoami):" /etc/subuid /etc/subgid
sudo apt install uidmap slirp4netns docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin docker-ce-rootless-extras

sudo systemctl disable --now docker.service docker.socket
if [ -S /run/docker.sock ]; then sudo unlink /run/docker.sock; fi
dockerd-rootless-setuptool.sh install
sudo loginctl enable-linger "$USER"
```

Use Ubuntu's default of `1` for `kernel.apparmor_restrict_unprivileged_userns`
on fresh installs. For a temporary test on Nandi, run
`sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0`. This resets
on reboot. Revisit which tool needs the override before making it persistent.
[Docker's Ubuntu AppArmor guidance](https://docs.docker.com/engine/security/rootless/troubleshoot/#distribution-specific-hint)

Run Docker and Compose from the Linux shell over SSH. Verify that the context
is `rootless`, the security options include `name=rootless`, and the test
container runs. [Docker rootless mode](https://docs.docker.com/engine/security/rootless/)

```bash
docker context show
docker info --format '{{json .SecurityOptions}}'
docker compose version
docker run --rm hello-world
```

## 6. Join the team tailnet

On Linux, install Tailscale and keep your LAN SSH session open. Finish sign-in
on the Mac and select the tailnet that hosts `mad-llm-router`.
[Tailscale Linux setup](https://tailscale.com/docs/install/linux)

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
tailscale status
tailscale ip -4
```

## 7. Configure Mad Swarm

On the Mac, review `m2/mad-swarm/.envrc` before copying it to each Linux checkout.
It should start with `source_up` to inherit the workspace environment,
set `MAD_STACK_ROOT` from the parent directory, and read credentials from
outside the checkout. Keep those credentials in the Swarm environment.

```bash
cd "$HOME/Development/Mad-Labs"
for i in 1 2 3 4 5; do
  scp -p m2/mad-swarm/.envrc "nandi:Development/Mad-Labs/n$i/mad-swarm/.envrc" || break
done
```

Remove any automatic `gh auth token` lookup from the Linux copies before
approving them. A locked login keyring can block direnv. Run `gh auth login`
separately when GitHub CLI authentication is needed.

On Linux, create one MCP token for all five workspaces. Reuse it on reruns.

```bash
install -d -m 700 "$HOME/.config/mad-swarm"
(
  umask 077
  cd "$HOME/.config/mad-swarm" || exit 1
  if [ ! -e mcp-token ]; then openssl rand -hex 32 > mcp-token; fi
)
```

On the Mac, copy the two local credential files and write the router token
from the Login Keychain directly to Nandi. Keep credential values out of Git
and shell history.

```bash
scp -p "$HOME/.config/mad-swarm/hub-passphrase" \
  "$HOME/.config/mad-swarm/parallel-api-key" nandi:.config/mad-swarm/
(
  set -e
  router_token=$(security find-generic-password -s mad-llm-router-token -w)
  test -n "$router_token"
  printf '%s\n' "$router_token" |
    ssh nandi 'umask 077; cat > "$HOME/.config/mad-swarm/router-token"'
)
ssh nandi 'chmod 600 "$HOME"/.config/mad-swarm/{router-token,hub-passphrase,parallel-api-key}'
```

On Linux, review and approve each `.envrc`. The check prints `ready` once its
workspace and credentials are loaded.

```bash
for i in 1 2 3 4 5; do
  cd "$HOME/Development/Mad-Labs/n$i/mad-swarm" || break
  direnv allow . && direnv exec . bash -c '
    [[ "$MAD_STACK_ROOT" == "$(cd .. && pwd -P)" &&
       -n "$SWARM_MCP_TOKEN" && -n "$LLM_ROUTER_TOKEN" &&
       -n "$HUB_PASSPHRASE" && -n "$PARALLEL_API_KEY" ]]
  ' && echo "n$i ready" || break
done
```

Verify that the router lists the configured model.

```bash
cd "$HOME/Development/Mad-Labs/n1/mad-swarm"
direnv exec . bash -s <<'CHECK_MODEL'
set -o pipefail
printf 'Authorization: Bearer %s\n' "$LLM_ROUTER_TOKEN" |
  curl -fsS --noproxy '*' --max-time 10 -H @- "$LLM_ROUTER_URL/models" |
  jq -er --arg model "$LLM_MODEL" '.data[].id | select(. == $model)'
CHECK_MODEL
```

## 8. Install Codex and Claude Code

Install both CLIs as the Ubuntu login user. The `.zshenv` from section 3
puts them on the SSH command path.
[Codex installation](https://learn.chatgpt.com/docs/environments/dev-box) · [Claude Code installation](https://code.claude.com/docs/en/setup)

```bash
mkdir -p "$HOME/.local/bin"
curl -fsSL https://chatgpt.com/codex/install.sh | sh
curl -fsSL https://claude.ai/install.sh | bash
codex --version
claude --version
```

Link both CLIs to the same instructions in the shared config, as on the Mac.
Review any existing file at either destination before replacing it.

```bash
mkdir -p "$HOME/.codex" "$HOME/.claude"
ln -sT "$HOME/Development/config/AGENTS.md" "$HOME/.codex/AGENTS.md"
ln -sT "$HOME/Development/config/AGENTS.md" "$HOME/.claude/CLAUDE.md"
```

Sign in to one CLI at a time on Linux and finish each login on the Mac.

```bash
codex login --device-auth
codex login status
claude auth login
claude auth status --text
```

Use tmux to keep sessions running across SSH disconnects. Substitute `claude`
for `codex` as needed. Give concurrent sessions different checkouts and names.

```bash
cd "$HOME/Development/Mad-Labs/n1/mad-swarm"
tmux new-session -A -s n1 -c "$PWD" 'direnv exec . codex'
```

Press Ctrl+B, then D to detach. Reconnect with `ssh nandi`, then run
`tmux attach -t n1`.

In Codex on the Mac, add the host under **Settings → Connections → SSH**, then
select the remote checkout.
[Codex SSH](https://learn.chatgpt.com/docs/remote-connections#connect-to-an-ssh-host) · [Claude Desktop SSH](https://code.claude.com/docs/en/desktop-ssh)

## 9. Verify after reboot

From the Mac, check that key-only SSH, the development CLIs, and rootless Docker
are available after restarting Ubuntu. Expect the new hostname and the
`rootless` Docker context.

```bash
ssh -S none -o BatchMode=yes nandi \
  'hostname && nix --version && codex --version && claude --version &&
    docker context show && systemctl --user is-active docker'
```

## Optional SSD-backed /tmp

On Nandi, Ubuntu's default RAM-backed `/tmp` was about 14 GiB total with an
11 GiB per-user limit. For larger builds, use the main SSD instead. Run this on
Nandi, then reboot once running jobs finish. [systemd mount guidance](https://wiki.freedesktop.org/Software/systemd/APIFileSystems/)

```bash
sudo systemctl mask tmp.mount
```

After reboot, verify that `/tmp` uses the root `ext4` filesystem and check its
available space.

```bash
findmnt -T /tmp
df -h /tmp
```

Nandi's SSD-backed `/tmp` shares free space with the OS and uses Ubuntu's
10-day cleanup policy. To restore the RAM-backed mount, run
`sudo systemctl unmask tmp.mount` and reboot.

## Optional iPhone access

For access away from home, turn on Tailscale on the iPhone, join the same
tailnet as Nandi, and confirm **nandi** appears in the device list.
[Tailscale for iOS](https://tailscale.com/docs/install/ios)

In Codex on iPhone, open **Settings → Add connection → SSH** or edit the
existing Nandi connection. Use Nandi's Tailscale IP `100.68.132.90`, port
`22`, username `manju`, and **Private key**. Reuse the existing iPhone SSH
key when switching from the LAN address. Tap **Save** and reconnect.
[Codex iOS release notes](https://learn.chatgpt.com/docs/changelog)

On the Mac, create a dedicated key for this iPhone and host. The import that
worked on Nandi used PKCS#8 PEM with a named P-256 curve. Run this once for a new
key, then reuse that key if you reconnect.

```bash
(
  set -e
  set -o pipefail
  umask 077
  key="$HOME/.ssh/nandi-iphone.pem"
  scratch=$(mktemp -d "${TMPDIR:-/tmp}/nandi-iphone.XXXXXXXX")
  trap 'rm -r -- "$scratch"' EXIT
  ssh-keygen -t ecdsa -b 256 -m PEM -N '' -C codex-iphone-nandi -f "$key"
  openssl ec -in "$key" -param_enc named_curve |
    openssl pkcs8 -topk8 -nocrypt -out "$scratch/key.pem"
  mv "$scratch/key.pem" "$key"
  ssh-copy-id -f -i "$key.pub" nandi
  pbcopy < "$key"
)
```

Use Universal Clipboard to paste directly into the iPhone's **Private key**
field, then save. Open a workspace and run `hostname && pwd` in a Codex task
to verify the host and directory. A workspace may appear in Projects only
after its first chat.
[Apple Universal Clipboard](https://support.apple.com/102430)

To test away-from-home access, turn off Wi-Fi, keep Tailscale connected, and
reconnect to Nandi in Codex over cellular.

## Remote desktop from the Mac

On Nandi, sign in to the Ubuntu desktop and open **Settings → System →
Remote Desktop → Desktop Sharing**. Turn on **Desktop Sharing** and **Remote
Control**. Note the port and the credentials shown under **Login Details**.
[GNOME Desktop Sharing](https://help.gnome.org/gnome-help/sharing-desktop.html)

Install Microsoft's Windows App on the Mac. With both machines connected to
Tailscale, choose **+ → Add PC** in Windows App and enter `100.68.132.90:3389`
for Nandi. Use the port shown in Ubuntu if it differs. Sign in with Nandi's
**Login Details**. If the client asks you to trust the connection, compare its
fingerprint with **Verify Encryption** on Nandi.
[Windows App for Mac](https://apps.apple.com/us/app/windows-app/id1295203466?mt=12) · [Add a PC](https://learn.microsoft.com/en-us/windows-app/get-started-connect-devices-desktops-apps?pivots=remote-pc)

Desktop Sharing shows the Ubuntu session already open on Nandi's monitor.

## Games

### Jill of the Jungle

Download the Linux offline installer from GOG. Run the downloaded `.sh` file
with Bash on Nandi and select **Create a desktop shortcut** in the installer.
[Jill of the Jungle on GOG](https://www.gog.com/en/game/jill_of_the_jungle_the_complete_trilogy)

GOG's bundled DOSBox needs `libFLAC.so.8`, which Nandi's Ubuntu install lacks.
Install DOSBox-X from the shared Nix pin.

```bash
nix profile add --inputs-from "$HOME/Development/config" nixpkgs#dosbox-x
```

Open the installed desktop shortcut in a text editor.

```bash
vim "$HOME/Desktop/gog_com-Jill_of_the_Jungle_The_Complete_Trilogy_1.desktop"
```

Set `Exec` and `Path` to the following. Adjust the home directory or game
installation path if needed.

```ini
Exec="/home/manju/.nix-profile/bin/dosbox-x" -conf dosbox_jill.conf -conf dosbox_jill_single.conf
Path=/home/manju/GOG Games/Jill of the Jungle The Complete Trilogy
```

If Ubuntu asks you to trust the shortcut, right-click it and select **Allow
Launching**. Double-click it, then press **1** for the first episode. The game
opens on Nandi's desktop. See [Remote desktop from the Mac](#remote-desktop-from-the-mac)
to play it from your Mac.
