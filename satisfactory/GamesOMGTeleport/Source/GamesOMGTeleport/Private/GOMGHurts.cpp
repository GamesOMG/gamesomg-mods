#include "GOMGHurts.h"

#include "GOMGPlaces.h"
#include "GOMGRowText.h"

#include "GOMGHurts.inl"

namespace
{
	const FGOMGPathDef GAS_MASK = { TEXT("/Game/FactoryGame/Resource/Equipment/GasMask/BP_EquipmentDescriptorGasmask.BP_EquipmentDescriptorGasmask_C"), TEXT("Gas Mask") };
	const FGOMGPathDef HAZMAT = { TEXT("/Game/FactoryGame/Resource/Equipment/HazmatSuit/BP_EquipmentDescriptorHazmatSuit.BP_EquipmentDescriptorHazmatSuit_C"), TEXT("Hazmat Suit") };

	TMap<FString, int32> GHurtIndex;

	FString GameName(const FGOMGPathDef& D) { return GOMGPlaces::ItemName(D.Class, D.English).ToString(); }

	/** "a", "a and b", "a, b and c" */
	FString List(const TArray<FString>& A)
	{
		FString O;
		for (int32 i = 0; i < A.Num(); ++i) O += (i == 0 ? TEXT("") : i == A.Num() - 1 ? TEXT(" and ") : TEXT(", ")) + A[i];
		return O;
	}

	// what takes your health, as a sentence needs it
	FString WhatHurts(const FGOMGHurtDef& H)
	{
		TArray<FString> A;
		if (H.What & GOMGHurts::Gas) A.Add(TEXT("poison gas"));
		if (H.What & GOMGHurts::Spores) A.Add(TEXT("a spore cloud"));
		if (H.What & GOMGHurts::Radiation) A.Add(TEXT("radiation"));
		return List(A);
	}

	// what keeps it off you: one mask does for gas and spores
	FString Gear(const FGOMGHurtDef& H)
	{
		TArray<FString> A;
		if (H.What & (GOMGHurts::Gas | GOMGHurts::Spores)) A.Add(GameName(GAS_MASK));
		if (H.What & GOMGHurts::Radiation) A.Add(GameName(HAZMAT));
		return List(A);
	}

	const TCHAR* const A_DROP = TEXT("A drop is one step away.");
	// one or the other: only at night where every one of them comes at night only
	FString Zone(const FGOMGHurtDef& H)
	{
		return H.What & GOMGHurts::Combat ? TEXT("Combat zone, enter at your own risk") : H.What & GOMGHurts::CombatNight ? TEXT("Combat zone at night, enter at your own risk") : TEXT("");
	}
	FString Under(const FString& A, const FString& B) { return A.IsEmpty() ? B : B.IsEmpty() ? A : A + TEXT("\n") + B; }
	FString Then(const FString& A, const FString& B) { return A.IsEmpty() ? B : B.IsEmpty() ? A : A + TEXT(" ") + B; }
}

namespace GOMGHurts
{
	FGOMGHurtDef Of(int32 Place)
	{
		const FGOMGHurtDef Nothing = { "", 0, 0, 0 };
		if (Place < 0 || Place >= GOMGPlaces::Num() || !GOMGPlaces::HasCheckedLanding(Place)) return Nothing;
		if (GHurtIndex.Num() == 0)
			for (int32 i = 0; i < (int32)UE_ARRAY_COUNT(GOMG_HURTS); ++i) GHurtIndex.Add(FString(ANSI_TO_TCHAR(GOMG_HURTS[i].Id)), i);
		const int32* Found = GHurtIndex.Find(GOMGPlaces::IdOf(Place));
		return Found ? GOMG_HURTS[*Found] : Nothing;
	}

	int32 PlaceAt(const FVector& Feet)
	{
		// the map copies whole metres or centimetres of it; two places' landings are never this close together with different air
		int32 Best = INDEX_NONE;
		double BestD = 150.0;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			const FGOMGPlaceDef& P = GOMGPlaces::Get(i);
			if (FMath::Abs(P.LX - Feet.X) > BestD || FMath::Abs(P.LY - Feet.Y) > BestD || !GOMGPlaces::HasCheckedLanding(i)) continue;
			const FVector L = GOMGPlaces::LandingOf(i);
			const double D = FVector::Dist2D(L, Feet);
			if (D < BestD && FMath::Abs(L.Z - Feet.Z) < 250.0) { Best = i; BestD = D; }
		}
		return Best;
	}

	FString Red(const FGOMGHurtDef& H)
	{
		FString O;
		if (H.What & Gas) O = TEXT("Gas");
		if (H.What & Spores) O = GOMGRows::Join(O, TEXT("Spores"));
		if (H.What & Radiation) O = GOMGRows::Join(O, GOMGPlaces::GameText(TEXT("IconLibrary_Data"), TEXT("Icons/Radiation"), TEXT("Radiation")).ToString());
		return Under(O, Zone(H));
	}

	FString Land(const FGOMGHurtDef& H)
	{
		const FString Fight = Zone(H);
		return Under((H.What & Harm) ? TEXT("You land in ") + WhatHurts(H) + TEXT(". ") + Gear(H) + TEXT(" on first.") : FString(), Fight.IsEmpty() ? Fight : Fight + TEXT("."));
	}

	FString Quiet(const FGOMGHurtDef& H)
	{
		FString O;
		if (H.What & Drop) O = A_DROP;
		if (H.What & DeepWater) O = Then(O, TEXT("You land in deep water."));
		if ((H.What & GasAround) && (H.What & SporesAround)) O = Then(O, TEXT("Poison gas and spore clouds close by."));
		else if (H.What & GasAround) O = Then(O, TEXT("Poison gas close by."));
		else if (H.What & SporesAround) O = Then(O, TEXT("Spore clouds close by."));
		FString Who;
		for (int32 B = 0; B < (int32)UE_ARRAY_COUNT(GOMG_BEASTS); ++B)
		{
			const bool bNight = ((H.Night >> B) & 1) != 0;
			if (!bNight && !((H.Near >> B) & 1)) continue;
			Who += (Who.IsEmpty() ? TEXT("") : TEXT(", ")) + GameName(GOMG_BEASTS[B]) + (bNight ? TEXT(" (at night)") : TEXT(""));
		}
		return Who.IsEmpty() ? O : Then(O, TEXT("Hostile nearby: ") + Who + TEXT("."));
	}

	FString Arrival(const FGOMGHurtDef& H)
	{
		const FString Harms = (H.What & Harm) ? Gear(H) + TEXT(" on: ") + WhatHurts(H) + TEXT(".") : FString();
		return Then(Harms, (H.What & Drop) ? FString(A_DROP) : FString());
	}

	FString Covered(const FGOMGHurtDef& H, double Seconds)
	{
		if (Seconds < 5.0 || !((H.What & (Harm | Combat)) || H.Near)) return FString();   // creatures of the night only: by day there'd be nothing to warn of
		return (H.What & Harm) ? TEXT("Nothing can hurt you for 5 seconds.") : TEXT("Hostile creatures nearby: nothing can hurt you for 5 seconds.");
	}

	void WarmNames()
	{
		GameName(GAS_MASK);
		GameName(HAZMAT);
		for (int32 B = 0; B < (int32)UE_ARRAY_COUNT(GOMG_BEASTS); ++B) GameName(GOMG_BEASTS[B]);
	}
}
