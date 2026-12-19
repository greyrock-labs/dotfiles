# dotfiles

chezmoi source for CachyOS (Arch, KDE Plasma). `setup.sh` prepares a fresh machine; the scripts in
`home/.chezmoiscripts/` install packages and write the root-owned files below.

## Fingerprint reader

Digital Persona U.are.u 4500 (USB `05ba:000a`), supported by libfprint's `uru4000` driver. Only machines with the `has_fingerprint` trait (`home/.chezmoi.toml.tmpl`) get
this. Packages (pacman): `fprintd`, `libfprint` (the `fingerprint` group in `home/.chezmoidata/packages.yaml`), `usbutils` (for `lsusb`).

`home/.chezmoiscripts/run_onchange_after_99-configure-system-linux.sh.tmpl` writes, root-owned with mode 0644
(PAM files are never symlinked into the home directory):

- `/etc/pam.d/sudo`: the line `auth sufficient pam_fprintd.so` is inserted as the first `auth` line; the rest of the
  file is unchanged.
- `/etc/pam.d/polkit-1`: the whole file, `pam_fprintd.so` first, then the `system-auth` includes.

Not overridden on purpose: the KDE lock screen already uses `/usr/lib/pam.d/kde-fingerprint`, and the login screen
(Plasma Login Manager) keeps taking a password. FIDO keys (`pam_u2f`) are not used.

Per user, by hand (prints live in `/var/lib/fprint`, are not portable and are not tracked):

```sh
fprintd-enroll
fprintd-verify
```

Also in 1Password: Settings > Security > "Unlock using system authentication service".

**A typo in `/etc/pam.d` can lock you out of sudo and polkit. Keep a root shell open (`su -` or a TTY login) while
applying, and test sudo from a second terminal before closing it.**
