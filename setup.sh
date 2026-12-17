#!/usr/bin/env bash

set -Eeuo pipefail

declare -r DOTFILES_REPO_URL="git@git.greyrock.io:greyrock-labs/dotfiles.git"

# Packages come from pacman (and mise, via chezmoi); secrets from OpenBao (bao.greyrock.io) with the owner's login
if command -v chezmoi &>/dev/null && command -v bao &>/dev/null; then
  echo "Chezmoi and the OpenBao CLI are already installed."
else
  sudo pacman -S --needed --noconfirm chezmoi openbao
fi

# The templates read OpenBao through `bao`, with the token this login writes to ~/.vault-token
env BAO_ADDR=https://bao.greyrock.io:443 bao login -no-print -method=oidc role=owner-cli callbackmode=direct

# 1password is not in the Arch repos; its SSH agent signs commits
read -p "Please open 1Password and log into all accounts. Press any key to continue." -n 1 -r

# Apply dotfiles
echo "Applying Chezmoi configuration."
chezmoi init "${DOTFILES_REPO_URL}"
chezmoi apply
