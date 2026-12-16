#!/usr/bin/env bash
#===============================================================================
# linux-hub-focusable.sh -- make the Flow Hub window focusable (and therefore
# WM-managed) on Linux, in the webpack-bundled Electron main process
# (.webpack/main/index.js).
#
# WHY THIS PATCH EXISTS (issue #36)
# ---------------------------------
# Older builds created the Hub BrowserWindow with `focusable:!1` on EVERY
# platform:
#
#   const t={title:"Flow Hub",...,show:!1,...,webPreferences:{...,
#     preload:require("path").resolve(__dirname,"../renderer","hub",
#     "preload.js"),devTools:...},focusable:!1};
#
# macOS recovers: the focus-suppression helpers (`withHubFocusSuppressed` and
# friends) toggle `setFocusable(!0)` back on behind an isMac gate. Windows
# tolerates it (focusable:false only implies skipTaskbar there). Linux gets
# NEITHER: per the Electron docs, `focusable:false` on Linux "makes the window
# stop interacting with wm" -- the window is created as an X11
# override-redirect (unmanaged) window. The result is exactly issue #36: the
# Hub floats above every other window, has no Alt+Tab entry, and cannot be
# moved, minimized, maximized, or switched away from on X11.
#
# THE PATCH (surgical, ONE property at the Hub window-config site)
# ----------------------------------------------------------------
# Rewrite the Hub config's `focusable:!1` to a platform expression:
#
#   focusable:!1
#     becomes
#   focusable:/*WISPR_LINUX_HUB_FOCUSABLE*/"linux"===process.platform
#
# Linux evaluates to `true` (normal, WM-managed, focusable window); darwin and
# win32 evaluate to `false` -- behaviorally identical to the shipped `!1`, so
# the macOS focus-suppression dance and the Windows treatment are unchanged.
# Since 1.6.1865 upstream already uses its Linux flag here. Verify that the
# referenced export tests process.platform and mark the original expression.
#
# WHY ONLY THE HUB SITE
# ---------------------
# The 1.6.7 bundle has exactly THREE `focusable:!1` window configs:
#   1. the floating overlay (status pill) -- intentionally non-focusable HUD
#   2. the "Flow Context Menu" overlay    -- intentionally non-focusable;
#      toggles setFocusable at runtime when opened
#   3. the Hub                            -- the bug
# The scratchpad window sets no `focusable` key (defaults true). We therefore
# anchor on the Hub's OWN developer literals -- the `"hub","preload.js"`
# preload path inside its webPreferences -- and touch nothing else.
#
# Anchor (unique in the bundle), keyed on stable developer string literals --
# NOT on minified symbols (the config var and platform-flag symbols churn
# every release):
#   "hub","preload.js"),<no-braces>},focusable:!1}
# The rest of webPreferences is captured as `[^{}]*` so the match cannot
# escape that object, whatever keys follow the preload (1.6.1264 added
# `webviewTag:` before `devTools:`); if upstream ever puts braces in there or
# moves `focusable` off the tail of the config, the EXPECTED count assertion
# below fails loudly instead of patching the wrong site.
#
# Usage: linux-hub-focusable.sh <path-to-.webpack/main/index.js>
#===============================================================================
set -euo pipefail

# shellcheck source=scripts/patches/_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
patch_begin "WISPR_LINUX_HUB_FOCUSABLE" "${1:-}" "extract/app/.webpack/main/index.js"

# --- Patch (anchored on stable developer string literals) ---------------------
python3 - "$BUNDLE" "$MARKER" <<'PY'
import sys, io, re
path, marker = sys.argv[1], sys.argv[2]
with io.open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
    data = f.read()

# Anchor: the Hub renderer preload path (developer strings, minifier-stable)
# through the end of webPreferences, then the `focusable:!1` that closes the
# Hub config object. `[^{}]*` keeps the remaining webPreferences keys from
# spanning into another object; every minified identifier inside them is left
# uncaptured.
site = re.compile(
    r'("hub","preload\.js"\),[^{}]*\},)'           # g1: preload anchor ->
    r'focusable:(?P<gate>!1|[\w$]+\.(?P<flag>[\w$]+))\}'
)
matches = list(site.finditer(data))

# How many Hub window configs of this shape SHOULD exist. The 1.6.7 audit
# found exactly one. If the bundle ever sprouts another (or the config shape
# moves), EXPECTED must be bumped deliberately after re-auditing -- we do not
# silently patch an unknown count.
EXPECTED = 1
if len(matches) != EXPECTED:
    sys.exit(
        f"ERROR: expected exactly {EXPECTED} Hub focusable window-config "
        f"site(s), found {len(matches)}. Bundle layout may have changed; "
        f"re-audit the \"hub\",\"preload.js\" / focusable sites before "
        f"patching."
    )

# Verify the export and its local binding in the same platform module.
# A different platform's flag would have exactly the same shape at the Hub.
match = matches[0]
gate = '"linux"===process.platform'
if match['flag']:
    quote = r'[`"\']'
    export = re.compile(
        r'[,{]' + re.escape(match['flag']) + r':\(\)=>(?P<linux>[\w$]+)(?=[,}])'
        r'[^;]{0,500};(?:var [^;]{1,500};)?const [^;]{0,400}?'
        r'(?<![\w$])(?P=linux)=' + quote + r'linux' + quote + r'===process\.platform'
    )
    if len(export.findall(data)) != 1:
        sys.exit("ERROR: could not verify the Hub's Linux focusable flag.")
    gate = match['gate']
    print("Verified upstream Linux focusable flag for the Hub.")
else:
    print("Patched Hub window to be focusable on Linux.")

data = data[:match.start('gate')] + '/*' + marker + '*/' + gate + data[match.end('gate'):]

with io.open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
    f.write(data)
PY

# --- Verify the result --------------------------------------------------------
patch_verify_marker

# Confirm the rewritten property is well-formed: the marker must sit inside
# the focusable value, followed by the linux platform test that closes the
# Hub config object.
patch_expect_shape -qE \
	'focusable:/\*'"$MARKER"'\*/("linux"===process\.platform|[[:alnum:]_$]+\.[[:alnum:]_$]+)\}' \
	-- 'rewritten property not in expected form.'

# Syntax-check the patched bundle.
patch_finish "Hub window focusable on Linux in $BUNDLE"
