#!/usr/bin/env bash
#===============================================================================
# linux-wayland-ignore-mouse.sh -- keep BrowserWindow.setIgnoreMouseEvents a
# no-op on native Wayland, in the Wispr Flow main bundle
# (.webpack/main/index.js).
#
# WHY THIS PATCH EXISTS
# ---------------------
# Wispr makes the transparent parts of its overlay windows click-through
# with a main-process poll: read screen.getCursorScreenPoint(), compare it
# with the window's bounds (and, for the status pill, the alpha of the pixel
# under it), then call setIgnoreMouseEvents(true, {forward:true}) when the
# cursor is "outside" and setIgnoreMouseEvents(false) when it is "inside".
# The status pill (ignoreMouseEventsWhenNotInAlphaRegion), the context-menu
# drawer and the overlay panels all work this way.
#
# On native Wayland the poll cannot work. A client only learns where the
# pointer is while the pointer is over one of its own surfaces, so
# getCursorScreenPoint() is stale or a point outside every window. Up to the
# Electron in Wispr 1.6.1337 that did not matter: setIgnoreMouseEvents did
# nothing on Wayland, the windows always took input, and the helper's GNOME
# extension clips the pill window to the pill (linux-status-shape.sh).
#
# The Electron 43 in Wispr 1.6.1710 implements setIgnoreMouseEvents(true) on
# Wayland with an empty input region. Now the poll's first "outside" makes the
# window ignore the pointer, the pointer can never reach it again to update
# getCursorScreenPoint(), and the window stays click-through for good: the
# pill no longer reacts to hover or clicks at all (checked on GNOME 50 with
# Electron 43.8.8: a window after setIgnoreMouseEvents(true, {forward:true})
# gets no enter, motion or button events; with this patch it gets them all).
#
# THE PATCH
# ---------
# A guard at the top of the bundle, after the license banner and the early
# single-instance guard (or at byte 0 without either), before any window
# exists:
#
#   /*WISPR_LINUX_WAYLAND_IGNORE_MOUSE*/try{if(<native Wayland>)
#     require("electron").BrowserWindow.prototype.setIgnoreMouseEvents=
#     function(){}}catch(e){}
#
# where <native Wayland> is the gate linux-status-picker-anchor.sh uses and
# the launcher's backend choice mirrors:
#   "linux"===process.platform && WAYLAND_DISPLAY set &&
#   the ozone-platform switch is not "x11"
# Under X11 and XWayland (WISPR_USE_X11=1) the poll sees the real cursor and
# setIgnoreMouseEvents works as upstream intends, so nothing changes there.
# The override shadows the native method on BrowserWindow.prototype, so every
# Wispr window gets the 1.6.1337 behaviour back. No minified name is touched;
# the anchor is the bundle head, the same one linux-early-singleton.sh uses.
#
# Usage: linux-wayland-ignore-mouse.sh <path-to-.webpack/main/index.js>
#===============================================================================
set -euo pipefail

# shellcheck source=scripts/patches/_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
patch_begin "WISPR_LINUX_WAYLAND_IGNORE_MOUSE" "${1:-}"

python3 - "$BUNDLE" "$MARKER" <<'PY'
import io, sys

path, marker = sys.argv[1], sys.argv[2]
with io.open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
	src = f.read()

GUARD = (
	'/*' + marker + '*/'
	'try{var __wisprIgnE=require("electron");'
	'if("linux"===process.platform&&!!process.env.WAYLAND_DISPLAY'
	'&&"x11"!==__wisprIgnE.app.commandLine.getSwitchValue("ozone-platform"))'
	'__wisprIgnE.BrowserWindow.prototype.setIgnoreMouseEvents=function(){}'
	'}catch(__wisprIgnErr){}'
)

# Keep the vendor license banner as line 1, and the early single-instance
# guard (linux-early-singleton.sh) ahead of this one when it is there, so a
# second instance still exits before anything else runs.
lines = src.split('\n')
at = 0
if len(lines) > 1 and lines[0].startswith('/*!') and lines[0].rstrip().endswith('*/'):
	at = 1
if at < len(lines) - 1 and lines[at].startswith('/*WISPR_LINUX_EARLY_SINGLETON'):
	at += 1
lines.insert(at, GUARD)
src = '\n'.join(lines)

with io.open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
	f.write(src)
print("Patched: setIgnoreMouseEvents is a no-op on native Wayland.")
PY

# --- Verify the result --------------------------------------------------------
patch_verify_marker
patch_expect_shape -qF \
	'BrowserWindow.prototype.setIgnoreMouseEvents=function(){}' \
	-- 'setIgnoreMouseEvents override not in expected form.'
if [[ "$(grep -cF -- "$MARKER" "$BUNDLE")" -ne 1 ]]; then
	echo "ERROR: marker present more than once. Restoring backup." >&2
	patch_restore
	exit 1
fi

patch_finish "setIgnoreMouseEvents kept a no-op on native Wayland in $BUNDLE"
