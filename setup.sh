#!/usr/bin/env bash

set -Eeuo pipefail

declare -r DOTFILES_REPO_URL="git@git.greyrock.io:greyrock-labs/dotfiles.git"

# Packages come from pacman (and mise, via chezmoi); secrets from the 1Password app's CLI integration
if command -v chezmoi &>/dev/null; then
  echo "Chezmoi is already installed."
else
  sudo pacman -S --needed --noconfirm chezmoi
fi

# 1password and 1password-cli are not in the Arch repos; install the CLI the same way as the app
if command -v op &>/dev/null; then
  echo "1Password CLI is already installed."
else
  echo "Install the 1Password CLI (op) before continuing." >&2
  exit 1
fi
read -p "Please open 1Password, log into all accounts and set under Settings>Developer activate Integrate with 1Password CLI. Press any key to continue." -n 1 -r

# Apply dotfiles
echo "Applying Chezmoi configuration."
chezmoi init "${DOTFILES_REPO_URL}"
chezmoi apply
