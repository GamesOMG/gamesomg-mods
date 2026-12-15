// What a row says, what a save keeps, and what a death leaves, run on the mod's own source (GOMGRowText.h, GOMGPlaces.cpp,
// GOMGStore.cpp, GOMGStoreTest.cpp, GOMGLine.h) with the game's names in every language and its own font's widths. run.mjs builds and
// runs it.
#include "ue_shim.h"
#include "GOMGPlaces.h"
#include "GOMGHurts.h"
#include "GOMGFacing.h"
#include "GOMGLanding.h"
#include "GOMGShield.h"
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
		Ok(GOMGPlaces::ItemName(TEXT("/Game/Nothing/There.There_C"), TEXT("Gas Mask")).ToString() == TEXT("Gas Mask"), L"gear the game can't give has no name");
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
		Ok(Sent.Label == GOMGClient::PlaceLabel(Cave).ToString() && Sent.After == TEXT("Gas Mask on: a spore cloud."), L"a place's two numbers don't say its name", Sent.Label + Sent.After);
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

	// ── what hurts where you land (GOMGHurts.cpp and its table) ──
	bool Has(const FString& S, const FString& W) { return S.S.find(W.S) != std::wstring::npos; }
	int32 Times(const FString& S, const FString& W) { int32 N = 0; for (size_t At = 0; (At = S.S.find(W.S, At)) != std::wstring::npos; At += W.S.size()) ++N; return N; }

	void Hurts(bool bPrint)
	{
		using namespace GOMGHurts;
		const TCHAR* const MaskClass = TEXT("/Game/FactoryGame/Resource/Equipment/GasMask/BP_EquipmentDescriptorGasmask.BP_EquipmentDescriptorGasmask_C");
		const TCHAR* const SuitClass = TEXT("/Game/FactoryGame/Resource/Equipment/HazmatSuit/BP_EquipmentDescriptorHazmatSuit.BP_EquipmentDescriptorHazmatSuit_C");
		// the creatures in the order of the table's bits: their English names, and the class the game names them by
		struct FBeast { const TCHAR* English; const TCHAR* Class; };
		const FBeast Beasts[] = { { TEXT("Small Stinger"), TEXT("StingerSmall") }, { TEXT("Fluffy-Tailed Hog"), TEXT("HogBasic") }, { TEXT("Small Forest Spitter"), TEXT("SpitterForest_Small") },
			{ TEXT("Small Desert Spitter"), TEXT("SpitterDesert_Small") }, { TEXT("Alpha Hog"), TEXT("HogAlpha") }, { TEXT("Small Aquatic Spitter"), TEXT("SpitterAquatic_Small") },
			{ TEXT("Alpha Desert Spitter"), TEXT("SpitterDesert_Alpha") }, { TEXT("Gas Stinger"), TEXT("StingerElite") }, { TEXT("Alpha Forest Spitter"), TEXT("SpitterForest_Alpha") },
			{ TEXT("Cliff Hog"), TEXT("HogCliff") }, { TEXT("Alpha Stinger"), TEXT("StingerAlpha") }, { TEXT("Alpha Aquatic Spitter"), TEXT("SpitterAquatic_Alpha") },
			{ TEXT("Radioactive Cliff Hog"), TEXT("HogNuclear") }, { TEXT("Tropical Crab Hatcher"), TEXT("HatcherBasic") } };
		auto BeastClass = [](const FBeast& B) { const FString D = FString(TEXT("Desc_")) + B.Class; return FString(TEXT("/Game/FactoryGame/Character/Creature/CreatureDescriptors/")) + D + TEXT(".") + D + TEXT("_C"); };

		// the table against the list: a place it knows has a landing, one without a landing has no warning
		int32 Red1 = 0, Any = 0, Night = 0, Fights = 0, NightFights = 0;
		std::map<std::wstring, FGOMGHurtDef> Kinds;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			const FGOMGHurtDef H = Of(i);
			if (!GOMGPlaces::HasCheckedLanding(i)) { Ok(!H.What && !H.Near && !H.Night, L"a warning for a place you can't go to", GOMGPlaces::IdOf(i)); continue; }
			if (H.What || H.Near || H.Night) { ++Any; Ok(FString(ANSI_TO_TCHAR(H.Id)) == GOMGPlaces::IdOf(i), L"a place has another one's warning", GOMGPlaces::IdOf(i)); }
			Ok((H.Near & H.Night) == 0 && (H.What & ~0x1FF) == 0 && (H.What & (Combat | CombatNight)) != (Combat | CombatNight) && H.Near < (1 << 14) && H.Night < (1 << 14), L"the table has bits nobody knows", GOMGPlaces::IdOf(i));
			if (H.What & Harm) ++Red1;
			if (H.Night) ++Night;
			if (H.What & Combat) ++Fights;
			if (H.What & CombatNight) ++NightFights;
			Kinds[std::to_wstring(H.What) + L"/" + std::to_wstring(H.Near) + L"/" + std::to_wstring(H.Night)] = H;
		}
		Ok(Any > 1500 && Red1 > 400 && Red1 < Any / 2 && Night > 50, L"the table is empty, or nearly everything in it is red", FString(std::to_wstring(Any) + L" " + std::to_wstring(Red1)));
		Ok(Fights == 90 && NightFights == 1, L"not the combat zones we were given", FString(std::to_wstring(Fights) + L" " + std::to_wstring(NightFights)));
		Ok(!Of(-1).What && !Of(GOMGPlaces::Num()).What, L"a place that isn't one has a warning");
		// three known ones: a Mercer Sphere in gas and radiation, the Hard Drive beside the radioactive hog, a place with gas close by
		const FGOMGHurtDef Sphere = Of(GOMGPlaces::FindById(TEXT("285fa472"))), Pod = Of(GOMGPlaces::FindById(TEXT("3cb04b67"))), Gap = Of(GOMGPlaces::FindById(TEXT("93517709")));
		Ok((Sphere.What & Harm) == (Gas | Radiation), L"the Mercer Sphere in the gas isn't");
		Ok((Pod.What & Harm) == Radiation && Pod.Near == 1 << 12, L"the Hard Drive beside the radioactive hog isn't");
		Ok(Gap.What == GasAround, L"the place with gas close by isn't");
		// and the combat zones: two free Hard Drives in Titan Forest, one among four of them and one beside a single spitter; the only one at night only
		const FGOMGHurtDef Fight = Of(GOMGPlaces::FindById(TEXT("202b72aa"))), One = Of(GOMGPlaces::FindById(TEXT("49119d23"))), Dark = Of(GOMGPlaces::FindById(TEXT("f8398086")));
		Ok(Fight.What == (Radiation | Combat) && !(One.What & (Combat | CombatNight)) && (Dark.What & (Combat | CombatNight)) == CombatNight, L"a combat zone is somewhere else");

		const std::set<std::wstring> Few = { L"en-US", L"de", L"fr", L"ru", L"ar", L"ja", L"no" };
		int32 LongRed = 0, LongLand = 0, LongQuiet = 0, N = 0;
		std::wstring LongQuietAt;
		for (const auto& L : Game().Names)
		{
			if (!bPrint && !Few.count(L.first)) continue;
			Game().Lang = L.first;
			auto Named = [&](const FString& Class, const TCHAR* English) { const FString S = GOMGPlaces::ItemName(*Class, English).ToString();
				Ok(!S.IsEmpty() && !S.Contains(TEXT("\r")) && !S.Contains(TEXT("\n")) && !S.Contains(TEXT("?")), L"a name that breaks the line, or none", FString(L.first) + TEXT(" ") + Class); return S; };
			const FString Mask = Named(MaskClass, TEXT("Gas Mask")), Suit = Named(SuitClass, TEXT("Hazmat Suit"));
			std::vector<FString> Who;
			for (const FBeast& B : Beasts) Who.push_back(Named(BeastClass(B), B.English));
			if (L.first == L"en-US") { for (size_t B = 0; B < Who.size(); ++B) Ok(Who[B] == Beasts[B].English, L"the table's creatures aren't in the order its bits count", Who[B]); Ok(Mask == TEXT("Gas Mask") && Suit == TEXT("Hazmat Suit"), L"the gear isn't what keeps it off you", Mask + Suit); }
			if (L.first == L"de") Ok(Mask != TEXT("Gas Mask") && Who[9] != TEXT("Cliff Hog"), L"gear and creatures are in English for a German player", Mask + TEXT(" ") + Who[9]);
			for (const auto& K : Kinds)
			{
				const FGOMGHurtDef& H = K.second;
				const FString At = FString(L.first) + TEXT(" ") + FString(ANSI_TO_TCHAR(H.Id)), R = Red(H), La = Land(H), Q = Quiet(H), Ar = Arrival(H);
				const bool bGas = (H.What & Gas) != 0, bSp = (H.What & Spores) != 0, bRad = (H.What & Radiation) != 0, bHarm = bGas || bSp || bRad, bFight = (H.What & (Combat | CombatNight)) != 0;
				const FString Zone = (H.What & CombatNight) ? FString(TEXT("Combat zone at night, enter at your own risk")) : FString(TEXT("Combat zone, enter at your own risk"));
				++N;
				// the row: red for what takes your health, for a combat zone, and for nothing else
				Ok(R.IsEmpty() == !(bHarm || bFight), L"the row is red for something that doesn't hurt, or isn't for what does", At + TEXT(" ") + R);
				Ok(Has(R, TEXT("Gas")) == bGas && Has(R, TEXT("Spores")) == bSp, L"the row doesn't say gas or spores", At + TEXT(" ") + R);
				Ok(Times(R, GOMGRows::Sep) == (bGas + bSp + bRad > 0 ? bGas + bSp + bRad - 1 : 0), L"the row leaves something out that hurts", At + TEXT(" ") + R);
				// the bar: what it is and what to wear, each once
				Ok(La.IsEmpty() == !(bHarm || bFight), L"the bar warns of nothing, or says nothing of what hurts", At);
				Ok(Has(La, TEXT("poison gas")) == bGas && Has(La, TEXT("a spore cloud")) == bSp && Has(La, TEXT("radiation")) == bRad, L"the bar doesn't say what you land in", At + TEXT(" ") + La);
				if (bHarm) Ok(Times(La, Mask) == (bGas || bSp ? 1 : 0) && Times(La, Suit) == (bRad ? 1 : 0), L"the bar doesn't say what to wear", At + TEXT(" ") + La);
				// the combat zone: a line of its own on the row and in the bar, once in each, and nowhere else
				Ok(Times(R, TEXT("Combat zone")) == bFight && Times(La, TEXT("Combat zone")) == bFight && Times(Q, TEXT("ombat")) == 0 && Times(Ar, TEXT("ombat")) == 0, L"a combat zone isn't said once on the row and once in the bar", At + TEXT(" ") + R + TEXT(" / ") + La + TEXT(" / ") + Q);
				if (bFight) Ok(R.S.size() >= Zone.S.size() && R.S.substr(R.S.size() - Zone.S.size()) == Zone.S && Has(La, Zone + TEXT(".")), L"the combat zone doesn't say when, or not at the end", At + TEXT(" ") + R + TEXT(" / ") + La);
				Ok(Times(R, TEXT("\n")) == (bHarm && bFight) && Times(La, TEXT("\n")) == (bHarm && bFight), L"gas and a combat zone run into one line", At + TEXT(" ") + R);
				// the quiet line: everybody who's near, the night ones marked, the drop and the water
				for (size_t B = 0; B < Who.size(); ++B)
				{
					const bool bNear = (H.Near >> B) & 1, bNight = (H.Night >> B) & 1;
					if (bNear || bNight) Ok(Has(Q, Who[B]), L"a creature that's near isn't named", At + TEXT(" ") + Q);
					if (bNight) Ok(Has(Q, Who[B] + TEXT(" (at night)")), L"a creature of the night isn't marked", At + TEXT(" ") + Q);
				}
				if (!H.Near && !H.Night) Ok(!Has(Q, TEXT("Hostile")), L"hostile creatures where there are none", At + TEXT(" ") + Q);
				Ok(Has(Q, TEXT("A drop is one step away.")) == ((H.What & Drop) != 0), L"the drop isn't in the bar", At + TEXT(" ") + Q);
				Ok(Has(Q, TEXT("deep water")) == ((H.What & DeepWater) != 0), L"the deep water isn't in the bar", At + TEXT(" ") + Q);
				Ok((Has(Q, TEXT("gas close by")) == ((H.What & GasAround) != 0)) && (Has(Q, TEXT("pore clouds close by")) == ((H.What & SporesAround) != 0)), L"the clouds close by aren't in the bar", At + TEXT(" ") + Q);
				// on arrival: what to put on and the drop, no list of creatures
				Ok(Ar.IsEmpty() == !(bHarm || (H.What & Drop)), L"the arrival line warns of nothing, or keeps quiet", At + TEXT(" ") + Ar);
				if (bHarm) Ok(Times(Ar, Mask) == (bGas || bSp ? 1 : 0) && Times(Ar, Suit) == (bRad ? 1 : 0) && Has(Ar, TEXT("poison gas")) == bGas, L"the arrival line doesn't say what to put on", At + TEXT(" ") + Ar);
				Ok(!Has(Ar, TEXT("Hostile")) && Has(Ar, TEXT("A drop is one step away.")) == ((H.What & Drop) != 0), L"the arrival line lists creatures, or forgets the drop", At + TEXT(" ") + Ar);
				for (const FString* S : { &R, &La, &Q, &Ar }) Ok(!S->Contains(TEXT("\r")) && (S == &R || S == &La || !S->Contains(TEXT("\n"))) && !S->Contains(TEXT("  ")) && S->TrimStartAndEnd().Len() == S->Len(), L"a line break or a hole in a warning", At + TEXT(" ") + *S);
				// and it fits: the row's red line in the deepest row, the bar's lines (12.5 px in the panel's whole width)
				auto Most = [](const FString& S, float W) { int32 M = 0; for (size_t From = 0; From < S.S.size();) { size_t To = S.S.find(L'\n', From); if (To == std::wstring::npos) To = S.S.size(); M = FMath::Max(M, LinesIn(FString(S.S.substr(From, To - From)), W, false)); From = To + 1; } return M; };
				const int32 RL = Most(R, GOMGRows::InnerW - GOMGRows::ScrollW - 76 - GOMGRows::UnderR - 16);
				const int32 LL = Most(La, GOMGRows::InnerW * 12 / 12.5f), QL = Q.IsEmpty() ? 0 : LinesIn(Q, GOMGRows::InnerW * 12 / 12.5f, false);
				LongRed = FMath::Max(LongRed, RL); LongLand = FMath::Max(LongLand, LL); if (QL > LongQuiet) { LongQuiet = QL; LongQuietAt = At.S + L": " + Q.S; }
				Ok(RL <= ((H.What & CombatNight) ? 2 : 1), L"the row's red line takes two lines", At + TEXT(" ") + R);
				Ok(LL <= 3 && QL <= 6, L"a warning in the bar that nobody reads to its end", At + TEXT(" ") + La + TEXT(" ") + Q);
			}
		}
		Game().Lang = L"en-US";
		Ok(NoWidth.empty(), L"letters with no width in widths.tsv (make it again)", FString(std::to_wstring(NoWidth.size())));
		Ok(Land(Sphere) == TEXT("You land in poison gas and radiation. Gas Mask and Hazmat Suit on first."), L"the bar's sentence isn't the one we wrote", Land(Sphere));
		Ok(Arrival(Sphere) == TEXT("Gas Mask and Hazmat Suit on: poison gas and radiation."), L"the arrival sentence isn't the one we wrote", Arrival(Sphere));
		Ok(Red(Fight) == TEXT("Radiation\nCombat zone, enter at your own risk"), L"the row's two red lines aren't the ones we wrote", Red(Fight));
		Ok(Land(Fight) == TEXT("You land in radiation. Hazmat Suit on first.\nCombat zone, enter at your own risk."), L"the bar's two red lines aren't the ones we wrote", Land(Fight));
		Ok(Red(Dark) == TEXT("Combat zone at night, enter at your own risk"), L"the red line of the night isn't the one we wrote", Red(Dark));
		Ok(Quiet(Gap) == TEXT("Poison gas close by. Hostile nearby: Gas Stinger, Alpha Stinger."), L"the quiet line isn't the one we wrote", Quiet(Gap));

		// all the way from a click, and from the place's own two numbers, to what's said on arrival
		using GOMGClient::SubmitLine;
		const int32 S = GOMGPlaces::FindById(TEXT("285fa472"));
		Sent = FSent(); GOMGClient::GoToPlace(S);
		Ok(Sent.N == 1 && Sent.After == Arrival(Sphere), L"a click on a place in the gas says nothing on arrival", Sent.After);
		Ok(Sent.bHurts, L"the arrival line at a place in the gas isn't red");
		Sent = FSent(); GOMGClient::GoToPlace(GOMGPlaces::FindById(TEXT("93517709")));
		Ok(Sent.N == 1 && !Sent.bHurts, L"the arrival line is red where nothing hurts");
		Sent = FSent(); SubmitLine(FString::Printf(TEXT("%d, %d"), GOMGPlaces::Get(S).X / 100, GOMGPlaces::Get(S).Y / 100));
		Ok(Sent.N == 1 && Has(Sent.After, Arrival(Sphere)), L"a place's own two numbers say nothing on arrival", Sent.After);
		// the line the map copies is the landing itself (whole metres or centimetres), and a place you've been to is where you stood
		int32 Other = 0;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			if (!GOMGPlaces::HasCheckedLanding(i)) continue;
			const FVector L = GOMGPlaces::LandingOf(i);
			const FVector Round(FMath::RoundToDouble(L.X / 100) * 100, FMath::RoundToDouble(L.Y / 100) * 100, FMath::RoundToDouble(L.Z / 100) * 100);
			Ok(PlaceAt(L) != INDEX_NONE && PlaceAt(Round) != INDEX_NONE, L"a landing isn't known by its own numbers", GOMGPlaces::IdOf(i));
			if (Arrival(Of(PlaceAt(L))) != Arrival(Of(i)) || Arrival(Of(PlaceAt(Round))) != Arrival(Of(i))) ++Other;
		}
		int32 Same = 0;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			if (!GOMGPlaces::HasCheckedLanding(i) || PlaceAt(GOMGPlaces::LandingOf(i)) != i) continue;   // two landings on one spot: either will do
			const FGOMGPlaceDef& P = GOMGPlaces::Get(i);
			Sent = FSent(); GOMGClient::GoToPlace(i);
			const FSent Click = Sent;
			Sent = FSent(); SubmitLine(FString::Printf(TEXT("/tp %.2f %.2f %.2f"), P.LX / 100.0, P.LY / 100.0, P.LZ / 100.0));
			++Same;
			Ok(Sent.N == 1 && Sent.Target.Equals(Click.Target) && Sent.bHint && Sent.Hint.Equals(Click.Hint) && Sent.Flags == Click.Flags && Sent.Label == Click.Label && Sent.After == Click.After && Sent.bHurts == Click.bHurts,
				L"a line off the map isn't the trip a click is", GOMGPlaces::IdOf(i));
		}
		Ok(Same > 2900, L"hardly any line off the map is compared with a click", FString(std::to_wstring(Same)));
		Ok(Other <= 2, L"landings next to each other say different things", FString(std::to_wstring(Other)));
		Ok(PlaceAt(GOMGPlaces::LandingOf(S) + FVector(200, 0, 0)) != S && PlaceAt(GOMGPlaces::LandingOf(S) + FVector(0, 0, 900)) != S, L"a spot somewhere else has the place's warning");
		const FVector SL = GOMGPlaces::LandingOf(S);
		Sent = FSent(); SubmitLine(FString::Printf(TEXT("/tp %d %d %d"), (int)(SL.X / 100), (int)(SL.Y / 100), (int)(SL.Z / 100)));
		Ok(Sent.N == 1 && Sent.After == Arrival(Sphere) && Sent.bHurts, L"the line the map copies says nothing on arrival", Sent.After);
		{
			FGOMGSpot Been; Been.Name = TEXT("x"); Been.Feet = SL;
			Sent = FSent(); GOMGClient::GoToSpot(Been);
			Ok(Sent.N == 1 && Sent.After == Arrival(Sphere) && Sent.bHurts && Sent.Flags == GOMGFlags::ExactFirst, L"a place you've been to says nothing on arrival", Sent.After);
			Been.Feet = SL + FVector(0, 3000, 0);
			Sent = FSent(); GOMGClient::GoToSpot(Been);
			Ok(Sent.N == 1 && Sent.After.IsEmpty() && !Sent.bHurts, L"your own place warns of what isn't there", Sent.After);
		}
		if (bPrint) std::fwprintf(stdout, L"  %d places with something to say, %d of them red, %zu different warnings in %d lines; longest: row %d, bar %d and %d lines (%s)\n", Any, Red1, Kinds.size(), N, LongRed, LongLand, LongQuiet, LongQuietAt.c_str());
	}

	// ── which way you look once you've landed (GOMGFacing.h) ──
	void Facing()
	{
		auto Near = [](double A, double B) { double D = std::fmod(std::fabs(A - B), 360.0); return D < .01 || D > 359.99; };
		const FVector Spot(149941, 146722, 12300);
		// a line off the map: the spot itself, and the landing a rounding error away from it, whichever way
		for (const FVector& Off : { FVector(0, 0, 94), FVector(0.0000001, -0.0000003, 94), FVector(-0.4, 0.2, 94), FVector(9, -12, 94) })
			for (const double Came : { -170.0, -45.0, 0.0, 33.5, 180.0 })
				Ok(Near(GOMGFacing::Yaw(Spot, Spot + Off, Came, false), Came), L"on the spot itself you're turned round by chance");
		// beside a place: towards it, whatever you looked at before
		struct FWay { double DX, DY, Yaw; };
		for (const FWay& W : { FWay{ 250, 0, 0 }, FWay{ 0, 250, 90 }, FWay{ -250, 0, 180 }, FWay{ 0, -250, -90 }, FWay{ 180, 180, 45 }, FWay{ 60, 0, 0 } })
			Ok(Near(GOMGFacing::Yaw(Spot, Spot - FVector(W.DX, W.DY, 400), 77, false), W.Yaw), L"you don't face the place you went to");
		// the map's line for a place, and a trip from before: the landing's own numbers, and you look at the place
		int32 Turned = 0;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			if (!GOMGPlaces::HasCheckedLanding(i)) continue;
			const FVector L = GOMGPlaces::LandingOf(i), At = GOMGPlaces::LocationOf(i);
			if (FVector::Dist2D(L, At) < 200.0 || GOMGHurts::PlaceAt(L) != i) continue;
			++Turned;
			Ok(Near(GOMGFacing::Yaw(GOMGFacing::Thing(L, false), L, 77, false), std::atan2(At.Y - L.Y, At.X - L.X) * 180.0 / 3.14159265358979323846), L"the map's line doesn't turn you to the place", GOMGPlaces::IdOf(i));
			Ok(GOMGFacing::Thing(At, true).Equals(At), L"from the list you look at something else than you picked", GOMGPlaces::IdOf(i));
		}
		Ok(Turned > 2000, L"the map's line turns you to hardly any place", FString(std::to_wstring(Turned)));
		Ok(GOMGFacing::Thing(Spot, false).Equals(Spot), L"a spot of your own is taken for a place's");
		// Return: as you stood, however far the spot is off now
		Ok(Near(GOMGFacing::Yaw(Spot, Spot + FVector(300, 0, 0), 123, true), 123), L"Return turns you round");
	}

	// ── one exact spot, and when it won't have you: right beside it, on top of what's there, or not at all (GOMGLanding.h) ──
	void NextTo()
	{
		// a world of its own: a floor, round things that stand on it, and rocks that stop you and your look from outside only
		struct FPost { double X, Y, R; };
		struct FTest
		{
			std::vector<FPost> Posts, Rocks, Tops; double FloorZ = 1000, TopZ = 0, StepFrom = 1e9, StepZ = 0; int32 Looks = 0; bool bExactly = false;
			static double Off(const FPost& P, double X, double Y) { return std::hypot(X - P.X, Y - P.Y); }
			bool Find(const FVector& At, FVector& Out)
			{
				return GOMGLanding::At(At,
					[this](double X, double Y, FVector& F) { F = FVector(X, Y, X > StepFrom ? FloorZ + StepZ : FloorZ); for (const FPost& T : Tops) if (Off(T, X, Y) < T.R) F.Z += TopZ; return true; },
					[this](const FVector& F) { for (const FPost& P : Posts) if (Off(P, F.X, F.Y) < P.R + 40) return false; return true; },
					[this](const FVector& A, const FVector& B)
					{
						++Looks;
						for (const FPost& R : Rocks)   // seen from inside there's nothing there
							if (Off(R, A.X, A.Y) >= R.R) for (int32 i = 1; i <= 100; ++i) if (Off(R, A.X + (B.X - A.X) * i / 100, A.Y + (B.Y - A.Y) * i / 100) < R.R) return false;
						return true;
					}, Out, bExactly);
			}
		};
		const FVector At(5000, -7000, 1000);
		auto Flat = [&](const FVector& F) { return FVector::Dist2D(F, At); };
		FVector F;
		{ FTest W; Ok(W.Find(At, F) && W.bExactly && F.Equals(At), L"a free spot isn't where you land"); }
		{ FTest W; W.FloorZ = 1045; Ok(W.Find(At, F) && W.bExactly && Flat(F) == 0 && F.Z == 1045, L"a floor a hand higher isn't the spot's own"); }
		{ FTest W; W.Tops = { { 5000, -7000, 90 } }; W.TopZ = 115; Ok(W.Find(At, F) && !W.bExactly && F.Z == 1000 && Flat(F) >= 99 && Flat(F) < 205, L"you're put on top of a boulder with the ground a step away"); }
		{ FTest W; W.Tops = { { 5000, -7000, 3000 } }; W.TopZ = 100; Ok(W.Find(At, F) && Flat(F) == 0 && F.Z == 1100, L"on your own floor over the spot you aren't put on it"); }
		{ FTest W; W.Tops = { { 5000, -7000, 3000 } }; W.TopZ = 100; W.Posts = { { 5000, -7000, 60 } }; Ok(W.Find(At, F) && F.Z == 1100 && Flat(F) <= 101, L"with a machine on your own floor over the spot you aren't put beside it"); }
		{ FTest W; W.Posts = { { 5000, -7000, 60 } }; Ok(W.Find(At, F) && !W.bExactly && Flat(F) <= 101 && Flat(F) >= 99, L"with a thing on the landing you aren't put a step beside it"); }
		{ FTest W; W.Posts = { { 5000, -7000, 220 } }; Ok(W.Find(At, F) && Flat(F) > 259 && Flat(F) < 305, L"with a big thing on it you aren't put past it"); }
		{ FTest W; W.Posts = { { 5000, -7000, 900 } }; Ok(!W.Find(At, F), L"a landing with no room anywhere near still gives one"); }
		{
			// a rock's face a step away on three sides: never in it, though from in there you'd see out
			FTest W; W.Posts = { { 5000, -7000, 60 } }; W.Rocks = { { 5250, -7000, 200 }, { 5000, -6750, 200 }, { 4750, -7000, 200 } };
			const bool bGot = W.Find(At, F);
			bool bIn = false; for (const auto& R : W.Rocks) bIn |= FTest::Off(R, F.X, F.Y) < R.R;
			Ok(bGot && !bIn, L"beside the landing is inside a rock");
		}
		{
			// and not the other way round either: the checked spot itself in the rock's shell, so to speak
			FTest W; W.Posts = { { 5000, -7000, 100 } }; W.Rocks = { { 5000, -7000, 150 } };   // no room inside, plenty outside
			Ok(!W.Find(At, F), L"beside the landing is on the other side of a rock's face");
		}
		{ FTest W; W.Posts = { { 5000, -7000, 60 } }; W.StepFrom = 5001; W.StepZ = -400; Ok(W.Find(At, F) && F.X <= 5001 && F.Z == 1000, L"beside the landing is another level"); }
		// the ones we moved off their place, and only those: there, right beside it, or not at all
		int32 Only = 0;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			if (!GOMGPlaces::IsOnlyThere(i)) continue;
			++Only;
			Ok(GOMGPlaces::HasCheckedLanding(i) && !GOMGPlaces::HasNoLanding(i) && GOMGPlaces::IsOnlyThere(GOMGHurts::PlaceAt(GOMGPlaces::LandingOf(i))), L"a moved landing isn't known by its own spot", GOMGPlaces::IdOf(i));
		}
		Ok(Only > 60 && Only < 200, L"none of the moved landings is marked, or far too many are", FString(std::to_wstring(Only)));
		Ok(GOMGPlaces::IsOnlyThere(GOMGPlaces::FindById(TEXT("285fa472"))) && !GOMGPlaces::IsOnlyThere(GOMGPlaces::FindById(TEXT("5a804216"))) && !GOMGPlaces::IsOnlyThere(INDEX_NONE), L"the wrong landings are marked as moved");
	}

	// ── nothing hurts you while a trip holds you, nor for five seconds after; and it's over after every one of them (GOMGShield.h) ──
	void Cover()
	{
		using namespace GOMGShield;
		const FString Me = TEXT("me"), You = TEXT("you");
		// a hold as the server's tick runs it: every tenth of a second, for so long. Open for one blow in between = red
		struct FTrip
		{
			TList<FString> L; double T = 1000; bool bOpen = false;
			void Held(const FString& Who, double For) { L.Hold(Who, T); for (double E = T + For; T < E; T += .1) { for (int32 k = 0; k < 10; ++k) bOpen |= !L.Covers(Who, T + k * .01); L.Hold(Who, T); } }
			double Left(const FString& Who) const { double S = 0; while (S < 1000 && L.Covers(Who, T + S)) S += .05; return S; }
		};
		auto Is = [](double A, double B) { return std::fabs(A - B) <= .11; };
		for (const double For : { .6, 2.4, 25.1 }) { FTrip X; X.Held(Me, For); Ok(!X.bOpen, L"held, and something can hurt you"); }
		{ FTrip X; X.Held(Me, 2); const double S = X.L.Land(Me, X.T, 90000); Ok(S == 5 && Is(X.Left(Me), 5.5), L"after landing it isn't five seconds", FString(std::to_wstring(X.Left(Me)))); }
		// every way a trip can end: it's over, at once or when it runs out, and it never comes back
		{ FTrip X; X.Held(Me, 2); X.L.End(Me, X.T); Ok(X.Left(Me) == 0, L"a refused trip leaves you covered"); }
		{ FTrip X; X.Held(Me, 25.1); X.L.End(Me, X.T); Ok(X.Left(Me) == 0, L"a hold that timed out with no landing leaves you covered"); }
		{ FTrip X; X.Held(Me, 2); Ok(X.Left(Me) <= 10.01, L"nobody ends the hold, and the cover never runs out", FString(std::to_wstring(X.Left(Me)))); }
		{ FTrip X; X.Held(Me, 2); X.L.Clear(); Ok(X.Left(Me) == 0, L"the mod shuts down and you stay covered"); }
		{ FTrip X; X.Held(Me, 2); X.L.Land(Me, X.T, 90000); X.T += 600; Ok(X.Left(Me) == 0, L"ten minutes later you're still covered"); }
		{ FTrip X; Ok(X.Left(Me) == 0, L"covered without a trip"); }
		{ FTrip X; X.Held(Me, 2); Ok(X.Left(You) == 0, L"somebody else is covered too"); X.L.Land(Me, X.T, 90000); Ok(X.Left(You) == 0, L"somebody else is covered too"); }
		{ FTrip X; X.L.Hold(You, X.T); X.Held(Me, 2); X.L.End(You, X.T); Ok(!X.bOpen && X.Left(Me) > 0 && X.Left(You) == 0, L"one player's end ends another's"); }
		// paused: the world's seconds stand still, and so does this
		{ FTrip X; X.Held(Me, 2); X.L.Land(Me, X.T, 90000); X.T += 2; const double Before = X.Left(Me); Ok(Is(Before, 3.5) && X.Left(Me) == Before, L"a pause eats the five seconds"); }
		// no way through a fight
		{ FTrip X; X.Held(Me, 2); Ok(X.L.Land(Me, X.T, 300) == 0 && X.Left(Me) == 0, L"a trip to where you stand covers you"); }
		{
			FTrip X; X.Held(Me, 1); X.L.Land(Me, X.T, 90000); X.T += 3; X.Held(Me, 1); Ok(!X.bOpen, L"held a second time, and something can hurt you");
			Ok(X.L.Land(Me, X.T, 90000) == 1 && Is(X.Left(Me), 1), L"landing again within a minute gives the full time once more");
			for (int32 k = 0; k < 5; ++k) { X.T += 9; X.Held(Me, 1); Ok(X.L.Land(Me, X.T, 90000) == 1 && Is(X.Left(Me), 1), L"landing again within a minute gives the full time once more"); }
			X.T += 20; X.Held(Me, 1); Ok(X.L.Land(Me, X.T, 90000) == 5, L"a minute after the last five seconds you don't get them again");
		}
		{ FTrip X; X.Held(Me, 2); X.L.Land(Me, X.T, 90000); X.L.End(Me, X.T); X.T += 70; for (int32 k = 0; k < 50; ++k) { X.L.Hold(FString(std::to_wstring(k)), X.T); X.L.Land(FString(std::to_wstring(k)), X.T, 90000); X.T += 70; } Ok(X.L.Num() <= 2, L"the list keeps everybody who ever travelled"); }
		{ TList<FString> L; L.Hold(Me, 5000); Ok(!L.Covers(Me, 3), L"a new world's clock starts and you're covered for an hour"); }

		// the look at what's round you, while it loads: three the same, running
		GOMGLanding::FLooks K; const FVector A(1, 2, 3), B(300, 2, 3);
		Ok(!K.Add(true, A) && !K.Add(true, A) && K.Add(true, A), L"three looks the same aren't enough, or two are");
		K = GOMGLanding::FLooks(); K.Add(true, A); K.Add(true, A); Ok(!K.Add(true, B) && !K.Add(false, B) && !K.Add(true, B) && !K.Add(true, B) && K.Add(true, B), L"a landing that moved or went is taken for a settled one");
	}

	// ── and what you read about it: only when the server says so, only where something would hurt you, and not a second too long ──
	void CoverWords()
	{
		using namespace GOMGHurts;
		const FGOMGHurtDef Sphere = Of(GOMGPlaces::FindById(TEXT("285fa472"))), None = { "", 0, 0, 0 }, Beasts = { "", 0, 0x10, 0 }, Nightly = { "", 0, 0, 0x10 }, Fall = { "", Drop, 0, 0 }, Zone = { "", Combat, 0, 0 }, DarkZone = { "", CombatNight, 0, 0x400 };
		const FText X = FText::FromString(TEXT("X"));
		GNow = 500;
		GOMGClient::SayArrival(X, Arrival(Sphere), Sphere, 5);
		Ok(Sent.Said == TEXT("You're at X. Gas Mask and Hazmat Suit on: poison gas and radiation. Nothing can hurt you for 5 seconds.") && GOMGClient::ToastFor == 5 && GOMGClient::bToastRed, L"the arrival line in the gas doesn't say you're covered", Sent.Said);
		GNow = 504.9; GOMGClient::EndCover(GNow); Ok(Sent.Said.Contains(TEXT("Nothing can hurt")), L"the line is over before the five seconds are");
		GNow = 505; GOMGClient::EndCover(GNow);
		Ok(Sent.Said == TEXT("You're at X. Gas Mask and Hazmat Suit on: poison gas and radiation.") && GOMGClient::bToastRed, L"after five seconds it still says nothing can hurt you", Sent.Said);
		GOMGClient::SayArrival(X, FString(), Beasts, 5);
		Ok(Sent.Said == TEXT("You're at X. Hostile creatures nearby: nothing can hurt you for 5 seconds."), L"the arrival line among creatures doesn't say you're covered", Sent.Said);
		GOMGClient::Toast(FText::FromString(TEXT("Going to Y…"))); GNow = 700; GOMGClient::EndCover(GNow); Ok(Sent.Said == TEXT("Going to Y…"), L"the rest of an old arrival line lands on a new one", Sent.Said);
		for (const double S : { 0., 1. }) for (const FGOMGHurtDef& H : { Sphere, Beasts }) { GOMGClient::SayArrival(X, Arrival(H), H, S); Ok(!Sent.Said.Contains(TEXT("othing can hurt")), L"it says nothing can hurt you, and that isn't so", Sent.Said); }
		GOMGClient::SayArrival(X, Arrival(Zone), Zone, 5); Ok(Has(Sent.Said, TEXT("nothing can hurt you for 5 seconds.")), L"the arrival line in a combat zone doesn't say you're covered", Sent.Said);
		for (const FGOMGHurtDef& H : { None, Nightly, Fall, DarkZone }) { GOMGClient::SayArrival(X, Arrival(H), H, 5); Ok(!Sent.Said.Contains(TEXT("othing can hurt")), L"it says nothing can hurt you where nothing would", Sent.Said); }
		Ok(GOMGShield::NumberFor(7) == -7, L"the cover's message can be taken for a landing");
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
	if (bPrint) std::fwprintf(stdout, L"warnings: what hurts where you land, every kind of it in every language\n");
	Hurts(bPrint);
	Facing();
	NextTo();
	if (bPrint) std::fwprintf(stdout, L"cover: every way a trip can end, and what you read\n");
	Cover();
	CoverWords();
	if (bPrint) std::fwprintf(stdout, L"places.json: 1.1.1's file, a death, a damaged file\n");
	Store();
	if (bPrint) std::fwprintf(stdout, L"GOMGStoreTest.cpp, as it runs in the editor\n");
	{ FGOMGStoreTest T; T.RunTest(FString()); Checks += T.Checks; Fails += T.Fails; }
	NoClasses();
	std::fwprintf(stdout, L"%s: %d checks, %d failed\n", Fails ? L"RED" : L"GREEN", Checks, Fails);
	return Fails ? 1 : 0;
}
