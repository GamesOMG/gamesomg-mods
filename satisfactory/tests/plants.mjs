// Defects put in on purpose (run.mjs --plant): each breaks one thing the tests say they check. `red` is the line that must appear.
const ROW = 'GOMGRowText.h', STORE = 'GOMGStore.cpp', PLACES = 'GOMGPlaces.cpp';
export const PLANTS = [
  { name: "1.1.1's row: what doesn't fit beside the name is cut, front first", red: "a row that doesn't say all it must",
    change: { [ROW]: [['\t\t// beside the name: only when all of the words fit', `\t\t{
			FString Ln = Join(What, Dist);
			int32 Cut;
			while (SmallFont(Ln) > SideMax && (Cut = Ln.Find(Sep)) != INDEX_NONE) Ln = Ln.Mid(Cut + FCString::Strlen(Sep));
			L.Side = Ln; L.NameW = Room(Ln);
			return L;
		}
		// beside the name: only when all of the words fit`]] } },
  { name: 'the height goes when the name needs the room', red: 'how far up or down went',
    change: { [ROW]: [['L.Under = bBoth ? What : Join(What, Height);', 'L.Under = What;']] } },
  { name: "an item the game can't name comes out as ?", red: "blank when the game can't give the class",
    change: { [PLACES]: [['return FText::FromString(GOMG_PATHS[PathIndex].English);', 'return FText::FromString(TEXT("?"));']] } },
  { name: 'a pod that needs power says it opens free', red: "a pod that needs power doesn't say how much",
    change: { [PLACES]: [['if (P.Aux0 == 2)\n', 'if (P.Aux0 == 3)\n']] } },
  { name: 'a tape without its name', red: 'a row with no name',
    change: { [PLACES]: [['if (Key == TEXT("tapes")) return PathName(P.Aux1, true);', 'if (Key == TEXT("tapes")) return FText();']] } },
  { name: 'a search only finds words in the row\'s own order', red: "a hard drive isn't found by its words",
    change: { [ROW]: [['for (const FString& W : Words) if (!Text.Contains(W)) return false;\n\t\treturn true;', 'return Text.Contains(Search);']] } },
  { name: "a search knows small letters only from A to Z", red: 'capitals count in Russian',
    change: { [ROW]: [['return FText::FromString(S).ToLower().ToString();', 'return S.ToLower();']] } },
  { name: 'a second death is ignored', red: "a second death doesn't replace the first",
    change: { [STORE]: [['if (!IsPlace(Spot)) return false;\n\t\tW.bDied', 'if (!IsPlace(Spot) || W.bDied) return false;\n\t\tW.bDied']] } },
  { name: 'going back leaves the death', red: "going back doesn't clear the death",
    change: { [STORE]: [['if (Trip == ETrip::Death) { ForgetDeath(W); return; }', 'if (Trip == ETrip::Death) return;']] } },
  { name: 'the trip to where you died takes the Return spot', red: 'the old Return spot is lost by the trip to where you died',
    change: { [STORE]: [['if (Trip == ETrip::Death) { ForgetDeath(W); return; }', 'if (Trip == ETrip::Death) ForgetDeath(W);']] } },
  { name: "another world shows this one's death", red: 'a death in one world shows in another',
    change: { [STORE]: [['\t\tW.bDied = true;\n', '\t\tW.bDied = true;\n\t\tfor (auto& P : GWorlds) P.Value.bDied = true;\n']] } },
  { name: 'a death is never written', red: "a death doesn't survive leaving and loading the world",
    change: { [STORE]: [['\t\t\tif (W.bDied)\n', '\t\t\tif (false)\n']] } },
  { name: 'a damaged death counts as one', red: 'a damaged death is taken for one',
    change: { [STORE]: [['FVector Spot, Things;', 'FVector Spot(0, 0, 0), Things;'], ['&& ReadPoint(*D, TEXT("spot"), Spot))', '&& (ReadPoint(*D, TEXT("spot"), Spot) || true))']] } },
  { name: "1.1.1's ticks aren't read", red: "1.1.1's file: ticks",
    change: { [STORE]: [['\t\t\t\tStringSet(*WO, TEXT("found"), W.Found);\n', '']] } },
  { name: 'the file moves to version 3', red: "the file's version moved",
    change: { 'GOMGStore.h': [['FileVersion = 2,', 'FileVersion = 3,']] } },
];
