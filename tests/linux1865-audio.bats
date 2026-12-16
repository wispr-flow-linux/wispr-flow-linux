#!/usr/bin/env bats

@test "1.6.1865 leaves native Linux capture intact and serves display audio" {
	command -v node >/dev/null || skip 'node not installed'
	local patches="$BATS_TEST_DIRNAME/../scripts/patches"
	local main="$BATS_TEST_TMPDIR/main.js" hub="$BATS_TEST_TMPDIR/hub.js"

	# Native Notetaker and renderer display requests use separate paths.
	cat > "$main" <<'JS'
function start(id){if(os.win)windows.start(id);else if(os.linux)native.start(id);else hub.start(id)}
function stop(id){return os.win?windows.stop(id):os.linux?native.stop(id):hub.stop(id)}
function install(){if("linux"===process.platform)return s().info("[MeetingDisplayMedia] Skipping handler install on Linux (system audio is captured natively)"),void(O=!0);session.setDisplayMediaRequestHandler((e,$t)=>{if("win32"===process.platform)return void $t({audio:"loopback"});$t({})})}
JS
	cat > "$hub" <<'JS'
function display(){return navigator.mediaDevices.getDisplayMedia({audio:!0,video:!1})}
JS
	bash "$patches/linux-meeting-loopback.sh" "$main"
	bash "$patches/linux-renderer-raw-loopback.sh" "$hub"

	node - "$main" "$hub" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const code = process.argv.slice(2).map(p => fs.readFileSync(p, "utf8")).join("\n");
for (const platform of ["linux", "win32", "darwin"]) {
    const linux = platform === "linux", win = platform === "win32";
    const calls = [];
    let handler;
    const context = {
        os: {linux, win}, process: {platform},
        window: {electron: {platform: {os: platform}}},
        native: {start: id => calls.push(["start", id]), stop: id => calls.push(["stop", id])},
        session: {setDisplayMediaRequestHandler: fn => {handler = fn}},
        navigator: {mediaDevices: {getDisplayMedia: request => request}}
    };
    vm.runInNewContext(code, context);
    context.install();
    const request = context.display();
    assert.equal(request.video, false);
    if (linux) {
        context.start(42);
        context.stop(42);
        assert.deepEqual(calls, [["start", 42], ["stop", 42]]);
        assert.deepEqual({...request.audio}, {
            echoCancellation: false, noiseSuppression: false, autoGainControl: false
        });
    } else assert.equal(request.audio, true);
    const answers = [];
    handler(request, answer => answers.push(answer.audio));
    assert.deepEqual(answers, [linux || win ? "loopback" : undefined]);
}
JS
}
