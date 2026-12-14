// GamesOMG Teleport for Satisfactory: what stands in the box or on your clipboard, read as a trip. No widgets and no game in here,
// so satisfactory/tests runs this very file outside the game.
//
// Up to 1.2.0 only "/tp X Y Z" went anywhere. The game's own map gives two numbers ("Coordinates:  -2002, -177") and so does every
// pin of the GamesOMG map ("1,499, 1,467"), so two are enough now, with or without the /tp.
//
// What stays a search: anything that isn't two or three numbers and nothing else. "90", "5 modular" and "1,499" (one number: a whole
// metre here has four digits at most, so one digit, a comma and three digits are a thousand) look for places as they always did.
#pragma once

#include "CoreMinimal.h"
#include "GOMGPlaces.h"

namespace GOMGLine
{
	enum class EIs : uint8
	{
		Search,    // words, or one number: something to look for
		Numbers,   // X and Y, and maybe a height
		Wrong,     // begins with /tp, but can't be read
	};

	struct FRead
	{
		EIs Is = EIs::Search;
		int32 Num = 0;                // how many numbers
		double V[3] = { 0, 0, 0 };    // metres, as the in-game map counts them
		bool bSky = false;            // "~" for the height
	};

	/** The same text in the letters the reader knows. A browser writes the map's numbers the way its language does (1.499 · 1 499 ·
	 *  1’499, a long minus), and Arabic and Persian have digits and commas of their own */
	inline FString Plain(const FString& In)
	{
		FString Out;
		for (int32 i = 0; i < In.Len(); ++i)
		{
			const uint32 C = (uint32)In[i];
			if (C >= 0x0660 && C <= 0x0669) Out.AppendChar((TCHAR)(TEXT('0') + (C - 0x0660)));
			else if (C >= 0x06F0 && C <= 0x06F9) Out.AppendChar((TCHAR)(TEXT('0') + (C - 0x06F0)));
			else if (C == 0x2212 || (C >= 0x2010 && C <= 0x2015)) Out.AppendChar(TEXT('-'));
			else if (C == 0x2019 || C == 0x066C) Out.AppendChar(TEXT('\''));
			else if (C == 0x00A0 || C == 0x202F || C == 0x2009) Out.AppendChar((TCHAR)0x00A0);
			else if (C == 0x060C || C == 0xFF0C) Out.AppendChar(TEXT(','));
			else if (C == 0x066B) Out.AppendChar(TEXT('.'));
			else if (C == 0xFF1A) Out.AppendChar(TEXT(':'));
			else if (C == 0x00B7 || C == 0x3000 || C == TEXT('\t') || C == TEXT(';') || C == TEXT('|')) Out.AppendChar(TEXT(' '));
			else if (C == TEXT('\r')) Out.AppendChar(TEXT('\n'));
			else if ((C >= 0x200E && C <= 0x200F) || C == 0x061C || (C >= 0x202A && C <= 0x202E) || (C >= 0x2066 && C <= 0x2069) || C == 0xFEFF) {}   // marks nobody sees
			else Out.AppendChar(In[i]);
		}
		return Out.TrimStartAndEnd();
	}

	inline TCHAR At(const FString& S, int32 i) { return i >= 0 && i < S.Len() ? S[i] : TEXT('\0'); }
	inline bool IsDigit(const FString& S, int32 i) { const TCHAR C = At(S, i); return C >= TEXT('0') && C <= TEXT('9'); }
	inline bool IsBlank(TCHAR C) { return C == TEXT(' ') || C == (TCHAR)0x00A0; }
	/** A mark at i with one digit before it and three behind: what a thousand looks like */
	inline bool IsThousand(const FString& S, int32 i)
	{
		return IsDigit(S, i - 1) && S[i - 1] != TEXT('0') && !IsDigit(S, i - 2) && At(S, i - 2) != TEXT('.')
			&& IsDigit(S, i + 1) && IsDigit(S, i + 2) && IsDigit(S, i + 3) && !IsDigit(S, i + 4);
	}

	/** One number from i on, and i behind it. bDots, bBlanks: whether "1.499" and "1 499" are thousands in this text */
	inline bool Number(const FString& S, int32& i, bool bDots, bool bBlanks, double& Out)
	{
		const bool bMinus = At(S, i) == TEXT('-');
		if (bMinus || At(S, i) == TEXT('+')) ++i;
		const int32 From = i;
		double V = 0;
		auto Take = [&]() { while (IsDigit(S, i)) { V = V * 10 + (S[i] - TEXT('0')); ++i; } };
		Take();
		if (i == From || i - From > 6) return false;
		const TCHAR M = At(S, i);
		const bool bMark = M == TEXT(',') || M == TEXT('\'') || M == (TCHAR)0x00A0 || (bDots && M == TEXT('.')) || (bBlanks && M == TEXT(' '));
		if (bMark && IsThousand(S, i)) { ++i; Take(); }
		if (At(S, i) == TEXT('.') && IsDigit(S, i + 1))
		{
			double F = .1;
			for (++i; IsDigit(S, i); ++i, F /= 10) V += F * (S[i] - TEXT('0'));
		}
		Out = bMinus ? -V : V;
		return true;
	}

	/** Where the numbers begin: behind the game's "Coordinates:" in whatever language, or our card's "Map X, Y" */
	inline int32 AfterLabel(const FString& S)
	{
		if (S.StartsWith(TEXT("Map X, Y"))) return At(S, 8) == TEXT(':') ? 9 : 8;
		for (int32 i = 0; i < S.Len() && i < 32 && !IsDigit(S, i); ++i)
			if (S[i] == TEXT(':')) return S.Left(i).TrimEnd().Len() > 1 ? i + 1 : 0;   // a lone letter is "X:", read with its number
		return 0;
	}

	inline FRead Read(const FString& In)
	{
		FRead R;
		if (In.Len() > 200) return R;   // the clipboard can hold a whole book
		FString S = Plain(In);
		const bool bTp = S.StartsWith(TEXT("/tp"));
		if (bTp) { S = S.Mid(3); R.Is = EIs::Wrong; }
		int32 i = bTp ? 0 : AfterLabel(S);
		// "1.499, 1.467" is a German browser's 1,499, 1,467; "1499.5, 2.125" has decimals. A /tp line only ever has decimals
		bool bDots = !bTp, bCommas = false;
		for (int32 k = i; k < S.Len(); ++k)
		{
			if (S[k] == TEXT('.') && !IsThousand(S, k)) bDots = false;
			if (S[k] == TEXT(',')) bCommas = true;
		}
		const TCHAR* const Axis = TEXT("xyz");
		while (true)
		{
			// two lines of a list are two numbers too: not a pair, except behind /tp
			while (IsBlank(At(S, i)) || At(S, i) == TEXT(',') || (At(S, i) == TEXT('\n') && (bTp || R.Num == 0))) ++i;
			if (i >= S.Len()) break;
			if (R.Num == 3) return R;
			if ((At(S, i) | 0x20) == Axis[R.Num])
			{
				for (++i; IsBlank(At(S, i)); ++i) {}
				if (At(S, i) == TEXT(':') || At(S, i) == TEXT('=')) ++i;
				while (IsBlank(At(S, i))) ++i;
			}
			if (R.Num == 2 && At(S, i) == TEXT('~')) { ++i; R.bSky = true; }
			else if (!Number(S, i, bDots, !bTp && bCommas, R.V[R.Num])) return R;
			++R.Num;
			const TCHAR Next = At(S, i);
			if (i < S.Len() && !IsBlank(Next) && Next != TEXT(',') && Next != TEXT('\n')) return R;
		}
		if (R.Num >= 2) R.Is = EIs::Numbers;
		return R;
	}

	// ── where it goes ─────────────────────────────────────────────────────────────────────────────────────────────────────────
	/** Would the game's map print this coordinate as Metres? It divides by 100 and cuts the rest off. The list is in whole
	 *  centimetres, so a place on the edge of a metre is known by both numbers */
	inline bool Prints(int32 Cm, int64 Metres) { return (int64)((Cm - .5) / 100.0) == Metres || (int64)((Cm + .5) / 100.0) == Metres; }

	/** The list's places with these two numbers that have a landing */
	inline TArray<int32> PlacesAt(double X, double Y)
	{
		TArray<int32> Out;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			const FGOMGPlaceDef& P = GOMGPlaces::Get(i);
			if (Prints(P.X, (int64)X) && Prints(P.Y, (int64)Y) && !GOMGPlaces::HasNoLanding(i)) Out.Add(i);
		}
		return Out;
	}

	struct FTrip
	{
		enum class ETo : uint8 { Nowhere, Wrong, Place, Spot };
		ETo To = ETo::Nowhere;        // Nowhere: not a line, so a search
		int32 Place = INDEX_NONE;     // Place: that one's own landing
		FVector Target = FVector(0, 0, 0);
		bool bSky = false;            // Spot: no height, so the ground is looked for from the sky
		FString Label;                // Spot: the numbers
		FString After;                // said once you're there, behind "You're at …."
	};

	/** One place of those with the same two numbers: the highest, as a spot without a height is the highest ground. After says so */
	inline int32 Highest(const TArray<int32>& Hits, FString& After)
	{
		int32 Best = Hits[0];
		double Low = GOMGPlaces::LocationOf(Best).Z;
		for (const int32 i : Hits)
		{
			const double Z = GOMGPlaces::LocationOf(i).Z;
			if (Z > GOMGPlaces::LocationOf(Best).Z) Best = i;
			Low = FMath::Min(Low, Z);
		}
		if (GOMGPlaces::LocationOf(Best).Z - Low > 500.0)
			After = FString::Printf(TEXT("%d places have those two numbers: this is the top one. The list has them all."), Hits.Num());
		return Best;
	}

	/** The height of the nearest place in the list: where you wait while the ground of a spot without a height streams in */
	inline double HeightNear(double XCm, double YCm)
	{
		double Z = 0, BestD = -1;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			const FVector L = GOMGPlaces::LocationOf(i);
			const double D = (L.X - XCm) * (L.X - XCm) + (L.Y - YCm) * (L.Y - YCm);
			if (BestD < 0 || D < BestD) { BestD = D; Z = L.Z; }
		}
		return Z;
	}

	inline FTrip Plan(const FString& In)
	{
		FTrip T;
		const FString Word = In.TrimStartAndEnd();
		T.Place = Word.Len() == 8 ? GOMGPlaces::FindById(Word) : INDEX_NONE;
		if (T.Place != INDEX_NONE) { T.To = FTrip::ETo::Place; return T; }
		const FRead R = Read(In);
		if (R.Is == EIs::Search) return T;
		if (R.Is == EIs::Wrong) { T.To = FTrip::ETo::Wrong; return T; }
		if (R.Num == 2)
		{
			const TArray<int32> Hits = PlacesAt(R.V[0], R.V[1]);
			if (Hits.Num() > 0) { T.To = FTrip::ETo::Place; T.Place = Highest(Hits, T.After); return T; }
			T.After = TEXT("No height given, so you're on the surface: anything in a cave is below you.");
		}
		T.To = FTrip::ETo::Spot;
		T.bSky = R.bSky || R.Num == 2;
		// the in-game map shows world / 100 (metres); so does our web map's Copy Teleport
		T.Target = FVector(R.V[0] * 100.0, R.V[1] * 100.0, R.V[2] * 100.0);
		if (T.bSky) T.Target.Z = HeightNear(T.Target.X, T.Target.Y);
		T.Label = FString::Printf(TEXT("%d, %d"), (int32)R.V[0], (int32)R.V[1]);
		return T;
	}

	inline bool IsLine(const FString& In)
	{
		const FString Word = In.TrimStartAndEnd();
		return Read(In).Is != EIs::Search || (Word.Len() == 8 && GOMGPlaces::FindById(Word) != INDEX_NONE);
	}
}
