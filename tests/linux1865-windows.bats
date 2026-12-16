#!/usr/bin/env bats
# Synthetic fixtures for the native Linux window paths in 1.6.1865.

setup() {
	PATCH_DIR="$BATS_TEST_DIRNAME/../scripts/patches"
	FIX="$BATS_TEST_TMPDIR/main.js"
}

apply_twice() {
	local patch="$PATCH_DIR/linux-$1.sh"
	bash "$patch" "$FIX"
	cp "$FIX" "$FIX.once"
	bash "$patch" "$FIX"
	cmp "$FIX" "$FIX.once"
}

reject_unchanged() {
	cp "$FIX" "$FIX.before"
	run bash "$PATCH_DIR/linux-$1.sh" "$FIX"
	[[ $status -ne 0 ]]
	[[ $output == *"$2"* ]]
	cmp "$FIX" "$FIX.before"
}

write_recorder() {
	cat > "$FIX" <<'JS'
const $t={webPreferences:{preload:path.resolve("meeting_recorder","preload.js"),spellcheck:!0},focusable:!0};p.mac?Object.assign($t,{frame:!1,titleBarStyle:"hidden"}):Object.assign($t,{titleBarStyle:"hidden",frame:!1,autoHideMenuBar:!0});
p.mac?Object.assign(u,{titleBarStyle:"hidden"}):Object.assign(u,{titleBarStyle:"hidden",autoHideMenuBar:!0});
JS
}

@test "window-frame: verifies the recorder's non-Mac branch without changing it" {
	write_recorder
	apply_twice window-frame
	grep -qF ":/*WISPR_LINUX_FRAMELESS*/Object.assign(\$t," "$FIX"
	sed 's|/\*WISPR_LINUX_FRAMELESS\*/||' "$FIX" | cmp "$FIX.orig" -
}

@test "window-frame: rejects a recorder that re-enables native frames" {
	write_recorder
	sed -i 's/frame:!1,autoHideMenuBar/frame:!0,autoHideMenuBar/' "$FIX"
	reject_unchanged window-frame 'found 0'
}

write_hub() {
	cat > "$FIX" <<'JS'
n.d(t,{win:()=>w,$L:()=>$flag});var p=n(42);const w="win32"===process.platform,$flag="linux"===process.platform;
const hub={webPreferences:{preload:path.resolve("hub","preload.js"),devTools:!0},focusable:p.$L};
JS
}

@test "hub-focusable: keeps a verified Linux flag on the Hub" {
	write_hub
	apply_twice hub-focusable
	grep -qF "focusable:/*WISPR_LINUX_HUB_FOCUSABLE*/p.\$L}" "$FIX"
	sed 's|/\*WISPR_LINUX_HUB_FOCUSABLE\*/||' "$FIX" | cmp "$FIX.orig" -
}

@test "hub-focusable: refuses to mark a different platform's flag" {
	write_hub
	sed -i 's/focusable:p\.[$]L/focusable:p.win/' "$FIX"
	reject_unchanged hub-focusable 'could not verify'
}

write_pickers() {
	cat > "$FIX" <<'JS'
bind(c.m.ShowAutoPolishPicker,!1,e=>{log("Showing auto polish picker"),send(a.contextMenuWindow,c.m.ShowAutoPolishPicker,e)});
bind(c.m.ShowExtensionContextMenu,!1,e=>{log("Showing extension context menu"),send(a.contextMenuWindow,c.m.ShowExtensionContextMenu,e)});
bind(c.m.ShowShortcutJoinDrawer,!0,e=>{log("Showing shortcut join drawer"),send(a.contextMenuWindow,c.m.ShowShortcutJoinDrawer,{...e,open:!0})});
send(a.statusWindow,c.m.DidHide,{cursorScreenPoint:(0,N.E$)()});
send(a.statusWindow,c.m.DidHide,{cursorScreenPoint:(0,N.E$)()});
JS
}

@test "picker-anchor: converts both helper screen points only on native Wayland" {
	write_pickers
	apply_twice status-picker-anchor
	node - "$FIX" <<'JS'
const assert = require("node:assert/strict");
const body = require("node:fs").readFileSync(process.argv[2], "utf8");
const run = new Function("process", "require", "c", "bind", "a", "send", "N", body);
const processMock = {platform:"linux", env:{WAYLAND_DISPLAY:"wayland-1"}};
const a = {statusWindow:{getBounds:()=>({x:100,y:200})}};
const N = {E$:()=>({x:121,y:210})};
for (const ozone of ["wayland", "x11"]) {
	const points = [];
	const electron = {app:{commandLine:{getSwitchValue:()=>ozone}}};
	run(processMock, ()=>electron, {m:{}}, ()=>{}, a,
		(w,c,p)=>points.push(p.cursorScreenPoint), N);
	const expected = ozone === "wayland" ? {x:21,y:10} : {x:121,y:210};
	assert.deepEqual(points,[expected,expected]);
}
JS
}

@test "picker-anchor: refuses an unexpected cursor helper argument" {
	write_pickers
	sed -i '4s/)()}/)(1)}/' "$FIX"
	reject_unchanged status-picker-anchor "'E DidHide cursor point' site(s), found 1"
}

overlay_fixture() {
	cat > "$FIX" <<'JS'
function status(phase,opts) {
const win=getWin();opts.skipBubbleIPC?log().info("updateDictationStatus: skipping bubble DictationStatus IPC"):(0,w.send)(win,k.LF.DictationStatus,phase),(0,w.send)(app.hub,k.LF.DictationStatus,phase);const prev=session.active.status;
}
const show=(w=platform.win,$l=platform.linux)=>{const n=app.main.statusWindow;if(!n||n.isDestroyed())return log().error("Status window is not available or destroyed. Recreating.");n.showInactive(w,$l)};
const openStatus=()=>{const win=(app.main.statusWindow&&!app.main.statusWindow.isDestroyed()||(log().error("Tried to show/hide status window, but it was destroyed. Rebuilding."),app.main.statusWindow=create()),app.main.statusWindow);win.showInactive()};
const ready=()=>{report.sendEvent(event.AnalyticsEventKey.AppReady,{timeToOpen:Date.now()-app.main.appReadyTime}),(0,windows.open)()};
JS
}

@test "cosmic-overlay: the deferred Electron fallback retains both platform flags" {
	overlay_fixture
	apply_twice cosmic-overlay
	node - "$FIX" <<'JS'
const assert = require("node:assert/strict");
const bundle = require("node:fs").readFileSync(process.argv[2], "utf8");
const shows = [];
const win = {isDestroyed:()=>false, showInactive:(...args)=>shows.push(args)};
const electron = {app:{once(){}, commandLine:{getSwitchValue:()=>"wayland"}}};
require("node:vm").runInNewContext(bundle + `
	let fallback;
	wisprLinuxCosmicOverlay.deferShow = cb => {fallback=cb;return true};
	show(true,false);
	wisprLinuxCosmicOverlay.deferShow = () => false;
	fallback();
`, {
	process:{platform:"linux", resourcesPath:"/resources",
		env:{WAYLAND_DISPLAY:"wayland-1",XDG_CURRENT_DESKTOP:"COSMIC"}},
	require:name=>name==="electron"?electron:require(name),
	platform:{win:false,linux:true}, app:{main:{statusWindow:win}},
});
assert.deepEqual(shows,[[true,false]]);
JS
}

@test "cosmic-overlay: native Wayland skips X11 regions and pointer tracking" {
	overlay_fixture
	cat >> "$FIX" <<'JS'
const p=(e,t,n)=>{if(e.isDestroyed())return;const r=e.getNativeWindowHandle().readUInt32LE(0),i={};n?.(true);logCall("--set-input-shape",r)};
const b=(e,t)=>{if(e.isDestroyed())return;if(f.set(e,t),m.has(e))return void g(e,t);const n=h.get(e)??(e=>{const t=e.getNativeWindowHandle().readUInt32LE(0),n=logCall("--hold-input-shape",String(t));return n})(e)};
function watch(n){platform.linux&&!platform.hypr&&((e,{spawnFn:t=logCall,settleMs:n=50}={})=>{const r=e.getNativeWindowHandle().readUInt32LE(0);let i;try{i=t("--watch-crossings",String(r))}catch(err){throw err}})(n)}
JS
	apply_twice cosmic-overlay
	node - "$FIX" <<'JS'
const assert = require("node:assert/strict");
const bundle = require("node:fs").readFileSync(process.argv[2],"utf8");
for (const ozone of ["wayland","x11"]) {
    const calls = [];
    const win = {isDestroyed:()=>false,
        setIgnoreMouseEvents:flag=>calls.push(flag),
        getNativeWindowHandle:()=>{assert.equal(ozone,"x11");return Buffer.alloc(4)}};
    const electron = {app:{once(){},commandLine:{getSwitchValue:()=>ozone}}};
    require("node:vm").runInNewContext(bundle +
        'b(win,[]);b(win,[{}]);watch(win);p(win,[],ok=>logCall(ok));', {
        process:{platform:"linux",resourcesPath:"/resources",
            env:{WAYLAND_DISPLAY:"wayland-1",XDG_CURRENT_DESKTOP:"COSMIC"}},
        require:name=>name==="electron"?electron:require(name),
        platform:{linux:true,hypr:false},win,logCall:cmd=>calls.push(cmd),
        f:new WeakMap(),h:new WeakMap(),m:new WeakSet()
    });
    assert.deepEqual(calls,ozone==="wayland" ? [true,false,false] :
        ["--hold-input-shape","--hold-input-shape","--watch-crossings",true,"--set-input-shape"]);
}
JS
}
