// map-check.mjs: the mod's list against gamesomg.com/hood-map/'s data. Reads, writes nothing.
//   node tests/map-check.mjs [hood-map.json or its URL] [--release] [--plant <name>]        default: the live map
// Fails on: a place the map no longer has, a pin that moved or was renamed since the list was built, a map pin that isn't
// listed, a landing far from its pin or different in data/landings.json, a language the map carries that names.tsv doesn't,
// any name that isn't the map's, and headings that aren't the map's layers in its order and words.
// PENDING: pins waiting for their in-game survey. They only warn here; with --release (release.ps1) they fail too.
// --plant breaks one thing in memory and must end in exit 1: leftover, moved, renamed, unlisted, landing, far, nolang, name, heading, headorder.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const PENDING = ['shop-pawn', 'shop-chop'];
const GAME_LOCALES = ['ru', 'es', 'zh_CN', 'zh_TW', 'pt_BR', 'ja', 'ko', 'de', 'fr', 'it', 'tr', 'pl'];   // scripts/core/loc.gd, build 27245245
const FAR = 25;   // metres, flat, landing to pin: the next farthest the surveys took is the Harbour Yard door, 17 m
const FAR_OK = { 'heist-industrial_warehouse': 45 };   // its pin is deep in a big warehouse and the landing is the street door, 42 m off

const top = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const args = process.argv.slice(2);
const plant = args.includes('--plant') ? args[args.indexOf('--plant') + 1] : '';
const release = args.includes('--release');
const src = args.find((a, i) => !a.startsWith('--') && args[i - 1] !== '--plant') || 'https://gamesomg.com/assets/data/hood-map.json';
const map = /^https?:/.test(src) ? await (await fetch(src)).json() : JSON.parse(fs.readFileSync(src, 'utf8'));
const tsv = (rel) => fs.readFileSync(path.join(top, rel), 'utf8').split(/\r?\n/).filter((l) => l && !l.startsWith('#')).map((l) => l.split('\t'));
let places = tsv('mod/GamesOMG/places.tsv');
let names = tsv('mod/GamesOMG/names.tsv');
const landings = JSON.parse(fs.readFileSync(path.join(top, 'data/landings.json'), 'utf8')).landings;

const PLANTS = {
  leftover: () => places.push(['gang-KastelHqFront', 'gang', 'Gang crews', 'Kastel crew', 'Kastel Row', 'Kastel Row', '-51.30', '0.05', '-19.00', '-51.30', '0.20', '-19.00']),
  moved: () => { map.pins.find((p) => p.id === 'taxi-carpimp').x += 2; },
  renamed: () => { map.pins.find((p) => p.id === 'shop-salvage').name = 'Scrap Yard'; },
  unlisted: () => { places = places.filter((r) => r[0] !== 'atm-ATM_Pizzeria'); },
  landing: () => { places.find((r) => r[0] === 'taxi-quay')[6] = '130.00'; },
  far: () => { const r = places.find((q) => q[0] === 'taxi-quay'); r[6] = '190.00'; landings['taxi-quay'].x = 190; },
  nolang: () => { names = names.filter((r) => r[1] !== 'ko'); },
  heading: () => { map.layers.find((l) => l.id === 'deal').n = 'Deals'; },
  headorder: () => { map.layers.reverse(); },
  name: () => { names.find((r) => r[1] === 'pl' && r[0] === 'sewer-gardener')[2] = 'Ogrodniczka'; },
};
if (plant) { if (!PLANTS[plant]) { console.error('--plant: ' + Object.keys(PLANTS).join(', ')); process.exit(2); } PLANTS[plant](); }

const fails = [];
const warns = [];
const clean = (s) => String(s ?? '').replace(/[\t\r\n]+/g, ' ').trim();
const pins = new Map(map.pins.map((p) => [p.id, p]));
const listed = new Set(places.map((r) => r[0]));
const full = (p, t = (s) => s) => (p.layer === 'contact' && p.role ? `${clean(t(p.name))} (${clean(t(p.role))})` : clean(t(p.name)));

for (const r of places) {
  const p = pins.get(r[0]);
  if (!p) { fails.push(`${r[0]} (${r[3]}): not on the map any more`); continue; }
  if (Math.hypot(p.x - r[9], p.y - r[10], p.z - r[11]) > 0.011) fails.push(`${r[0]}: the map's pin is at ${p.x} ${p.y} ${p.z}, the list has ${r.slice(9).join(' ')}`);
  if (full(p) !== r[3]) fails.push(`${r[0]}: the map calls it "${full(p)}", the list "${r[3]}"`);
  if (clean(p.district) !== r[5]) fails.push(`${r[0]}: district "${clean(p.district)}" on the map, "${r[5]}" in the list`);
  const l = landings[r[0]];
  if (!l || Math.hypot(l.x - r[6], l.y - r[7], l.z - r[8]) > 0.011) fails.push(`${r[0]}: its landing is not data/landings.json's`);
  const off = Math.hypot(p.x - r[6], p.z - r[8]);
  if (off > (FAR_OK[r[0]] ?? FAR)) fails.push(`${r[0]}: the landing is ${off.toFixed(0)} m from the pin`);
}
for (const p of map.pins) {
  if (listed.has(p.id)) { if (PENDING.includes(p.id)) fails.push(`${p.id} is listed now: take it out of PENDING in tests/map-check.mjs`); continue; }
  (PENDING.includes(p.id) && !release ? warns : fails).push(`${p.id} (${p.name}): on the map, not in the list${PENDING.includes(p.id) ? ', waiting for its survey' : ''}`);
}
const have = new Map(names.map((r) => [r[0] + ' ' + r[1], r]));
const perLang = {};
for (const loc of new Set([...GAME_LOCALES, ...Object.keys(map.i18n)])) {
  const t = (s) => (map.i18n[loc] || {})[s] || s;
  if (!GAME_LOCALES.includes(loc)) fails.push(`${loc}: on the map, not a language this check knows the game has: look in the game's scripts/core/loc.gd`);
  if (!map.i18n[loc]) fails.push(`${loc}: the game has it, the map's names don't`);
  perLang[loc] = names.filter((r) => r[1] === loc && listed.has(r[0])).length;
  if (!perLang[loc]) fails.push(`${loc}: no names in names.tsv`);
  for (const p of map.pins) {
    const want = full(p, t);
    const got = have.get(p.id + ' ' + loc)?.[2] ?? full(p);
    if (got !== want && perLang[loc]) fails.push(`${p.id} in ${loc}: "${want}" on the map, "${got}" in names.tsv`);
  }
}
const heads = names.filter((r) => r[0].startsWith('layer:')).map((r) => `${r[0].slice(6)} ${r[1]} ${r[2]}`).join(' | ');
const wantHeads = map.layers.flatMap((l) => [`${l.id} en ${l.n}`, ...Object.keys(map.i18n).sort().filter((loc) => map.i18n[loc][l.n] && map.i18n[loc][l.n] !== l.n).map((loc) => `${l.id} ${loc} ${map.i18n[loc][l.n]}`)]).join(' | ');
if (heads !== wantHeads) fails.push(`the box's headings are not the map's layers: "${heads}" against "${wantHeads}"`);
for (const r of places) if (!map.layers.some((l) => l.id === r[1])) fails.push(`${r[0]}: its layer "${r[1]}" has no heading on the map`);
for (const r of names) if (!r[0].startsWith('layer:') && !pins.has(r[0])) fails.push(`names.tsv: ${r[0]} is not on the map`);

console.log(`map check: ${places.length} places against ${map.pins.length} pins (HOOD ${map.version}, build ${map.build}); names ${Object.entries(perLang).map(([l, n]) => `${l} ${n}`).join(', ')}`);
for (const w of warns) console.log('WARN ' + w);
for (const x of fails) console.log('FAIL ' + x);
if (!fails.length) console.log('PASS the list matches the map');
process.exitCode = fails.length ? 1 : 0;   // not process.exit(): after a fetch, Node on Windows can crash in it
