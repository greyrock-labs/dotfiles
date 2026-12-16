# Working in this repository

Read this before making changes.

## What this repo is

A chezmoi source repository. `.chezmoiroot` points at `home/`, so every managed
file lives under `home/` using chezmoi's naming (`dot_`, `private_`, `.tmpl`).

## Applying the dotfiles is the user's job

Never run `chezmoi apply` or `chezmoi update`. The user runs those. Apply
rewrites their live home directory.

Read-only chezmoi commands are fine: `status`, `diff`, `source-path`,
`managed`, `execute-template`.

## Platform

This repo targets Arch-based Linux desktops (CachyOS) only. Do not add macOS or
Homebrew support.

- `.chezmoi.toml.tmpl`: a machine with the `1password` app on `PATH` is a
  workstation (desktop-app sign-in); other machines stay on the service account.
- `.chezmoiignore` skips `.config/1Password` only on non-workstations, and
  `private_dot_ssh/config.d/1password_agent.tmpl` and
  `dot_config/fish/conf.d/00-env.fish.tmpl` (`SSH_AUTH_SOCK`, which commit
  signing needs) point workstations at `~/.1password/agent.sock`.
- `run_onchange_after_0-install-pacman-packages.sh.tmpl` installs packages with
  pacman. Tools the Arch repos lack, or ship far behind upstream, are listed in
  `dot_config/mise/config.toml.tmpl`. The same script installs `paru` and
  builds the few chosen AUR packages (Microsoft's VS Code,
  `visual-studio-code-bin`); prefer pacman, then mise, before adding to it.
- VS Code: settings live in `dot_config/Code/User/settings.json`, and
  `run_onchange_after_3-install-vscode-extensions.sh.tmpl` holds the extension
  list.
- Fonts: `MonaspiceKr Nerd Font` (pacman `otf-monaspace-nerd`), set in
  `dot_config/ghostty/config` and the VS Code settings. A fallback list does not
  work on Linux: fontconfig substitutes a missing family instead of failing.

## Secrets

Secrets never appear in a config file. They reach the config through the
environment, which is what lets most config files stay non-`.tmpl`:

- `home/dot_config/mise/secrets.env.toml.tmpl` resolves the secret and exports it
- the config references it as `{env:VAR_NAME}`

Only files that must resolve a secret at render time carry a `.tmpl` suffix and
call `onepasswordRead`. Those refs are UUID-form, with no
account argument (only one 1Password account is signed in):

```
{{ onepasswordRead "op://<vault-uuid>/<item-uuid>/<field>" }}
```

The one named-form ref is mise's `credential_command`
(`op://Developer/GitHub - Mise/password`).

The `Developer` vault (`scxg6mxpeiyz4coi6ivojwp2mq`) holds the SSH signing key
and the GitHub token that mise uses for its API rate limit. Moving an item
between vaults changes its item id, so re-read ids after any move.

Never print a secret's value. To check that a ref resolves, pipe it to
`wc -c` and report the byte count.

## Git conventions

- Use the normal workflow: branch, commit, push, open a pull request, merge.
  Merge it yourself once the change is verified and the merge is not
  destructive (no force-push, no history rewrite, no deleting anything
  unrecoverable). Delete the branch on merge, locally and on the remote.
- Push and merge safe changes without asking — routine, verified changes such
  as adding or removing packages and tools, or doc edits. Ask before pushing
  anything risky: secrets or 1Password refs, signing or SSH config,
  `.chezmoiscripts` changes, shell startup files, history rewrites, or
  anything you could not verify.
- Commits are signed through the 1Password SSH agent. A signing failure usually
  means the agent config (`~/.config/1Password/ssh/agent.toml`) names the wrong
  vault, or the 1Password app is not running — it is not a missed prompt.
- `origin` fetches from the GitHub mirror and pushes to Forgejo. The mirror
  propagates from Forgejo within seconds.

## Verifying a change

- `mise latest <tool>` confirms a tool name resolves before adding it.
- `pacman -Si <name>` confirms a package exists.
- Templates: `chezmoi execute-template` renders without applying.
- Never assume a rename or move is safe because the surrounding text matches;
  check the actual file on disk.
