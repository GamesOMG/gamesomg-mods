// What a row says, what a save keeps, and what a death leaves, run on the mod's own source (GOMGRowText.h, GOMGPlaces.cpp,
// GOMGStore.cpp, GOMGStoreTest.cpp) with the game's names in every language and its own font's widths. run.mjs builds and runs it.
#include "ue_shim.h"
#include "GOMGPlaces.h"
#include "GOMGRowText.h"
#include "GOMGStore.h"
#include "GOMGStoreTest.cpp"

#include <fcntl.h>
#include <io.h>
#include <set>

namespace
{
	int32 Fails = 0, Checks = 0;
	std::map<std::wstring, int32> Seen;   // the same failure over thousands of rows: the first few, then a count
	void Fail(const std::wstring& What, const FString& Where)
	{
		++Fails;
		if (++Seen[What] <= 3) std::fwprintf(stdout, L"  FAIL %s: %s\n", What.c_str(), *Where);
	}
	bool Ok(bool b, const wchar_t* What, const FString& Where = FString()) { ++Checks; if (!b) Fail(What, Where); return b; }

	// ── the game's font: how wide each letter draws at the panel's two row sizes, rounded up to the wider of hinted and unhinted ──
	std::unordered_map<uint32, std::pair<float, float>> Wide;   // code point → at 12 px, at 15 px
	std::set<uint32> NoWidth;
	std::vector<uint32> Points(const std::wstring& S)
	{
		std::vector<uint32> O;
		for (size_t i = 0; i < S.size(); ++i)
		{
			uint32 C = S[i];
			if (C >= 0xD800 && C < 0xDC00 && i + 1 < S.size()) C = 0x10000 + ((C - 0xD800) << 10) + (S[++i] - 0xDC00);
			O.push_back(C);
		}
		return O;
	}
	float One(uint32 C, bool bBig) { auto W = Wide.find(C); if (W == Wide.end()) { NoWidth.insert(C); return bBig ? 15.f : 12.f; } return bBig ? W->second.second : W->second.first; }
	float Measure(const FString& S, bool bBig) { float T = 0; for (uint32 C : Points(S.S)) T += One(C, bBig); return T; }
	float Small(const FString& S) { return Measure(S, false); }
	float Big(const FString& S) { return Measure(S, true); }

	bool Breaks(uint32 C) { return C == ' ' || (C >= 0x2E80 && C < 0xFB00) || (C >= 0x0E00 && C < 0x0E80) || C >= 0x20000; }   // CJK and Thai break between letters
	/** How many lines a text takes in a width, the way the panel wraps it: at spaces, else (AllowPerCharacterWrapping) anywhere */
	int32 LinesIn(const FString& S, float Max, bool bBig)
	{
		const std::vector<uint32> P = Points(S.S);
		int32 Lines = 1; float X = 0, Word = 0;
		for (size_t i = 0; i < P.size(); ++i)
		{
			const float W = One(P[i], bBig) * GOMGRows::Slack;
			if (P[i] == ' ') { X += Word + W; Word = 0; if (X > Max) { ++Lines; X = 0; } continue; }
			if (Breaks(P[i])) { X += Word; Word = 0; if (X + W > Max) { ++Lines; X = 0; } X += W; continue; }
			Word += W;
			if (X > 0 && X + Word > Max) { ++Lines; X = 0; }
			if (Word > Max) { ++Lines; Word = W; }
		}
		return Lines;
	}

	const TCHAR* const NoLanding = TEXT("no checked landing yet");

	// SGOMGPanel.cpp's PlaceName and PlaceWords, line for line (that file needs the engine; run.mjs fails if these drift apart)
	// >>> PlaceName
	FString PlaceName(int32 i)
	{
		const FGOMGPlaceDef& P = GOMGPlaces::Get(i);
		if (GOMGPlaces::IsNamed(i)) return GOMGPlaces::PlaceDetail(i).ToString();
		const FText Region = GOMGPlaces::RegionName(P.Region);
		return (Region.IsEmpty() ? GOMGPlaces::CatName(P.Cat) : Region).ToString();
	}
	// <<< PlaceName
	using GOMGRows::Join;
	// >>> PlaceWords
	FString PlaceWords(int32 i, bool bMixed)
	{
		const FGOMGPlaceDef& P = GOMGPlaces::Get(i);
		const bool bNamed = GOMGPlaces::IsNamed(i);
		FString W = bNamed ? GOMGPlaces::RegionName(P.Region).ToString() : GOMGPlaces::PlaceDetail(i).ToString();
		if (bMixed && !bNamed) W = Join(GOMGPlaces::CatName(P.Cat).ToString(), W);
		return GOMGPlaces::HasNoLanding(i) ? Join(W, TEXT("no checked landing yet")) : W;
	}
	// <<< PlaceWords

	bool IsPod(int32 i) { return GOMGPlaces::TickOf(i) == EGOMGTick::DropPod; }

	void Rows(bool bPrint)
	{
		int32 Rows = 0, Places = 0, Longest = 0, LongName = 0;
		std::wstring LongestAt, LongNameAt;
		const int32 Depths[] = { 0, 1, 2, 3 };
		struct FTrip { const TCHAR* Dist; const TCHAR* Height; };
		const FTrip Trips[] = { { TEXT(""), TEXT("") }, { TEXT("8 m"), TEXT("240 m above you") }, { TEXT("888 m"), TEXT("") }, { TEXT("1.2 km"), TEXT("") }, { TEXT("10.8 km"), TEXT("") } };
		std::vector<std::wstring> Langs;
		// a planted defect shows in a handful of languages as well as in all
		const std::set<std::wstring> Few = { L"en-US", L"de", L"fr", L"ru", L"ar", L"ja" };
		for (const auto& L : Game().Names) if (bPrint || Few.count(L.first)) Langs.push_back(L.first);
		for (const std::wstring& Lang : Langs)
		{
			Game().Lang = Lang;
			std::map<FString, float> MemoS, MemoB;
			auto MS = [&](const FString& S) { auto F = MemoS.find(S); if (F != MemoS.end() && F->first.S == S.S) return F->second; const float W = Small(S); MemoS[S] = W; return W; };
			auto MB = [&](const FString& S) { auto F = MemoB.find(S); if (F != MemoB.end() && F->first.S == S.S) return F->second; const float W = Big(S); MemoB[S] = W; return W; };
			std::set<std::wstring> Done;   // two rows that say the same are laid out once
			for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
			{
				const FGOMGPlaceDef& P = GOMGPlaces::Get(i);
				const FString Key = GOMGPlaces::Cat(P.Cat).Key;
				const FString Id = FString(Lang) + TEXT(" ") + GOMGPlaces::IdOf(i) + TEXT(" ") + Key;
				const FString Name = PlaceName(i), Detail = GOMGPlaces::PlaceDetail(i).ToString();
				// nothing blank, nothing unknown
				Ok(!Name.TrimStartAndEnd().IsEmpty(), L"a row with no name", Id);
				const bool bSays = IsPod(i) || GOMGPlaces::IsNamed(i) || (GOMGPlaces::Cat(P.Cat).Group >= 3 && Key != TEXT("start"));
				if (bSays) Ok(!Detail.TrimStartAndEnd().IsEmpty(), L"a place that says nothing about itself", Id);
				Ok(!Detail.Contains(TEXT("?")) && !Name.Contains(TEXT("?")), L"a name that came out as ?", Id + TEXT(" ") + Detail);
				// the need itself: how many of what, or the power, or that it opens free
				if (IsPod(i))
				{
					const FString Item = GOMGPlaces::PathName(P.Aux1, false).ToString();
					if (P.Aux0 == 1) Ok(P.Aux2 > 0 && !Item.IsEmpty() && Detail.S == FText::AsNumber(P.Aux2).ToString().S + L" × " + Item.S, L"a pod that needs items doesn't say how many of what", Id + TEXT(": ") + Detail);
					else if (P.Aux0 == 2) Ok(P.Aux2 > 0 && Detail.Contains(TEXT(" MW")), L"a pod that needs power doesn't say how much", Id + TEXT(": ") + Detail);
					else Ok(Detail.S == L"Opens free", L"a free pod doesn't say so", Id);
				}
				if (GOMGPlaces::IsStack(i)) Ok(P.Aux2 > 0 && GOMGPlaces::StackActor(i) != nullptr && Detail.S.find(GOMGPlaces::PathName(P.Aux1, false).ToString().S) != std::wstring::npos, L"a stack without its item or amount", Id);
				++Places;
				if (!Done.insert(Key.S + L"|" + Name.S + L"|" + PlaceWords(i, true).S).second) continue;
				for (const int32 Depth : Depths)
				{
					const FString Words = PlaceWords(i, Depth < 2);
					const float Indent = Depth >= 3 ? 42.f : Depth == 2 ? 30.f : Depth == 1 ? 12.f : 0.f;
					for (const FTrip& T : Trips)
					{
						++Rows;
						const GOMGRows::FLook L = GOMGRows::Lay(Name, Words, IsPod(i) || GOMGPlaces::IsNamed(i), T.Dist, T.Height, 6 + Indent + 28, true, MB, MS);
						const FString At = Id + TEXT(" depth ") + FString(std::to_wstring(Depth)) + TEXT(" ") + T.Dist + TEXT(": [") + L.Side + TEXT("] [") + L.Under + TEXT("] wanted [") + Words + TEXT("]");
						// the words, whole, in one place or the other, and the layer in front where layers mix
						const bool bThere = Words.IsEmpty() || L.Under.S.rfind(Words.S, 0) == 0 || L.Side.S.rfind(Words.S, 0) == 0;
						Ok(bThere, L"a row that doesn't say all it must", At);
						if (IsPod(i)) Ok(L.Under.S.find(Detail.S) != std::wstring::npos, L"a hard drive's need isn't on its own line", At);
						if (Depth < 2 && !GOMGPlaces::IsNamed(i)) Ok((L.Side + L.Under).S.find(GOMGPlaces::CatName(P.Cat).ToString().S) != std::wstring::npos, L"a mixed list's row doesn't say what it is", At);
						if (GOMGPlaces::HasNoLanding(i)) Ok((L.Side + L.Under).S.find(NoLanding) != std::wstring::npos, L"a place with no landing doesn't say so", At);
						// what's drawn beside the name fits beside it, and the name has room; the distance is only ever dropped whole
						const float MainW = GOMGRows::InnerW - GOMGRows::ScrollW - (34 + Indent) - GOMGRows::NoteW;
						Ok(L.Side.IsEmpty() || MS(L.Side) <= MainW * GOMGRows::SideShare, L"the text beside the name is too wide", At);
						Ok(L.NameW >= 80 && L.NameW + (L.Side.IsEmpty() ? 0 : MS(L.Side) + 16) <= MainW + .5f, L"the name and the text beside it don't fit in the row", At);
						Ok(FString(T.Dist).IsEmpty() || L.Side.S.find(T.Dist) != std::wstring::npos, L"the distance went", At);
						Ok(FString(T.Height).IsEmpty() || (L.Side + L.Under).S.find(T.Height) != std::wstring::npos, L"how far up or down went", At);
						// wrapped, it stays a row you can read at a glance
						const int32 NL = LinesIn(Name, L.NameW, true), UL = L.Under.IsEmpty() ? 0 : LinesIn(L.Under, L.UnderW, false);
						if (UL > Longest) { Longest = UL; LongestAt = At.S; }
						if (NL > LongName) { LongName = NL; LongNameAt = At.S; }
						Ok(UL <= 4 && NL <= 4, L"a row longer than four lines of one thing", At);   // Estonian calls a Rotor a whole sentence
					}
				}
			}
		}
		Ok(NoWidth.empty(), L"letters with no width in widths.tsv (make it again)", FString(std::to_wstring(NoWidth.size())));
		if (bPrint)
		{
			std::fwprintf(stdout, L"  %zu languages, %d names and needs read, %d different rows laid out; longest line under a name: %d lines (%s)\n", Langs.size(), Places, Rows, Longest, LongestAt.c_str());
			std::fwprintf(stdout, L"  longest name: %d lines (%s)\n", LongName, LongNameAt.c_str());
		}
		Game().Lang = L"en-US";
	}

	/** Last, because the mod remembers a class it couldn't have: no class to be had gives the English names, never a blank */
	void NoClasses()
	{
		Game().Lang = L"de";
		GClassesLoad = false;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
			if (IsPod(i) || GOMGPlaces::IsNamed(i)) Ok(!GOMGPlaces::PlaceDetail(i).IsEmpty() && !GOMGPlaces::PlaceDetail(i).ToString().Contains(TEXT("?")), L"blank when the game can't give the class", GOMGPlaces::IdOf(i));
		const int32 Frames = GOMGPlaces::FindById(TEXT("f2acb4d4"));
		Ok(GOMGPlaces::PlaceDetail(Frames).ToString().S == L"5 × Modular Frame", L"the English name when the class is gone", GOMGPlaces::PlaceDetail(Frames).ToString());
		GClassesLoad = true;
	}

	void Search()
	{
		Game().Lang = L"en-US";
		auto Hits = [](const TCHAR* What, bool bStacks) { int32 N = 0; for (int32 i = 0; i < GOMGPlaces::Num(); ++i) if (GOMGPlaces::IsStack(i) == bStacks && GOMGPlaces::PlaceSearchText(i).ToString().Contains(What)) ++N; return N; };
		Ok(Hits(TEXT("computer"), true) > 0, L"search: no stack for \"computer\"");
		Ok(Hits(TEXT("heavy modular frame"), true) > 0, L"search: no stack for \"heavy modular frame\"");
		Ok(Hits(TEXT("computer"), false) > 0, L"search: no hard drive that needs a computer");
		// every word, in any order: the hard drives among a hundred stacks of the same part
		auto Finds = [](const TCHAR* What, const TCHAR* Id) { return GOMGRows::Matches(GOMGPlaces::PlaceSearchText(GOMGPlaces::FindById(Id)).ToString(), What); };
		for (const TCHAR* What : { TEXT("hard drive modular frame"), TEXT("modular frame hard drive"), TEXT("5 modular  frame"), TEXT("modular frame"), TEXT("f2acb4d4"), TEXT("") })
			Ok(Finds(What, TEXT("f2acb4d4")), L"search: a hard drive isn't found by its words", What);
		Ok(!Finds(TEXT("hard drive modular frame rotor"), TEXT("f2acb4d4")), L"search: a word that isn't there still matches");
		Game().Lang = L"de";
		if (Game().Names.count(L"de")) Ok(Hits(TEXT("computer"), true) > 0 && Hits(TEXT("schwerer"), true) > 0, L"search: no stack by its German name");
		// capitals in other alphabets: typed small, it finds the name the game writes with a capital
		Game().Lang = L"ru";
		if (Game().Names.count(L"ru"))
			Ok(GOMGRows::Matches(GOMGPlaces::PlaceSearchText(GOMGPlaces::FindById(TEXT("f2acb4d4"))).ToString(), GOMGRows::Lower(TEXT("жёсткий модульный КАРКАС"))), L"search: capitals count in Russian");
		Game().Lang = L"en-US";
	}

	// ── the places file: what 1.1.1 wrote still reads, what we write 1.1.1 still reads, and a death is kept as it should be ──
	const TCHAR* const PlacesPath = TEXT("Saved/GamesOMGTeleport/places.json");

	FString Played111()   // a file as 1.1.1 writes it: ticks, notes, saved places, folds, a layer ticked on
	{
		return TEXT("{\"version\":2,\"settings\":{\"panelKey\":\"F9\",\"backKey\":\"F8\",\"closeAfterTeleport\":true,\"clickTeleports\":false,\"textSize\":120,\"side\":\"left\",\"opacity\":90,\"hideFound\":false,\"sort\":\"near\",")
			TEXT("\"flipped\":[\"g:1\",\"l:pod\",\"l:tapes\"],\"on\":[\"somersloop\",\"pod\"]},\"worlds\":{\"Test World\":{\"found\":[\"5a804216\",\"f2acb4d4\",\"ce7edb04\"],")
			TEXT("\"back\":{\"x\":100,\"y\":200,\"z\":300,\"yaw\":45,\"n\":\"Iron Ore, Grass Fields\"},\"saved\":[{\"n\":\"Main base\",\"x\":1000,\"y\":2000,\"z\":300,\"yaw\":90,\"fav\":true,\"note\":\"Coal next door\"},")
			TEXT("{\"n\":\"The sloop\",\"x\":5,\"y\":6,\"z\":7,\"yaw\":0,\"pin\":\"5a804216\"}],\"recent\":[{\"n\":\"Hard Drive, Grass Fields\",\"x\":9,\"y\":9,\"z\":9,\"yaw\":0}],\"notes\":{\"f2acb4d4\":\"Locked\"}},")
			TEXT("\"Other World\":{\"found\":[\"401076a2\"],\"saved\":[],\"recent\":[]}}}");
	}

	void Store()
	{
		using namespace GOMGStore;
		int32 V = 0;
		ResetForTest();
		Ok(FromJson(Played111(), V) && V == 2, L"1.1.1's file doesn't read");
		auto Same = [](const wchar_t* When)
		{
			const std::wstring T = When;
			FGOMGWorld& W = World(TEXT("Test World"));
			Ok(W.Found.Num() == 3 && W.Found.Contains(TEXT("5a804216")) && W.Found.Contains(TEXT("f2acb4d4")) && W.Found.Contains(TEXT("ce7edb04")), (T + L": ticks").c_str());
			Ok(W.Saved.Num() == 2 && W.Saved[0].Name == TEXT("Main base") && W.Saved[0].bFav && W.Saved[0].Note == TEXT("Coal next door") && W.Saved[1].Pin == TEXT("5a804216"), (T + L": saved places").c_str());
			Ok(W.Notes.Num() == 1 && W.Notes.FindRef(TEXT("f2acb4d4")) == TEXT("Locked"), (T + L": notes").c_str());
			Ok(W.Recent.Num() == 1, (T + L": recent trips").c_str());
			Ok(W.bHasBack && W.Back.Equals(FVector(100, 200, 300)) && W.BackName == TEXT("Iron Ore, Grass Fields"), (T + L": Return").c_str());
			Ok(World(TEXT("Other World")).Found.Contains(TEXT("401076a2")), (T + L": the other world's tick").c_str());
			const FGOMGSettings& S = Settings();
			Ok(S.BackKey == EKeys::F8 && !S.bClickTeleports && S.TextSize == 120 && S.bLeft, (T + L": settings").c_str());
			Ok(S.Flipped.Num() == 3 && S.Flipped.Contains(TEXT("l:pod")) && S.On.Num() == 2 && S.On.Contains(TEXT("pod")), (T + L": folds and ticked layers").c_str());
			Ok(!S.On.Contains(TEXT("items")), (T + L": item stacks are off in Nearest until ticked").c_str());
		};
		Same(L"1.1.1's file");
		// every id 1.1.1 could tick or note is still a place (run.mjs compares the whole list with the released one)
		for (const TCHAR* Id : { TEXT("5a804216"), TEXT("f2acb4d4"), TEXT("ce7edb04"), TEXT("401076a2") }) Ok(GOMGPlaces::FindById(Id) != INDEX_NONE, L"an id 1.1.1 knew is gone", Id);
		Ok(!World(TEXT("Test World")).bDied, L"1.1.1's file has no death in it");

		// you die: the spot and where your things are, in this world only
		FGOMGWorld& W = World(TEXT("Test World"));
		const FVector Spot(50000, -60000, 1200), Crate(50900, -60100, 2400), Spot2(-7000, 8000, 900), Crate2(-7000, 8000, 900);
		Ok(Died(W, Spot, Crate) && W.bDied, L"a death isn't kept");
		Ok(!World(TEXT("Other World")).bDied, L"a death in one world shows in another");
		Same(L"after a death");
		const FString Json = ToJson();
		ResetForTest();
		Ok(FromJson(Json, V) && V == 2, L"our file doesn't read back");
		{
			FGOMGWorld& R = World(TEXT("Test World"));
			Ok(R.bDied && R.DeathSpot.Equals(Spot) && R.DeathThings.Equals(Crate), L"a death doesn't survive leaving and loading the world");
			Ok(!World(TEXT("Other World")).bDied, L"a death in one world shows in another after a reload");
			Same(L"written and read by this version");
			// a world with nothing but a death in it is written too
			Died(World(TEXT("Third World")), Spot, Spot);
			int32 V2 = 0;
			const FString J3 = ToJson();
			Ok(FromJson(J3, V2) && World(TEXT("Third World")).bDied, L"a world with only a death in it isn't written");
		}
		{
			// a second death replaces the first
			FGOMGWorld& R = World(TEXT("Test World"));
			Died(R, Spot2, Crate2);
			Ok(R.bDied && R.DeathSpot.Equals(Spot2) && R.DeathThings.Equals(Crate2), L"a second death doesn't replace the first");
			// not there yet, then there: within 10 m of the crate or the spot
			Ok(!AtDeath(R, FVector(-7000, 9500, 900)), L"15 m off counts as back");
			Ok(AtDeath(R, FVector(-7000, 8600, 900)), L"6 m off doesn't count as back");
			Ok(!AtDeath(World(TEXT("Other World")), FVector(-7000, 8000, 900)), L"back at a death in a world without one");
			// the trip there: the death is done with, Return and Recently travelled are what they were before you died
			Arrived(R, ETrip::Death, FVector(1, 1, 1), 0, TEXT("the respawn"), TEXT("where you died"), FVector(-7000, 8250, 900), 0);
			Ok(!R.bDied, L"going back doesn't clear the death");
			Ok(R.bHasBack && R.Back.Equals(FVector(100, 200, 300)) && R.BackYaw == 45.f && R.BackName == TEXT("Iron Ore, Grass Fields"), L"the old Return spot is lost by the trip to where you died");
			Ok(R.Recent.Num() == 1 && R.Recent[0].Name == TEXT("Hard Drive, Grass Fields"), L"the trip to where you died went on Recently travelled");
			Ok(!FString(ToJson()).Contains(TEXT("\"death\":{\"spot\":{\"x\":-7000")), L"the cleared death is still written");
			Same(L"after the trip back");
			// and the ordinary trips as 1.1.1 did them
			Arrived(R, ETrip::Place, FVector(11, 12, 13), 30, TEXT("Coal, Swamp"), TEXT("Somersloop, Titan Forest"), FVector(90000, 0, 0), 10);
			Ok(R.Back.Equals(FVector(11, 12, 13)) && R.BackName == TEXT("Coal, Swamp") && R.Recent.Num() == 2 && R.Recent[0].Name == TEXT("Somersloop, Titan Forest"), L"a trip to a place doesn't set Return and Recently travelled");
			Arrived(R, ETrip::Return, FVector(21, 22, 23), 60, TEXT("Somersloop, Titan Forest"), TEXT("Coal, Swamp"), FVector(11, 12, 13), 30);
			Ok(R.Back.Equals(FVector(21, 22, 23)) && R.Recent.Num() == 2, L"Return doesn't swap, or went on Recently travelled");
			// Return while a death waits leaves the death alone
			Died(R, Spot, Crate);
			Arrived(R, ETrip::Return, FVector(1, 2, 3), 0, TEXT(""), TEXT(""), FVector(21, 22, 23), 0);
			Arrived(R, ETrip::Place, FVector(1, 2, 3), 0, TEXT(""), TEXT("x"), FVector(0, 0, 0), 0);
			Ok(R.bDied && R.DeathSpot.Equals(Spot), L"another trip clears the death");
			ForgetDeath(R);
		}
		// numbers that aren't a place are no death
		Ok(!Died(World(TEXT("Other World")), FVector(std::numeric_limits<double>::quiet_NaN(), 0, 0), Crate) && !World(TEXT("Other World")).bDied, L"a death at nowhere is kept");
		Ok(!Died(World(TEXT("Other World")), FVector(1e12, 0, 0), Crate) && !World(TEXT("Other World")).bDied, L"a death outside any world is kept");

		// a damaged death in the file: no death, and everything else as it was
		const TCHAR* Bad[] = { TEXT("7"), TEXT("null"), TEXT("[]"), TEXT("\"x\""), TEXT("{}"), TEXT("{\"spot\":{}}"), TEXT("{\"spot\":5}"), TEXT("{\"spot\":{\"x\":1,\"y\":2}}"),
			TEXT("{\"spot\":{\"x\":\"a\",\"y\":2,\"z\":3}}"), TEXT("{\"spot\":{\"x\":1e300,\"y\":2,\"z\":3}}"), TEXT("{\"things\":{\"x\":1,\"y\":2,\"z\":3}}") };
		for (const TCHAR* B : Bad)
		{
			FString T = Played111();
			const int32 At = T.Find(TEXT("\"found\":[\"5a804216\""));
			T = T.Left(At) + TEXT("\"death\":") + B + TEXT(",") + T.Mid(At);
			ResetForTest();
			Ok(FromJson(T, V), L"a damaged death stops the whole file", B);
			Ok(!World(TEXT("Test World")).bDied, L"a damaged death is taken for one", B);
			Same((std::wstring(L"with a damaged death ") + B).c_str());
		}
		{
			FString T = Played111();
			const int32 At = T.Find(TEXT("\"found\":[\"5a804216\""));
			T = T.Left(At) + TEXT("\"death\":{\"spot\":{\"x\":1,\"y\":2,\"z\":3},\"things\":\"gone\"},") + T.Mid(At);
			ResetForTest();
			FromJson(T, V);
			const FGOMGWorld& R = World(TEXT("Test World"));
			Ok(R.bDied && R.DeathThings.Equals(FVector(1, 2, 3)), L"a death whose crate won't read should fall back to the spot");
		}
		// 1.1.1 reads a version-2 file and keeps what it knows: the version must not move, or it locks the file
		Ok(FileVersion == 2, L"the file's version moved: 1.1.1 would refuse to write it");

		// back to 1.0.0 and here again: the death is in places.v2.json with the rest
		ResetForTest();
		FromJson(Played111(), V);
		Died(World(TEXT("Test World")), Spot, Crate);
		const FString Mirror = ToJson();
		FromJson(TEXT("{\"version\":1,\"settings\":{\"panelKey\":\"F9\",\"backKey\":\"F8\",\"closeAfterTeleport\":true},\"worlds\":{\"Test World\":{\"found\":[\"5a804216\"],\"back\":[100,200,300,45]}}}"), V);
		Ok(TakeBack(Mirror) && World(TEXT("Test World")).bDied, L"a trip to 1.0.0 and back loses the death");
		Same(L"after 1.0.0 and back");
	}

	bool ReadTsv(const char* Names, const char* Widths)
	{
		auto Slurp = [](const char* P, std::wstring& Out)
		{
			std::ifstream F(P, std::ios::binary);
			if (!F) return false;
			const std::string B((std::istreambuf_iterator<char>(F)), {});
			for (size_t i = 0; i < B.size();)
			{
				const unsigned char C = B[i];
				const int N = C < 0x80 ? 1 : C < 0xE0 ? 2 : C < 0xF0 ? 3 : 4;
				uint32 U = N == 1 ? C : C & (0xFF >> (N + 1));
				for (int k = 1; k < N; ++k) U = (U << 6) | (B[i + k] & 0x3F);
				i += N;
				if (U >= 0x10000) { U -= 0x10000; Out += (wchar_t)(0xD800 + (U >> 10)); Out += (wchar_t)(0xDC00 + (U & 0x3FF)); } else Out += (wchar_t)U;
			}
			return true;
		};
		std::wstring N, W, Line, Lang;
		std::map<std::wstring, std::wstring> Keys;
		if (!Slurp(Names, N) || !Slurp(Widths, W)) return false;
		std::wistringstream A(N), B(W);
		while (std::getline(A, Line))
		{
			if (!Line.empty() && Line.back() == L'\r') Line.pop_back();
			if (Line.empty() || Line[0] == L'#') continue;
			const size_t T = Line.find(L'\t');
			if (T == std::wstring::npos) { Lang = Line; Game().Names[Lang]; continue; }
			if (Line[0] == L'=') Keys[Line.substr(1, T - 1)] = Line.substr(T + 1);
			else Game().Names[Lang][Keys[Line.substr(0, T)]] = Line.substr(T + 1);
		}
		while (std::getline(B, Line))
		{
			if (Line.empty() || Line[0] == L'#') continue;
			uint32 C; float S, L;
			if (std::swscanf(Line.c_str(), L"%u\t%f\t%f", &C, &S, &L) == 3) Wide[C] = { S, L };
		}
		return Game().Names.size() > 1 && Wide.size() > 100;
	}
}

int main(int Argc, char** Argv)
{
	_setmode(_fileno(stdout), _O_U8TEXT);
	if (Argc < 3 || !ReadTsv(Argv[1], Argv[2])) { std::fwprintf(stdout, L"usage: tests <names.tsv> <widths.tsv>\n"); return 2; }
	const bool bPrint = Argc < 4;
	if (bPrint) std::fwprintf(stdout, L"rows: every place, every language, the panel's own fitting code\n");
	Rows(bPrint);
	Search();
	if (bPrint) std::fwprintf(stdout, L"places.json: 1.1.1's file, a death, a damaged file\n");
	Store();
	if (bPrint) std::fwprintf(stdout, L"GOMGStoreTest.cpp, as it runs in the editor\n");
	{ FGOMGStoreTest T; T.RunTest(FString()); Checks += T.Checks; Fails += T.Fails; }
	NoClasses();
	std::fwprintf(stdout, L"%s: %d checks, %d failed\n", Fails ? L"RED" : L"GREEN", Checks, Fails);
	return Fails ? 1 : 0;
}
