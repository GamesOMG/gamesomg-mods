// Doggo Recall for Satisfactory: the words of the Doggos heading, its row, and which doggo comes first. No widgets and no
// world in here: satisfactory/tests runs this file over every language.
#pragma once

#include "CoreMinimal.h"
#include "GamesOMGDoggosRCO.h"
#include "GDoggoNames.h"
#include "GDoggoRows.h"

namespace GDoggoText
{
	constexpr int32 NameMax = 60;              // as long as a name of your own places
	constexpr float LeadW = 36;                // the dot and what's around it
	constexpr float BringW = 84, BringGap = 8; // the button at the right; the name, the distance and the region keep clear of it
	constexpr double Beside = 800.0;           // a moment after the move it has had time for a few steps, no more

	inline FString Bring() { return TEXT("Bring here"); }

	/** The game's own word for the animal, in your language */
	inline FString Kind() { return GDoggoNames::GameText(TEXT("World_Data"), TEXT("Creatures/LizardDoggo"), TEXT("Lizard Doggo")).ToString(); }

	/** The heading. The game has no word for more than one, so in another language it's the word for one of them; where the game
	 *  leaves that in English, ours */
	inline FString Heading()
	{
		const FString One = GDoggoNames::GameText(TEXT("World_Data"), TEXT("Creatures/LizardDoggo"), TEXT("Doggos")).ToString();
		return One.Equals(TEXT("Lizard Doggo")) ? FString(TEXT("Doggos")) : One;
	}

	inline FString NameOf(const FGamesOMGDoggo& D) { return D.Name.IsEmpty() ? Kind() : D.Name; }

	/** The region a spot is in: that of the nearest map place within 1 km, as Save here names a spot. Empty when nothing is near */
	inline FString RegionAt(const FVector& At)
	{
		int32 Near = INDEX_NONE;
		double BestD = 100000.0;
		for (int32 i = 0; i < GDoggoNames::Num(); ++i)
		{
			const double D = FVector::Dist2D(GDoggoNames::LocationOf(i), At);
			if (D <= BestD && GDoggoNames::Get(i).Region >= 0) { Near = i; BestD = D; }
		}
		return Near == INDEX_NONE ? FString() : GDoggoNames::RegionName(GDoggoNames::Get(Near).Region).ToString();
	}

	/** What a search looks through: the name, the animal's own word, the heading and the region, as a map place's row has its layer's */
	inline FString SearchText(const FGamesOMGDoggo& D) { return GDoggoRows::Lower(NameOf(D) + TEXT(" ") + Kind() + TEXT(" ") + Heading() + TEXT(" ") + RegionAt(D.At)); }

	/** Which rows there are and in what order: nearest first whatever the list's sort is. Filter: as the panel keeps it, through Lower */
	inline TArray<int32> Order(const TArray<FGamesOMGDoggo>& L, const FString& Filter, const FVector& Me, bool bMe)
	{
		TArray<int32> Out;
		for (int32 i = 0; i < L.Num(); ++i)
			if (Filter.IsEmpty() || GDoggoRows::Matches(SearchText(L[i]), Filter)) Out.Add(i);
		if (bMe) Out.StableSort([&](int32 A, int32 B) { return FVector::Dist2D(L[A].At, Me) < FVector::Dist2D(L[B].At, Me); });
		return Out;
	}

	/** Its row: the name and how far on top, the region on its own line, both clear of the button */
	inline GDoggoRows::FLook Look(const FGamesOMGDoggo& D, const FVector& Me, bool bMe, const GDoggoRows::FMeasure& NameFont, const GDoggoRows::FMeasure& SmallFont)
	{
		FString Height;
		const FString Dist = GDoggoRows::HowFar(D.At, Me, bMe, Height);
		return GDoggoRows::Lay(NameOf(D), RegionAt(D.At), true, Dist, Height, LeadW + BringW + BringGap, false, NameFont, SmallFont);
	}

	/** "in Rocky Desert, 1.2 km from you, 40 m below"; what isn't known is left out */
	inline FString WhereIs(const FVector& At, const FVector& Me, bool bMe)
	{
		const FString Region = RegionAt(At);
		FString S = Region.IsEmpty() ? FString(TEXT("out")) : FString(TEXT("in ")) + Region;
		if (!bMe) return S;
		S += TEXT(", ") + GDoggoRows::Distance(FVector::Dist2D(At, Me)) + TEXT(" from you");
		const double Dz = (At.Z - Me.Z) / 100.0;
		if (FMath::Abs(Dz) >= 3.0) S += FString::Printf(TEXT(", %d m %s"), FMath::RoundToInt(FMath::Abs(Dz)), Dz > 0 ? TEXT("higher") : TEXT("lower"));
		return S;
	}

	inline bool IsBad(EGamesOMGBring R) { return R != EGamesOMGBring::Here; }

	/** The line you get. Name: the doggo's. Where: WhereIs of the place the server says it's at now */
	inline FString Say(EGamesOMGBring R, const FString& Name, const FString& Where)
	{
		const FString Stays = TEXT(" ") + Name + TEXT(" stays where it is.");
		switch (R)
		{
		case EGamesOMGBring::Here: return Name + TEXT(" is here.");
		case EGamesOMGBring::YouDown: return TEXT("You're down or respawning.") + Stays;
		case EGamesOMGBring::YouInVehicle: return TEXT("Get out of the vehicle first.") + Stays;
		case EGamesOMGBring::YouInAir: return TEXT("You're in the air: stand on the ground first.") + Stays;
		case EGamesOMGBring::YouSwimming: return TEXT("You're swimming: stand on dry ground first.") + Stays;
		case EGamesOMGBring::YouNotStanding: return TEXT("Stand on the ground first, not on a ladder, in a tube or on a zip line.") + Stays;
		case EGamesOMGBring::NoRoom: return FString(TEXT("No room here. It needs floor within 4 m of you, level with you, in sight and away from an edge.")) + Stays;
		case EGamesOMGBring::ItsGone: return Name + TEXT(" isn't in this world any more. Nothing moved.");
		case EGamesOMGBring::ItsDead: return Name + TEXT(" is dead. Nothing moved.");
		case EGamesOMGBring::ItsWild: return Name + TEXT(" isn't tame any more. Nothing moved.");
		case EGamesOMGBring::ItsDown: return Name + TEXT(" has been knocked over. Try again when it's on its feet. Nothing moved.");
		case EGamesOMGBring::ItsHandled: return TEXT("Another player is busy with ") + Name + TEXT(". Try again in a moment. Nothing moved.");
		case EGamesOMGBring::WindowOpen: return TEXT("Close the game's own window first.") + Stays;
		case EGamesOMGBring::Busy: return TEXT("One at a time: the last one is still on its way. Nothing moved.");
		case EGamesOMGBring::Disabled: return TEXT("This server has bringing doggos off for guests.") + Stays;
		case EGamesOMGBring::WontMove: return TEXT("The game wouldn't move ") + Name + TEXT(". It's still ") + Where + TEXT(".");
		case EGamesOMGBring::Died: return Name + TEXT(" was moved and then died, ") + Where + TEXT(".");
		case EGamesOMGBring::Strayed: return Name + TEXT(" was moved and didn't stay beside you. It's ") + Where + TEXT(".");
		}
		return FString();
	}
}
