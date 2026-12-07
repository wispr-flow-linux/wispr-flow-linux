#!/usr/bin/env bash
#===============================================================================
# linux-meeting-loopback.sh -- let Notetaker record the other people in a
# meeting on Linux, in the Wispr Flow main bundle (.webpack/main/index.js).
#
# WHY THIS PATCH EXISTS
# ---------------------
# Notetaker records two streams: the microphone, which is you, and the
# system's audio output, which is everyone else in the call. The hub renderer
# gets the second one from
#
#   navigator.mediaDevices.getDisplayMedia({audio:!0,video:!1})
#
# and tags its transcript segments source:"system", which is how the summary
# tells your words from the other participants'. That call only works when
# the main process has installed a setDisplayMediaRequestHandler. Upstream
# installs one on Windows ({audio:"loopback"}) and macOS (a process tap or
# ScreenCaptureKit), and skips Linux outright:
#
#   if("linux"===process.platform)return s().info("[MeetingDisplayMedia]
#     Skipping handler install on Linux (no system loopback path)"),void(S=!0);
#
# so on Linux getDisplayMedia rejects, the system stream never starts, and a
# meeting transcript holds only your own voice.
#
# Chromium does have a Linux loopback path: the "loopback" audio device opens
# a capture stream on the default sink's monitor through PulseAudio (PipeWire's
# pipewire-pulse on current desktops). Checked under Electron 43.8.8 on GNOME
# 50 with PipeWire: the handler returning {audio:"loopback"} yields a "System
# audio" track whose capture node links to the default sink's monitor ports,
# and audio played by another process arrives in it. It arrives only when
# the renderer asks for raw capture; with Wispr's default constraints
# Chromium's gain control turns the monitor down to silence, which
# linux-meeting-system-raw.sh fixes in the hub renderer.
#
# THE ANCHORS
# -----------
# A. The Linux early return, keyed on its own log line, which says what it
#    skips:
#      if("linux"===process.platform)return <log>().info("[MeetingDisplayMedia]
#        Skipping handler install on Linux (no system loopback path)"),
#        void(<flag>=!0);
# B. The Windows branch at the top of the handler:
#      setDisplayMediaRequestHandler((<req>,<cb>)=>{if("win32"===process
#        .platform)return void <cb>({audio:"loopback"});
#
# Each must match exactly once (asserted before anything is written).
#
# THE PATCH
# ---------
# A is removed, so Linux installs the handler, and B takes the Windows branch
# on Linux too:
#
#   if(/*WISPR_LINUX_MEETING_LOOPBACK*/"win32"===process.platform
#       ||"linux"===process.platform)return void t({audio:"loopback"});
#
# What gets recorded is whatever plays on the default output device. Audio
# routed elsewhere, or a sink whose monitor is muted or turned down, records
# silence; docs/troubleshooting.md has the check.
#
# Usage: linux-meeting-loopback.sh <path-to-.webpack/main/index.js>
#===============================================================================
set -euo pipefail

# shellcheck source=scripts/patches/_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
patch_begin "WISPR_LINUX_MEETING_LOOPBACK" "${1:-}"

python3 - "$BUNDLE" "$MARKER" <<'PY'
import io, re, sys

path, marker = sys.argv[1], sys.argv[2]
with io.open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
	src = f.read()

ID = r'[\w$]+'
skip = re.compile(
	r'if\("linux"===process\.platform\)return ' + ID + r'\(\)\.info\('
	r'"\[MeetingDisplayMedia\] Skipping handler install on Linux '
	r'\(no system loopback path\)"\),void\(' + ID + r'=!0\);'
)
win = re.compile(
	r'(setDisplayMediaRequestHandler\(\((?P<req>' + ID + r'),(?P<cb>' + ID
	+ r')\)=>\{if\()"win32"===process\.platform(\)return void (?P=cb)'
	r'\(\{audio:"loopback"\}\);)'
)

for name, rx in (("Linux handler-skip", skip), ("win32 loopback branch", win)):
	n = len(rx.findall(src))
	if n != 1:
		sys.exit(
			f"ERROR: expected 1 {name} anchor, found {n}. Bundle layout may "
			f"have changed; re-audit the MeetingDisplayMedia handler install "
			f"(see this script's header) before patching.")

src = skip.sub('', src, count=1)
src = win.sub(
	lambda m: m.group(1) + '/*' + marker + '*/"win32"===process.platform'
	'||"linux"===process.platform' + m.group(4),
	src, count=1)

with io.open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
	f.write(src)
print("Patched: meeting display-media handler installed on Linux "
      "with system loopback audio.")
PY

# --- Verify the result --------------------------------------------------------
patch_verify_marker
patch_expect_shape -qF \
	'/*'"$MARKER"'*/"win32"===process.platform||"linux"===process.platform)return void ' \
	-- 'linux loopback branch not in expected form.'
if grep -qF 'Skipping handler install on Linux' "$BUNDLE"; then
	echo "ERROR: the Linux handler-skip is still in the bundle. Restoring backup." >&2
	patch_restore
	exit 1
fi

patch_finish "meeting system audio captured via loopback on Linux in $BUNDLE"
