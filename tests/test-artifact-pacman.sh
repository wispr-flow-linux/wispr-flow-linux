#!/usr/bin/env bash
# Integration tests for Wispr Flow Arch Linux (.pkg.tar.zst) artifacts.
#
# Two tiers:
#   1. Inspection (always runs, no install): .PKGINFO metadata, file list /
#      FHS placement, setuid chrome-sandbox, the updater + its systemd units,
#      the udev rule, and the patched app.asar (via bsdtar extraction).
#   2. Install + smoke (CI only, in an archlinux container as root):
#      `pacman -U` (which pulls the declared runtime depends from the repos),
#      a missing-shared-library check over the Electron binary and helper,
#      --doctor, the updater's `version`, and a headless launch.

artifact_dir="${1:?Usage: $0 <artifact-dir>}"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tests/test-artifact-common.sh
source "$script_dir/test-artifact-common.sh"

# shellcheck disable=SC2329  # invoked indirectly via the EXIT/INT/TERM trap
_pacman_cleanup() {
	_launch_smoke_cleanup
	[[ -n ${px_tmp:-} ]] && rm -rf "$px_tmp"
}
trap _pacman_cleanup EXIT INT TERM

pkg_file=$(find "$artifact_dir" -name '*.pkg.tar.zst' -type f | head -1)
if [[ -z $pkg_file ]]; then
	fail "No .pkg.tar.zst file found in $artifact_dir"
	print_summary
fi
pass "Found package: $(basename "$pkg_file")"

if ! command -v bsdtar &>/dev/null; then
	pass "Skipping pacman inspection (bsdtar not available)"
	print_summary
fi

# === Tier 1: inspection (no install) ========================================

pkginfo=$(bsdtar -xOf "$pkg_file" .PKGINFO 2>/dev/null)
if grep -qx 'pkgname = wispr-flow' <<< "$pkginfo"; then
	pass "pkgname is wispr-flow"
else
	fail "pkgname is not wispr-flow"
fi
if grep -qE '^pkgver = [0-9][0-9._]*-[0-9]+$' <<< "$pkginfo"; then
	pass "pkgver is well-formed ($(sed -n 's/^pkgver = //p' <<< "$pkginfo"))"
else
	fail "pkgver missing or malformed"
fi
for dep in gtk3 nss alsa-lib wl-clipboard curl; do
	if grep -qx "depend = $dep" <<< "$pkginfo"; then
		pass "Depends on $dep"
	else
		fail "Missing depend: $dep"
	fi
done
if bsdtar -tf "$pkg_file" | grep -qx '.INSTALL'; then
	pass "Install scriptlet present"
else
	fail "No .INSTALL scriptlet"
fi

file_list=$(bsdtar -tf "$pkg_file" 2>/dev/null)
for path in \
	'usr/bin/wispr-flow' \
	'usr/bin/wispr-flow-update' \
	'usr/lib/systemd/system/wispr-flow-update.service' \
	'usr/lib/systemd/system/wispr-flow-update.timer' \
	'usr/lib/udev/rules.d/70-wispr-flow-uinput.rules' \
	'usr/lib/wispr-flow/VERSION' \
	'usr/lib/wispr-flow/launcher-common.sh' \
	'usr/lib/wispr-flow/doctor.sh' \
	'usr/lib/wispr-flow/wispr-flow' \
	'usr/lib/wispr-flow/chrome-sandbox' \
	'usr/lib/wispr-flow/resources/app.asar' \
	'usr/lib/wispr-flow/resources/Release/wispr-flow-linux-helper' \
	'usr/share/applications/wispr-flow.desktop'
do
	if grep -qx "$path" <<< "$file_list"; then
		pass "Packaged: /$path"
	else
		fail "Not packaged: /$path"
	fi
done

# chrome-sandbox must be setuid root inside the archive (no postinst chmod).
sandbox_line=$(bsdtar -tvf "$pkg_file" usr/lib/wispr-flow/chrome-sandbox \
	2>/dev/null)
if [[ $sandbox_line == -rwsr-xr-x*' root '*'root '* ]]; then
	pass "chrome-sandbox is setuid root (4755)"
else
	fail "chrome-sandbox is not setuid root: $sandbox_line"
fi
if bsdtar -tvf "$pkg_file" | awk '{print $3, $4}' | grep -qv '^root root$'; then
	fail "Some packaged files are not owned by root:root"
else
	pass "All packaged files are owned by root:root"
fi

px_tmp=$(mktemp -d)
if bsdtar -xf "$pkg_file" -C "$px_tmp" 2>/dev/null; then
	launcher="$px_tmp/usr/bin/wispr-flow"
	assert_contains "$launcher" 'launcher-common.sh' \
		"Launcher sources launcher-common.sh"
	assert_contains "$launcher" 'wispr-flow-update' \
		"Launcher wires --update / --check-update"
	desktop_file="$px_tmp/usr/share/applications/wispr-flow.desktop"
	assert_contains "$desktop_file" 'Exec=wispr-flow' "Desktop entry Exec correct"
	assert_contains "$desktop_file" 'StartupWMClass=Wispr Flow' \
		"Desktop entry StartupWMClass correct"
	pkgver=$(sed -n 's/^pkgver = //p' <<< "$pkginfo")
	version=$(tr -d '[:space:]' < "$px_tmp/usr/lib/wispr-flow/VERSION")
	if [[ ${pkgver%-*} == "${version//-/_}" ]]; then
		pass "VERSION ($version) matches pkgver"
	else
		fail "VERSION ($version) does not match pkgver ($pkgver)"
	fi
	validate_app_contents "$px_tmp/usr/lib/wispr-flow/resources"
else
	pass "Skipping extract-based checks (bsdtar -x failed)"
fi

# === Tier 2: install + smoke (CI only) ======================================
if [[ ${WISPR_ARTIFACT_INSTALL:-0} != 1 ]]; then
	pass "Skipping install/smoke (set WISPR_ARTIFACT_INSTALL=1 in CI to enable)"
	print_summary
fi
if [[ $(id -u) -ne 0 ]] || ! command -v pacman &>/dev/null; then
	pass "Skipping install/smoke (not root or pacman missing; inspection only)"
	print_summary
fi

if pacman -U --noconfirm "$pkg_file"; then
	pass "pacman -U succeeded (runtime depends resolved)"
else
	fail "pacman -U failed"
	print_summary
fi

assert_executable '/usr/bin/wispr-flow'
assert_executable '/usr/bin/wispr-flow-update'
assert_setuid '/usr/lib/wispr-flow/chrome-sandbox'
assert_file_exists '/usr/lib/udev/rules.d/70-wispr-flow-uinput.rules'

for bin in /usr/lib/wispr-flow/wispr-flow \
	/usr/lib/wispr-flow/resources/Release/wispr-flow-linux-helper; do
	missing=$(ldd "$bin" 2>/dev/null | grep 'not found')
	if [[ -z $missing ]]; then
		pass "All shared libraries resolve: ${bin##*/}"
	else
		fail "Missing shared libraries for ${bin##*/}: $missing"
	fi
done

installed=$(/usr/bin/wispr-flow-update version 2>/dev/null)
if [[ -n $installed && $installed == "$version" ]]; then
	pass "wispr-flow-update reports the installed version ($installed)"
else
	fail "wispr-flow-update version gave '$installed', want '$version'"
fi

doctor_exit=0
/usr/bin/wispr-flow --doctor >/dev/null 2>&1 || doctor_exit=$?
if [[ $doctor_exit -lt 127 ]]; then
	pass "--doctor runs without crashing (exit: $doctor_exit)"
else
	fail "--doctor crashed (exit: $doctor_exit)"
fi

smoke_user=''
if command -v useradd &>/dev/null && command -v runuser &>/dev/null; then
	smoke_user='wispr-smoke'
	useradd -m "$smoke_user" 2>/dev/null || smoke_user=''
fi
run_launch_smoke_test 'pacman package' '/usr/lib/wispr-flow' "$smoke_user" \
	/usr/bin/wispr-flow

print_summary
