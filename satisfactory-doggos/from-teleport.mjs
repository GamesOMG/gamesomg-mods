// The doggo half of this mod is GamesOMG Teleport for Satisfactory 1.3.0's, the version that was played: the same files with other
// names, so that both mods can be in one game (Unreal takes no two classes of one name, and Linux no two libraries' functions).
//   node from-teleport.mjs <gamesomg-mods checkout>/satisfactory           writes the files below from it
//   node from-teleport.mjs <…>/satisfactory --check                        says whether they still are the same code
// What isn't here is this mod's own: the window, the key, the settings file, the names' table.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const from = process.argv[2], check = process.argv.includes('--check');
if (!from || !existsSync(join(from, 'GamesOMGTeleport'))) { console.error('where is the satisfactory folder of gamesomg-mods?'); process.exit(2); }
const SRC = join(from, 'GamesOMGTeleport', 'Source', 'GamesOMGTeleport');
const OUT = join(dirname(fileURLToPath(import.meta.url)), 'GamesOMGDoggos', 'Source', 'GamesOMGDoggos');

// longest first where one name holds another
const NAMES = [
  ['GamesOMG Teleport for Satisfactory', 'Doggo Recall for Satisfactory'],
  ['satisfactory/tests runs all three outside the game, over a made-up world.', "GamesOMG Teleport's own tests run these files outside the game, over a made-up world."],
  ['FGamesOMGTeleportModule', 'FGamesOMGDoggosModule'], ['GamesOMGTeleportModule.h', 'GamesOMGDoggosModule.h'], ['LogGamesOMGTeleport', 'LogGamesOMGDoggos'],
  ['GAMESOMGTELEPORT_API', 'GAMESOMGDOGGOS_API'], ['GamesOMGTeleport', 'GamesOMGDoggos'],
  ['GOMGDoggoRCO.generated.h', 'GamesOMGDoggosRCO.generated.h'], ['UGOMGDoggoRCO', 'UGamesOMGDoggosRCO'], ['GOMGDoggoRCO.h', 'GamesOMGDoggosRCO.h'],
  ['FGOMGDoggo', 'FGamesOMGDoggo'], ['EGOMGBring', 'EGamesOMGBring'], ['EGOMGIcon', 'EGDoggoIcon'],
  ['GOMGDoggosClient', 'GDoggosClient'], ['GOMGDoggoText', 'GDoggoText'], ['GOMGDoggos', 'GDoggos'],
  ['GOMGClient', 'GDoggoClient'], ['GOMGPlaces', 'GDoggoNames'], ['GOMGRowText', 'GDoggoRows'], ['GOMGRows', 'GDoggoRows'],
  ['GOMGTheme', 'GDoggoTheme'], ['GOMGArt', 'GDoggoArt'], ['GOMGStore::Clean', 'GDoggoNames::Clean'], ['GOMGStore.h', 'GDoggoNames.h'],
  ["   // about 45 degrees, as for your own landings (not GOMGServer.cpp's name for it: Unreal compiles the two as one file)", '   // about 45 degrees'],
  ['SCENE_QUERY_STAT(GOMGDoggo)', 'SCENE_QUERY_STAT(GamesOMGDoggos)'],
];
// what had to differ, each said once: [file, as it stands in 1.3.0 after the names, as it is here]
const CHANGES = {
  'Private/GDoggos.cpp': [
    ['	const int64 KnowsDoggos[3] = { 1, 3, 0 };', '	const int64 KnowsDoggos[3] = { 1, 0, 0 };'],
    ['so there\'s no Doggos heading"));', 'so there\'s no list"));'],
  ],
  'Private/GDoggosClient.cpp': [
    ['		if (GBringing.Id || GDoggoClient::IsBusy()) {', '		if (GBringing.Id) {'],
    ['		// a teleport of yours holds you in the air over there: that first\n', ''],
    ['	TArray<FGamesOMGDoggo> GList, GComing;   // what the panel shows; what of the next one has arrived\n', '	TArray<FGamesOMGDoggo> GList, GComing;   // what the window shows; what of the next one has arrived\n	bool GHasList = false;                  // one has arrived, an empty one too\n'],
    ['		GList.Reset();\n		GComing.Reset();\n		GBringing = FBringing();', '		GList.Reset();\n		GComing.Reset();\n		GHasList = false;\n		GBringing = FBringing();'],
    ['	const TArray<FGamesOMGDoggo>& List() { return GList; }', '	const TArray<FGamesOMGDoggo>& List() { return GList; }\n	bool HasList() { return GHasList; }\n	bool CanAsk() { return DoggoRco() != nullptr; }'],
    ['		const bool bNew = Differs(GList, GComing);', '		const bool bNew = !GHasList || Differs(GList, GComing);\n		GHasList = true;'],
  ],
  'Private/GDoggos.h': [
    [`// Doggo Recall for Satisfactory: the Doggos heading. Every tamed Lizard Doggo in the world by name, and a "Bring here" button
// that puts that one on the ground beside you.`, `// Doggo Recall for Satisfactory: every tamed Lizard Doggo in the world by name, and a "Bring here" button that puts that one on
// the ground beside you.`],
    ['	const TArray<FGamesOMGDoggo>& List();              // empty when the server doesn\'t send one', '	const TArray<FGamesOMGDoggo>& List();          // empty when the server doesn\'t send one\n	bool HasList();                                // a list has come, even an empty one\n	bool CanAsk();                                 // whoever runs the game has the mod and will answer'],
    ['	void Ask();                                    // at the opening of the panel', '	void Ask();                                    // at the opening of the window'],
  ],
  'Private/GDoggoText.h': [
    ['"This server has teleporting off for guests."', '"This server has bringing doggos off for guests."'],
  ],
  'Public/GamesOMGDoggosRCO.h': [
    [`// It is an object of its own, not three more calls on UGOMGTeleportRCO, for the versions before it: Unreal numbers a network
// object's calls, so new ones there would move the old ones' numbers and a 1.2 player could no longer teleport on this server.
// And a game that doesn't know this class may not be sent one: ShouldRegister… says no to the game's own "every class for
// everybody", and GDoggos::RegisterPlayers hands it out, player by player. No object, no list, so no Doggos heading.
`, `// A game that doesn't know this class may not be sent one: ShouldRegister… says no to the game's own "every class for everybody",
// and GDoggos::RegisterPlayers hands it out, player by player. No object, no list.
`],
  ],
  'Private/GamesOMGDoggosRCO.cpp': [],
  'Private/GDoggoTheme.h': [
    [/^\/\/ Doggo Recall for Satisfactory 1\.1\.0: how the panel looks[\s\S]*?(?=#pragma once)/, `// Doggo Recall for Satisfactory: how the window looks: GamesOMG Teleport's colours, sizes, mark and icons, and the game's own
// font. Font(Px) takes pixels at 1080p; Slate's sizes are points at 96 DPI.
`],
  ],
  'Private/GDoggoTheme.cpp': [],
  'Private/GDoggoRows.h': [],
};
const IN = {
  'Public/GamesOMGDoggosRCO.h': 'Public/GOMGDoggoRCO.h', 'Private/GamesOMGDoggosRCO.cpp': 'Private/GOMGDoggoRCO.cpp',
  'Private/GDoggos.h': 'Private/GOMGDoggos.h', 'Private/GDoggos.cpp': 'Private/GOMGDoggos.cpp', 'Private/GDoggosClient.cpp': 'Private/GOMGDoggosClient.cpp',
  'Private/GDoggoText.h': 'Private/GOMGDoggoText.h', 'Private/GDoggoRows.h': 'Private/GOMGRowText.h',
  'Private/GDoggoTheme.h': 'Private/GOMGTheme.h', 'Private/GDoggoTheme.cpp': 'Private/GOMGTheme.cpp',
};

// the names' table: for "in Rocky Desert" the mod needs each map place's region and where it is, and nothing else of it
function regions() {
  const t = readFileSync(join(SRC, 'Private/GOMGPlaces.inl'), 'utf8').replace(/\r\n/g, '\n');
  const regs = t.slice(t.indexOf('GOMG_REGIONS[] = {')).split('\n};')[0].split('\n').slice(1);
  const places = [...t.slice(t.indexOf('GOMG_PLACES[] = {')).matchAll(/^\t\{ "[0-9a-f]{8}", -?\d+, (-?\d+), (-?\d+), (-?\d+),/gm)].filter((m) => +m[1] >= 0).map((m) => `{${m[1]},${m[2]},${m[3]}}`);
  const rows = [];
  for (let i = 0; i < places.length; i += 8) rows.push('\t' + places.slice(i, i + 8).join(', ') + ',');
  return `// GENERATED by from-teleport.mjs from GamesOMG Teleport's place list (the GamesOMG Satisfactory map data). Do not edit by hand.
// ${regs.length} regions, ${places.length} map places that say which region a spot is in: region, X, Y (world cm).
static const FGDoggoRegionDef GDOGGO_REGIONS[] = {
${regs.join('\n')}
};
static const FGDoggoRegionPoint GDOGGO_POINTS[] = {
${rows.join('\n')}
};
`;
}
function art() {
  const hex = (f) => { const b = readFileSync(join(OUT, '..', '..', '..', 'art', f)), l = []; for (let i = 0; i < b.length; i += 24) l.push('\t' + [...b.subarray(i, i + 24)].map((v) => '0x' + v.toString(16).padStart(2, '0')).join(', ') + ','); return l.join('\n'); };
  return `// GENERATED by from-teleport.mjs from art/mark.png and art/icons.png. Do not edit by hand.
static const uint8 GOMG_MARK_PNG[] = {
${hex('mark.png')}
};
static const uint8 GOMG_ICONS_PNG[] = {
${hex('icons.png')}
};
`;
}

let bad = 0;
const put = (f, t) => {
  const p = join(OUT, f);
  if (!check) { writeFileSync(p, t); console.log('wrote', f); return; }
  const same = existsSync(p) && readFileSync(p, 'utf8').replace(/\r\n/g, '\n') === t;
  console.log(same ? 'same   ' : 'DIFFERS', f);
  if (!same) bad = 1;
};
for (const [out, src] of Object.entries(IN)) {
  let t = readFileSync(join(SRC, src), 'utf8').replace(/\r\n/g, '\n');
  for (const [a, b] of NAMES) t = t.split(a).join(b);
  for (const [a, b] of CHANGES[out]) { if (a instanceof RegExp ? !a.test(t) : t.split(a).length !== 2) throw new Error(`${out}: ${t.split(a).length - 1} of\n${a}`); t = t.replace(a, () => b); }
  if (/GOMGTeleport|GOMGStore|\bU?F?E?GOMG[A-Z][a-z]/.test(t.replace(/^\s*\/\/.*$/gm, ''))) throw new Error(`${out}: a name of the big mod is left: ${t.match(/.*(GOMGTeleport|GOMGStore|\bU?F?E?GOMG[A-Z][a-z]).*/)[0]}`);
  put(out, t);
}
put('Private/GDoggoRegions.inl', regions());
put('Private/GDoggoArt.inl', art());
process.exit(bad);
