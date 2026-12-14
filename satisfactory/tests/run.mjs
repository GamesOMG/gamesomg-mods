// The mod's offline tests: its own source, compiled outside the engine with whatever MSVC is already on this PC.
//   node satisfactory/tests/run.mjs                 build and run; GREEN or RED
//   node satisfactory/tests/run.mjs --plant         then break the source on purpose, one defect at a time: each must turn it RED
//   --only <words>: only the planted defects with these words in their name
// Needs: Visual Studio (or its Build Tools) with C++, 2019 or newer. names.tsv and widths.tsv (the game's names in every language
// and its font's letter widths) are made by the map's tools in GamesOMG's own site repo: --data <folder>, or SF_TEST_DATA.
// What it covers: GOMGRowText.h, GOMGPlaces.cpp (+ .inl), GOMGStore.cpp, GOMGStoreTest.cpp. The panel, the player's side and the
// server's side need the engine: those are checked in the game.
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { constants, setPriority, tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

try { setPriority(0, constants.priority.PRIORITY_LOW); } catch { /* as it is */ }   // idle, and what it starts inherits it: somebody may be playing on this PC

const HERE = dirname(fileURLToPath(import.meta.url));
const SRC = join(HERE, '..', 'GamesOMGTeleport', 'Source', 'GamesOMGTeleport');
const arg = (k) => { const i = process.argv.indexOf(k); return i > 0 ? process.argv[i + 1] : null; };
const DATA = arg('--data') || process.env.SF_TEST_DATA || 'C:/Git/gamesomg-site/tools/satisfactory-tp-mod/test';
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

const OWN = ['GOMGPlaces.h', 'GOMGPlaces.cpp', 'GOMGPlaces.inl', 'GOMGStore.h', 'GOMGStore.cpp', 'GOMGStoreTest.cpp', 'GOMGRowText.h'];
const read = (f) => readFileSync(join(SRC, 'Private', f), 'utf8').replace(/\r\n/g, '\n');

// the two functions the test had to copy out of the panel must still be the panel's
const panel = read('SGOMGPanel.cpp'), tests = readFileSync(join(HERE, 'tests.cpp'), 'utf8').replace(/\r\n/g, '\n');
const body = (t, name) => { const i = t.indexOf(`\tFString ${name}(`); const j = t.indexOf('\n\t}\n', i); if (i < 0 || j < 0) throw new Error(`${name} not found`); return t.slice(i, j); };
for (const n of ['PlaceName', 'PlaceWords']) if (body(panel, n) !== body(tests, n)) { console.error(`RED: ${n} in SGOMGPanel.cpp isn't the one in tests.cpp any more: copy it over`); process.exit(1); }
if (!/GOMGRows::Lay\(Name, Words, bPlace && \(IsPod\(i\) \|\| GOMGPlaces::IsNamed\(i\)\), Dist, Height, LeadW, bNoteable,/.test(panel)) { console.error('RED: the panel no longer lays its rows out with GOMGRows::Lay the way the test does'); process.exit(1); }

function build(dir, change = {}) {
  mkdirSync(join(dir, 'inc'), { recursive: true });
  const want = new Set();
  for (const f of OWN) {
    let t = read(f);
    for (const [a, b] of change[f] || []) { if (t.split(a).length !== 2) throw new Error(`plant: ${f} has ${t.split(a).length - 1} of:\n${a}`); t = t.replace(a, () => b); }
    writeFileSync(join(dir, f), '\ufeff' + t);
    for (const m of t.matchAll(/#include "([^"]+)"/g)) if (!OWN.includes(m[1])) want.add(m[1]);
  }
  for (const h of want) { mkdirSync(dirname(join(dir, 'inc', h)), { recursive: true }); writeFileSync(join(dir, 'inc', h), '#include "ue_shim.h"\n'); }
  const r = spawnSync('cl.exe', ['/nologo', '/std:c++20', '/utf-8', '/EHsc', '/O2', '/W3', '/wd4244', '/wd4267', '/wd4996', `/I${dir}`, `/I${join(dir, 'inc')}`, `/I${HERE}`, '/Fetests.exe', join(HERE, 'tests.cpp'), join(dir, 'GOMGPlaces.cpp'), join(dir, 'GOMGStore.cpp')],
    { cwd: dir, env: compilerEnv(), encoding: 'utf8', windowsHide: true });
  if (r.status !== 0) { console.log(r.stdout, r.stderr || r.error || ''); throw new Error('does not compile'); }
  if (/warning/.test(r.stdout)) console.log(r.stdout);
  return join(dir, 'tests.exe');
}
const run = (exe, quiet) => { const r = spawnSync(exe, [join(DATA, 'names.tsv'), join(DATA, 'widths.tsv'), ...(quiet ? ['quiet'] : [])], { encoding: 'utf8', windowsHide: true, maxBuffer: 1 << 26 }); return { ok: r.status === 0, out: r.stdout || '' }; };

const root = mkdtempSync(join(tmpdir(), 'gomg-sf-tests-'));
let bad = 0;
try {
  const r = run(build(join(root, 'real')));
  process.stdout.write(r.out);
  if (!r.ok) bad = 1;

  if (process.argv.includes('--plant') && r.ok) {
    const { PLANTS } = await import('./plants.mjs');
    let n = 0;
    const only = arg('--only');
    for (const p of PLANTS.filter((x) => !only || x.name.includes(only))) {
      const q = run(build(join(root, 'p' + n++), p.change), true);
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
