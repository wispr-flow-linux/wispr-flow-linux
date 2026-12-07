# Changelog

All notable changes to this project are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Semantic versioning applies to the wrapper (`REPO_VERSION`); the bundled Wispr
Flow app version is tracked separately by the `+wispr{X.Y.Z}` suffix.

## [Unreleased]

## [v1.0.5.8] - 2026-12-07 (shirubasoft fork)

### Fixed

- The status pill reacts to the mouse again on Wayland: hover opens its
  toolbar and its buttons click. Wispr 1.6.1710's Electron 43 made
  `setIgnoreMouseEvents` work on Wayland, and Wispr's click-through poll,
  which can't see the cursor there, turned the pill click-through for
  good. `linux-wayland-ignore-mouse.sh` makes the call a no-op on native
  Wayland, as it was before 1.6.1710; on GNOME the extension still clips
  the window to the pill. X11 and XWayland are unchanged.

## [v1.0.5.7] - 2026-12-07 (shirubasoft fork)

### Added

- GNOME Wayland: drag the status pill wherever you want it. Drag it with
  the mouse, or hold Super and drag (Super+drag never clicks the pill's
  buttons). It stays where you drop it, across restarts; drop it near
  the default bottom-centre spot to send it back there. It sits above
  the dock and the top bar, so it can go over the dock. The position is
  kept in `~/.config/wispr-flow-linux/status-position.json`.
- The helper is now v0.1.7, which carries the extension change. Its
  repository has a nested-shell test (`tests/nested-shell/run.sh`) that
  drags the pill in a throwaway headless GNOME Shell, so the extension
  is never tested in a live session.

## [v1.0.5.6] - 2026-12-07 (shirubasoft fork)

### Added

- Notetaker records the other people in a meeting, not just you. Wispr Flow
  skipped its system-audio capture on Linux; `linux-meeting-loopback.sh` turns
  it on through Chromium's PulseAudio loopback (the default output device's
  monitor, via pipewire-pulse on PipeWire desktops). Their speech is a
  separate "system" source next to your microphone, so the transcript keeps
  telling you apart from them. `linux-meeting-system-raw.sh` has the hub
  record that stream without echo cancellation, noise suppression or gain
  control, as it already records the microphone: Chromium's gain control
  would otherwise turn the output device's monitor down to silence.

## [v1.0.5.5] - 2026-12-07 (shirubasoft fork)

### Changed

- Wispr Flow 1.6.1710, up from 1.6.1337. It moves to Electron 43.8.8.
- The native sqlite modules are rebuilt for Electron 43 (ABI 148, V8 15.0)
  and now come from `shirubasoft/wispr-flow-linux-native-modules` (`native-v2`).
  The existing V8 patch applies unchanged.
- `linux-status-picker-anchor.sh` skips the fetch-link picker site when the
  bundle has none: 1.6.1710 removed that picker.
- The tripwires follow 1.6.1710: Wispr's own Linux platform checks went from
  5 to 4 (the credential store no longer refuses the `basic_text` safeStorage
  backend), and the fetch-link picker handler is gone.

## [v1.0.5.4] - 2026-12-07 (shirubasoft fork)

### Fixed

- GNOME Wayland: the status pill's hover toolbar (the scratchpad and
  notetaker buttons and their tooltips) and the toasts drawn above it, such as
  meeting reminders, are no longer cut off. On GNOME the status window keeps
  Wispr's own 512x614 size, since the extension's clip to the painted box
  already lets clicks through the empty part. Other desktops keep the 200x110
  window.
- GNOME Wayland: at that size the helper's extension drops the pill's
  always-on-top state while each new window maps, so Mutter still gives new
  windows focus when they open under the pill.
- The helper is now v0.1.6, which carries the extension change.

## [v1.0.5.3] - 2026-12-04 (shirubasoft fork)

### Fixed

- GNOME Wayland: the transparent part of the status pill's window no longer
  catches clicks meant for the window beneath it. The status page publishes
  the pill's painted box in its title (`Status|x,y,w,h`, upstream PR #78), and
  the helper's extension clips the window to that box. The extension also
  forces a re-pick when the pointer crosses the box, so a stale pointer pick
  can't keep the old shape.
- GNOME Wayland: minimizing or closing a window, or switching workspaces, no
  longer hands keyboard focus to the status pill. The focus goes to the most
  recently used window on the workspace instead. Clicks on the pill keep
  their focus.
- The helper is now v0.1.5 from `shirubasoft/wispr-flow-linux-helper`, which
  carries both extension fixes.

## [v1.0.5.2] - 2026-12-04 (shirubasoft fork)

### Fixed

- `wispr-flow-update` confirms the installed version after the package
  manager runs, and reports a failure instead of "installed" when apt or
  pacman skipped the package. `install --force` now really reinstalls.

## [v1.0.5.1] - 2026-12-04 (shirubasoft fork)

### Added

- A native Arch Linux package (`.pkg.tar.zst`) for Arch, CachyOS and other
  Arch-based systems: `./build.sh --build pacman`, built in CI and attached
  to each release.
- `wispr-flow-update` and `wispr-flow-update.timer`: the packages install new
  GitHub Releases from `shirubasoft/wispr-flow-linux` automatically, verify
  them against the release's `SHA256SUMS`, and notify logged-in users. The
  same script bootstraps a first install. See `FORK.md`.
- `wispr-flow --update` and `wispr-flow --check-update`.

### Changed

- The `.deb` now declares Electron's shared libraries as dependencies, so it
  installs on a minimal Ubuntu or Debian system.
- Packages no longer depend on the builder's umask: directories ship as 0755
  and files are never group- or world-writable.
- The helper comes from the `shirubasoft/wispr-flow-linux-helper` fork.
- Releases publish to GitHub only. The APT, DNF and AUR jobs are removed.

### Changed

- Wispr Flow 1.6.1337. Upstream's credential store for extension
  connections now refuses to run on Linux without a Secret Service keyring;
  see the "Secure credential storage is unavailable" entry in
  `docs/troubleshooting.md`.
- The bundled helper is now v0.1.4. On GNOME 45 and later the status pill
  sits bottom-centre above the dock instead of mid-screen, and lets clicks
  through when it is over a fullscreen app. Log out and back in after
  upgrading so GNOME Shell loads the updated extension. Thanks to
  @crafteraadarsh (helper #16 to #19, #34).

## [v1.0.5] - 2026-10-28

### Added

- "Open at login" works on Linux (#81). `linux-autostart.sh` backs
  Electron's login-item API with an XDG autostart entry,
  `~/.config/autostart/wispr-flow.desktop`, whose `Exec=` carries
  `--hidden`, as Anthropic's official Claude Desktop for Linux does. A login
  start now keeps the Hub hidden through upstream's own "opened at login"
  branch, and a manual launch still shows it. The entry is written when you
  turn the setting on, so an existing profile whose toggle already shows on
  has no entry until you turn it off and on again. `TryExec=` makes desktops
  skip the entry once the app is uninstalled, and a moved AppImage repairs
  it on its next start. `--doctor` reports the entry. Builds on
  @crafteraadarsh's shim in #69 and @vascode2's diagnosis in #81.

### Fixed

- The status pill's window on Linux is sized to the pill, 200x110 instead
  of upstream's 512x614, so its transparent margin no longer swallows clicks
  meant for the windows around it (#67, refs #44). The new
  `linux-status-compact.sh` patch does it; verified on the shipped 1.6.1209
  and 1.6.1264 bundles by @Z3roS4n. If new pill UI ever looks clipped, this
  box is the first place to look.
- `--doctor` no longer aborts with `target: unbound variable` when the
  autostart entry's `Exec=` line is not the quoted `--hidden` form (#119).
- The bundled helper is now v0.1.3. Held Ctrl, Alt and Shift are no longer
  left stuck after a paste (#53, #123), injected text follows the active
  keyboard layout such as Dvorak (#122), focus changes reach the app
  without a setting (#121), keyboards plugged in after start are picked up,
  and Mouse 4 and 5 can be used as shortcuts.
- Wispr Flow 1.6.1264 builds again, so the nightly bump can move the pin
  past 1.6.1209 (#135). Upstream reshaped three patch sites while keeping
  their literals: the cold-start deep-link guard now ends a comma sequence,
  the Applications-folder guard is an async arrow, and the Hub's
  webPreferences gained `webviewTag` before `devTools`. `linux-deeplink.sh`,
  `mac-gates.sh` and `linux-hub-focusable.sh` accept both shapes and leave
  1.6.1209 byte-identical.
- On native Wayland the pickers the status pill opens (auto-polish,
  fetch link, extension bubble menu, shortcut-join drawer) now open next to
  the pill instead of the screen's top-left corner, and the pill's hover
  check after a menu closes lines up again. Wayland reports
  `window.screenX/Y` as 0, so `linux-status-picker-anchor.sh` has main add
  the status window's bounds to each forwarded point and take them off the
  cursor point it sends back. X11 and XWayland are unchanged.
- The database, meetings, backups and extension state now live in
  `~/.config/Wispr Flow` (or `$XDG_CONFIG_HOME/Wispr Flow`) instead of
  `~/Library/Application Support/Wispr Flow`, and the app no longer creates
  `~/Library` on Linux (#100). `linux-xdg-data-dir.sh` gives the app's data
  and logs dirs a Linux arm. The launcher moves an existing legacy dir over
  on the first start after the update, and skips the move while an instance
  holds the lock or when any file would be overwritten. `--doctor` warns
  while a legacy dir remains.
- The nightly bump no longer stalls when upstream's `latest.json` is
  unreachable or unparsable (#83). `resolve-installer-url.sh` falls back to
  the Squirrel `RELEASES` file beside the installer, downloads the Setup
  `.exe` it names to compute the SHA-256 the pin requires, and checks the
  SHA-1 of the `*-full.nupkg` inside against the `RELEASES` line. A
  manifest that parses but is refused stays fatal.

### Changed

- `ACKNOWLEDGMENTS.md` is removed. Contributor credit goes by handle in the
  commit body, and `CONTRIBUTING.md` no longer asks for a line in the file
  on every merged external PR or credited close.
- D-012 is removed from `docs/decisions.md`. The pull request policy it
  recorded lives in `CONTRIBUTING.md` alone.

## [v1.0.4] - 2026-09-24

### Added

- `scripts/patches/_lib.sh`, the shell the patches share (bundle
  resolution, the marker guard, the `.orig` backup, the post-patch marker,
  shape and `node --check` checks that restore on a miss); nine patch
  scripts source it and produce byte-identical output. `scripts/patches/
  tripwires.tsv` lists the upstream literals each patch depends on with
  their pristine counts, and `scripts/check-upstream-tripwires.sh` runs them
  over an unpatched tree in step 3, in `tests/test-patch-stage.sh` and in
  the nightly bump pre-check, so "upstream changed the thing" fails by name
  before an anchor can miss.

### Fixed

- A main-bundle or renderer patch that fails to apply now fails the build
  at step 3, naming the patch, instead of logging a `[WARN]` and surfacing
  minutes later as a `MISSING` marker at verify-patches with the real
  diagnosis buried mid-log. The three "bundle not found, skipping" branches
  fail the same way, since verify-patches requires their markers anyway.
- The nightly bump pre-checks itself: `check-wispr-version` now runs the
  bats suite and `tests/test-patch-stage.sh` over the newly pinned
  installer before it commits, pushes the commit and the tag only on green,
  and opens or bumps a `bump-failure` issue on any failure (closed by the
  next green run). The 1.6.937 bump had landed red on `main` with no
  signal.
- The 1.6.937 bump did not build: Wispr moved the helper-path ternary into
  its own exported resolver, so `helper-resolver.sh` lost the anchor it
  took from the adjacent `existsSync` guard and the build failed at
  verify-patches with the helper markers missing (nothing shipped: the tag
  build fails closed). The patch now prepends a Linux case
  to the ternary's head, which is the same on 1.6.774 and 1.6.937 and
  needs no const->let flip. Three `installer-pin.bats` cases that
  hardcoded 1.6.897 as the pinned version now read it from the pin, so the
  nightly bump no longer fails them.
- Every local build re-downloaded the installer (~350 MB) and the Electron
  runtime (~100 MB): `build-linux.sh` step 2 wiped all of `build-linux/`,
  including the `downloads/` cache `download.sh` had just verified, and
  any package built for another format. Step 2 now keeps `downloads/` and
  clears the rest. Because the Electron dist can now survive a build,
  `build.sh` mirrors the staged tree into it exactly (a file the previous
  stage had and this one does not is removed; Electron's own
  `default_app.asar` stays) and `fetch_electron` stamps the dist with its
  Electron version and re-stages one that is stale or unstamped.
  `tests/build-workdir.bats` and new `installer-pin.bats` cases pin all
  three.
- Every package carried the patch scripts' backup copies inside `app.asar`:
  each patch keeps a `<bundle>.orig` beside the file it rewrites, and the
  repack packed them, so nine pristine copies of the main and renderer
  bundles (102 MB on 1.6.897) rode in a 192 MB asar and into every deb,
  rpm and AppImage. `build-linux.sh` now drops `*.orig` from the asar
  contents before packing, and the artifact tests read the packed asar's
  header and fail on any `.orig` entry.
- `./build.sh` without `--exe` works again. Wispr repointed the stable
  "latest" redirect at a versionless web-bootstrap stub with no payload, so
  `resolve-installer-url.sh` died on every build and the nightly bump workflow
  failed since 2026-09-14 (#83). The resolver now reads the JSON manifest the
  stub itself uses (`latest.json`: versioned full-installer URL plus a
  published SHA-256) and emits `SHA256=` as a third key (#55, by
  @khamsakamal48).
- The AppImage build no longer fails AppStream validation on hosts with
  `appstream-glib` (Arch): the generated metadata dropped the `<icon>`
  element `appstream-util` rejects; the icon resolves from the `.desktop`
  file's `Icon=` key (#55, by @khamsakamal48).
- Fresh Linux profiles were seeded with the macOS shortcut map, so
  push-to-talk landed on keycode `-1` (no such key on Linux): Settings showed
  a blank binding, dictation could not be triggered, and the onboarding
  shortcuts step could not be completed (#33, #46). The renderer already
  showed Windows chords, but the main process writes the profile with its own
  `"win32"===process.platform` flag. The new `linux-main-shortcut-defaults.sh`
  widens that flag only where the shortcuts module reads it (eight ternary
  chord selections on 1.6.897) and fails closed if any read there is not a
  ternary, so the flag's other consumers keep the real platform (#55, by
  @khamsakamal48). Only new profiles are affected; an existing profile keeps
  its `-1` binding until the shortcut is re-recorded in Settings.
- Two bundle patches silently stopped matching the Wispr 1.6.7xx+ main
  bundle, and the marker gate correctly refused to build 1.6.897:
  `helper-env.sh` (upstream hoisted the helper's telemetry-only spawn env
  into a factory, so the `env:{` spawn-site anchor found nothing and the
  helper fell to the no-op `stub` injection backend) now anchors on the
  `{sentryDSN:` object itself, wherever it lives (#55, by @khamsakamal48);
  `linux-window-frame.sh` (upstream inserted `frame:!1` between the two keys
  the anchor spanned) now matches the win32 window config as a brace-fenced
  property bag instead of exact text. Both carry near-miss bats fixtures
  copied from the shipped 1.6.897 bytes.
- On X11 the Hub window opened as an unmanaged (override-redirect) window:
  pinned above every other window, missing from Alt+Tab, and impossible to
  move, minimize, or maximize. Upstream creates the window with `focusable:!1`
  on every platform and only macOS restores focus later, so Linux inherited
  Electron's override-redirect treatment of non-focusable windows. The new
  `linux-hub-focusable.sh` patch rewrites the Hub config so `focusable` is
  true on Linux only, leaving the shipped macOS and Windows behavior
  untouched. (#36)
- Launching a second instance while the app was running crashed with
  `SIGABRT` (`V8 FATAL: Error::ThrowAsJavaScriptException napi_throw`).
  Upstream only requests the single-instance lock at the end of its main
  bundle, so a second launch fully initialised native modules, the database
  and the helper before quitting, and tearing that down aborted. The new
  `linux-early-singleton.sh` patch takes the lock before the webpack IIFE
  and exits at once when it is not acquired; the running primary still gets
  `second-instance` and focuses its Hub, and `--quit-app` and `wispr-flow:`
  deep links still reach it (#51, by @jcartu).
- Dragging the status pill on Wayland never moved it and left a dimming
  overlay that swallowed clicks and scroll until Escape was pressed: the
  drag moves the window to absolute coordinates, which native Wayland
  ignores. The new `linux-disable-pill-drag.sh` patch forces the drag-overlay
  activation flag false on Linux at the one handler that enacts it, so the
  gesture is a no-op and no overlay appears (#66, by @crafteraadarsh).
- `nix build` failed on a fixed-output hash mismatch: `nix/wispr-flow.nix`
  shipped `lib.fakeHash` for the helper fetch. The real hash is pinned and the
  helper pin tracks v0.1.2 like `helper-version.txt` (#40, by @Anirudh-K96).

### Added

- Claude Code hooks, wired by a committed `.claude/settings.json`:
  `.claude/hooks/pre-pr-lint.sh` runs the CI shellcheck line, codespell over
  tracked files, actionlint on changed workflows and `bats tests/*.bats`
  when a shell or bats file changed, before any `git push`, and blocks the
  push on a failure; `.claude/hooks/session-start.sh` installs the missing
  lint and test tools at session start (apt or dnf, passwordless sudo only)
  or lists what to install. `tests/hooks.bats` drives the pre-push hook
  against throwaway git repos.
- `tests/test-patch-stage.sh` runs the real patch stage over the real
  bundle: it sources `scripts/build-linux.sh` (whose `main` is now guarded
  so the file can be sourced), unpacks the pinned pristine `app.asar` into
  a temp dir, runs every main and renderer patch, and asserts no `[WARN]`
  from any patch, a byte-identical second pass, no packed `*.orig`,
  `node --check` on every `.webpack/` file of the repacked asar, and every
  `verify-patches.sh` marker. Not in CI (the installer is ~350 MB); the
  release checklist asks for it when a patch changed.
- `WISPR_USE_X11=1` runs the app under XWayland on a Wayland session
  (`--ozone-platform=x11`), the opt-in that brings the status pill X11-style
  click-through back on compositors with no Wayland input-shaping path, at
  the cost of HiDPI blur. It wins over `WISPR_USE_WAYLAND` when both are set,
  does nothing on an X11 session, and leaves the helper on the Wayland
  injection path. `--doctor` reports `Mode: XWayland forced`, the launcher
  log's env block lists the variable, and `docs/troubleshooting.md` gains
  the pill dead-zone entry that points at it.
- The upstream installer is pinned in-tree: `scripts/setup/installer-pin.sh`
  holds the version, download URL and SHA-256 the build downloads and
  verifies. `build.sh` reads `APP_VERSION` from it, the CI build workflows
  download and `sha256sum -c` it, and a digest mismatch is fatal. `--exe`
  stays the local override (warned about, never rejected, when its digest is
  not the pin's; `WISPR_EXE_SHA256` enforces one). `docs/decisions.md` D-010
  records the decision (#83).
- `scripts/setup/write-installer-pin.sh` rewrites the pin from the resolver's
  `URL=`/`VERSION=`/`SHA256=` output, validating every field and refusing a
  partial write. `tests/installer-pin.bats` covers the pin's shape, the
  writer, the manifest resolver (driven over `file://`), the pinned fetch's
  digest gate and cache, the `--exe` warning, and the `extract/` reuse check.
- `extract_installer` refuses to reuse an `extract/` tree holding a different
  Wispr version than the build wants (read from the nupkg name inside it),
  instead of silently staging the wrong bundle under the pinned label.

- The headless launch smoke test in `tests/test-artifact-common.sh` now reads
  the helper's injection-backend line from `launcher.log` after the readiness
  marker and fails on `stub` (or on no backend line at all). This is the
  assert that would have caught the `helper-env.sh` no-op: the app reached
  helper-ready and recorded fine while nothing was ever typed.

- `CONTRIBUTING.md` gains a pull request policy (duplicates close with credit
  to the earliest mergeable PR, 30 days of author silence allows a
  cherry-pick under maintainer edits or a close, first-time contributors get
  CI approved on request, stacked PRs say so in the first line, a patch
  names the bundle it was verified against), recorded as D-012 in
  `docs/decisions.md`. The stale "local-build-only, no publish
  infrastructure" paragraph is replaced with the actual rule: the release
  layer is maintainer-owned and changes to it start with an issue.
- `docs/learnings/test-methodology.md`: the shell-test discipline ported from
  claude-desktop-debian (the `run`-subshell counter trap, near-miss fixtures,
  real-tool FAIL branches, host-state isolation, launch-smoke blind spots, the
  mutation check), grounded on this repo's bats and artifact suites.
- `--doctor` says that a failed input-monitor check also blocks the shortcut
  setup step during onboarding, and `docs/troubleshooting.md` gains a section
  for push-to-talk and the shortcut recorder capturing nothing (#37, by
  @rajivranjanmars) and the `wl-copy` hang as a paste-failure cause, with an
  `xclip` shim (#42, by @caio-passos).

### Changed

- `linux-disable-pill-drag.sh` no longer requires the exact `let t,n;`
  the minifier hoists between the drag-overlay handler's `{` and its `if(`:
  the anchor spans that prelude as a bounded, brace-fenced run of up to 80
  characters and reproduces it verbatim, so a re-minification that splits,
  reorders or drops the declaration still patches, while a nested block in
  the prelude or a comma-expression handler (the 1.5.789 shape) still fails
  closed. The injected gate is now a braced `if(...){e=!1}` so the fence
  cannot absorb it on a re-run. Fixtures cover the no-prelude, split-prelude,
  nested-block and 81-character near misses.
- The artifact tests' headless launch harness runs its `pkill -f` sweep only
  under `CI`. The sweep's patterns (`/usr/lib/wispr-flow`, the AppImage path)
  also match a live Wispr Flow on a developer's desktop, so a local run that
  reaped by pattern would have killed it; locally the process-group kill is
  the only reaper. `tests/test-artifact-common.bats` drives the harness
  through PATH shims and pins the guard.
- A `-rc` suffix on the wrapper version (`v1.0.4-rc.1+wispr1.6.897`) builds,
  tests and creates a GitHub pre-release, but the APT, DNF and AUR publish jobs
  skip it. The suffix is dropped from the package version so the rc assets are
  the ones the final tag would ship. This is the manual look-first path for a
  publish chain that is otherwise automatic and fails closed (D-011).
- `check-wispr-version.yml` is now the only thing that resolves upstream. It
  reads `latest.json`, rewrites the pin (version, URL, sha256 together) and
  the Nix version, commits, updates `WISPR_FLOW_VERSION`, and tags; it also
  re-pins when upstream re-publishes the same version with new bytes (no
  re-tag) and refuses to bump onto a manifest without a digest. The hardcoded
  `APP_VERSION` constant in `build.sh` is gone; `test-flags.yml` and
  `build-linux.sh`'s standalone default read the pin.
- `docs/learnings/patching-minified-js.md` gains the sibling project's newer
  lessons: quote classes for string anchors, callee-indirection call shapes,
  bounded `[^{}]` preludes (adjacency), developer-literal terminators, anchors
  that survive their own patch, per-anchor file resolution, and the
  shared-gate rule (grep every consumer before flipping a predicate), each
  regrounded on a patch or PR in this repo.

## [v1.0.3] - 2026-06-11

### Fixed

- `wispr-flow --doctor` reported `Helper binary: present and executable` (and
  an overall pass) for a helper that aborted on startup, because the check
  only stat-ed the file. The doctor now execs the binary (`--version` probe
  with stdin at EOF, 5s timeout, fd 3 discarded) and surfaces the captured
  stderr — e.g. the loader's `GLIBC_2.39 not found` — on failure. (#16)
- Local builds failed at packaging with `Linux helper not staged` because the
  prebuilt helper was only fetched in CI; staging now auto-fetches the release
  pinned in `helper-version.txt` when `HELPER_BIN` is unset. An explicit
  `HELPER_BIN` (e.g. a local helper build) is still honored and never fetched
  over. (#15)
- `build.sh` emitted `readonly variable` errors when dispatching staging:
  `APP_VERSION`/`ELECTRON_VERSION` are readonly, so the command-prefix env
  assignments were rejected and `build-linux.sh` silently fell back to its own
  defaults. The version constants are now exported instead. (#15)
- A previously fetched helper in `helper-bin/` was reused forever, so bumping
  `helper-version.txt` silently kept shipping the stale binary in local builds.
  `fetch-helper-bin.sh` now stamps the fetched tag (`helper-bin/.tag`) and
  staging refetches when the stamp disagrees with the pin. A manual pre-drop
  (no stamp) and an explicit `HELPER_BIN` are still used as-is.

### Changed

- Helper pin bumped to `v0.1.2`: the helper now supports a `--version` flag,
  the launch probe `wispr-flow --doctor` uses to catch binaries that abort on
  startup (wispr-flow-linux/helper#3, groundwork for #16).
- Helper pin bumped to `v0.1.1`: the helper binaries are now built on Ubuntu
  22.04 (glibc 2.35 floor), so they no longer abort on startup with
  `GLIBC_2.39 not found` on Ubuntu 22.04-era distros (wispr-flow-linux/helper#1).
- The prebuilt native sqlite addons now build and release from their own repo
  (`wispr-flow-linux/native-modules`) instead of this one, mirroring the helper —
  so these CI-consumed artifacts no longer inflate the main project's Release
  download counts. `fetch-native-bin.sh` pulls from the new repo (pin unchanged
  in `native-modules-version.txt`); the local from-source rebuild is now opt-in
  via `WISPR_NATIVE_REBUILD=1` (was an automatic fallback) and never runs by
  default or in CI.
- `build.sh` now downloads the Wispr Flow installer from Wispr's official
  endpoint by default (resolving it via `resolve-installer-url.sh`, the same path
  CI uses), so `--exe` is no longer required. Pass `--exe <path>` to build
  against a local installer instead. The auto-download verifies the resolved
  version matches the pinned `APP_VERSION` and aborts on a mismatch.

## [v1.0.2] - 2026-06-07

### Fixed

- Package shipped `resources/` and its subdirectories as `0700` root-only, so a
  non-root user couldn't traverse them to reach `app.asar` or the helper and the
  app crashed on launch. All three makers now force directories to `0755` after
  staging; artifact tests assert `resources/` is other-traversable. (Regression
  from the `%defattr(-, root, root, -)` change in v1.0.1.)

## [v1.0.1] - 2026-06-07

### Added

- End-user install documentation: `docs/installation.md` plus a README
  Installation section (APT, DNF, AUR, AppImage, manual).
- AppImage auto-update metadata: CI embeds `gh-releases-zsync` update info and
  emits a companion `.AppImage.zsync`.
- `wispr-flow --doctor` install-integrity checks: chrome-sandbox setuid,
  Electron runtime, desktop entry, and free disk.

### Changed

- README opening rewritten in declarative style; Status and Supported-environments
  sections removed.
- rpm spec hardened: `%defattr` default and explicit `%global debug_package %{nil}`.
- `verify-patches.sh` dropped `set -e` per the bash styleguide.

### Fixed

- rpm could ship a non-setuid / missing chrome-sandbox; the setuid `4755` bit is
  now baked into the FHS tree and the build fails on "File listed twice".
- `build.sh --clean` was a no-op; it now prunes intermediates while keeping the
  package and `downloads/`.
- `build-linux.sh` staged a stale version (`APP_VERSION` default `1.5.619` →
  `1.5.695`).

## [v1.0.0] - 2026-06-07

Initial release — unofficial Linux repackaging of Wispr Flow (1.5.695) as
`.deb` / `.rpm` / AppImage for amd64 and arm64, with the clean-room Rust helper
(text injection, clipboard, global key capture), the Linux platform-gate
patches, Nix flake, docs tree, and the tag-driven release/publish pipeline.

[Unreleased]: https://github.com/wispr-flow-linux/wispr-flow-linux/compare/v1.0.5+wispr1.6.1209...HEAD
[v1.0.5]: https://github.com/wispr-flow-linux/wispr-flow-linux/compare/v1.0.4+wispr1.6.957...v1.0.5+wispr1.6.1209
[v1.0.4]: https://github.com/wispr-flow-linux/wispr-flow-linux/compare/v1.0.3+wispr1.6.897...v1.0.4+wispr1.6.937
[v1.0.3]: https://github.com/wispr-flow-linux/wispr-flow-linux/compare/v1.0.2+wispr1.5.751...v1.0.3+wispr1.5.751
[v1.0.2]: https://github.com/wispr-flow-linux/wispr-flow-linux/compare/v1.0.1+wispr1.5.695...v1.0.2+wispr1.5.695
[v1.0.1]: https://github.com/wispr-flow-linux/wispr-flow-linux/compare/v1.0.0+wispr1.5.695...v1.0.1+wispr1.5.695
[v1.0.0]: https://github.com/wispr-flow-linux/wispr-flow-linux/releases/tag/v1.0.0+wispr1.5.695
