#!/usr/bin/env bash
#===============================================================================
# linux-autostart.sh -- make "Open at login" work on Linux and start the app
# hidden when it was launched at login (issue #81), in the main bundle
# (.webpack/main/index.js).
#
# Electron's app.setLoginItemSettings / getLoginItemSettings do nothing
# useful on Linux: the setter writes no autostart entry and the getter
# always reports wasOpenedAtLogin:false. Wispr Flow reaches both from code
# that runs on Linux:
#
#   the Settings toggle        setLoginItemSettings({openAtLogin:e})
#   the new-user hook          setLoginItemSettings({openAtLogin:!0})
#   the Hub launch decision    getLoginItemSettings().wasOpenedAtLogin
#                              ? stay hidden : show
#
# so the toggle is a no-op and the Hub opens on every launch, login
# included. linux-autostart.js (beside this file) replaces the two methods
# on Linux with an XDG autostart entry carrying `--hidden`, which is how
# Anthropic's official Claude Desktop for Linux does it. Replacing the
# methods covers all three callers in older builds. The three call
# shapes above are tripwires (the toggle's argument as `[\w$]+`, since
# only the call matters), so a caller that
# moves or disappears fails by name in step 3.
#
# In 1.6.1865 a Linux-specific writer would also create an AppImage
# autostart entry on every launch. Route its explicit changes through
# the shim, skip that refresh, and honor --hidden on a second launch.
#
# Insertion: right after the webpack license banner on line 1 when there is
# one (the same slot linux-early-singleton.sh uses; the two do not depend on
# each other's order), else at byte 0. The injected code has no side effects
# at load beyond replacing the two methods; outside the setter, its only
# file write is the repair in the first getLoginItemSettings() call, which
# only the primary instance makes.
#
# Verified against the pristine 1.6.897 and 1.6.937 bundles.
#
# Usage: linux-autostart.sh <path-to-.webpack/main/index.js>
#===============================================================================
set -euo pipefail

# shellcheck source=scripts/patches/_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
patch_begin "WISPR_LINUX_AUTOSTART" "${1:-}"

SHIM="$PATCH_LIB_DIR/linux-autostart.js"

python3 - "$BUNDLE" "$MARKER" "$SHIM" <<'PY'
import io, re, sys

path, marker, shim_path = sys.argv[1], sys.argv[2], sys.argv[3]
with io.open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
	src = f.read()
with io.open(shim_path, "r", encoding="utf-8") as f:
	shim = f.read()

if not shim.startswith("/*" + marker + "*/"):
	sys.exit(f"ERROR: {shim_path} must open with the {marker} marker.")
if not shim.endswith("\n"):
	shim += "\n"

if '"ai.wispr.Flow.desktop"' in src:
	def replace_once(pattern, replacement, label):
		global src
		src, count = re.subn(pattern, replacement, src)
		if count != 1:
			sys.exit(f"ERROR: expected one Linux {label}, found {count}.")

	# Both Settings and the new-user hook call this same async writer.
	replace_once(
		r'(?P<head>=async (?P<enabled>[\w$]+)=>\{)'
		r'(?=const [\w$]+=[\w$]+\(\)\.join\((?P<app>[\w$]+\.app)'
		r'\.getPath\("appData"\),"autostart","ai\.wispr\.Flow\.desktop"\);)',
		r'\g<head>if("linux"===process.platform)return '
		r'\g<app>.setLoginItemSettings({openAtLogin:\g<enabled>});',
		'autostart writer',
	)

	# Preserve user edits and existing profiles with no desktop entry.
	# The shim repairs only a missing TryExec target on the first get().
	replace_once(
		r',[\w$]+\.[\w$]+&&\((?P<p>[\w$]+)=[\w$]+\.[\w$]+\.prefs,'
		r'[\w$]+\.app\.isPackaged&&void 0!==(?P=p)\?\.user\?\.openAtLogin'
		r'&&\(0,[\w$]+\.[\w$]+\)\((?P=p)\.user\.openAtLogin\)\)(?=,)',
		'', 'autostart refresh',
	)

	# The native --opened-at-login branch only sees a second instance's
	# argv. The primary instance's getLoginItemSettings() cannot help it.
	replace_once(
		r'(?<![\w$])(?P<flag>[\w$]+\.[\w$]+)&&(?P<test>(?P<argv>[\w$]+)'
		r'\.includes\([\w$]+\.[\w$]+\))(?=\?[\w$]+\(\)\.info\('
		r'"Ignoring a second launch at login while Flow is already running"\))',
		r'\g<flag>&&(\g<test>||\g<argv>.includes("--hidden"))',
		'second launch at login',
	)

first, nl, rest = src.partition("\n")
if first.startswith("/*!") and first.rstrip().endswith("*/") and nl:
	src = first + "\n" + shim + rest
	where = "after the license banner"
else:
	src = shim + src
	where = "at the top of the bundle"

if src.count(marker) != 1:
	sys.exit("ERROR: expected the marker exactly once after injection.")

with io.open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
	f.write(src)
print(f"Patched: login-item shim injected {where}.")
PY

patch_verify_marker

patch_finish "Linux login items backed by an XDG autostart entry in $BUNDLE"
