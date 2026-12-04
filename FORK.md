# shirubasoft fork

This fork ships Wispr Flow for Linux as GitHub Releases, adds a native Arch
package for CachyOS, and installs updates on its own.

| Repository | Upstream |
|---|---|
| [`shirubasoft/wispr-flow-linux`](https://github.com/shirubasoft/wispr-flow-linux) (this repo) | [`wispr-flow-linux/wispr-flow-linux`](https://github.com/wispr-flow-linux/wispr-flow-linux) |
| [`shirubasoft/wispr-flow-linux-helper`](https://github.com/shirubasoft/wispr-flow-linux-helper) | [`wispr-flow-linux/helper`](https://github.com/wispr-flow-linux/helper) |

The native sqlite addons still come from upstream's
`wispr-flow-linux/native-modules` releases (pinned in
`native-modules-version.txt`).

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/shirubasoft/wispr-flow-linux/main/scripts/updater/wispr-flow-update \
  | sudo bash -s -- install
```

The command picks the package for your system, checks it against the
release's `SHA256SUMS`, and installs it with the system package manager:

| System | Package | Verified |
|---|---|---|
| Ubuntu / Debian | `wispr-flow_<ver>_amd64.deb` (and `arm64`) | Install and headless launch in an `ubuntu:26.04` container; CI on `ubuntu-latest` |
| Arch / CachyOS / EndeavourOS | `wispr-flow-<ver>-1-x86_64.pkg.tar.zst` | Install and headless launch in `cachyos/cachyos` and `archlinux` containers; CI on `archlinux` |
| Fedora | `wispr-flow-<ver>.x86_64.rpm` (and `aarch64`) | Upstream's CI (`fedora:42`) |

On KDE Plasma (Wayland), the helper uses its KWin script bridge for the
active window and `/dev/uinput` for typing. Upstream validated both on Plasma
6. GNOME uses the helper's Shell extension instead.

The AppImage is also attached to each release. It does not use the updater.

## Updates

Each package installs:

- `/usr/bin/wispr-flow-update`, the updater;
- `wispr-flow-update.service` and `wispr-flow-update.timer`, enabled on
  install. The timer runs 10 minutes after boot and every 6 hours after that.

On each run, the updater:

1. reads `release.txt` and `SHA256SUMS` from the latest (non-pre-release)
   GitHub Release;
2. compares the release version with `/usr/lib/wispr-flow/VERSION`;
3. downloads the package for this system and architecture, and refuses it
   unless its SHA-256 matches `SHA256SUMS`;
4. installs it with `apt-get`, `pacman -U` or `dnf`;
5. sends a desktop notification to logged-in users. If Wispr Flow is running,
   the notification asks you to quit and reopen it.

Commands:

```bash
wispr-flow-update check            # installed vs. latest; exit 10 = update available
sudo wispr-flow-update install     # install the latest release now
wispr-flow --update                # same, from the app launcher
systemctl list-timers wispr-flow-update.timer
journalctl -u wispr-flow-update.service
sudo systemctl disable --now wispr-flow-update.timer   # turn automatic updates off
```

Optional settings go in `/etc/wispr-flow/update.conf`:

```bash
AUTO_INSTALL=no                         # notify only; do not install
UPDATE_REPO=shirubasoft/wispr-flow-linux # GitHub repo to follow
```

## Versions

Release tags follow upstream's scheme, `v<repoVer>+wispr<wisprVer>`. The fork
appends a fork revision to upstream's wrapper version:

- `v1.0.5.1+wispr1.6.1337` is upstream 1.0.5, fork revision 1, Wispr 1.6.1337.
- The package version is `<wisprVer>-<repoVer>`, e.g. `1.6.1337-1.0.5.1`
  (pacman: `1.6.1337_1.0.5.1-1`). It sorts above upstream's `1.6.1337-1.0.5`,
  so a fork build replaces an upstream install.

## Releasing

```bash
git tag 'v1.0.5.2+wispr1.6.1337'
git push origin 'v1.0.5.2+wispr1.6.1337'
```

The tag runs `ci.yml`: lint and unit gates, then deb/rpm/AppImage builds for
amd64 and arm64, the pacman build (x86_64), artifact tests (including an
install test in an `archlinux` container), and the GitHub Release with
`SHA256SUMS` and `release.txt`. Installed systems pick up the release within
about 6 hours. Use an `-rc.N` tag (`v1.0.5.2-rc.1+wispr1.6.1337`) for a
pre-release that the updater ignores.

To ship a helper change, tag the helper fork (`v0.1.5`, its `release`
workflow publishes the binaries), then set `helper-version.txt` here to that
tag.

## What differs from upstream

- `scripts/packaging/pacman.sh` and `build.sh --build pacman`: a native Arch
  package built from the same FHS tree as the `.deb` (`DEB_STAGE_ONLY=1`).
  `makepkg` runs on an Arch host, or in `archlinux:base-devel` with docker.
- `scripts/updater/`: the updater and its systemd units, packaged by
  `deb.sh` (and so by `pacman.sh`). The launcher gains `--update` and
  `--check-update`.
- `scripts/setup/fetch-helper-bin.sh` fetches the helper from
  `shirubasoft/wispr-flow-linux-helper` (override with
  `WISPR_HELPER_REPO`).
- `ci.yml` publishes only GitHub Releases. Upstream's APT, DNF and AUR jobs
  are removed, because they need upstream's signing key, AUR account and
  Cloudflare Worker.
- The scheduled workflows (`check-wispr-version`, `apt-repo-heartbeat`,
  `update-flake-lock`, `cleanup-runs`, `maintainer-edits`) stay inactive in
  this fork. GitHub only registers a fork's workflow after a push changes its
  file. The Wispr version bump is manual for now:
  `scripts/setup/resolve-installer-url.sh | scripts/setup/write-installer-pin.sh`.

## Syncing with upstream

```bash
git fetch upstream
git merge upstream/main     # conflicts are most likely in ci.yml and deb.sh
```
