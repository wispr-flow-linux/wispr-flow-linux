#!/usr/bin/env bats

# Model the two shared shortcut maps and the new Linux portal map.
setup() {
	PATCH_DIR="$BATS_TEST_DIRNAME/../scripts/patches"
	FIX="$BATS_TEST_TMPDIR/bundle.js"
	cat > "$FIX" <<'JS'
const bridge=window.electron;
const win=bridge?.platform?.isWindows??!1,linux=bridge?.platform?.isLinux??!1;
const platform={w:win,l:linux},portal={validate:()=>({valid:false})};
const base=(e,t)=>{return e.length<=3?{valid:true}:{valid:false,errorCode:"no_modifier"}},check=(e,t)=>platform.l?(0,portal.validate)(e,t,base):base(e,t);
const k={ctrl:162,win:91,space:32,shift:160,fn:63},bind=e=>e.join("+");
const a={Ptt:"ptt",Popo:"popo",Lens:"lens"};
const w=bind([k.ctrl,k.win]),wl="wLens",wm={[w]:a.Ptt,[bind([k.ctrl,k.win,k.space])]:a.Popo,[wl]:a.Lens,};
const m=bind([k.fn]),ml="mLens",mm={[m]:a.Ptt,[bind([k.fn,k.space])]:a.Popo,[ml]:a.Lens,};
const l=bind([k.ctrl,k.space]),ll=bind([k.ctrl,k.win,k.space]),$lm={[l]:a.Ptt,[bind([k.ctrl,k.shift,k.space])]:a.Popo,[ll]:a.Lens,};
const defaults=platform.w?wm:platform.l?$lm:mm;
const ptt=platform.w?w:platform.l?l:m,lens=platform.w?wl:platform.l?ll:ml;
const other=platform.w?"windows":platform.l?"linux":"mac";
JS
}

apply_twice() {
	local patch="$PATCH_DIR/linux-$1.sh"
	bash "$patch" "$FIX"
	cp "$FIX" "$FIX.once"
	bash "$patch" "$FIX"
	cmp "$FIX" "$FIX.once"
}

assert_shortcuts() {
	node - "$FIX" <<'JS'
const assert=require("node:assert/strict");
const source=require("node:fs").readFileSync(process.argv[2],"utf8");
const run=new Function("window",source+"\nreturn {defaults,ptt,lens,other,check,win,linux}");
for (const os of ["linux","windows","mac"]) {
	const platform={isLinux:os==="linux",isWindows:os==="windows"};
	const result=run({electron:{platform}});
	assert.equal(result.win,platform.isWindows);
	assert.equal(result.linux,platform.isLinux);
	assert.equal(result.other,os);
	assert.equal(result.ptt,os==="mac"?"63":"162+91");
	assert.equal(result.defaults[result.ptt],"ptt");
	assert.equal(result.defaults[result.lens],"lens");
	assert.equal(result.defaults[os==="mac"?"63+32":"162+91+32"],"popo");
	assert.equal(result.check([162,91]).valid,true);
	assert.equal(result.check([20]).valid,true);
	assert.equal(result.check([162,91,32,160]).valid,false);
}
JS
}

@test "1.6.1865 main uses helper shortcuts and retains base validation" {
	apply_twice main-shortcut-defaults
	grep -qF 'WISPR_LINUX_MAIN_SHORTCUT_DEFAULTS' "$FIX"
	assert_shortcuts
}

@test "1.6.1865 hub retains Linux UI and accepts modifier-only chords" {
	apply_twice renderer-treat-as-windows
	grep -qF 'WISPR_LINUX_RENDERER_ISWIN' "$FIX"
	assert_shortcuts
}

@test "1.6.1865 smaller renderers omit the validator and wrap the map" {
	sed -i -e '/^const base=/d' -e 's/lm={/lm=(bind([k.ctrl]),{/' \
		-e '/^const l=bind/s/};$/});/' "$FIX"
	echo 'const messages={"settings_shortcut_error_no_modifier":"test"};' >> "$FIX"
	apply_twice renderer-treat-as-windows
	grep -qF '(platform.w||platform.l)/*WISPR_LINUX_RENDERER_ISWIN*/?wm:mm' "$FIX"
}

@test "1.6.1865 refuses a different portal validator" {
	sed -i 's/validate)(e,t,base)/validate)(e,t,other)/' "$FIX"
	run bash "$PATCH_DIR/linux-main-shortcut-defaults.sh" "$FIX"
	[[ "$status" -ne 0 ]]
	[[ "$output" == *'portal shortcut validator, found 0'* ]]
	cmp "$FIX" "$FIX.orig"
}

@test "1.6.1865 refuses an unrelated Linux map" {
	sed -i 's/k.ctrl,k.shift,k.space/k.ctrl,k.win,k.shift/' "$FIX"
	run bash "$PATCH_DIR/linux-renderer-treat-as-windows.sh" "$FIX"
	[[ "$status" -ne 0 ]]
	[[ "$output" == *'Linux chord map'* ]]
	cmp "$FIX" "$FIX.orig"
}

@test "1.6.1865 requires both platform flags from the same renderer bridge" {
	sed -i 's/linux=bridge?/linux=other?/' "$FIX"
	run bash "$PATCH_DIR/linux-renderer-treat-as-windows.sh" "$FIX"
	[[ "$status" -ne 0 ]]
	[[ "$output" == *'inconsistent renderer platform bridges'* ]]
	cmp "$FIX" "$FIX.orig"
}

@test "1.6.1865 uses native styling for shared Linux window controls" {
	cat > "$FIX" <<'JS'
const css=".win32 ._button,.linux ._button{border-radius:0;width:46px}";
document.documentElement.classList.add(window.electron.platform.os);
JS
	apply_twice renderer-chrome
	grep -qF 'classList.add(/*WISPR_LINUX_WIN32_CHROME*/window.electron.platform.os)' "$FIX"
}
