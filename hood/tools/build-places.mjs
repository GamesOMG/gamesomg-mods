// build-places.mjs: the mod's places from the GamesOMG HOOD map's data (gamesomg-site assets/data/hood-map.json; until the
// map ships, the extract in the Bridge notes folder). Writes:
//   data/survey-list.tsv          every pin, landing = the pin itself (the survey looks for the pavement beside it)
//   mod/GamesOMG/places.tsv       with --survey <survey.tsv>: only the pins the survey stood beside, at the spot it stood on;
//                                 without: the planned list (landing = pin), marked "# Planned", which release.ps1 refuses
//   data/landings.json            with --survey: id -> {x, y, z, kind} for the map's Copy Teleport button (waits on Jason)
// Usage: node tools/build-places.mjs <hood-map.json> [--survey <survey.tsv>] [--date YYYY-MM-DD]
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const args = process.argv.slice(2);
const src = args[0];
if (!src) { console.error('usage: node tools/build-places.mjs <hood-map.json> [--survey <survey.tsv>] [--date YYYY-MM-DD]'); process.exit(2); }
const opt = (k) => { const i = args.indexOf(k); return i > 0 ? args[i + 1] : null; };
const surveyPath = opt('--survey');
const date = opt('--date') || new Date().toISOString().slice(0, 10);
const map = JSON.parse(fs.readFileSync(src, 'utf8'));

const LAYERS = {   // the map's layer ids → the box's layer word (searchable), map order
  taxi: 'Taxi stops', property: 'Properties', business: 'Businesses', shop: 'Shops', contact: 'Kastel contacts',
  job: 'Jobs', heist: 'Heists', mission: 'Missions', deal: 'Street deals', atm: 'ATMs', sewer: 'Sewers', gang: 'Gang crews',
};
const clean = (s) => String(s ?? '').replace(/[\t\r\n]+/g, ' ').trim();
const f = (v) => (Math.round(Number(v) * 100) / 100).toFixed(2);

const pins = map.pins.filter((p) => LAYERS[p.layer] && [p.x, p.y, p.z].every((v) => Number.isFinite(Number(v))));
const unknown = [...new Set(map.pins.filter((p) => !LAYERS[p.layer]).map((p) => p.layer))];
if (unknown.length) console.warn('layers not in the list (left out): ' + unknown.join(', '));
const nameCount = {};
for (const p of pins) nameCount[p.name] = (nameCount[p.name] || 0) + 1;
const order = Object.keys(LAYERS);
pins.sort((a, b) => order.indexOf(a.layer) - order.indexOf(b.layer) || clean(a.name).localeCompare(clean(b.name)) || a.id.localeCompare(b.id));

function row(p, land) {
  // a name the map uses more than once (ATM, Client meet, a crew) gets its district as "near", so the box can tell them apart
  const near = nameCount[p.name] > 1 ? clean(p.district) : '';
  const name = p.layer === 'contact' && p.role ? `${clean(p.name)} (${clean(p.role)})` : clean(p.name);
  return [p.id, p.layer, LAYERS[p.layer], name, near, clean(p.district), f(land.x), f(land.y), f(land.z), f(p.x), f(p.y), f(p.z)].join('\t');
}
const head = (lines) => lines.map((l) => '# ' + l).join('\n') + '\n# id\tlayer\tlayer name\tname\tnear\tregion\tx\ty\tz (the landing)\tpin_x\tpin_y\tpin_z (the thing itself)\n';
const build = `HOOD ${map.build ?? '?'}`;

// the game's own names in the other languages its files carry (the map's i18n block: locale -> English -> theirs), per
// pin: id, locale, name, near, region; a row only where one of them differs from English
const I18N = map.i18n || {};
const tr = (loc, s) => clean((I18N[loc] || {})[s] || s);
const nameRows = [];
for (const p of pins) {
  for (const loc of Object.keys(I18N).sort()) {
    const near = nameCount[p.name] > 1 ? clean(p.district) : '';
    let name = tr(loc, p.name);
    if (p.layer === 'contact' && p.role) name = `${name} (${tr(loc, p.role)})`;
    const en = p.layer === 'contact' && p.role ? `${clean(p.name)} (${clean(p.role)})` : clean(p.name);
    const n2 = near ? tr(loc, near) : '';
    const r2 = tr(loc, p.district);
    if (name !== en || n2 !== near || r2 !== clean(p.district)) nameRows.push([p.id, loc, name, n2, r2].join('\t'));
  }
}
fs.writeFileSync(path.join(here, 'mod', 'GamesOMG', 'names.tsv'),
  `# GamesOMG Teleport for HOOD: the places' names in the game's own words for each language its files translate (${build}),\n` +
  '# from the map\'s i18n block (the game\'s .po files). Written by tools/build-places.mjs. Do not hand-edit.\n' +
  '# id\tlocale\tname\tnear\tregion\n' + nameRows.join('\n') + '\n');

fs.mkdirSync(path.join(here, 'data'), { recursive: true });
fs.writeFileSync(path.join(here, 'data', 'survey-list.tsv'),
  head([`GamesOMG Teleport for HOOD: the survey's list, every pin of gamesomg.com/hood-map/ (${build}). Landing = the pin;`,
    'the survey looks for the pavement beside it. Written by tools/build-places.mjs. Do not hand-edit.']) +
  pins.map((p) => row(p, p)).join('\n') + '\n');

if (!surveyPath) {
  fs.writeFileSync(path.join(here, 'mod', 'GamesOMG', 'places.tsv'),
    head([`GamesOMG Teleport for HOOD: every pin of gamesomg.com/hood-map/ (${build}), written by tools/build-places.mjs.`,
      'Planned: landing = the pin, NOT surveyed in game yet (release.ps1 refuses this file). Do not hand-edit.']) +
    pins.map((p) => row(p, p)).join('\n') + '\n');
  console.log(`${pins.length} pins → data/survey-list.tsv and the planned mod/GamesOMG/places.tsv`);
  process.exit(0);
}

// fold the survey: per pin, the pin itself when the survey stood on it out in the open (a taxi stop, an ATM, a street
// deal); else the pavement at its building's street door; else the nearest pavement; else the pin (indoors)
const lines = fs.readFileSync(surveyPath, 'utf8').split(/\r?\n/).filter(Boolean);
const cols = lines.shift().split('\t');
const at = (c, k) => c[cols.indexOf(k)];
const got = new Map();     // id -> {pin, street}
const tried = new Map();
for (const l of lines) {
  const c = l.split('\t');
  const id = at(c, 'id');
  const kind = at(c, 'kind');
  tried.set(id, (tried.get(id) || []).concat(kind + ':' + at(c, 'state')));
  if (at(c, 'state') !== 'stood') continue;
  if (!/hp=\d+/.test(at(c, 'post')) || /dead=true|downed=true|ragdoll=true/.test(at(c, 'pre') + at(c, 'post'))) continue;   // alive or no row
  const g = got.get(id) || {};
  g[kind] = { x: +at(c, 'at_x'), y: +at(c, 'at_y'), z: +at(c, 'at_z'), kind, inside: at(c, 'interior') === 'true' };
  got.set(id, g);
}
const stood = new Map();
for (const [id, g] of got) {
  const pick = g.pin && !g.pin.inside ? g.pin : g.door || g.street || g.pin;
  if (pick) stood.set(id, pick);
}
const kept = pins.filter((p) => stood.has(p.id));
const missing = pins.filter((p) => !stood.has(p.id));
fs.writeFileSync(path.join(here, 'mod', 'GamesOMG', 'places.tsv'),
  head([`GamesOMG Teleport for HOOD: every pin of gamesomg.com/hood-map/ with a landing (${build}). Written by tools/build-places.mjs.`,
    `Surveyed in game ${date}: ${kept.length} of ${pins.length} pins stood on by a live character (time, HP and dead/downed/ragdoll on every row).`,
    'Landing = where the character stood: the pin out in the open, else the pavement at its street door or nearest it, else the pin indoors. Do not hand-edit.']) +
  kept.map((p) => row(p, stood.get(p.id))).join('\n') + '\n');
const landings = {};
for (const p of kept) { const s = stood.get(p.id); landings[p.id] = { x: +f(s.x), y: +f(s.y), z: +f(s.z), kind: s.kind }; }
fs.writeFileSync(path.join(here, 'data', 'landings.json'), JSON.stringify({ game: 'HOOD', build: map.build, surveyed: date, landings }, null, 1) + '\n');
console.log(`${kept.length} of ${pins.length} pins stood on → mod/GamesOMG/places.tsv + data/landings.json`);
if (missing.length) console.log('not stood on:\n' + missing.map((p) => `  ${p.id}  ${clean(p.name)}  [${(tried.get(p.id) || ['not in the survey']).join(', ')}]`).join('\n'));
