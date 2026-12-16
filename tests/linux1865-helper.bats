#!/usr/bin/env bats

# 1.6.1865 splits the Linux IPC daemon from one-shot native utility calls.
# Model both call sites and the Linux-specific tail of the env factory.
setup() {
	PATCH_DIR="$BATS_TEST_DIRNAME/../scripts/patches"
	FIX="$BATS_TEST_TMPDIR/bundle.js"
	cat > "$FIX" <<'JS'
const a={tD:process.platform==="darwin",ig:process.platform==="linux"};
const l={ty:{isHelperProcessRunningManually:false}},r={app:{isPackaged:true}};
const $s=()=>({info(){}}),c={y:()=>"/vendor"};
const d=()=>{if(a.tD){return"/mac"}return a.ig?($s().info("Running Linux Helper service"),(0,c.y)()):l.ty.isHelperProcessRunningManually||!r.app.isPackaged?"/dev":($s().info("Running packaged Windows Helper service"),"/windows")};
const tool=()=>(0,c.y)();
const z=()=>({WISPR_HELPER_STATE_DIR:"/user-data"});
const $=(e=r.app.isPackaged)=>({sentryDSN:"app",developmentFileLogging:e?"false":"true",...a.ig?z():{}});
const o={spawn:(path,opts)=>({path,...opts})};
const start=()=>(0,o.spawn)(d(),{stdio:["pipe","pipe","pipe","pipe"],env:$()});
JS
}

@test "1.6.1865: only the IPC daemon uses the staged helper and session env" {
	bash "$PATCH_DIR/helper-resolver.sh" "$FIX"
	bash "$PATCH_DIR/helper-env.sh" "$FIX"
	grep -qF 'WISPR_LINUX_HELPER_BRANCH' "$FIX"
	grep -qF 'WISPR_LINUX_HELPER_ENV' "$FIX"
	grep -qF 'Running packaged Linux Helper service' "$FIX"
	cp "$FIX" "$FIX.once"
	bash "$PATCH_DIR/helper-resolver.sh" "$FIX"
	bash "$PATCH_DIR/helper-env.sh" "$FIX"
	cmp "$FIX" "$FIX.once"

	if command -v node >/dev/null; then
		cat >> "$FIX" <<'JS'
const assert=require("assert").strict;
const expected={linux:"/res/Release/wispr-flow-linux-helper",darwin:"/mac",win32:"/windows"};
const child=start();
assert.equal(child.path,expected[process.platform]);
assert.equal(tool(),"/vendor");
assert.deepEqual(child.stdio,["pipe","pipe","pipe","pipe"]);
assert.equal(child.env.sentryDSN,"app");
assert.equal(child.env.WAYLAND_DISPLAY,"wayland-test");
assert.equal(child.env.XDG_RUNTIME_DIR,"/run/session");
if(a.ig)assert.equal(child.env.WISPR_HELPER_STATE_DIR,"/user-data");
JS
		local platform
		for platform in linux win32 darwin; do
			node -e '
				Object.defineProperty(process,"platform",{value:process.argv[1]});
				process.resourcesPath="/res";
				process.env.WAYLAND_DISPLAY="wayland-test";
				process.env.XDG_RUNTIME_DIR="/run/session";
				process.env.sentryDSN="parent";
				process.env.WISPR_HELPER_STATE_DIR="/parent";
				require(process.argv[2]);' "$platform" "$FIX"
		done
	fi
}

@test "1.6.1865: reject a different native helper call signature" {
	sed -i 's/(0,c\.y)()):/(0,c.y)(1)):/' "$FIX"
	grep -qF '(0,c.y)(1)):' "$FIX"
	run bash "$PATCH_DIR/helper-resolver.sh" "$FIX"
	[[ "$status" -ne 0 ]]
	[[ "$output" == *'expected exactly 1 helper-resolver ternary head, found 0'* ]]
	cmp "$FIX" "$FIX.orig"
}

@test "1.6.1865: reject duplicate native helper arms" {
	sed -n '/^const d=/s/^const d=/const other=/p' "$FIX" > "$FIX.extra"
	cat "$FIX.extra" >> "$FIX"
	run bash "$PATCH_DIR/helper-resolver.sh" "$FIX"
	[[ "$status" -ne 0 ]]
	[[ "$output" == *'expected exactly 1 helper-resolver ternary head, found 2'* ]]
	cmp "$FIX" "$FIX.orig"
}
