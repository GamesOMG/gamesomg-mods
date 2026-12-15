// GamesOMG Teleport for Satisfactory: which way you look once you've landed. No engine in here: the offline tests run this file.
#pragma once

#include "CoreMinimal.h"
#include "GOMGHurts.h"
#include "GOMGPlaces.h"

namespace GOMGFacing
{
	/** What you came to see. From the list that's the place itself. The map's line for a place, and a trip from before, name the spot
	 *  beside it: the place is what's there to look at */
	inline FVector Thing(const FVector& Target, bool bFromList)
	{
		const int32 Place = bFromList ? INDEX_NONE : GOMGHurts::PlaceAt(Target);
		return Place == INDEX_NONE ? Target : GOMGPlaces::LocationOf(Place);
	}

	/**
	 * Beside a place: towards it. On the spot itself (a line with a height off a map, a node you stand on) there's no "towards": what's
	 * left between the two is a rounding error, and its direction is chance. 1.3.0 turned you anywhere at 2 of 43 such landings, and east
	 * at the others. There you keep looking the way you did when you left, and so you do on a Return.
	 * Target: the place. Stand: where you are now. CameYaw: the way you looked when you left, in degrees
	 */
	inline double Yaw(const FVector& Target, const FVector& Stand, double CameYaw, bool bReturn)
	{
		if (bReturn || FVector::Dist2D(Target, Stand) < 30.0) return CameYaw;
		return FMath::RadiansToDegrees(FMath::Atan2(Target.Y - Stand.Y, Target.X - Stand.X));
	}
}
