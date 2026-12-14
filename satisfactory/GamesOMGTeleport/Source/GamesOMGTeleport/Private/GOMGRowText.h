// GamesOMG Teleport for Satisfactory: what a place's row says, and where it goes. No widgets and no game in here, so
// satisfactory/tests runs this very file outside the game, over every place in every language.
//
// 1.1 gave a row one line and let what didn't fit go, front first. For a hard drive the front is what the crash site needs:
// "5 × Modular Frame · 1.2 km" came out as "1.2 km" (reported 13 Dec 2026: "some of the lines are blank and not stating what
// was needed"). Now the words never go. They sit beside the name when all of it fits there, else on their own line under it,
// wrapped if it's long. "40 m above you" moves down with them when the name needs the room. Only the distance can give way.
#pragma once

#include "CoreMinimal.h"

namespace GOMGRows
{
	/** How wide a line of text draws, in the panel's layout units */
	using FMeasure = TFunctionRef<float(const FString&)>;

	// the panel's fixed measures: the list inside the panel, its scroll bar, the note button, the gaps around the right-hand text
	constexpr float InnerW = 328, ScrollW = 12, NoteW = 28, SideGapL = 12, SideGapR = 4, UnderR = 10;
	constexpr float SideShare = .54f;   // the most of the main line the right-hand text may take
	constexpr float Slack = 1.03f;      // text is measured at 100 % and drawn at the screen's scale, a pixel here or there wider
	const TCHAR* const Sep = TEXT(" · ");

	inline FString Join(const FString& A, const FString& B) { return A.IsEmpty() ? B : B.IsEmpty() ? A : A + Sep + B; }

	/** Lower case in every alphabet. FString's own ToLower and its IgnoreCase only know A to Z, so "модульный каркас" didn't find
	 *  "Модульный каркас" */
	inline FString Lower(const FString& S) { return FText::FromString(S).ToLower().ToString(); }

	/** A search: every word of it is in the place's text, in any order ("hard drive modular frame"). Both through Lower */
	inline bool Matches(const FString& Text, const FString& Search)
	{
		TArray<FString> Words;
		Search.ParseIntoArray(Words, TEXT(" "));
		for (const FString& W : Words) if (!Text.Contains(W)) return false;
		return true;
	}

	inline FString Distance(double Cm)
	{
		const double M = Cm / 100.0;
		return M < 1000.0 ? FString::Printf(TEXT("%d m"), FMath::RoundToInt(M)) : FString::Printf(TEXT("%.1f km"), M / 1000.0);
	}

	/** "1.2 km" on the flat; Height: "40 m above you", only when the place is mostly straight up or down from you (the model's
	 *  RowMeta.ShowsHeight), else empty. Nothing when it isn't known where you are */
	inline FString HowFar(const FVector& Target, const FVector& Me, bool bMe, FString& Height)
	{
		Height.Reset();
		if (!bMe) return FString();
		const double Flat = FVector::Dist2D(Target, Me);
		const double Dy = (Target.Z - Me.Z) / 100.0;
		if (FMath::Abs(Dy) >= 20.0 && FMath::Abs(Dy) >= Flat / 100.0 * .5)
			Height = FString::Printf(TEXT("%d m %s you"), FMath::RoundToInt(FMath::Abs(Dy)), Dy > 0 ? TEXT("above") : TEXT("below"));
		return Distance(Flat);
	}

	struct FLook
	{
		FString Side;      // right of the name: the distance, and the words when everything fits there
		FString Under;     // the line under the name: the words, whole
		float NameW = 0;   // the width the name has: it wraps there
		float UnderW = 0;
	};

	/**
	 * Name: the row's name. What: the words that must be read (the need, the purity, the layer in a mixed list); may be empty.
	 * bOwnLine: What always gets its own line, so every row of a layer looks the same (hard drives, tapes, item stacks).
	 * Dist, Height: how far, and "40 m above you"; may be empty. LeadW: what stands left of the name. bNote: the row has the + button.
	 */
	inline FLook Lay(const FString& Name, const FString& What, bool bOwnLine, const FString& Dist, const FString& Height, float LeadW, bool bNote,
		const FMeasure& NameFont, const FMeasure& SmallFont)
	{
		const float MainW = InnerW - ScrollW - LeadW - (bNote ? NoteW : 0.f);
		const float SideMax = MainW * SideShare;
		auto Fits = [&](const FString& S) { return SmallFont(S) <= SideMax; };
		auto Room = [&](const FString& S) { return MainW - (S.IsEmpty() ? 0.f : SmallFont(S) + SideGapL + SideGapR); };
		FLook L;
		L.UnderW = InnerW - ScrollW - LeadW - UnderR;
		// beside the name: only when all of the words fit there with the distance, and the name still has room for itself
		if (!bOwnLine && !What.IsEmpty())
		{
			const FString Short = Join(What, Dist), Full = Join(Short, Height);
			for (const FString& S : { Full, Short })
				if (Fits(S) && NameFont(Name) * Slack <= Room(S))
				{
					L.Side = S;
					L.NameW = Room(S);
					if (S.Len() != Full.Len()) L.Under = Height;
					return L;
				}
		}
		const FString Both = Join(Dist, Height);
		const bool bBoth = Fits(Both) && NameFont(Name) * Slack <= Room(Both);
		L.Side = bBoth ? Both : Fits(Dist) ? Dist : FString();
		L.Under = bBoth ? What : Join(What, Height);
		L.NameW = Room(L.Side);
		return L;
	}
}
