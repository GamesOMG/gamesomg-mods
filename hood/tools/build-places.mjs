// build-places.mjs: the mod's places from the GamesOMG HOOD map's data (gamesomg-site assets/data/hood-map.json) and the
// in-game surveys kept beside it: data/survey-<date>.tsv (the survey build's own survey.tsv, untouched) and
// data/survey-<date>-list.tsv (the list it was given: where each pin was that day).
//   node tools/build-places.mjs <hood-map.json> [--redo <pin id>[,<pin id>]] [--site <hood-landings.json>]
// Writes:
//   mod/GamesOMG/places.tsv       every pin a survey stood beside, at the spot it stood on
//   mod/GamesOMG/names.tsv        the box's headings (the map's layers, its order and words), then the pins' names in the
//                                 game's other languages (the map's i18n block)
//   data/landings.json            id -> {x, y, z, kind}; a landing from a later survey also carries its date
//   data/survey-list.tsv          every pin, landing = the pin itself: a whole new survey's list
//   data/survey-new.tsv           the short list for the next sitting: pins with no landing, pins the map moved, and the controls
//   <hood-landings.json>          with --site: the map's Copy Teleport lines (its "tp" block only), map order
// The surveys are read oldest first, and the first one that stood on a pin keeps it: a later survey only adds the pins that
// had no landing, so measuring two new places never shifts an old one. --redo takes the newest survey for the pins it names.
// A control pin that a later survey stood on more than 1 m from its landing is printed: that landing needs a look.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const args = process.argv.slice(2);
const src = args[0];
if (!src || src.startsWith('--')) { console.error('usage: node tools/build-places.mjs <hood-map.json> [--redo <id,id>] [--site <hood-landings.json>]'); process.exit(2); }
const opt = (k) => { const i = args.indexOf(k); return i > 0 ? args[i + 1] : null; };
const redo = new Set((opt('--redo') || '').split(',').filter(Boolean));
const sitePath = opt('--site');
const map = JSON.parse(fs.readFileSync(src, 'utf8'));
const write = (rel, text) => fs.writeFileSync(path.join(here, ...rel.split('/')), text);

const LAYERS = {   // the map's layer ids → the box's layer word (searchable), map order
  taxi: 'Taxi stops', property: 'Properties', business: 'Businesses', shop: 'Shops', contact: 'Kastel contacts',
  job: 'Jobs', heist: 'Heists', mission: 'Missions', deal: 'Street deals', atm: 'ATMs', sewer: 'Sewers', gang: 'Gang crews',
};
// known landings measured again beside the new ones: two out in the open, two street doors, one on the nearest pavement
const CONTROLS = ['taxi-eastside_gas', 'taxi-carpimp', 'shop-second-gear', 'biz-hardware_downtown', 'sewer-casino'];
const MOVED = 0.3;   // metres: a pin further than this from where its survey measured it goes on the short list
const clean = (s) => String(s ?? '').replace(/[\t\r\n]+/g, ' ').trim();
const f = (v) => (Math.round(Number(v) * 100) / 100).toFixed(2);

const pins = map.pins.filter((p) => LAYERS[p.layer] && [p.x, p.y, p.z].every((v) => Number.isFinite(Number(v))));
const unknown = [...new Set(map.pins.filter((p) => !LAYERS[p.layer]).map((p) => p.layer))];
if (unknown.length) console.warn('layers not in the list (left out): ' + unknown.join(', '));
const nameCount = {};
for (const p of pins) nameCount[p.name] = (nameCount[p.name] || 0) + 1;
const order = Object.keys(LAYERS);
pins.sort((a, b) => order.indexOf(a.layer) - order.indexOf(b.layer) || clean(a.name).localeCompare(clean(b.name)) || a.id.localeCompare(b.id));
const byId = new Map(pins.map((p) => [p.id, p]));

function row(p, land) {
  // a name the map uses more than once (ATM, Client meet, a crew) gets its district as "near", so the box can tell them apart
  const near = nameCount[p.name] > 1 ? clean(p.district) : '';
  const name = p.layer === 'contact' && p.role ? `${clean(p.name)} (${clean(p.role)})` : clean(p.name);
  return [p.id, p.layer, LAYERS[p.layer], name, near, clean(p.district), f(land.x), f(land.y), f(land.z), f(p.x), f(p.y), f(p.z)].join('\t');
}
const head = (lines) => lines.map((l) => '# ' + l).join('\n') + '\n# id\tlayer\tlayer name\tname\tnear\tregion\tx\ty\tz (the landing)\tpin_x\tpin_y\tpin_z (the thing itself)\n';
const build = `HOOD ${map.build ?? '?'}`;

// the game's own names in the other languages its files carry (the map's i18n block: locale -> English -> theirs), per
// pin: id, locale, name, near, region; a row only where one of them differs from English. The locale is the .po file's
// name, which is also what the game sets TranslationServer to (scripts/core/loc.gd LOCALES: ko, pl, pt_BR, zh_TW...).
const I18N = map.i18n || {};
const tr = (loc, s) => clean((I18N[loc] || {})[s] || s);
const nameRows = [];
for (const l of map.layers.filter((x) => LAYERS[x.id])) {
  nameRows.push([`layer:${l.id}`, 'en', clean(l.n), '', ''].join('\t'));
  for (const loc of Object.keys(I18N).sort()) if (tr(loc, l.n) !== clean(l.n)) nameRows.push([`layer:${l.id}`, loc, tr(loc, l.n), '', ''].join('\t'));
}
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
write('mod/GamesOMG/names.tsv',
  `# GamesOMG Teleport for HOOD: the places' names in the game's own words for each language its files translate (${build}),\n` +
  '# from the map\'s i18n block (the game\'s .po files). First the box\'s headings: the map\'s layers in its order, in another language\n' +
  '# only where that block has the word. Written by tools/build-places.mjs. Do not hand-edit.\n' +
  '# id\tlocale\tname\tnear\tregion\n' + nameRows.join('\n') + '\n');

// one survey file -> per pin the landing it found: the pin itself when the survey stood on it out in the open (a taxi stop,
// an ATM, a street deal); else the pavement at its building's street door; else the nearest pavement; else the pin (indoors)
function read(file) {
  const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/).filter(Boolean);
  const cols = lines.shift().split('\t');
  const at = (c, k) => c[cols.indexOf(k)];
  const got = new Map();     // id -> {pin, door, street}
  const tried = new Map();   // id -> what each try said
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
  return { stood, tried };
}
const files = fs.readdirSync(path.join(here, 'data')).filter((n) => /^survey-\d{4}-\d\d-\d\d\.tsv$/.test(n)).sort();
if (!files.length) { console.error('no data/survey-<date>.tsv: nothing to take a landing from'); process.exit(1); }
const stood = new Map();     // id -> {x, y, z, kind, date}
const tried = new Map();
const where = new Map();     // id -> the pin as the latest survey that measured it had it
for (const n of files) {
  const date = n.slice(7, 17);
  const s = read(path.join(here, 'data', n));
  for (const [id, t] of s.tried) tried.set(id, (tried.get(id) || []).concat(t.map((x) => `${date} ${x}`)));
  for (const l of fs.readFileSync(path.join(here, 'data', `survey-${date}-list.tsv`), 'utf8').split(/\r?\n/)) {
    const c = l.split('\t');
    if (c.length >= 12 && !l.startsWith('#') && s.tried.has(c[0])) where.set(c[0], { x: +c[9], z: +c[11] });
  }
  for (const [id, l] of s.stood) {
    const had = stood.get(id);
    if (!had || redo.has(id)) { stood.set(id, { ...l, date }); if (had) console.log(`redone ${id}: ${f(had.x)} ${f(had.y)} ${f(had.z)} -> ${f(l.x)} ${f(l.y)} ${f(l.z)}`); continue; }
    const off = Math.hypot(l.x - had.x, l.y - had.y, l.z - had.z);
    console.log(`${off > 1 ? 'LOOK' : 'same'} ${id}: ${date} stood ${off.toFixed(2)} m from the ${had.date} landing, which stays`);
  }
}
const kept = pins.filter((p) => stood.has(p.id));
const missing = pins.filter((p) => !stood.has(p.id));
const gone = [...stood.keys()].filter((id) => !byId.has(id));

const count = {};
for (const p of kept) { const d = stood.get(p.id).date; count[d] = (count[d] || 0) + 1; }
write('mod/GamesOMG/places.tsv',
  head([`GamesOMG Teleport for HOOD: every pin of gamesomg.com/hood-map/ with a landing (${build}). Written by tools/build-places.mjs.`,
    `Surveyed in game ${Object.keys(count).sort().map((d) => `${d} (${count[d]})`).join(', ')}: ${kept.length} of ${pins.length} pins stood on by a live character (time, HP and dead/downed/ragdoll on every row).`,
    'Landing = where the character stood: the pin out in the open, else the pavement at its street door or nearest it, else the pin indoors. Do not hand-edit.']) +
  kept.map((p) => row(p, stood.get(p.id))).join('\n') + '\n');
const landings = {};
for (const p of kept) {
  const s = stood.get(p.id);
  landings[p.id] = { x: +f(s.x), y: +f(s.y), z: +f(s.z), kind: s.kind, ...(s.date !== files[0].slice(7, 17) && { surveyed: s.date }) };
}
write('data/landings.json', JSON.stringify({ game: 'HOOD', build: map.build, surveyed: files[0].slice(7, 17), landings }, null, 1) + '\n');

write('data/survey-list.tsv',
  head([`GamesOMG Teleport for HOOD: the survey's list, every pin of gamesomg.com/hood-map/ (${build}). Landing = the pin;`,
    'the survey looks for the pavement beside it. Written by tools/build-places.mjs. Do not hand-edit.']) +
  pins.map((p) => row(p, p)).join('\n') + '\n');
const moved = kept.filter((p) => where.has(p.id) && Math.hypot(where.get(p.id).x - p.x, where.get(p.id).z - p.z) > MOVED);
const short = [...missing, ...moved, ...CONTROLS.map((id) => byId.get(id)).filter((p) => p && !missing.includes(p) && !moved.includes(p))];
write('data/survey-new.tsv',
  head([`GamesOMG Teleport for HOOD: the next sitting's short list (${build}): ${missing.length} pins with no landing, ${moved.length} the map moved since`,
    `their survey, ${short.length - missing.length - moved.length} controls. Landing = the pin. Written by tools/build-places.mjs. Do not hand-edit.`]) +
  short.map((p) => row(p, p)).join('\n') + '\n');

console.log(`${kept.length} of ${pins.length} pins have a landing → mod/GamesOMG/places.tsv + data/landings.json; ${nameRows.length} name rows in ${Object.keys(I18N).length} languages → names.tsv`);
if (gone.length) console.log('surveyed, no longer on the map (dropped): ' + gone.join(', '));
for (const p of moved) console.log(`moved since its survey: ${p.id}  ${clean(p.name)}  pin ${f(where.get(p.id).x)} ${f(where.get(p.id).z)} -> ${f(p.x)} ${f(p.z)}; its landing stays, ${Math.hypot(stood.get(p.id).x - p.x, stood.get(p.id).z - p.z).toFixed(1)} m from the pin now`);
if (missing.length) console.log('no landing yet:\n' + missing.map((p) => `  ${p.id}  ${clean(p.name)}  [${(tried.get(p.id) || ['never surveyed']).join(', ')}]`).join('\n'));

if (sitePath) {
  const text = fs.readFileSync(sitePath, 'utf8');
  const eol = text.includes('\r\n') ? '\r\n' : '\n';
  const open = text.indexOf('"tp": {', text.indexOf('"config"'));
  if (open < 0) { console.error(sitePath + ': no "tp" block'); process.exit(1); }
  const rows = map.pins.filter((p) => landings[p.id]).map((p) => { const l = landings[p.id]; return `    "${p.id}": [${l.x},${l.y},${l.z}]`; });
  const out = text.slice(0, open) + '"tp": {' + eol + rows.join(',' + eol) + eol + '  }' + eol + '}' + eol;
  JSON.parse(out);
  fs.writeFileSync(sitePath, out);
  console.log(`${rows.length} Copy Teleport lines → ${sitePath} (its "note" names the survey: change that by hand)`);
}
