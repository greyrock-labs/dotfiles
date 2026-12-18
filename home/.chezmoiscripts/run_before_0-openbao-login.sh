#!/usr/bin/env bash
# ---------------------------------------------------------------------------------------------------------------------
# The templates read OpenBao with the owner's token in ~/.vault-token, which expires. Check it before
# every apply and log in again (browser, OIDC) when it is missing or no longer valid.
# ---------------------------------------------------------------------------------------------------------------------
set -Eeuo pipefail

export BAO_ADDR=https://bao.greyrock.io:443

if bao token lookup &>/dev/null; then
  exit 0
fi

echo "OpenBao token missing or expired; logging in"
bao login -no-print -method=oidc role=owner-cli callbackmode=direct
