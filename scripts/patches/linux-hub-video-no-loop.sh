#!/usr/bin/env bash
#===============================================================================
# linux-hub-video-no-loop.sh -- stop the Hub's CloudflareVideo component from
# looping, in the Hub renderer bundle (.webpack/renderer/hub/index.js).
#
# WHY THIS PATCH EXISTS (issue #178)
# ----------------------------------
# Hub banners (for example the microphone quiz v2 banner) play a muted,
# looping HLS clip through the `CloudflareVideo` component (hls.js + MSE).
# On Linux the Hub window stays "visible" to Chromium when it is on another
# workspace, so the clip loops without end. The Hub renderer then grows in
# native memory ([anon:partition_alloc]) by about 0.5 MB/min, about 0.7 GB
# per day. The JS heap stays flat. A pause of the video released 616 MB at
# once, and the growth stopped.
#
# THE PATCH
# ---------
# The component spreads the caller's props last onto its <video>:
#
#   (0,X.jsx)("video",{ref:d,src:S,poster:t,...,onError:j,...s})});
#   Qn.displayName="CloudflareVideo"
#
# Append `loop:!1` after the spread, so it overrides every caller's
# `loop:!0`. Each clip plays once and stops on its last frame.
#
# The anchor is the developer literal `displayName="CloudflareVideo"`. The
# minified symbols are matched with [\w$]+ and are not captured by name.
#
# Usage: linux-hub-video-no-loop.sh <path-to-.webpack/renderer/hub/index.js>
#===============================================================================
set -euo pipefail

# shellcheck source=scripts/patches/_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
patch_begin "WISPR_LINUX_HUB_VIDEO_NO_LOOP" "${1:-}"

python3 - "$BUNDLE" "$MARKER" <<'PY'
import io, re, sys

path, marker = sys.argv[1], sys.argv[2]
with io.open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
	src = f.read()

ID = r'[\w$]+'
# g1: the props spread that closes the <video> props object.
# g2: the component close and its displayName literal.
site = re.compile(
	r'("video",\{ref:' + ID + r',[^{}]*,\.\.\.' + ID + r')'
	r'(\}\)\}\);' + ID + r'\.displayName="CloudflareVideo")'
)
ms = list(site.finditer(src))
EXPECTED = 1
if len(ms) != EXPECTED:
	sys.exit(
		f"ERROR: expected {EXPECTED} CloudflareVideo <video> site, found "
		f"{len(ms)}. Bundle layout may have changed; re-audit the "
		f"CloudflareVideo component before patching.")

src = site.sub(
	lambda m: m.group(1) + ',loop:/*' + marker + '*/!1' + m.group(2),
	src, count=EXPECTED)

with io.open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
	f.write(src)
print("Patched: CloudflareVideo plays once (loop forced off).")
PY

patch_verify_marker
patch_expect_shape -qF \
	',loop:/*'"$MARKER"'*/!1})});' \
	-- 'loop override not in expected form.'

patch_finish "Hub CloudflareVideo loop disabled in $BUNDLE"
