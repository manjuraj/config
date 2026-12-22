# Ubuntu development machine setup

Use Ubuntu Desktop 26.04 LTS and the same `manjuraj/config` commit across
development machines. Its `flake.lock` pins the development tools. Replace
`nandi`, `manju`, and `192.168.7.47` below with the new host, user, and LAN IP.

## 1. Install Ubuntu and host tools

Install Ubuntu and connect it to the LAN. Run these commands on the new machine.

```bash
sudo hostnamectl set-hostname nandi
sudo apt update
sudo apt install git openssh-server zsh direnv curl vim tmux
sudo systemctl enable --now ssh.service
hostname -I
```

## 2. Set up key-only SSH

On the Mac, copy your public key to the new machine.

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

Add the public key as an authentication key. Run `ssh -T git@github.com`,
verify the host fingerprint if prompted, and check for your GitHub username.
[GitHub SSH keys](https://github.com/settings/keys) · [GitHub fingerprints](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints)

```bash
mkdir -p "$HOME/Development"
git clone git@github.com:manjuraj/config.git "$HOME/Development/config"
curl -sSfL https://channels.nixos.org/nix-latest/nix-installer | sh -s -- install

for file in .zprofile .zshrc .gitconfig .tmux.conf .vimrc; do
  ln -sT "$HOME/Development/config/$file" "$HOME/$file"
done
chsh -s "$(command -v zsh)"
```

Reconnect over SSH and use the same config commit as the reference machine.
Install Delta for the Git pager and fzf for Ctrl+R history search.
[Nix installation guide](https://nix.dev/install-nix.html)

```bash
git -C "$HOME/Development/config" rev-parse HEAD
nix profile add --inputs-from "$HOME/Development/config" nixpkgs#delta nixpkgs#fzf
ln -sT "$HOME/Development/config/fzf.zsh" "$HOME/.fzf.zsh"
nix develop "$HOME/Development/config#rust" -c rustc --version
```

## 4. Create development workspaces

Sign in to the GitHub CLI supplied by the shared flake. Use the device code
from the terminal to finish authorizing the login in your browser.

```bash
nix develop "$HOME/Development/config#rust" -c gh auth login \
  --hostname github.com --git-protocol ssh --web --skip-ssh-key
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
sibling dependencies. Run `cargo check --locked` in a Rust repo to test the
workspace.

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

For desktop sessions, select the SSH host and remote checkout.
[Codex SSH](https://learn.chatgpt.com/docs/remote-connections#connect-to-an-ssh-host) · [Claude Desktop SSH](https://code.claude.com/docs/en/desktop-ssh)
