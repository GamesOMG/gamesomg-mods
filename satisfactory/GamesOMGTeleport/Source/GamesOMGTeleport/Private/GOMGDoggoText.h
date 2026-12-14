// GamesOMG Teleport for Satisfactory: the words of the Doggos heading, its row, and which doggo comes first. No widgets and no
// world in here: satisfactory/tests runs this file over every language.
#pragma once

#include "CoreMinimal.h"
#include "GOMGDoggoRCO.h"
#include "GOMGPlaces.h"
#include "GOMGRowText.h"

namespace GOMGDoggoText
{
	constexpr int32 NameMax = 60;              // as long as a name of your own places
	constexpr float LeadW = 36;                // the dot and what's around it
	constexpr float BringW = 84, BringGap = 8; // the button at the right; the name, the distance and the region keep clear of it
	constexpr double Beside = 800.0;           // a moment after the move it has had time for a few steps, no more

	inline FString Bring() { return TEXT("Bring here"); }

	/** The game's own word for the animal, in your language */
	inline FString Kind() { return GOMGPlaces::GameText(TEXT("World_Data"), TEXT("Creatures/LizardDoggo"), TEXT("Lizard Doggo")).ToString(); }

	/** The heading. The game has no word for more than one, so in another language it's the word for one of them; where the game
	 *  leaves that in English, ours */
	inline FString Heading()
	{
		const FString One = GOMGPlaces::GameText(TEXT("World_Data"), TEXT("Creatures/LizardDoggo"), TEXT("Doggos")).ToString();
		return One.Equals(TEXT("Lizard Doggo")) ? FString(TEXT("Doggos")) : One;
	}

	inline FString NameOf(const FGOMGDoggo& D) { return D.Name.IsEmpty() ? Kind() : D.Name; }

	/** The region a spot is in: that of the nearest map place within 1 km, as Save here names a spot. Empty when nothing is near */
	inline FString RegionAt(const FVector& At)
	{
		int32 Near = INDEX_NONE;
		double BestD = 100000.0;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			const double D = FVector::Dist2D(GOMGPlaces::LocationOf(i), At);
			if (D <= BestD && GOMGPlaces::Get(i).Region >= 0) { Near = i; BestD = D; }
		}
		return Near == INDEX_NONE ? FString() : GOMGPlaces::RegionName(GOMGPlaces::Get(Near).Region).ToString();
	}

	/** What a search looks through: the name, the animal's own word, the heading and the region, as a map place's row has its layer's */
	inline FString SearchText(const FGOMGDoggo& D) { return GOMGRows::Lower(NameOf(D) + TEXT(" ") + Kind() + TEXT(" ") + Heading() + TEXT(" ") + RegionAt(D.At)); }

	/** Which rows there are and in what order: nearest first whatever the list's sort is. Filter: as the panel keeps it, through Lower */
	inline TArray<int32> Order(const TArray<FGOMGDoggo>& L, const FString& Filter, const FVector& Me, bool bMe)
	{
		TArray<int32> Out;
		for (int32 i = 0; i < L.Num(); ++i)
			if (Filter.IsEmpty() || GOMGRows::Matches(SearchText(L[i]), Filter)) Out.Add(i);
		if (bMe) Out.StableSort([&](int32 A, int32 B) { return FVector::Dist2D(L[A].At, Me) < FVector::Dist2D(L[B].At, Me); });
		return Out;
	}

	/** Its row: the name and how far on top, the region on its own line, both clear of the button */
	inline GOMGRows::FLook Look(const FGOMGDoggo& D, const FVector& Me, bool bMe, const GOMGRows::FMeasure& NameFont, const GOMGRows::FMeasure& SmallFont)
	{
		FString Height;
		const FString Dist = GOMGRows::HowFar(D.At, Me, bMe, Height);
		return GOMGRows::Lay(NameOf(D), RegionAt(D.At), true, Dist, Height, LeadW + BringW + BringGap, false, NameFont, SmallFont);
	}

	/** "in Rocky Desert, 1.2 km from you, 40 m below"; what isn't known is left out */
	inline FString WhereIs(const FVector& At, const FVector& Me, bool bMe)
	{
		const FString Region = RegionAt(At);
		FString S = Region.IsEmpty() ? FString(TEXT("out")) : FString(TEXT("in ")) + Region;
		if (!bMe) return S;
		S += TEXT(", ") + GOMGRows::Distance(FVector::Dist2D(At, Me)) + TEXT(" from you");
		const double Dz = (At.Z - Me.Z) / 100.0;
		if (FMath::Abs(Dz) >= 3.0) S += FString::Printf(TEXT(", %d m %s"), FMath::RoundToInt(FMath::Abs(Dz)), Dz > 0 ? TEXT("higher") : TEXT("lower"));
		return S;
	}

	inline bool IsBad(EGOMGBring R) { return R != EGOMGBring::Here; }

	/** The line you get. Name: the doggo's. Where: WhereIs of the place the server says it's at now */
	inline FString Say(EGOMGBring R, const FString& Name, const FString& Where)
	{
		const FString Stays = TEXT(" ") + Name + TEXT(" stays where it is.");
		switch (R)
		{
		case EGOMGBring::Here: return Name + TEXT(" is here.");
		case EGOMGBring::YouDown: return TEXT("You're down or respawning.") + Stays;
		case EGOMGBring::YouInVehicle: return TEXT("Get out of the vehicle first.") + Stays;
		case EGOMGBring::YouInAir: return TEXT("You're in the air: stand on the ground first.") + Stays;
		case EGOMGBring::YouSwimming: return TEXT("You're swimming: stand on dry ground first.") + Stays;
		case EGOMGBring::YouNotStanding: return TEXT("Stand on the ground first, not on a ladder, in a tube or on a zip line.") + Stays;
		case EGOMGBring::NoRoom: return FString(TEXT("No room here. It needs floor within 4 m of you, level with you, in sight and away from an edge.")) + Stays;
		case EGOMGBring::ItsGone: return Name + TEXT(" isn't in this world any more. Nothing moved.");
		case EGOMGBring::ItsDead: return Name + TEXT(" is dead. Nothing moved.");
		case EGOMGBring::ItsWild: return Name + TEXT(" isn't tame any more. Nothing moved.");
		case EGOMGBring::ItsDown: return Name + TEXT(" has been knocked over. Try again when it's on its feet. Nothing moved.");
		case EGOMGBring::ItsHandled: return TEXT("Another player is busy with ") + Name + TEXT(". Try again in a moment. Nothing moved.");
		case EGOMGBring::WindowOpen: return TEXT("Close the game's own window first.") + Stays;
		case EGOMGBring::Busy: return TEXT("One at a time: the last one is still on its way. Nothing moved.");
		case EGOMGBring::Disabled: return TEXT("This server has teleporting off for guests.") + Stays;
		case EGOMGBring::WontMove: return TEXT("The game wouldn't move ") + Name + TEXT(". It's still ") + Where + TEXT(".");
		case EGOMGBring::Died: return Name + TEXT(" was moved and then died, ") + Where + TEXT(".");
		case EGOMGBring::Strayed: return Name + TEXT(" was moved and didn't stay beside you. It's ") + Where + TEXT(".");
		}
		return FString();
	}
}
