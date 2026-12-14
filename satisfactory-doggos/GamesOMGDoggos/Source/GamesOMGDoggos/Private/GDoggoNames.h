// Doggo Recall for Satisfactory: the game's own words (regions, the animal) in the player's language, and which region a spot is
// in. The table is GamesOMG Teleport's place list with only the regions left in it, so both mods say the same region for a doggo.
#pragma once

#include "CoreMinimal.h"

struct FGDoggoRegionDef
{
	const TCHAR* English;
	const TCHAR* AreaClass;   // a map-area class; its display name is the game's region name
};

struct FGDoggoRegionPoint
{
	int16 Region;
	int32 X, Y;               // world cm
};

namespace GDoggoNames
{
	int32 Num();
	const FGDoggoRegionPoint& Get(int32 Index);
	FVector LocationOf(int32 Index);

	/** One of the game's own strings (string-table namespace + key) in the player's language; English players get ours */
	FText GameText(const TCHAR* Namespace, const TCHAR* Key, const TCHAR* English);
	FText RegionName(int32 Region);
	/** One line, spaces squeezed, cut at Max letters */
	FString Clean(const FString& In, int32 Max);
}
