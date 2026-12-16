#!/usr/bin/env bash
#===============================================================================
# patch-helper-resolver.sh
#
# Routes the Linux branch of the Wispr Flow helper-path resolver in the
# webpack-bundled Electron main process (.webpack/main/index.js).
#
# WHY THIS PATCH EXISTS
# ---------------------
# Older bundles resolve the native helper binary with a TWO-WAY
# platform switch (isMac ? <mac path> : <windows path>) and NO Linux case.
# On Linux, process.platform === 'linux' is neither, so it falls into the
# Windows branch and builds a path ending in
#   ${resourcesRoot}\Release\Wispr Flow Helper.exe
# which (a) uses Windows backslashes and (b) points at a PE binary that does
# not exist on Linux -> existsSync() fails -> "Helper service script path not
# found" -> the entire text-injection feature is dead.
#
# In 1.6.1865 the resolver has its own Linux arm after a macOS early return.
# Replace that arm only. Its target is also used for vendor-only command-line
# tools that the clean-room IPC helper does not implement.
#
# UPSTREAM CODE, legacy shapes (see docs/reference/ipc-contract.md S8).
# Minified symbols churn per release; the names below are 1.6.897's:
#          f.tD = ("darwin"===process.platform) i.e. isMac;
#          S.ZI = the resources root dir (parent of the Release/ folder);
#          E.ty.isHelperProcessRunningManually = dev-mode flag;
#          d() = node:fs; l() = logger.
#
# Inline, through 1.6.897 (the ternary sits in the spawn function):
#
#   const s = f.tD
#     ? E.ty.isHelperProcessRunningManually
#         ? (l().info("Running Dev Mac Helper service"),
#            `${S.ZI}/swift-helper-app/DerivedData/Wispr Flow Helper/Build/Products/Debug/Wispr Flow.app/Contents/MacOS/Wispr Flow`)
#         : (l().info("Running packaged Mac Helper service"),
#            `${S.ZI}/swift-helper-app-dist/Wispr Flow.app/Contents/MacOS/Wispr Flow`)
#     : E.ty.isHelperProcessRunningManually || !a.app.isPackaged
#         ? (l().info("Running Dev Windows Helper service"),
#            `${S.ZI}\\windows-helper-app\\Wispr Flow Helper\\Release\\Wispr Flow Helper.exe`)
#         : (l().info("Running packaged Windows Helper service"),
#            `${S.ZI}\\Release\\Wispr Flow Helper.exe`);
#   if(!d().existsSync(s)) return void l().error("Helper service script path not found", ...);
#
# Own module, since 1.6.937 (the same ternary is the body of an exported
# arrow function; the spawn function and the meeting recorder's native
# capture both call it):
#
#   const l = () => o.tD ? a.ty.isHelperProcessRunningManually ? (...) : (...)
#                        : a.ty.isHelperProcessRunningManually || !r.app.isPackaged ? (...) : (...);
#   ...
#   const s = (0, f.j)(); if(!d().existsSync(s)) return void l().error(...);
#
# THE PATCH (surgical, one insertion point)
# -----------------------------------------
# For the legacy shapes, prepend a Linux case to the nested ternary:
#   const s = "linux"===process.platform
#     ? (l().info("Running packaged Linux Helper service"),
#        path.join(process.resourcesPath, "Release", "wispr-flow-linux-helper"))
#     : f.tD ? <mac> : <win>;
# On mac/win the new case is false, so the patch cannot regress them.
#
# Since 1.6.937 the ternary lives in its own exported resolver
# (`const l=()=>f.tD?...`) and the caller does `const s=(0,f.j)();
# if(!fs().existsSync(s))`, so an anchor on the existsSync guard no longer
# works. The ternary head is the same in both shapes, and it is keyed on stable
# strings (the Dev-Mac log line and isHelperProcessRunningManually), not on
# minified symbols.
#
# The Linux case uses process.resourcesPath rather than the minified `_.ZI`
# resources-root symbol. On a packaged build process.resourcesPath is the
# directory that contains Release/ and app.asar.
#
# stdio / fd-3 / exec-bit notes: see PATCH NOTES at the bottom of this file.
#===============================================================================
set -euo pipefail

# shellcheck source=scripts/patches/_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
patch_begin "WISPR_LINUX_HELPER_BRANCH" "${1:-}" "extract/app/.webpack/main/index.js"

# --- Patch (the one minified symbol used is DERIVED from a developer string) --
# The logger accessor churns every release. Derive it from the packaged
# Windows log line, then require it in the resolver's Linux or Dev Mac arm.
python3 - "$BUNDLE" "$MARKER" <<'PY'
import sys, io, re
path, marker = sys.argv[1], sys.argv[2]
with io.open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
    data = f.read()

# Any JS string delimiter. A bundler swap can re-emit every "literal" as a
# `literal` (docs/learnings/patching-minified-js.md, "Quote style"), so no
# anchor below spells a quote.
Q = r'[`"\']'

# 1) Logger accessor, from the packaged-Windows-helper log line (stable string).
lg = set(re.findall(
    r'([\w$]+)\(\)\.info\(' + Q + r'Running packaged Windows Helper service' + Q,
    data))
if len(lg) != 1:
    sys.exit(f"ERROR: could not uniquely derive logger symbol (candidates: {sorted(lg)}).")
LOG = lg.pop()

# 2) Legacy anchor: the resolver's isMac ternary, keyed on the Dev-Mac log
#    line (stable string) and the isHelperProcessRunningManually property.
#    We PREPEND a Linux case to the ternary rather than inserting a statement
#    after it, so the anchor holds for both shapes Wispr has shipped:
#      <=1.6.897  const s=isMac?...:...;if(!fs().existsSync(s))...   (inline)
#      >=1.6.937  const l=()=>isMac?...:...   (own module; caller does
#                 `const s=(0,f.j)();if(!fs().existsSync(s))`)
#    No variable is reassigned, so no const->let flip is needed either.
head = re.compile(
    r'(?<![\w$])(?=[\w$]+\.[\w$]+\?[\w$]+\.[\w$]+\.isHelperProcessRunningManually\?\('
    + re.escape(LOG) + r'\(\)\.info\(' + Q + r'Running Dev Mac Helper service' + Q + r'\))'
)
# 3) Native Linux branch (1.6.1865). Match the complete ternary arm,
# including its zero-argument resolver call and the following Windows guard.
# A new vendor call shape must fail closed, even if its log line survives.
native = re.compile(
    r'(?<=return )[\w$]+\.[\w$]+\?\(' + re.escape(LOG)
    + r'\(\)\.info\(' + Q + r'Running Linux Helper service' + Q
    + r'\),\(0,[\w$]+\.[\w$]+\)\(\)\):'
    + r'(?=[\w$]+\.[\w$]+\.isHelperProcessRunningManually\|\|!'
    + r'[\w$]+\.app\.isPackaged\?)'
)
sites = list(native.finditer(data)) + list(head.finditer(data))
if len(sites) != 1:
    sys.exit(f"ERROR: expected exactly 1 helper-resolver ternary head, found {len(sites)}.")

site = sites[0]
linux_case = (
    '"linux"===process.platform/*' + marker + '*/?(' + LOG +
    '().info("Running packaged Linux Helper service"),'
    'require("path").join(process.resourcesPath,"Release","wispr-flow-linux-helper")):'
)
data = data[:site.start()] + linux_case + data[site.end():]

with io.open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
    f.write(data)
print(f"Patched: derived logger={LOG!r}; Linux resolver uses the staged helper.")
PY

# --- Verify the result --------------------------------------------------------
patch_verify_marker

# Syntax-check: the override inserts a real JS statement; catch a replacement
# that serializes but doesn't parse before it ever reaches asar.
patch_finish "Linux helper-path branch inserted into $BUNDLE"
echo
echo "Patched resolver now does (conceptually):"
echo "  s = linux ? path.join(process.resourcesPath, 'Release', 'wispr-flow-linux-helper')"
echo "      : isMac ? <mac> : <win>;"
echo "  if (!fs.existsSync(s)) { ...feature dead... }"
echo
echo "Stage the helper at: <resourcesPath>/Release/wispr-flow-linux-helper (exec bit set)."

#===============================================================================
# PATCH NOTES (verified against extract/app/.webpack/main/index.js)
#===============================================================================
#
# 1. STDIO / fd-3 -- ALREADY CORRECT, NO PATCH NEEDED.
#    The helper spawn site (byte ~3666403) is platform-agnostic:
#      spawn(s, { stdio:["pipe","pipe","pipe","pipe"],
#                 env:{ sentryDSN, environment, segmentWriteKey,
#                       postHogProjectKey, sentryLocalDebug } })
#    The 4-pipe stdio (fd 3 = IPC return channel) is hard-coded for ALL
#    platforms, so our Linux helper gets fd 3 automatically. Good.
#
# 2. EXECUTABLE BIT -- NOT SET BY THE APP. MUST be set at build/stage time.
#    The spawn site does NOT chmod the helper. It only checks X_OK in the
#    *catch* block (i.e. after spawn already failed) for diagnostics:
#      catch(e){ try{ await fs.promises.access(s, fs.constants.X_OK); ... } }
#    So if the staged Linux helper is not already +x, spawn() throws ENOEXEC/
#    EACCES and the feature is dead. => build-linux.sh MUST chmod +x the
#    staged helper (and packaging must preserve the mode). This is handled in
#    build-linux.sh (stage_linux_helper) and verified there.
#
# 3. ENV -- old releases pass only sentry/segment/posthog keys. As of
#    1.6.1865 there is also a Linux allowlist. The Rust helper ignores the
#    telemetry keys, BUT the missing session vars (WAYLAND_DISPLAY/DISPLAY/
#    XDG_RUNTIME_DIR/DBUS_SESSION_BUS_ADDRESS) make its backend detection fall
#    to the no-op `stub` injector -> text injection is silently dead. This is
#    NOT harmless; helper-env.sh prepends `...process.env,` to fix it.
#
# 4. PATH ROOT -- the Linux case uses process.resourcesPath (robust) instead
#    of the minified resources-root symbol. On a packaged build both resolve to
#    the dir that contains Release/ and app.asar, and process.resourcesPath is
#    safer across forge layouts.
#===============================================================================
