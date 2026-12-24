# Ubuntu development machine setup

This runbook follows Nandi's Ubuntu Desktop 26.04 LTS setup. Use the same
`manjuraj/config` commit across development machines so `flake.lock` pins the
same tools. Replace `nandi`, `manju`, and `192.168.7.47` with the new host,
user, and LAN IP.

## 1. Install Ubuntu and host tools

Boot the Ubuntu Desktop USB and install Ubuntu to the internal drive. Remove
the USB when prompted, boot into the installed system, and connect to the LAN.
Run these commands at the Ubuntu console.

```bash
sudo hostnamectl set-hostname nandi
sudo apt update
sudo apt install ca-certificates curl direnv git openssh-server openssl tmux vim zsh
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
Open `ssh nandi` and keep it open while applying these settings on Linux.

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

Repeat the following for `n1` through `n5`.

```bash
workspace="$HOME/Development/Mad-Labs/n1"
mkdir -p "$workspace"
git clone git@github.com:Mad-Labs-HQ/mad-scripts.git "$workspace/mad-scripts"
printf '%s\n' 'use flake $HOME/Development/config' > "$workspace/.envrc"
direnv allow "$workspace/.envrc"
nix develop "$HOME/Development/config#rust" \
  -c env MAD_LABS_WORKSPACE_ROOT="$workspace" "$workspace/mad-scripts/mad-repos" \
  clone-missing --where mad_stack=true --where kind=rust
```

Match any additional published repos to the corresponding reference workspace
(`m1`–`m5` on the Mac). Keep their origins and checkout names so Cargo can resolve
sibling dependencies. In a Rust repo with a committed lockfile, run
`cargo check --locked` from a shell with direnv loaded to test the workspace.

## 5. Install rootless Docker and Compose

Add Docker's Ubuntu apt repository, then install the packages below. Confirm
the login user has at least 65,536 subordinate UIDs and GIDs.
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
It should use the shared Nix flake, set `MAD_STACK_ROOT` from the parent
directory, and read credentials from outside the checkout.

```bash
cd "$HOME/Development/Mad-Labs"
for i in 1 2 3 4 5; do
  scp -p m2/mad-swarm/.envrc "nandi:Development/Mad-Labs/n$i/mad-swarm/.envrc" || break
done
```

On Linux, create one MCP token for all five workspaces. Reuse it on reruns.

```bash
install -d -m 700 "$HOME/.config/mad-swarm"
(
  umask 077
  cd "$HOME/.config/mad-swarm" || exit 1
  if [ ! -e mcp-token ]; then openssl rand -hex 32 > mcp-token; fi
)
```

Provision these files in `~/.config/mad-swarm/` over SSH. Use mode `600` and
keep the values out of Git and shell history.

| Linux file | Mac source |
|---|---|
| `router-token` | Login Keychain item `mad-llm-router-token` |
| `hub-passphrase` | `~/.config/mad-swarm/hub-passphrase` |
| `parallel-api-key` | `~/.config/mad-swarm/parallel-api-key` |

On Linux, review and approve each `.envrc`. The check prints `ready` once its
workspace and credentials are loaded.

```bash
for i in 1 2 3 4 5; do
  cd "$HOME/Development/Mad-Labs/n$i/mad-swarm" || break
  direnv allow . && direnv exec . bash -c '
    [[ "$MAD_STACK_ROOT" == "$(cd .. && pwd -P)" &&
       -n "$SWARM_MCP_TOKEN" && -n "$GH_TOKEN" && -n "$LLM_ROUTER_TOKEN" &&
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

Add this to `~/.zshenv` on Linux so the CLIs and Nix work in SSH commands.

```zsh
# User-installed CLIs in login shells and noninteractive SSH commands.
if [[ :$PATH: != *":$HOME/.local/bin:"* ]]; then
  export PATH="$HOME/.local/bin:$PATH"
fi

# Non-login SSH commands skip .zprofile. direnv needs Nix for use flake.
if [[ -n ${SSH_CONNECTION:-} && ! -o login && -r /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]]; then
  . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
fi
```

Reconnect with `ssh nandi`. Install both CLIs as the login user.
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

## Optional iPhone access

In Codex on iPhone, open **Settings → Add connection → SSH**. Use the Ubuntu
username and port `22`. Use the LAN IP on home Wi-Fi or the Tailscale IP when
the phone is on the same tailnet. Choose **Private key**.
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
