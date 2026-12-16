#!/usr/bin/env bats

setup() {
	command -v node >/dev/null || skip 'node not installed'
	patch_dir="$BATS_TEST_DIRNAME/../scripts/patches"
	bundle="$BATS_TEST_TMPDIR/main.js"
	export HOME="$BATS_TEST_TMPDIR/home" XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/cfg"
	unset APPDIR APPIMAGE
}

apply_twice() {
	bash "$patch_dir/$1.sh" "$bundle"
	cp "$bundle" "$bundle.once"
	bash "$patch_dir/$1.sh" "$bundle"
	cmp "$bundle.once" "$bundle"
}

@test "startup: the negated Mac guard and native Linux argv scan survive" {
	cat > "$bundle" <<'JS'
const p={mac:false,win:false,linux:true},a={app:{getAppPath(){throw Error()}}};
const C=async()=>{if(!p.mac)return!1;const x=a.app.getAppPath();return x};
const parse=x=>x;
if(C(),p.win||p.linux){const u=parse(process.argv.find(a=>a.startsWith("wispr-flow:")));console.log(u)}
JS
	apply_twice mac-gates
	apply_twice linux-deeplink
	grep -qF 'if("darwin"!==process.platform)return!1;const x=' "$bundle"
	grep -qF 'p.win||p.linux){/*WISPR_LINUX_DEEPLINK*/' "$bundle"
	run node "$bundle" 'wispr-flow:home'
	[[ "$status" -eq 0 && "$output" == 'wispr-flow:home' ]]
}

@test "startup: a second argv condition from an unrelated object is refused" {
	cat > "$bundle" <<'JS'
if(p.win||q.linux){const u=parse(process.argv.find(a=>a.startsWith("wispr-flow:")))}
JS
	run bash "$patch_dir/linux-deeplink.sh" "$bundle"
	[[ "$status" -eq 1 && "$output" == *'found 0'* ]]
	cmp "$bundle.orig" "$bundle"
}

bootstrap_fixture() {
	cat > "$bundle" <<'JS'
const events=[],mod={linuxStartRelaunch:()=>null},l=()=>({warn(){}}),
e={app:{["request"+"SingleInstanceLock"](){events.push("lock");return process.argv[2]==="primary"}}},
load=id=>{events.push(id);return{N(){}}};
process.on("exit",()=>console.log(events.join(",")));
(()=>{void mod,e.app.requestSingleInstanceLock()||(l().warn("App is already running, exiting"),process.exit(0)),"linux"===process.platform&&load(42).N(),load(43)})(),module.exports={};
JS
}

@test "startup: the sole bootstrap lock precedes XSETTINGS and app init" {
	bootstrap_fixture
	apply_twice linux-early-singleton
	grep -qF '/*WISPR_LINUX_EARLY_SINGLETON_V1*/e.app.' "$bundle"
	[[ "$(grep -oF requestSingleInstanceLock "$bundle" | wc -l)" -eq 1 ]]
	run node "$bundle" primary
	[[ "$status" -eq 0 && "$output" == 'lock,42,43' ]]
	run node "$bundle" secondary
	[[ "$status" -eq 0 && "$output" == 'lock' ]]
}

@test "startup: a changed bootstrap exit cannot silently add a second lock" {
	bootstrap_fixture
	sed -i 's/process.exit(0)/process.exit(1)/' "$bundle"
	cp "$bundle" "$bundle.before"
	run bash "$patch_dir/linux-early-singleton.sh" "$bundle"
	[[ "$status" -eq 1 && "$output" == *'expected one bootstrap lock'* ]]
	cmp "$bundle.before" "$bundle"
}

autostart_fixture() {
	mkdir -p "$BATS_TEST_TMPDIR/node_modules/electron"
	cat > "$BATS_TEST_TMPDIR/node_modules/electron/index.js" <<'JS'
exports.app={isPackaged:true,getPath(){throw Error("vendor autostart writer")}};
JS
	cat > "$bundle" <<'JS'
const r=require("electron"),l=()=>require("path"),p={linux:true,login:"--opened-at-login"};
const g=async e=>{const t=l().join(r.app.getPath("appData"),"autostart","ai.wispr.Flow.desktop");return t};
const k={b:g},s={RA:{prefs:{user:{openAtLogin:true}}}},log=()=>({info(){return "ignored"}});
function startup(){let i;return void 0,p.linux&&(i=s.RA.prefs,r.app.isPackaged&&void 0!==i?.user?.openAtLogin&&(0,k.b)(i.user.openAtLogin)),r.app.getLoginItemSettings().wasOpenedAtLogin}
const second=t=>p.linux&&t.includes(p.login)?log().info("Ignoring a second launch at login while Flow is already running"):"show";
module.exports={startup,second,toggle:g};
JS
}

@test "startup: login settings use one --hidden entry and respect a missing one" {
	autostart_fixture
	apply_twice linux-autostart
	node - "$bundle" --hidden <<'JS'
const assert=require("node:assert/strict"),fs=require("node:fs");
const flow=require(process.argv[2]),dir=process.env.XDG_CONFIG_HOME+"/autostart";
(async()=>{
    assert.equal(flow.startup(),true);
    assert.equal(fs.existsSync(dir),false);
    await flow.toggle(true);
    assert.deepEqual(fs.readdirSync(dir),["wispr-flow.desktop"]);
    assert.match(fs.readFileSync(dir+"/wispr-flow.desktop","utf8"),/^Exec=wispr-flow --hidden$/m);
    assert.equal(flow.second(["--hidden"]),"ignored");
    assert.equal(flow.second(["--opened-at-login"]),"ignored");
    assert.equal(flow.second([]),"show");
    await flow.toggle(false);
    assert.deepEqual(fs.readdirSync(dir),[]);
})().catch(e=>{console.error(e);process.exitCode=1});
JS
}

@test "startup: a changed native autostart writer fails before injection" {
	autostart_fixture
	sed -i 's/"appData"/"userData"/' "$bundle"
	run bash "$patch_dir/linux-autostart.sh" "$bundle"
	[[ "$status" -eq 1 && "$output" == *'autostart writer, found 0'* ]]
	cmp "$bundle.orig" "$bundle"
}

@test "startup: the newer updater skips both feeds even in an AppImage" {
	cat > "$bundle" <<'JS'
const p={linux:true},u={isInstalledAppImage:()=>true};
class Updater{
    async checkForUpdates(e=!1,t=e){if(!p.linux||(0,u.isInstalledAppImage)())if(this.updateState!==1)if(p.linux)await this.checkForLinuxUpdate();else await this.setAutoUpdateUrl()}
    checkForLinuxUpdate(){throw Error("Linux feed")}
    setAutoUpdateUrl(){throw Error("other feed")}
}
const updater=new Updater;
Promise.all([updater.checkForUpdates(),updater.checkForUpdates(true)])
    .catch(e=>{console.error(e);process.exitCode=1});
JS
	apply_twice linux-package-updates
	node "$bundle"
}
