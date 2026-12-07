#!/usr/bin/env bash
#===============================================================================
# linux-meeting-system-raw.sh -- capture the meeting's system audio raw on
# Linux, in the hub renderer bundle (.webpack/renderer/hub/index.js).
#
# WHY THIS PATCH EXISTS
# ---------------------
# linux-meeting-loopback.sh lets the hub's system-audio request through on
# Linux. The hub asks for it with Chromium's default constraints:
#
#   navigator.mediaDevices.getDisplayMedia({audio:!0,video:!1})
#
# which turn on echo cancellation, noise suppression and automatic gain
# control. On Linux, Chromium's gain control works by setting the volume of
# the PulseAudio source it records from, and the loopback source is the
# default sink's monitor. Checked under Electron 43.8.8 on PipeWire: one
# capture with the default constraints leaves that sink's monitorVolumes at
# 0.000482, so the recording is silent, and the setting outlives the app,
# muting the monitor for every other recorder on the system too. With all
# three turned off the monitor stays at 1.0 and the audio arrives intact.
# (On Windows the loopback endpoint has no volume to turn, which is why the
# shipped constraints work there.)
#
# Wispr already records the microphone this way:
#   {echoCancellation:!1,noiseSuppression:!1,autoGainControl:!1,...}
#
# THE ANCHOR
# ----------
# The literal call, which survives minification whole:
#   getDisplayMedia({audio:!0,video:!1})
# 1.6.1710 has it twice in the hub: the meeting system capture and the
# system-source probe. Every site is patched; at least one must exist.
#
# THE PATCH
# ---------
#   getDisplayMedia({audio:/*WISPR_LINUX_MEETING_SYSTEM_RAW*/"linux"===
#     window.electron.platform.os?{echoCancellation:!1,noiseSuppression:!1,
#     autoGainControl:!1}:!0,video:!1})
#
# window.electron.platform.os is the preload bridge's honest OS name (the
# same chain linux-renderer-chrome.sh reads), so other platforms keep !0.
#
# Usage: linux-meeting-system-raw.sh <path-to-.webpack/renderer/hub/index.js>
#===============================================================================
set -euo pipefail

# shellcheck source=scripts/patches/_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
patch_begin "WISPR_LINUX_MEETING_SYSTEM_RAW" "${1:-}"

python3 - "$BUNDLE" "$MARKER" <<'PY'
import io, sys

path, marker = sys.argv[1], sys.argv[2]
with io.open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
	src = f.read()

anchor = 'getDisplayMedia({audio:!0,video:!1})'
n = src.count(anchor)
if n < 1:
	sys.exit(
		"ERROR: expected at least 1 `getDisplayMedia({audio:!0,video:!1})` "
		"site, found 0. Bundle layout may have changed; re-audit the hub's "
		"meeting system capture (see this script's header) before patching.")

src = src.replace(anchor,
	'getDisplayMedia({audio:/*' + marker + '*/"linux"===window.electron'
	'.platform.os?{echoCancellation:!1,noiseSuppression:!1,'
	'autoGainControl:!1}:!0,video:!1})')

with io.open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
	f.write(src)
print(f"Patched: {n} system-audio getDisplayMedia site(s) capture raw on Linux.")
PY

# --- Verify the result --------------------------------------------------------
patch_verify_marker
if grep -qF 'getDisplayMedia({audio:!0,video:!1})' "$BUNDLE"; then
	echo "ERROR: an unpatched system-audio getDisplayMedia site remains. Restoring backup." >&2
	patch_restore
	exit 1
fi

patch_finish "meeting system audio captured raw on Linux in $BUNDLE"
