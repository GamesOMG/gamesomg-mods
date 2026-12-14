// What a row says, what a save keeps, and what a death leaves, run on the mod's own source (GOMGRowText.h, GOMGPlaces.cpp,
// GOMGStore.cpp, GOMGStoreTest.cpp, GOMGLine.h) with the game's names in every language and its own font's widths. run.mjs builds and
// runs it.
#include "ue_shim.h"
#include "GOMGPlaces.h"
#include "GOMGRowText.h"
#include "GOMGLine.h"
#include "GOMGStore.h"
#include "GOMGStoreTest.cpp"
#include "shared.h"

#include <fcntl.h>
#include <io.h>
#include <set>

#include "client_part.inl"

namespace
{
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

	// ── what stands in the box: coordinates, or something to look for ─────────────────────────────────────────────────────────
	void Lines()
	{
		using namespace GOMGLine;
		const auto Show = [](const FString& S) { FString O; for (int32 i = 0; i < S.Len(); ++i) O += S[i] == L'\n' ? FString(TEXT("\\n")) : FString(S.S.substr(i, 1)); return O; };

		// two numbers, however they're written
		struct FTwo { const TCHAR* In; double X, Y; };
		const FTwo Two[] = {
			{ TEXT("/tp 1499 1467"), 1499, 1467 }, { TEXT("1499 1467"), 1499, 1467 }, { TEXT("1499, 1467"), 1499, 1467 }, { TEXT("1499,1467"), 1499, 1467 }, { TEXT("/tp 1499, 1467"), 1499, 1467 },
			{ TEXT("  1499\t1467 \r\n"), 1499, 1467 }, { TEXT("-2002, -177"), -2002, -177 }, { TEXT("-2002 -177"), -2002, -177 }, { TEXT("0, 0"), 0, 0 }, { TEXT("1499.41, -1467.2"), 1499.41, -1467.2 },
			// our map's card and its line under the cursor: thousands commas
			{ TEXT("1,499, 1,467"), 1499, 1467 }, { TEXT("1,499 1,467"), 1499, 1467 }, { TEXT("1,499,1,467"), 1499, 1467 }, { TEXT("/tp 1,499, 1,467"), 1499, 1467 }, { TEXT("499,467"), 499, 467 },
			{ TEXT("499, 467"), 499, 467 }, { TEXT("-1,257, -276"), -1257, -276 }, { TEXT("-1,257,-276"), -1257, -276 }, { TEXT("-276, -1,257"), -276, -1257 }, { TEXT("1, 499"), 1, 499 }, { TEXT("1,499, 5"), 1499, 5 },
			{ TEXT("Map X, Y\n1,499, 1,467"), 1499, 1467 }, { TEXT("Map X, Y: 1,499, 1,467"), 1499, 1467 }, { TEXT("Map X, Y1,499, 1,467"), 1499, 1467 }, { TEXT("X 1,499  Y -1,467"), 1499, -1467 },
			{ TEXT("X 1,499 · Y 1,467"), 1499, 1467 }, { TEXT("X: 1499 Y: 1467"), 1499, 1467 }, { TEXT("x=1499, y=-1467"), 1499, -1467 },
			// the same card in a browser that writes numbers another way
			{ TEXT("1.499, 1.467"), 1499, 1467 }, { TEXT("-1.257, -276"), -1257, -276 }, { TEXT("1\u202F499, 1\u202F467"), 1499, 1467 }, { TEXT("1\u00A0499, \u2212276"), 1499, -276 }, { TEXT("1 499, 1 467"), 1499, 1467 },
			{ TEXT("1\u2019499, 1\u2019467"), 1499, 1467 }, { TEXT("\u2212\u0661\u066C\u0664\u0669\u0669, \u0662\u0667\u0666"), -1499, 276 }, { TEXT("1499.5, 2.125"), 1499.5, 2.125 }, { TEXT("/tp 2.125 1499.5"), 2.125, 1499.5 },
			// the in-game map's own line, as the game has it in each of its languages
			{ TEXT("Coordinates:  -2002, -177"), -2002, -177 }, { TEXT("Koordinaten: -2002, -177"), -2002, -177 }, { TEXT("Coordonnées : 1499, 1467"), 1499, 1467 }, { TEXT("Coordonnées\u00A0: 1499, 1467"), 1499, 1467 },
			{ TEXT("坐标：1499, 1467"), 1499, 1467 }, { TEXT("座標:  1499, -1467"), 1499, -1467 }, { TEXT("Координаты: 1499, 1467"), 1499, 1467 }, { TEXT("الإحداثيات:  1499, 1467"), 1499, 1467 },
			{ TEXT("مختصات: \u06F1\u06F4\u06F9\u06F9\u060C\u06F1\u06F4\u06F6\u06F7"), 1499, 1467 }, { TEXT("Tọa độ: 1499, 1467"), 1499, 1467 }, { TEXT("พิกัด: 1499, 1467"), 1499, 1467 },
		};
		for (const FTwo& T : Two)
		{
			const FRead R = Read(T.In);
			Ok(R.Is == EIs::Numbers && R.Num == 2, L"two numbers aren't taken for coordinates", Show(T.In) + FString::Printf(TEXT(" (%d)"), R.Num));
			Ok(std::fabs(R.V[0] - T.X) < 1e-6 && std::fabs(R.V[1] - T.Y) < 1e-6, L"two numbers are read wrong", Show(T.In) + FString::Printf(TEXT(": %g, %g"), R.V[0], R.V[1]));
			Ok(IsLine(T.In), L"coordinates aren't a line", Show(T.In));
		}
		// three, and "~"
		struct FThree { const TCHAR* In; double X, Y, Z; bool bSky; };
		const FThree Three[] = { { TEXT("/tp 1499.41 -1467.22 -12.5"), 1499.41, -1467.22, -12.5, false }, { TEXT("1499 1467 123"), 1499, 1467, 123, false }, { TEXT("1,499, 1,467, 123"), 1499, 1467, 123, false },
			{ TEXT("/tp 1499 1467 ~"), 1499, 1467, 0, true }, { TEXT("1499, 1467, ~"), 1499, 1467, 0, true }, { TEXT("X 1499 Y 1467 Z 12"), 1499, 1467, 12, false }, { TEXT("/tp 5.123 6.456 7.789"), 5.123, 6.456, 7.789, false } };
		for (const FThree& T : Three)
		{
			const FRead R = Read(T.In);
			Ok(R.Is == EIs::Numbers && R.Num == 3 && R.bSky == T.bSky && std::fabs(R.V[0] - T.X) < 1e-6 && std::fabs(R.V[1] - T.Y) < 1e-6 && std::fabs(R.V[2] - T.Z) < 1e-6, L"three numbers are read wrong", T.In);
		}
		// something to look for stays a search
		for (const TCHAR* In : { TEXT(""), TEXT("90"), TEXT("5 modular"), TEXT("5 modular frame"), TEXT("1,499"), TEXT("1.499"), TEXT("30 ×"), TEXT("30 × Computer"), TEXT("30 x computer"), TEXT("5 10 modular"), TEXT("computer 30 10"),
			TEXT("iron ore"), TEXT("3 Pure · 2 Normal"), TEXT("30 MW"), TEXT("x"), TEXT("x 5"), TEXT("-"), TEXT("~"), TEXT("1499 ~"), TEXT("12345678 12345678"), TEXT("1 2 3 4"), TEXT("2026-12-14"), TEXT("10:03"), TEXT("192.168.1.10"),
			TEXT("2560x1440"), TEXT("12\n40"), TEXT("B-374 Helmet"), TEXT("coordinates"), TEXT("Coordinates: 1499"), TEXT("Navigate to:"), TEXT("1e5 1e5") })
			Ok(Read(In).Is == EIs::Search && !IsLine(In) && Plan(In).To == FTrip::ETo::Nowhere, L"something to look for became a trip", Show(In));
		for (int32 i = 0; i < GOMGPlaces::Num(); i += 7)   // what a row says is what people type: its name, its need, its amount
			for (const FString& In : { GOMGPlaces::PlaceDetail(i).ToString(), PlaceName(i), FString(std::to_wstring(GOMGPlaces::Get(i).Aux2)) })
				Ok(!IsLine(In), L"a row's own words became a trip", In);
		Ok(IsLine(TEXT("5a804216")) && IsLine(TEXT(" 5A804216 ")) && Plan(TEXT("5a804216")).Place == GOMGPlaces::FindById(TEXT("5a804216")), L"a pin id isn't a line any more");
		// a /tp line that can't be read says so, it isn't searched for
		for (const TCHAR* In : { TEXT("/tp"), TEXT("/tp 5"), TEXT("/tp 1,499"), TEXT("/tp a b"), TEXT("/tp 1 2 3 4"), TEXT("/tp 1499 1467 up"), TEXT("/tp ~ ~ ~") })
			Ok(Read(In).Is == EIs::Wrong && IsLine(In) && Plan(In).To == FTrip::ETo::Wrong, L"a /tp line that can't be read passes", In);

		// every place in the list answers to the two numbers the game prints for it, on the edge of a metre to both
		int32 Edges = 0;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			const FGOMGPlaceDef& P = GOMGPlaces::Get(i);
			for (const double Half : { -.4, 0., .4 })
			{
				const int32 X = (int32)((P.X + Half) / 100.), Y = (int32)((P.Y + Half) / 100.);
				Edges += Half != 0 && (X != (int32)(P.X / 100.) || Y != (int32)(P.Y / 100.));
				const FTrip T = Plan(FString::Printf(TEXT("%d, %d"), X, Y));
				if (GOMGPlaces::HasNoLanding(i)) Ok(T.To == FTrip::ETo::Spot && T.bSky, L"a place without a landing isn't looked for from the sky", GOMGPlaces::IdOf(i));
				else Ok(T.To == FTrip::ETo::Place && T.Place == i && T.After.IsEmpty(), L"a place isn't found by the numbers the game prints", GOMGPlaces::IdOf(i) + FString::Printf(TEXT(": %d, %d"), X, Y));
			}
		}
		Ok(Edges > 0, L"no place on the edge of a metre: this check checks nothing");

		// two on top of each other: the upper one, and it's said. None in today's list, so two places stand in for it
		int32 Up = 0, Down = 0;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i) { if (GOMGPlaces::LocationOf(i).Z > GOMGPlaces::LocationOf(Up).Z) Up = i; if (GOMGPlaces::LocationOf(i).Z < GOMGPlaces::LocationOf(Down).Z) Down = i; }
		FString After;
		Ok(Highest({ Down, Up }, After) == Up && After.Contains(TEXT("2 places")), L"of two places with one pair of numbers the wrong one, or nothing said");
		After.Reset();
		Ok(Highest({ Up, Up }, After) == Up && After.IsEmpty(), L"side by side isn't on top of each other");

		// what goes to the server: GOMGClient.cpp's own SubmitLine. 1.2.0's server knows FromSky and ExactFirst, so it takes this too
		const int32 Cave = GOMGPlaces::FindById(TEXT("5a804216"));
		Sent = FSent();
		Ok(GOMGClient::SubmitLine(TEXT("1,383, 612")) && Sent.N == 1 && Sent.bHint && Sent.Hint.Equals(GOMGPlaces::LandingOf(Cave)) && Sent.Target.Equals(GOMGPlaces::LocationOf(Cave)) && !(Sent.Flags & GOMGFlags::FromSky),
			L"a place's two numbers don't go to its checked landing");
		Ok(Sent.Label == GOMGClient::PlaceLabel(Cave).ToString() && Sent.After.IsEmpty(), L"a place's two numbers don't say its name", Sent.Label + Sent.After);
		Sent = FSent();
		Ok(GOMGClient::SubmitLine(TEXT("199, 2899")) && Sent.N == 1 && !Sent.bHint && Sent.Flags == (GOMGFlags::FromSky | GOMGFlags::ExactFirst) && Sent.Target.X == 19900 && Sent.Target.Y == 289900,
			L"two numbers without a height don't look for the ground from the sky");
		Ok(Sent.Label == TEXT("199, 2899") && Sent.After.Contains(TEXT("No height given")) && Sent.After.Contains(TEXT("cave")), L"nobody says that no height was given", Sent.Label + TEXT(" ") + Sent.After);
		Ok(Sent.Target.Z > -20000 && Sent.Target.Z < 60000, L"the wait for the ground is nowhere near it");
		Sent = FSent();
		Ok(GOMGClient::SubmitLine(TEXT("/tp 199 2899 ~")) && Sent.Flags == (GOMGFlags::FromSky | GOMGFlags::ExactFirst) && Sent.After.IsEmpty(), L"a line with ~ isn't what it was");
		Sent = FSent();
		Ok(GOMGClient::SubmitLine(TEXT("/tp 1499.41 1467.22 123")) && Sent.Flags == GOMGFlags::ExactFirst && Sent.Target.Equals(FVector(149941, 146722, 12300), 1e-3) && Sent.Label == TEXT("Iron Ore, Grass Fields") && Sent.After.IsEmpty(),
			L"a line with a height isn't what it was", Sent.Label);
		Sent = FSent();
		Ok(GOMGClient::SubmitLine(TEXT("/tp 5")) && Sent.N == 0 && Sent.Said.Contains(TEXT("1499, 1467")) && Sent.Said.Contains(TEXT("/tp X Y Z")), L"a line that can't be read doesn't say how to write one", Sent.Said);
		Sent = FSent();
		Ok(!GOMGClient::SubmitLine(TEXT("90")) && Sent.N == 0 && Sent.Said.IsEmpty(), L"a search goes off as a trip");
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
}

int main(int Argc, char** Argv)
{
	_setmode(_fileno(stdout), _O_U8TEXT);
	if (Argc < 3 || !ReadTsv(Argv[1], Argv[2])) { std::fwprintf(stdout, L"usage: tests <names.tsv> <widths.tsv>\n"); return 2; }
	const bool bPrint = Argc < 4;
	if (bPrint) std::fwprintf(stdout, L"rows: every place, every language, the panel's own fitting code\n");
	Rows(bPrint);
	Search();
	if (bPrint) std::fwprintf(stdout, L"lines: two numbers, three, and what stays a search\n");
	Lines();
	if (bPrint) std::fwprintf(stdout, L"places.json: 1.1.1's file, a death, a damaged file\n");
	Store();
	if (bPrint) std::fwprintf(stdout, L"GOMGStoreTest.cpp, as it runs in the editor\n");
	{ FGOMGStoreTest T; T.RunTest(FString()); Checks += T.Checks; Fails += T.Fails; }
	NoClasses();
	std::fwprintf(stdout, L"%s: %d checks, %d failed\n", Fails ? L"RED" : L"GREEN", Checks, Fails);
	return Fails ? 1 : 0;
}
