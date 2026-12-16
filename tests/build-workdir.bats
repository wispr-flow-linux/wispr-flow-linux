#!/usr/bin/env bats
#
# build-workdir.bats
# What survives between builds under build-linux/. Step 2 of
# scripts/build-linux.sh keeps downloads/ and clears every other output, and
# build.sh's sync_stage_to_dist mirrors the staged tree into the Electron
# dist exactly. Both scripts guard their main behind BASH_SOURCE, so they are
# sourced here and their functions run on temp trees.
#

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

setup() {
	unset WISPR_LINUX_UTILITY_BIN
	TEST_TMP=$(mktemp -d)
	export TEST_TMP
}

teardown() {
	rm -rf "$TEST_TMP"
}

# Lay down a build-linux/ tree the way a previous build leaves it.
_previous_workdir() {
	local w="$1"
	mkdir -p "$w/downloads/electron-dist" "$w/stage/Release" \
		"$w/app.asar.contents/.webpack/main" "$w/deb/pkgroot" "$w/appimage"
	printf 'exe' > "$w/downloads/wispr-flow-setup-0.0.0.exe"
	printf 'zip' > "$w/downloads/electron-v0.0.0-linux-x64.zip"
	printf 'bin' > "$w/downloads/electron-dist/wispr-flow"
	printf 'old' > "$w/stage/app.asar"
	printf 'old' > "$w/app.asar.contents/.webpack/main/index.js"
	printf 'old' > "$w/deb/old.deb"
	printf 'old' > "$w/appimage/old.AppImage"
}

# Source build-linux.sh (its main is guarded) and point it at temp trees.
# RESOURCES_SRC carries one file and no app.asar, so step 2 copies it and
# takes its no-asar branch: nothing here needs npx or the network.
_source_build_linux() {
	# shellcheck source=scripts/build-linux.sh
	source "$ROOT/scripts/build-linux.sh"
	WORK_DIR="$TEST_TMP/build-linux"
	STAGE="$WORK_DIR/stage"
	RESOURCES_SRC="$TEST_TMP/resources"
	mkdir -p "$RESOURCES_SRC/assets"
	printf 'new' > "$RESOURCES_SRC/assets/logo.png"
}

# Source build.sh (its main is guarded) with the one global the sync reads.
_source_build_sh() {
	# shellcheck source=build.sh
	source "$ROOT/build.sh"
	work_dir="$TEST_TMP/build-linux"
}

# A stage and a dist resources dir holding one file from each of: the new
# stage, Electron itself, and a previous stage.
_stage_and_dist() {
	local stage="$TEST_TMP/build-linux/stage"
	local res="$TEST_TMP/build-linux/downloads/electron-dist/resources"
	mkdir -p "$stage/Release" "$res/gone" "$res/Release"
	printf 'asar' > "$stage/app.asar"
	printf 'helper' > "$stage/Release/wispr-flow-linux-helper"
	printf 'electron' > "$res/default_app.asar"
	printf 'stale' > "$res/gone/old.txt"
	printf 'stale' > "$res/app.asar.stale"
	printf 'old' > "$res/Release/wispr-flow-linux-helper"
}

_assert_exact_mirror() {
	local res="$TEST_TMP/build-linux/downloads/electron-dist/resources"
	[[ $(< "$res/app.asar") == 'asar' ]]
	[[ $(< "$res/Release/wispr-flow-linux-helper") == 'helper' ]]
	[[ -x $res/Release/wispr-flow-linux-helper ]]
	[[ $(< "$res/default_app.asar") == 'electron' ]]
	[[ ! -e $res/gone ]]
	[[ ! -e $res/app.asar.stale ]]
}

# =============================================================================
# step2_stage_resources
# =============================================================================

@test "step 2: supplies the Linux tray icon from the bundled logo" {
	_source_build_linux
	mkdir -p "$RESOURCES_SRC/assets/logos"
	printf 'logo' > "$RESOURCES_SRC/assets/logos/wispr-logo.png"
	step2_stage_resources
	cmp "$RESOURCES_SRC/assets/logos/wispr-logo.png" "$STAGE/wispr.png"
	printf 'native' > "$RESOURCES_SRC/wispr.png"
	step2_stage_resources
	cmp "$RESOURCES_SRC/wispr.png" "$STAGE/wispr.png"
}

@test "step 2: stages the optional window utility separately from the IPC service" {
	_source_build_linux
	WISPR_LINUX_UTILITY_BIN="$TEST_TMP/window helper"
	printf '#!/bin/sh\nexit 0\n' > "$WISPR_LINUX_UTILITY_BIN"
	chmod +x "$WISPR_LINUX_UTILITY_BIN"
	step2_stage_resources
	local utility="$STAGE/rust-native-helper/wispr-flow-helper"
	[[ -x $utility ]]
	cmp "$WISPR_LINUX_UTILITY_BIN" "$utility"
	[[ ! -e "$STAGE/Release/wispr-flow-linux-helper" ]]
	unset WISPR_LINUX_UTILITY_BIN
	step2_stage_resources
	[[ ! -e $utility ]]
}

@test "step 2: rejects a missing window utility override" {
	_source_build_linux
	WISPR_LINUX_UTILITY_BIN="$TEST_TMP/missing"
	run step2_stage_resources
	[[ $status -ne 0 && $output == *'WISPR_LINUX_UTILITY_BIN'* ]]
}

@test "step 2: keeps downloads/ and clears every other build output" {
	_source_build_linux
	_previous_workdir "$WORK_DIR"

	step2_stage_resources >/dev/null 2>&1

	[[ $(< "$WORK_DIR/downloads/wispr-flow-setup-0.0.0.exe") == 'exe' ]]
	[[ -f $WORK_DIR/downloads/electron-v0.0.0-linux-x64.zip ]]
	[[ -f $WORK_DIR/downloads/electron-dist/wispr-flow ]]
	[[ ! -e $WORK_DIR/stage/app.asar ]]
	[[ ! -e $WORK_DIR/app.asar.contents ]]
	[[ ! -e $WORK_DIR/deb ]]
	[[ ! -e $WORK_DIR/appimage ]]
	[[ $(< "$STAGE/assets/logo.png") == 'new' ]]
}

@test "step 2: only the top-level downloads/ is spared, not a nested one" {
	# Near miss: a downloads/ inside another output must still be cleared.
	_source_build_linux
	_previous_workdir "$WORK_DIR"
	mkdir -p "$WORK_DIR/deb/downloads"
	printf 'x' > "$WORK_DIR/deb/downloads/keep-me-not"

	step2_stage_resources >/dev/null 2>&1

	[[ ! -e $WORK_DIR/deb ]]
	[[ -f $WORK_DIR/downloads/wispr-flow-setup-0.0.0.exe ]]
}

@test "step 2: a missing work dir is created, not an error" {
	_source_build_linux

	run step2_stage_resources
	[[ $status -eq 0 ]]
	[[ -f $STAGE/assets/logo.png ]]
}

# =============================================================================
# sync_stage_to_dist
# =============================================================================

@test "sync_stage_to_dist: mirrors the stage exactly and keeps default_app.asar" {
	_source_build_sh
	_stage_and_dist
	command -v rsync >/dev/null

	sync_stage_to_dist >/dev/null 2>&1

	_assert_exact_mirror
}

@test "sync_stage_to_dist: the cp fallback mirrors the same way" {
	_source_build_sh
	_stage_and_dist
	# Hide rsync: a PATH holding only the tools the fallback needs, set in
	# a subshell so bats' own teardown keeps its PATH (the temp bin dir is
	# gone by then, and a leaked PATH broke `rm` for bats itself in CI).
	local tool
	mkdir -p "$TEST_TMP/bin"
	for tool in cp find mkdir chmod rm; do
		ln -s "$(command -v "$tool")" "$TEST_TMP/bin/$tool"
	done
	(
		PATH="$TEST_TMP/bin"
		command -v rsync >/dev/null 2>&1 && exit 99
		sync_stage_to_dist >/dev/null 2>&1
	)
	[[ $? -eq 0 ]]

	_assert_exact_mirror
}

@test "sync_stage_to_dist: refuses a stage without app.asar" {
	_source_build_sh
	mkdir -p "$work_dir/stage"
	run sync_stage_to_dist
	[[ $status -ne 0 ]]
	[[ $output == *'staged app.asar missing'* ]]
}

# -----------------------------------------------------------------------------
# step 3: a patch that misses its anchor fails the step (issue #104)
# -----------------------------------------------------------------------------

# A work dir whose unpacked main bundle is junk: every upstream literal the
# patches depend on is absent, so the tripwire pass that opens step 3 fails
# on the real check-upstream-tripwires.sh, and no patch runs.
_junk_main_bundle() {
	mkdir -p "$WORK_DIR/app.asar.contents/.webpack/main"
	printf 'var x=1;\n' > "$WORK_DIR/app.asar.contents/.webpack/main/index.js"
}

@test "step 3: a bundle upstream changed fails at the tripwire pass, before any patch" {
	_source_build_linux
	_junk_main_bundle
	run step3_patch_bundle
	[[ "$status" -ne 0 ]]
	[[ "$output" == *'CHANGED  helper-resolver: the Dev-Mac helper log line: expected 1, found 0'* ]]
	[[ "$output" == *'ERROR:'*'Upstream tripwires changed'* ]]
	[[ "$output" != *'Running patch-helper-resolver.sh'* ]]
}

@test "step 3: an already-marked tree skips the tripwires; a patch that misses its anchor fails the step, naming it" {
	# The helper marker says the tree was patched (and its tripwires checked)
	# on an earlier pass. helper-resolver then reports itself already
	# applied and mac-gates fails on its real exactly-one assertion: the
	# FAIL branch through the real tool, not a stub.
	_source_build_linux
	mkdir -p "$WORK_DIR/app.asar.contents/.webpack/main"
	printf 'var x=1;/*WISPR_LINUX_HELPER_BRANCH*/\n' \
		> "$WORK_DIR/app.asar.contents/.webpack/main/index.js"
	run step3_patch_bundle
	[[ "$status" -ne 0 ]]
	[[ "$output" == *'tree already patched, checked on the first pass'* ]]
	[[ "$output" == *'Already patched (WISPR_LINUX_HELPER_BRANCH present'* ]]
	[[ "$output" == *'expected exactly 1 Applications-folder guard anchor, found 0'* ]]
	[[ "$output" == *'ERROR:'*'patch-mac-gates.sh'* ]]
	# the step stops at the first failure; the next patch never runs
	[[ "$output" != *'Running patch-helper-env.sh'* ]]
}

@test "step 3: no main bundle to patch is an error, not a skip" {
	_source_build_linux
	WEBPACK_MAIN="$TEST_TMP/nowhere/index.js"
	run step3_patch_bundle
	[[ "$status" -ne 0 ]]
	[[ "$output" == *'ERROR:'*'No main bundle available to patch'* ]]
}
