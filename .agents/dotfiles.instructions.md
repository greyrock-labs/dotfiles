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
  workstation (desktop-app sign-in, whose SSH agent signs commits). Secrets come
  from OpenBao on every machine (`[secret] command = "bao"`).
- `.chezmoiignore` skips `.config/1Password` only on non-workstations, and
  `private_dot_ssh/config.d/1password_agent.tmpl` and
  `dot_config/fish/conf.d/00-env.fish.tmpl` (`SSH_AUTH_SOCK`, which commit
  signing needs) point workstations at `~/.1password/agent.sock`.
- Host traits: what differs between machines is a boolean in `.chezmoi.toml.tmpl`
  (`is_gaming`: FFXIV window rules in `kwinrulesrc.tmpl`; `has_fingerprint`: the
  fprintd packages and PAM changes; `has_coolercontrol`: CoolerControl, the it87
  driver and `/etc/coolercontrol`, see the README; `has_openrgb`: OpenRGB, its user service and the resume restart, see the README), set from lists of hostnames there. Templates
  and scripts test the trait, never the hostname. Rerun `chezmoi init` after
  changing the lists. Add a trait only for a real difference between machines.
- Package and extension lists live in `.chezmoidata/packages.yaml` (`common`,
  plus a group per trait) and are rendered into the scripts, so a changed list
  reruns the script. Tools with their own file (mise, fisher, krewfile) keep it
  under `dot_config`, and the script hashes it.
- `run_onchange_after_0-install-pacman-packages.sh.tmpl` installs packages with
  pacman. Tools the Arch repos lack, or ship far behind upstream, are listed in
  `dot_config/mise/config.toml.tmpl`. The same script installs `paru` and
  builds the few chosen AUR packages (Microsoft's VS Code,
  `visual-studio-code-bin`); prefer pacman, then mise, before adding to it.
- VS Code: settings live in `dot_config/Code/User/settings.json`, and
  `run_onchange_after_3-install-vscode-extensions.sh.tmpl` holds the extension
  list.
- Fonts: `MonaspiceKr Nerd Font` (pacman `otf-monaspace-nerd`), set in
  `dot_config/ghostty/config.ghostty` and the VS Code settings. Ghostty reads
  `config.ghostty` first and the legacy `config` after it, so `.chezmoiremove` deletes the old name. A fallback list does not
  work on Linux: fontconfig substitutes a missing family instead of failing.

## Fresh install

`setup.sh` takes a new CachyOS machine to an applied state. Its prerequisites are
listed at the top of the script and printed when it starts; it checks what it can
before changing anything. Order matters: 1Password is installed (AUR, through paru)
before `chezmoi init`, because `.chezmoi.toml.tmpl` decides `is_workstation` from
`lookPath "1password"` at init time. The clone uses the GitHub mirror over HTTPS (no
key needed yet); the script then sets origin's push URL to Forgejo, since
`pushInsteadOf` in `git/config.tmpl` would otherwise send pushes to GitHub. Files that
`chezmoi status` reports as differing or to be removed are copied to
`~/.dotfiles-backup/<timestamp>/` before `chezmoi apply`.

Run scripts must not rely on the apply shell's PATH: `run_onchange_after_2-install-krewfile-packages`
adds the mise shims and `~/.krew/bin` itself.

`dot_config/fish/config.fish` sources CachyOS's `cachyos-config.fish` when present. It
runs after `conf.d`, so its `ls`/`ll`/`la`/`lt` aliases replace those from `conf.d/eza.fish.tmpl`.

## Claude Code sync

`claude-sync` (mise tool `github:tawanorg/claude-sync`; the npm package lags far behind the GitHub releases) syncs
parts of `~/.claude` between the owner's machines through the NAS S3 bucket `claude-sync`, age-encrypted.
`~/.claude-sync/config.yaml` is rendered from `home/private_dot_claude-sync/`. `sync_paths` there is an allowlist:
`CLAUDE.md`, `settings.json`, `agents`, `commands`, `skills`, `rules`, `workflows`, `projects`, `plans`, `tasks`.
Never add `plugins` (absolute paths, caches), `history.jsonl` (two machines overwrite each other) or
`settings.local.json`. `.credentials.json` and `~/.claude.json` are never synced.

## Claude Code identity (tank)

Claude Code commits and pushes as its own Forgejo account `tank`, never as the owner. Two files enforce and
provide that:

- `~/.claude/hooks/ssh-identity-guard.sh` (`home/private_dot_claude/hooks/`, private so `~/.claude` stays mode 700): a PreToolUse hook that denies plain `git`
  commit/push/pull/fetch/clone and any `ssh`/`scp` that is not `tgit` or Claude's own key. Its entry lives in
  `~/.claude/settings.json`, which `claude-sync` carries to every machine (see above); the script itself does not
  travel, so this repo installs it.
- `~/.local/bin/claude-tank-setup` (`home/dot_local/bin/`): rebuilds `$XDG_RUNTIME_DIR/bao-claude-code/` (tmpfs, empty
  after every reboot): the AppRole token, `tank_key`, `tank_signing`, `allowed_signers`, the `tgit` wrapper, and the
  `fjo` login for tank when none is stored. A Claude Code `SessionStart` hook in `settings.json` runs it.

A new machine needs, before the first session: its own AppRole `role_id` and `secret_id` in the keyring (service
`openbao`, accounts `claude-code-role-id` and `claude-code-secret-id`), and `kv/workstation/forgejo-tank-<hostname>`
(`ssh_private_key`, `signing_private_key`, `token`; own keys registered on the tank account). The first machine keeps
`kv/workstation/forgejo-tank`; no machine reads another's path.

## Secrets

Secrets never appear in a config file. They reach the config through the
environment, which is what lets most config files stay non-`.tmpl`:

- `home/dot_config/mise/secrets.env.toml.tmpl` resolves the secret and exports it
- the config references it as `{env:VAR_NAME}`

Only files that must resolve a secret at render time carry a `.tmpl` suffix and
read it from the NAS OpenBao (`https://bao.greyrock.io`) through chezmoi's
generic secret command, `bao`, with the token in `~/.vault-token`:

```
{{ (secretJSON "kv" "get" "-address=https://bao.greyrock.io" "-format=json" "kv/<path>").data.data.<key> }}
```

Paths (home-ops `scripts/openbao/mapping.yaml`):

- `kv/workstation/github-mise` (`password`): the GitHub token mise uses for
  its API rate limit, in `secrets.env.toml.tmpl` and mise's
  `credential_command`.
- `kv/workstation/claude-sync-age` (`age_key`): the age identity that encrypts the `~/.claude` sync, one key shared
  by all the owner's machines (his explicit decision). Rendered to `~/.claude-sync/age-key.txt`.
- `kv/workstation/claude-sync-<hostname>` (`access_key_id`, `secret_access_key`): the NAS S3 key of one machine, for
  the `claude-sync` bucket on `https://s3.greyrock.io`. Every machine gets its own key, minted by the owner. A new
  machine needs both paths filled before its first `chezmoi apply`, or rendering `~/.claude-sync/` fails.
- `kv/admin/sops-age-keys` (`age_keys.txt`): the sops age keys. Agents'
  OpenBao policy cannot read `kv/admin/`, so only the user's login renders
  them: `chezmoi apply` needs his login. `run_before_0-openbao-login.sh` checks
  the token in `~/.vault-token` before every apply and runs the OIDC login
  (`bao login -method=oidc role=owner-cli callbackmode=direct`, browser) when it
  is missing or expired.

The SSH signing and sudo public key is not a secret: it is
`.personal.ssh_public_key` in `.chezmoi.toml.tmpl` (the same key as home-ops
`ansible/todd.pub`). A change to `.chezmoi.toml.tmpl` takes effect after
`chezmoi init`, which the user runs.

`openbao` is a global mise tool: home-ops pins it in mise, and that shim
shadows a pacman `bao` outside the repository.

Never print a secret's value. To check that a path resolves, pipe
`bao kv get -field=<key>` to `wc -c` and report the byte count.

## Git conventions

- Use the normal workflow: branch, commit, push, open a pull request, merge.
  Merge it yourself without asking: every change here can be rolled back. Do
  not force-push or rewrite history. Delete the branch on merge, locally and on
  the remote.
- Never run `chezmoi apply` or `chezmoi update`; applying stays the user's job.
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
