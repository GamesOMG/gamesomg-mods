// GamesOMG Teleport for Satisfactory: what hurts where a place's landing stands, and how the panel and the arrival line say it.
// Gas, spores and radiation take health the moment you're there: those are red, on the row itself, and so is a landing among
// several strong creatures. Who lives near, a drop a step away, deep water and clouds close by are said once you pick the place,
// quietly: two landings in three have one, and a list that warns on every row gets read by nobody.
// The table is GOMGHurts.inl; gear, creatures and "Radiation" are the game's own words, so they come out in your language.
#pragma once

#include "CoreMinimal.h"

struct FGOMGHurtDef
{
	const char* Id;        // the place (GOMGPlaces' id, so the table can't slip against the list)
	uint16 What;           // EGOMGHurt bits
	uint16 Near;           // creatures that attack and spawn near: bits of GOMG_BEASTS
	uint16 Night;          // the same, only at night
};

namespace GOMGHurts
{
	constexpr uint16 Gas = 1, Spores = 2, Radiation = 4, Drop = 8, DeepWater = 16, GasAround = 32, SporesAround = 64, Combat = 128, CombatNight = 256;
	constexpr uint16 Harm = Gas | Spores | Radiation;   // takes health where you land

	/** What's known about a place's landing. All zero: nothing known, or it has no landing */
	FGOMGHurtDef Of(int32 Place);

	/** The place whose checked landing is right where these feet are: the line the GamesOMG map copies, a trip you made before. INDEX_NONE: none */
	int32 PlaceAt(const FVector& Feet);

	/** The row's red line: "Gas · Radiation", and under it "Combat zone, enter at your own risk". Empty when there's neither */
	FString Red(const FGOMGHurtDef& H);
	/** The picked place's red line: "You land in poison gas and radiation. Gas Mask and Hazmat Suit on first.", and the combat zone under it */
	FString Land(const FGOMGHurtDef& H);
	/** The quiet line under it: "A drop is one step away. Hostile nearby: Cliff Hog, Alpha Stinger (at night)." */
	FString Quiet(const FGOMGHurtDef& H);
	/** Behind "You're at …." on arrival: "Gas Mask on: poison gas." and the drop, the two that can't wait for a second look */
	FString Arrival(const FGOMGHurtDef& H);

	/** What the server's cover after the landing is worth saying (GOMGShield.h). Seconds: what he said you got, 0 when he's a version that has
	 *  none. Only the full five, and only where something would hurt you: "Nothing can hurt you for 5 seconds." */
	FString Covered(const FGOMGHurtDef& H, double Seconds);

	/** The game's classes behind those names, loaded once with the panel's others */
	void WarmNames();
}
