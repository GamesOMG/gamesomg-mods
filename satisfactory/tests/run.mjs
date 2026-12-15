// The mod's offline tests: its own source, compiled outside the engine with whatever MSVC is already on this PC.
//   node satisfactory/tests/run.mjs                 build and run; GREEN or RED
//   node satisfactory/tests/run.mjs --plant         then break the source on purpose, one defect at a time: each must turn it RED
//   --only <words>: only the planted defects with these words in their name
//   --suite rows | doggos: only that half · --time: how long each compile took
// Needs: Visual Studio (or its Build Tools) with C++, 2019 or newer. names.tsv and widths.tsv (the game's names in every language
// and its font's letter widths) are made by the map's tools in GamesOMG's own site repo: --data <folder>, or SF_TEST_DATA.
// What it covers. rows: GOMGRowText.h, GOMGPlaces.cpp (+ .inl), GOMGHurts.cpp (+ .inl), GOMGFacing.h, GOMGLanding.h, GOMGShield.h, GOMGStore.cpp, GOMGStoreTest.cpp, GOMGLine.h and the functions of
// GOMGClient.cpp that send a line off. doggos: GOMGDoggos.cpp,
// GOMGDoggosClient.cpp, GOMGDoggoRCO.cpp, GOMGDoggoText.h over a made-up world (world_shim.h), and the functions of SGOMGPanel.cpp that
// build the rows and answer a click. The widgets, the rest of the player's side and the server's side need the engine: those are
// checked in the game. So is the engine itself: the stand-ins do what we take it to do.
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { constants, setPriority, tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

try { setPriority(0, constants.priority.PRIORITY_LOW); } catch { /* as it is */ }   // idle, and what it starts inherits it: somebody may be playing on this PC

const HERE = dirname(fileURLToPath(import.meta.url));
const SRC = join(HERE, '..', 'GamesOMGTeleport', 'Source', 'GamesOMGTeleport');
const arg = (k) => { const i = process.argv.indexOf(k); return i > 0 ? process.argv[i + 1] : null; };
const DATA = arg('--data') || process.env.SF_TEST_DATA || join(HERE, '..', '..', '..', 'gamesomg-site', 'tools', 'satisfactory-tp-mod', 'test')   /* beside this repo */;
for (const f of ['names.tsv', 'widths.tsv']) if (!existsSync(join(DATA, f))) { console.error(`no ${f} in ${DATA}: give its folder with --data`); process.exit(2); }

// ── the compiler that's here ──
function vcvars() {
  const vswhere = 'C:/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe';
  if (existsSync(vswhere)) {
    const all = execFileSync(vswhere, ['-all', '-prerelease', '-products', '*', '-sort', '-property', 'installationPath'], { encoding: 'utf8', windowsHide: true }).split(/\r?\n/).filter(Boolean);
    const b = all.map((p) => join(p, 'VC', 'Auxiliary', 'Build', 'vcvars64.bat')).find((x) => existsSync(x));
    if (b) return b;
  }
  throw new Error('no Visual Studio with C++ found');
}
let env;
function compilerEnv() {
  if (env) return env;
  const out = execFileSync('cmd.exe', ['/d', '/s', '/c', `""${vcvars()}" >nul 2>nul && set"`], { encoding: 'utf8', windowsHide: true, windowsVerbatimArguments: true });
  env = {};
  for (const l of out.split(/\r?\n/)) { const i = l.indexOf('='); if (i > 0) env[l.slice(0, i)] = l.slice(i + 1); }
  return env;
}

const OWN = ['GOMGPlaces.h', 'GOMGPlaces.cpp', 'GOMGPlaces.inl', 'GOMGHurts.h', 'GOMGHurts.cpp', 'GOMGHurts.inl', 'GOMGFacing.h', 'GOMGLanding.h', 'GOMGShield.h', 'GOMGStore.h', 'GOMGStore.cpp', 'GOMGStoreTest.cpp', 'GOMGRowText.h', 'GOMGLine.h'];
const read = (f) => readFileSync(join(SRC, existsSync(join(SRC, 'Public', f)) ? 'Public' : 'Private', f), 'utf8').replace(/\r\n/g, '\n');
const DOGGOS = ['GOMGDoggoRCO.h', 'GOMGDoggoRCO.cpp', 'GOMGDoggos.h', 'GOMGDoggos.cpp', 'GOMGDoggosClient.cpp', 'GOMGDoggoText.h', 'GOMGClient.h'];
const SUITES = {
  rows: { own: OWN, shim: 'ue_shim.h', main: 'tests.cpp', data: [join(DATA, 'names.tsv'), join(DATA, 'widths.tsv')] },
  doggos: { own: [...OWN, ...DOGGOS], shim: 'world_shim.h', main: 'doggo_tests.cpp', data: [join(DATA, 'names.tsv'), join(DATA, 'widths.tsv'), join(HERE, 'doggo-words.tsv')] },
};

// the two functions the test had to copy out of the panel must still be the panel's
const panel = read('SGOMGPanel.cpp'), tests = readFileSync(join(HERE, 'tests.cpp'), 'utf8').replace(/\r\n/g, '\n');
const body = (t, name) => { const i = t.indexOf(`\tFString ${name}(`); const j = t.indexOf('\n\t}\n', i); if (i < 0 || j < 0) throw new Error(`${name} not found`); return t.slice(i, j); };
for (const n of ['PlaceName', 'PlaceWords']) if (body(panel, n) !== body(tests, n)) { console.error(`RED: ${n} in SGOMGPanel.cpp isn't the one in tests.cpp any more: copy it over`); process.exit(1); }
if (!/GOMGRows::Lay\(Name, Words, bPlace && \(IsPod\(i\) \|\| GOMGPlaces::IsNamed\(i\)\), Dist, Height, LeadW, bNoteable,/.test(panel)) { console.error('RED: the panel no longer lays its rows out with GOMGRows::Lay the way the test does'); process.exit(1); }

// where the warnings and the way you look are used: the widgets and the trip itself need the engine, so here it's the text that's held to it.
// [what it is, the file, the piece that must be there exactly once]
const WIRED = [
  ['the red line is worked out for the place you would land at', 'SGOMGPanel.cpp', 'const FGOMGHurtDef Hurt = GOMGHurts::Of(LandsAt(Spot, i));'],
  ['a found place has no red line', 'SGOMGPanel.cpp', 'const FString Red = Row->bInFound ? FString() : GOMGHurts::Red(Hurt);'],
  ['the red line is red, whole and wrapped beside its sign', 'SGOMGPanel.cpp', 'SNew(STextBlock).Text(Tx(Red)).Font(SmallFont).ColorAndOpacity(BadText).WrapTextAt(Look.UnderW - RedIcon - RedGap)'],
  ['a row with nothing but the red line under it is laid out for two lines', 'SGOMGPanel.cpp', 'MinDesiredHeight(bUnder || bRed ? RowTopH : RowH)'],
  ["the bar's warnings are the picked place's", 'SGOMGPanel.cpp', 'const FGOMGHurtDef Hurt = GOMGHurts::Of(LandsAt(Spot, SelIndex));'],
  ["the bar's red line", 'SGOMGPanel.cpp', 'SNew(STextBlock).Text(Tx(Land)).Font(Font(12.5f)).ColorAndOpacity(BadText).AutoWrapText(true)'],
  ["the bar's quiet line", 'SGOMGPanel.cpp', 'SNew(STextBlock).Text(Tx(Quiet)).Font(Font(12.5f)).ColorAndOpacity(Muted).AutoWrapText(true)'],
  ['a place saved from the map warns as the place does', 'SGOMGPanel.cpp', 'return !Spot ? Place : !Spot->Pin.IsEmpty() ? GOMGPlaces::FindById(Spot->Pin) : GOMGHurts::PlaceAt(Spot->Feet);'],
  ['the arrival line takes its colour along', 'GOMGClient.cpp', 'GPending.Hurt = Hurt;'],
  ['and is drawn in it', 'GOMGClient.cpp', 'GRoot->ShowToast(Message, bBad || bHurts, Seconds);'],
  ['and wraps', 'SGOMGPanel.cpp', 'SAssignNew(ToastText, STextBlock).Font(Font(14.5f)).ColorAndOpacity(Ink).WrapTextAt(ToastW)'],
  ['one exact spot is tried first, and right beside it, for a landing and for plain numbers', 'GOMGServer.cpp', 'const FVector* Spot = Hint ? Hint : bExact && !(Flags & GOMGFlags::FromSky) ? &Target : nullptr;'],
  ['and that is where you land', 'GOMGServer.cpp', 'if (bThere) return true;'],
  ['a moved landing that has no room is refused, not looked for round the place', 'GOMGServer.cpp', 'if (Hint && GOMGPlaces::IsOnlyThere(GOMGHurts::PlaceAt(*Hint)))'],
  ['a look begun inside something solid finds no floor', 'GOMGServer.cpp', 'if (Hit.bStartPenetrating) return false;'],
  ['with a look both ways at what stops one', 'GOMGServer.cpp', 'return !W->LineTraceSingleByChannel(Hit, A, B, ECC_Visibility, Params(Ch)); }, OutFeet, bExactly);'],
  ['every blow at a player asks the list', 'GOMGServer.cpp', 'SUBSCRIBE_METHOD_VIRTUAL(AFGCharacterPlayer::ShouldTakeDamage, GetMutableDefault<AFGCharacterPlayer>(),'],
  ["for anybody not on it the game's own answer stands", 'GOMGServer.cpp', 'if (!IsCovered(Self)) return;'],
  ['and so it does for what even God Mode lets through', 'GOMGServer.cpp', 'if (Type && Type->mPlayerIsAlwaysVulnerable) return;'],
  ['on the list: no', 'GOMGServer.cpp', 'Scope.Override(false);'],
  ['that is put in at start', 'GamesOMGTeleportModule.cpp', 'GOMGServer::InstallCover();'],
  ['let go: what is round the landing has to be there, sixty metres', 'GOMGServer.cpp', 'Q.Radius = 6000.f;'],
  ['all of it in the world, not only read', 'GOMGServer.cpp', 'WP->IsStreamingCompleted(EWorldPartitionRuntimeCellState::Activated, { Q }, false) && FindLanding(W, Ch, Target, Hint, Flags, Feet, nullptr, true);'],
  ['and the landing the same, look after look', 'GOMGServer.cpp', 'if (!N.Looks.Add(bFound, Feet)) return false;'],
  ['not from the sky down', 'GOMGServer.cpp', 'if (!W || !Ch || (Flags & GOMGFlags::FromSky)) return false;'],
  ["and on the guest's side too", 'GOMGServer.cpp', 'if (Held < MinHoldSeconds || (!(bServerReady && J.bClientDone) && !bTimedOut)) continue;'],
  ['covered from before you are moved', 'GOMGServer.cpp', '\t\tGShield.Hold(Job.Character, WorldNow(Ch));\n'],
  ['and on every tick of the hold', 'GOMGServer.cpp', '\t\t\tGShield.Hold(J.Character, WorldNow(Ch));\n'],
  ['landed: the last seconds', 'GOMGServer.cpp', 'const double Safe = GShield.Land(J.Character, WorldNow(Ch), FVector::Dist(J.OriginLocation, Dest));'],
  ['told to those who ask, before the landing', 'GOMGServer.cpp', 'if (J.bAsksCover) Reply(Rco, GOMGShield::NumberFor(J.RequestId), EGOMGResult::Ok, FVector(Safe, 0, 0));'],
  ['no trip, no cover', 'GOMGServer.cpp', 'GShield.End(J.Character, WorldNow(Ch));   // no trip, no cover'],
  ['left or died: no cover', 'GOMGServer.cpp', '{ GShield.End(J.Character, WorldNow(Ch)); J.State = EJobState::Done; continue; }   // left, died, respawned'],
  ['what the server said is what you read', 'GOMGClient.cpp', 'if (GPending.Id && RequestId == GOMGShield::NumberFor(GPending.Id)) { GPending.Safe = Where.X; return; }'],
  ['on arrival', 'GOMGClient.cpp', 'else SayArrival(Done.Label, Done.After, Done.Hurt, Done.Safe);'],
  ['and no longer than it is so', 'GOMGClient.cpp', 'EndCover(FPlatformTime::Seconds());'],
  ['you are set down looking the way GOMGFacing.h says', 'GOMGServer.cpp', 'const double Yaw = GOMGFacing::Yaw(GOMGFacing::Thing(J.Target, bHint), Dest, J.OriginRotation.Yaw, (J.Flags & GOMGFlags::IsBack) != 0);'],
  ['your body is turned that way', 'GOMGServer.cpp', 'Ch->TeleportTo(Dest, FRotator(0, Yaw, 0), false, true);'],
  ['and your view', 'GOMGServer.cpp', 'PC->ClientSetRotation(FRotator(0, Yaw, 0), true);'],
];
// the cover is a list of times: nothing in the mod may ever write to a character's own safety, or somebody could keep it
const SWITCHES = /SetGodMode|\bGodMode\s*=|CanBeDamaged|DamageModifier|AdjustDamageListener|ResetHealth|SetMaxHealth|RadiationImmunity|->Heal\(|->Kill\(|Scope\.Override\(true\)/;
const ALL = readdirSync(join(SRC, 'Private')).map((f) => join('Private', f)).concat(readdirSync(join(SRC, 'Public')).map((f) => join('Public', f))).filter((f) => /\.(cpp|h)$/.test(f));
const switched = (more = '') => ALL.filter((f) => SWITCHES.test(readFileSync(join(SRC, f), 'utf8').replace(/\/\/.*$/gm, ''))).concat(SWITCHES.test(more) ? ['planted'] : []);
for (const f of switched()) { console.error(`RED: ${f} writes to a player's God Mode, health or damage: the cover must be nothing but a list of times`); process.exit(1); }
const unwired = (get) => WIRED.filter(([, f, piece]) => get(f).split(piece).length !== 2).map(([what]) => what);
for (const what of unwired(read)) { console.error(`RED: not so any more in the panel or the trip: ${what}`); process.exit(1); }

// the panel's own functions behind the doggos' rows, as they stand: cut out by their first line, up to the brace that closes them
const PANEL_FNS = ['bool SGOMGRoot::IsOpen(', 'void SGOMGRoot::Flip(', 'FGOMGSpot* SGOMGRoot::SpotOf(', 'TSharedPtr<FGOMGRow> SGOMGRoot::Focused(', 'void SGOMGRoot::BuildMine(',
  'void SGOMGRoot::BuildMap(', 'void SGOMGRoot::Go(', 'void SGOMGRoot::BringDoggo(', 'void SGOMGRoot::Activate(', 'void SGOMGRoot::Select(', 'void SGOMGRoot::Toggle(',
  'void SGOMGRoot::MoveFocus(', 'void SGOMGRoot::PrefillLine(', 'void SGOMGRoot::Enter('];
function cut(t, first, end) {
  const i = t.indexOf('\n' + first) + 1;
  if (i < 1 || t.indexOf('\n' + first, i) >= 0) throw new Error(`SGOMGPanel: not exactly one ${first}`);
  const line = t.indexOf('\n', i);
  if (t[line - 1] === '}') return t.slice(i, line + 1);   // all on one line
  const j = t.indexOf('\n' + end + '\n', i);
  if (j < 0) throw new Error(`SGOMGPanel: no end of ${first}`);
  return t.slice(i, j + end.length + 2);
}
// the client's own functions between the box and the request to the server, as they stand
const CLIENT_FNS = ['FText PlaceLabel(int32 Index)', 'static void GoTo(', 'void GoToPlace(', 'void GoToSpot(', 'static void SayArrival(', 'static void EndCover(', 'bool IsLine(', 'bool SubmitLine('];
function clientPart(t) {
  const flags = read('GOMGTeleportRCO.h'), at = flags.indexOf('namespace GOMGFlags'), server = read('GOMGServer.cpp');
  return `${flags.slice(at, flags.indexOf('\n}', at) + 2)}\nnamespace GOMGServer\n{\n${cut(server, '\tuint8 FlagsFor(', '\t}')}}\n#include "client_stand_ins.h"\nnamespace GOMGClient\n{\n${CLIENT_FNS.map((f) => cut(t, '\t' + f, '\t}')).join('\n')}}\n`;
}
function panelPart(t) {
  // what hangs on a doggo's row and on its button must be what the test does when it clicks them
  const row = cut(t, 'TSharedRef<SWidget> SGOMGRoot::DoggoRow(', '}').replace(/\s+/g, ' ');
  for (const [what, want] of [['a click on the row', 'Later([this, Row]() { FocusKey = Row->Key; Activate(Row); });'], ['the button', 'Later([this, Row]() { FocusKey = Row->Key; BringDoggo(Row); });'],
    ['when the button is off', 'return !GOMGDoggos::IsBringing() && !GOMGClient::IsBusy();'], ['the row laid out by', 'GOMGDoggoText::Look(*D, MeFeet, bHaveMe,']])
    if (row.split(want).length !== 2) { console.error(`RED: ${what} in the panel's DoggoRow isn't what doggo_tests.cpp does any more`); process.exit(1); }
  if ((row.match(/OnClick|OnRightClick/g) || []).length !== 2) { console.error('RED: DoggoRow has another thing to click: doggo_tests.cpp knows two'); process.exit(1); }
  const feet = t.split('\n').find((l) => l.startsWith('\tFVector PlaceFeet('));
  return `#ifdef GOMG_PART_ROW\n${cut(read('SGOMGPanel.h'), 'struct FGOMGRow', '};')}#endif\n#ifdef GOMG_PART_CODE\nnamespace\n{\n${body(t, 'PlaceName')}\n\t}\n${feet}\n}\n${PANEL_FNS.map((f) => cut(t, f, '}')).join('\n')}#endif\n`;
}

// the version that knows the doggos is written down twice: the uplugin must be at least what GOMGDoggos.cpp hands the object to, and
// must let a 1.2.0 on the other side in (the loader's own rule without it: each side wants the other at its own version or newer)
{
  const up = JSON.parse(readFileSync(join(SRC, '..', '..', 'GamesOMGTeleport.uplugin'), 'utf8')), v = (s) => s.split('.').map(Number);
  const knows = v(read('GOMGDoggos.cpp').match(/KnowsDoggos\[3\] = \{ ([\d, ]+) \}/)[1].replace(/, /g, '.')), is = v(up.SemVersion), d = [0, 1, 2].map((i) => is[i] - knows[i]).find((x) => x) || 0;
  if (d < 0 || up.VersionName !== up.SemVersion || up.RemoteVersionRange !== '>=1.2.0' || up.RequiredOnRemote !== true) { console.error(`RED: the uplugin says ${up.VersionName} / ${up.SemVersion}, other side ${up.RemoteVersionRange}; GOMGDoggos.cpp gives the doggo object to ${knows.join('.')} and newer`); process.exit(1); }
}

function build(dir, suite, change = {}, base = null) {
  const S = SUITES[suite], OWNED = S.own;
  mkdirSync(join(dir, 'inc'), { recursive: true });
  const want = new Set();
  const planted = (f, t) => { for (const [a, b] of change[f] || []) { if (t.split(a).length !== 2) throw new Error(`plant: ${f} has ${t.split(a).length - 1} of:\n${a}`); t = t.replace(a, () => b); } return t; };
  for (const f of Object.keys(change)) if (!OWNED.includes(f) && !(suite === 'doggos' && f === 'SGOMGPanel.cpp') && !(suite === 'rows' && f === 'GOMGClient.cpp')) throw new Error(`plant: ${f} isn't in the ${suite} suite`);
  for (const f of OWNED) {
    let t = planted(f, read(f));
    // what Unreal's header tool writes into the network object
    if (f === 'GOMGDoggoRCO.h') { const at = t.indexOf('GENERATED_BODY()', t.indexOf('class GAMESOMGTELEPORT_API')); t = t.slice(0, at) + 'GOMG_DOGGO_RCO_BODY()' + t.slice(at + 16); }
    writeFileSync(join(dir, f), '\ufeff' + t);
    for (const m of t.matchAll(/#include "([^"]+)"/g)) if (!OWNED.includes(m[1])) want.add(m[1]);
  }
  for (const h of want) { mkdirSync(dirname(join(dir, 'inc', h)), { recursive: true }); writeFileSync(join(dir, 'inc', h), `#include "${S.shim}"\n`); }
  if (suite === 'doggos') writeFileSync(join(dir, 'panel_part.inl'), '\ufeff' + panelPart(planted('SGOMGPanel.cpp', read('SGOMGPanel.cpp'))));
  if (suite === 'rows') writeFileSync(join(dir, 'client_part.inl'), '\ufeff' + clientPart(planted('GOMGClient.cpp', read('GOMGClient.cpp'))));
  // a planted defect in a .cpp: only that file is compiled again, the rest is the good build's (somebody may be playing on this PC)
  const units = [S.main, ...OWNED.filter((f) => f.endsWith('.cpp') && f !== 'GOMGStoreTest.cpp')];
  const hit = Object.keys(change).map((f) => (f === 'SGOMGPanel.cpp' || f === 'GOMGClient.cpp' ? S.main : f));
  const again = base && hit.every((f) => units.includes(f)) ? hit : units;
  const t0 = Date.now();
  const r = spawnSync('cl.exe', ['/nologo', '/std:c++20', '/utf-8', '/EHsc', '/O2', '/W3', '/wd4244', '/wd4267', '/wd4996', `/I${dir}`, `/I${join(dir, 'inc')}`, `/I${HERE}`, '/Fetests.exe',
    ...units.map((f) => (again.includes(f) ? (f === S.main ? join(HERE, f) : join(dir, f)) : join(base, f.replace(/\.cpp$/, '.obj'))))],
    { cwd: dir, env: compilerEnv(), encoding: 'utf8', windowsHide: true });
  if (process.argv.includes('--time')) console.log(`  compiled ${again.join(' ')} in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
  if (r.status !== 0) { console.log(r.stdout, r.stderr || r.error || ''); throw new Error('does not compile'); }
  if (/warning/.test(r.stdout)) console.log(r.stdout);
  return join(dir, 'tests.exe');
}
const run = (exe, suite, quiet) => { const r = spawnSync(exe, [...SUITES[suite].data, ...(quiet ? ['quiet'] : [])], { encoding: 'utf8', windowsHide: true, maxBuffer: 1 << 26 }); return { ok: r.status === 0, out: r.stdout || '' }; };

const root = mkdtempSync(join(tmpdir(), 'gomg-sf-tests-'));
let bad = 0;
try {
  const suites = arg('--suite') ? [arg('--suite')] : Object.keys(SUITES);
  for (const s of suites) {
    console.log(`── ${s}`);
    const r = run(build(join(root, s), s), s);
    process.stdout.write(r.out);
    if (!r.ok) { bad = 1; if (!r.out.includes('RED')) console.log('RED: the test itself stopped'); }
  }

  if (process.argv.includes('--plant') && !bad) {
    // each wire cut once: the check on the text has to miss exactly that one
    let cuts = 0;
    for (const [what, f, piece] of WIRED) { const hit = unwired((g) => (g === f ? read(g).replace(piece, '') : read(g))); cuts++; if (hit.length !== 1 || hit[0] !== what) { bad = 1; console.log(`  STILL GREEN        cut: ${what} (${hit.join(', ') || 'nothing missed'})`); } }
    for (const s of ['Ch->SetCanBeDamaged(false);', 'PS->SetGodMode(true);', 'PS->GodMode = true;', 'Scope.Override(true);', 'Health->AddDamageModifier(M);']) if (!switched(s).length) { bad = 1; console.log(`  STILL GREEN        ${s}`); }
    if (!bad) console.log(`  red as it should be  ${cuts} wires from the warnings and the facing to the panel and the trip, each cut once`);
    const { PLANTS } = await import('./plants.mjs');
    let n = 0;
    const only = arg('--only');
    const from = Number(arg('--from') || 0);   // the first so many are left out: they ran before
    for (const p of PLANTS.filter((x) => (!only || x.name.includes(only)) && suites.includes(x.suite || 'rows')).slice(from)) {
      const s = p.suite || 'rows';
      const q = run(build(join(root, 'p' + n++), s, p.change, join(root, s)), s, true);
      const hit = q.out.includes(p.red);
      console.log(`${!q.ok && hit ? '  red as it should be' : '  STILL GREEN      '}  ${p.name}${!q.ok && !hit ? `  (red, but not for "${p.red}")` : ''}`);
      if (q.ok || !hit) { bad = 1; console.log(q.out); }
    }
    console.log(bad ? 'RED: a planted defect got through' : `GREEN: every planted defect was caught (${n})`);
  }
} finally {
  for (const d of readdirSync(root)) rmSync(join(root, d), { recursive: true, force: true });
  rmSync(root, { recursive: true, force: true });
}
process.exit(bad);
