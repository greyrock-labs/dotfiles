#!/usr/bin/env bash
# ---------------------------------------------------------------------------------------------------------------------
# Set up a fresh CachyOS machine: installs the tools chezmoi needs, then clones and applies these dotfiles.
# Safe to re-run: every step checks its own state first.
#
# BEFORE YOU RUN THIS, have the following lined up:
#   - sudo access: your password, entered once (the script keeps the sudo session alive)
#   - a working network connection, and a graphical session with a browser (the OpenBao OIDC login opens one)
#   - the 1Password app: installed by this script through paru if missing, then unlocked and signed in to all accounts
#   - the 1Password SSH agent enabled (Settings > Developer > "Use the SSH agent"), with the vault that holds the
#     ed25519 key listed in ~/.config/1Password/ssh/agent.toml; only SSH git access and commit signing need it, the
#     HTTPS clone does not
#   - a YubiKey, if pam_u2f is to be registered (keys live in ~/.config/Yubico/u2f_keys)
#   - the ability to review AUR PKGBUILDs when paru prompts (they are never auto-approved)
#
# The script checks what it can (pacman, sudo, display and browser, network) and stops with a message before it changes
# anything. Account sign-ins and vault contents cannot be checked; they are on the list above only.
# ---------------------------------------------------------------------------------------------------------------------

set -Eeuo pipefail

# The GitHub mirror needs no credentials, so a fresh machine can fetch before the 1Password SSH agent exists.
# Forgejo is the primary (git@git.greyrock.io:greyrock-labs/dotfiles.git); pushes go there, see below.
declare -r DOTFILES_REPO_URL="https://github.com/greyrock-labs/dotfiles.git"
declare -r DOTFILES_PUSH_URL="ssh://git@git.greyrock.io/greyrock-labs/dotfiles.git"
declare -r AGENT_SOCK="${HOME}/.1password/agent.sock"

PREREQUISITES='Before you run this, have the following lined up:
  - sudo access: your password, entered once
  - a working network connection, and a graphical session with a browser (the OpenBao login opens one)
  - the 1Password app, unlocked and signed in to all accounts (installed here through paru if missing)
  - the 1Password SSH agent enabled (Settings > Developer > "Use the SSH agent"), with the vault that holds the
    ed25519 key listed in ~/.config/1Password/ssh/agent.toml (SSH git access and commit signing only)
  - a YubiKey, if pam_u2f is to be registered (keys live in ~/.config/Yubico/u2f_keys)
  - the ability to review AUR PKGBUILDs when paru prompts'

die() {
  echo "ERROR: $*" >&2
  exit 1
}

echo "${PREREQUISITES}"
echo

# ---------------------------------------------------------------------------------------------------------------------
# Checks that can run before anything changes
# ---------------------------------------------------------------------------------------------------------------------
missing=()
[[ ${EUID} -ne 0 ]] || missing+=("run as your own user, not root (chezmoi writes to your home directory)")
command -v pacman &>/dev/null || missing+=("pacman (this repo targets Arch-based systems such as CachyOS)")
command -v sudo &>/dev/null || missing+=("sudo")
command -v curl &>/dev/null || missing+=("curl")
if [[ -z ${WAYLAND_DISPLAY:-} && -z ${DISPLAY:-} ]]; then
  missing+=("a graphical session (WAYLAND_DISPLAY and DISPLAY are unset): run this from a terminal inside your desktop")
fi
command -v xdg-open &>/dev/null || missing+=("xdg-open, which opens the browser for the OpenBao login")
if command -v curl &>/dev/null; then
  for url in https://bao.greyrock.io/v1/sys/health https://github.com https://aur.archlinux.org; do
    # No -f: a non-200 health status still proves the host is reachable
    curl -sS -o /dev/null --max-time 10 "${url}" 2>/dev/null || missing+=("network access to ${url}")
  done
fi
if ((${#missing[@]})); then
  echo "Cannot start; these prerequisites are missing:" >&2
  printf '  - %s\n' "${missing[@]}" >&2
  exit 1
fi

# ---------------------------------------------------------------------------------------------------------------------
# 1. sudo once, kept alive until the script ends
# ---------------------------------------------------------------------------------------------------------------------
echo "Asking for your sudo password once."
sudo -v || die "sudo failed: this user needs sudo access"
(
  while kill -0 "$$" 2>/dev/null; do
    sudo -n true 2>/dev/null || exit 0
    sleep 50
  done
) &
declare -r SUDO_KEEPALIVE_PID=$!
trap 'kill "${SUDO_KEEPALIVE_PID}" 2>/dev/null || true' EXIT

# ---------------------------------------------------------------------------------------------------------------------
# 2. git, chezmoi and the OpenBao CLI (secrets come from OpenBao, bao.greyrock.io, with the owner's login)
# ---------------------------------------------------------------------------------------------------------------------
if command -v git &>/dev/null && command -v chezmoi &>/dev/null && command -v bao &>/dev/null; then
  echo "git, chezmoi and the OpenBao CLI are already installed."
else
  sudo pacman -S --needed --noconfirm git chezmoi openbao
fi

# ---------------------------------------------------------------------------------------------------------------------
# 3. paru and the 1Password app, before `chezmoi init`: .chezmoi.toml.tmpl treats a machine as a workstation (SSH agent
#    config, SSH_AUTH_SOCK, ~/.config/1Password) only when `1password` is on PATH at init time.
#    1password is AUR-only. No --noconfirm: paru shows the PKGBUILD for review before building.
# ---------------------------------------------------------------------------------------------------------------------
if ! command -v paru &>/dev/null; then
  echo "paru is missing (it ships with CachyOS); building it from the AUR."
  sudo pacman -S --needed --noconfirm base-devel git
  paru_dir=$(mktemp -d)
  git clone https://aur.archlinux.org/paru-bin.git "${paru_dir}/paru-bin"
  read -r -p "Review ${paru_dir}/paru-bin/PKGBUILD, then press Enter to build and install paru. " _
  (cd "${paru_dir}/paru-bin" && makepkg -si)
  rm -rf "${paru_dir}"
fi

if command -v 1password &>/dev/null; then
  echo "The 1Password app is already installed."
else
  # The PKGBUILD verifies the download against 1Password's code signing key (validpgpkeys)
  curl -fsS https://downloads.1password.com/linux/keys/1password.asc | gpg --import
  paru -S --needed 1password
  command -v 1password &>/dev/null || die "the 1password package did not install"
fi

# ---------------------------------------------------------------------------------------------------------------------
# 4. OpenBao login, only when the token in ~/.vault-token is missing or expired (needs the browser)
# ---------------------------------------------------------------------------------------------------------------------
export BAO_ADDR=https://bao.greyrock.io:443
if bao token lookup &>/dev/null; then
  echo "OpenBao token is valid."
else
  echo "Logging in to OpenBao; a browser window opens."
  bao login -no-print -method=oidc role=owner-cli callbackmode=direct
fi

# ---------------------------------------------------------------------------------------------------------------------
# 5. 1Password SSH agent: sudo approval and commit signing use it. It only exposes keys from the vaults listed in
#    ~/.config/1Password/ssh/agent.toml, which this repo renders on the first apply.
# ---------------------------------------------------------------------------------------------------------------------
if [[ -S ${AGENT_SOCK} ]]; then
  echo "1Password SSH agent socket found."
else
  cat <<EOM

The 1Password SSH agent is not running (${AGENT_SOCK} is missing).
  1. Open 1Password, unlock it and sign in to all accounts.
  2. Open Settings > Developer and turn on "Use the SSH agent".
Waiting up to 10 minutes for the socket to appear...
EOM
  for _ in $(seq 1 300); do
    [[ -S ${AGENT_SOCK} ]] && break
    sleep 2
  done
  [[ -S ${AGENT_SOCK} ]] || die "no SSH agent socket after 10 minutes; enable it in 1Password and run this script again"
  echo "1Password SSH agent socket found."
fi

# ---------------------------------------------------------------------------------------------------------------------
# 6. Fetch over HTTPS from the GitHub mirror (re-running also regenerates the chezmoi config from the template)
# ---------------------------------------------------------------------------------------------------------------------
echo "Initialising chezmoi from ${DOTFILES_REPO_URL}"
chezmoi init "${DOTFILES_REPO_URL}"

# ~/.config/git/config rewrites pushes to github.com over SSH (pushInsteadOf), which would send them to the read-only
# mirror: push to Forgejo instead.
source_repo=$(git -C "$(chezmoi source-path)" rev-parse --show-toplevel)
if [[ $(git -C "${source_repo}" remote get-url --push origin) != "${DOTFILES_PUSH_URL}" ]]; then
  git -C "${source_repo}" remote set-url --push origin "${DOTFILES_PUSH_URL}"
fi

# ---------------------------------------------------------------------------------------------------------------------
# 7. Back up every existing file that chezmoi would overwrite or remove, then apply. This also covers a stale
#    ~/.config/ghostty/config.ghostty (Ghostty writes a template there; the repo owns that file name).
#    `chezmoi status` marks the second column M (file differs from the target state) or D (file would be removed).
# ---------------------------------------------------------------------------------------------------------------------
backup_dir="${HOME}/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
backed_up=0
while IFS= read -r -d '' path; do
  [[ -e ${path} || -L ${path} ]] || continue
  [[ ${path} == "${HOME}"/* ]] || continue
  destination="${backup_dir}/${path#"${HOME}"/}"
  mkdir -p "$(dirname "${destination}")"
  cp -a "${path}" "${destination}"
  echo "  backed up ${path}"
  backed_up=$((backed_up + 1))
done < <(chezmoi status --include=files,remove --path-style=absolute | awk '{ if (substr($0, 2, 1) ~ /[MD]/) { sub(/^.. /, ""); printf "%s%c", $0, 0 } }')

if ((backed_up)); then
  echo "Backed up ${backed_up} file(s) to ${backup_dir}"
else
  echo "No existing files would be overwritten; nothing to back up."
fi

echo "Applying Chezmoi configuration."
chezmoi apply
