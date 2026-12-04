#!/usr/bin/env bats
#
# updater.bats
# Tests for scripts/updater/wispr-flow-update (the packaged auto-updater):
#   * version ordering across fork / upstream / Wispr bumps
#   * release-asset selection per package format + architecture
#   * release.txt + SHA256SUMS parsing, with fetch stubbed to local fixtures
#   * download verification refuses a checksum mismatch
#   * the systemd units are well-formed

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
UPDATER="$SCRIPT_DIR/../scripts/updater/wispr-flow-update"
UNIT_DIR="$SCRIPT_DIR/../scripts/updater"

setup() {
	WISPR_UPDATE_SOURCED=1
	# shellcheck source=scripts/updater/wispr-flow-update
	source "$UPDATER"
	fixtures="$BATS_TEST_TMPDIR/release"
	mkdir -p "$fixtures"
	# Stub the network: map release URLs onto files in $fixtures.
	fetch() {
		local out='' url
		if [[ $1 == '-o' ]]; then
			out="$2"
			shift 2
		fi
		url="$1"
		local file="$fixtures/${url##*/}"
		[[ -f $file ]] || return 22
		if [[ -n $out ]]; then
			cp "$file" "$out"
		else
			cat "$file"
		fi
	}
}

@test "version_gt: fork revision beats upstream wrapper version" {
	version_gt '1.6.1337-1.0.5.1' '1.6.1337-1.0.5'
	! version_gt '1.6.1337-1.0.5' '1.6.1337-1.0.5.1'
}

@test "version_gt: a newer Wispr version wins over the wrapper version" {
	version_gt '1.6.1710-1.0.5.1' '1.6.1337-1.0.6'
}

@test "version_gt: equal versions are not newer" {
	! version_gt '1.6.1337-1.0.5.1' '1.6.1337-1.0.5.1'
}

@test "version_gt: numeric, not lexical, ordering" {
	version_gt '1.6.1337-1.0.10' '1.6.1337-1.0.9'
}

@test "asset_glob picks the package for each format on x86_64" {
	uname() { echo x86_64; }
	[[ $(asset_glob deb) == 'wispr-flow_*_amd64.deb' ]]
	[[ $(asset_glob pacman) == 'wispr-flow-*-x86_64.pkg.tar.zst' ]]
	[[ $(asset_glob rpm) == 'wispr-flow-*.x86_64.rpm' ]]
}

@test "asset_glob has no pacman package for aarch64" {
	uname() { echo aarch64; }
	[[ $(asset_glob deb) == 'wispr-flow_*_arm64.deb' ]]
	run asset_glob pacman
	[ "$status" -ne 0 ]
}

@test "release_url encodes the '+' in the tag" {
	UPDATE_REPO='o/r'
	[[ $(release_url 'v1.0.5.1+wispr1.6.1337' SHA256SUMS) \
		== 'https://github.com/o/r/releases/download/v1.0.5.1%2Bwispr1.6.1337/SHA256SUMS' ]]
}

@test "resolve_latest reads tag + version from release.txt" {
	printf 'tag=v1.0.5.1+wispr1.6.1337\nversion=1.6.1337-1.0.5.1\n' \
		> "$fixtures/release.txt"
	: > "$fixtures/SHA256SUMS"
	resolve_latest
	[[ $latest_tag == 'v1.0.5.1+wispr1.6.1337' ]]
	[[ $latest_version == '1.6.1337-1.0.5.1' ]]
	[[ -f $sums_file ]]
}

@test "resolve_latest rejects a release.txt without a tag" {
	printf 'version=1.6.1337-1.0.5.1\n' > "$fixtures/release.txt"
	run resolve_latest
	[ "$status" -ne 0 ]
}

@test "resolve_latest rejects a version with shell metacharacters" {
	printf 'tag=v1.0.5.1+wispr1.6.1337\nversion=1.6;rm -rf /\n' \
		> "$fixtures/release.txt"
	run resolve_latest
	[ "$status" -ne 0 ]
}

_release_with_asset() {
	local asset="$1" content="$2" sum="${3:-}"
	printf 'tag=v1.0.5.1+wispr1.6.1337\nversion=1.6.1337-1.0.5.1\n' \
		> "$fixtures/release.txt"
	printf '%s' "$content" > "$fixtures/$asset"
	[[ -n $sum ]] || sum=$(sha256sum "$fixtures/$asset" | awk '{print $1}')
	{
		echo "0000000000000000000000000000000000000000000000000000000000000000  release.txt"
		echo "$sum  $asset"
	} > "$fixtures/SHA256SUMS"
}

@test "download_package fetches and verifies the matching asset" {
	uname() { echo x86_64; }
	CACHE_DIR="$BATS_TEST_TMPDIR/cache"
	_release_with_asset 'wispr-flow-1.6.1337_1.0.5.1-1-x86_64.pkg.tar.zst' 'pkg'
	resolve_latest
	path=$(download_package pacman)
	[[ $path == "$CACHE_DIR/wispr-flow-1.6.1337_1.0.5.1-1-x86_64.pkg.tar.zst" ]]
	[[ $(cat "$path") == 'pkg' ]]
}

@test "download_package refuses a checksum mismatch" {
	uname() { echo x86_64; }
	CACHE_DIR="$BATS_TEST_TMPDIR/cache"
	_release_with_asset 'wispr-flow_1.6.1337-1.0.5.1_amd64.deb' 'deb' \
		'1111111111111111111111111111111111111111111111111111111111111111'
	resolve_latest
	run download_package deb
	[ "$status" -ne 0 ]
	[[ $output == *'checksum mismatch'* ]]
	[[ ! -e "$CACHE_DIR/wispr-flow_1.6.1337-1.0.5.1_amd64.deb" ]]
}

@test "download_package fails when the release has no asset for the format" {
	uname() { echo x86_64; }
	CACHE_DIR="$BATS_TEST_TMPDIR/cache"
	_release_with_asset 'wispr-flow_1.6.1337-1.0.5.1_amd64.deb' 'deb'
	resolve_latest
	run download_package pacman
	[ "$status" -ne 0 ]
}

@test "gvariant_str escapes quotes and backslashes" {
	[[ $(gvariant_str 'a "b" \c') == '"a \"b\" \\c"' ]]
}

@test "the timer and service units are well-formed" {
	grep -qx 'ExecStart=/usr/bin/wispr-flow-update auto' \
		"$UNIT_DIR/wispr-flow-update.service"
	grep -qx 'Type=oneshot' "$UNIT_DIR/wispr-flow-update.service"
	grep -qx 'WantedBy=timers.target' "$UNIT_DIR/wispr-flow-update.timer"
	grep -qx 'Persistent=true' "$UNIT_DIR/wispr-flow-update.timer"
	if command -v systemd-analyze >/dev/null 2>&1; then
		run systemd-analyze verify \
			"$UNIT_DIR/wispr-flow-update.service" \
			"$UNIT_DIR/wispr-flow-update.timer"
		[[ $output != *'Unknown key'* && $output != *'Invalid'* ]]
	fi
}
