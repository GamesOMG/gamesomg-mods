// GamesOMG Teleport for Satisfactory: standing on one exact spot, and where to stand when it won't have you. No engine in here: the
// offline tests run this file.
#pragma once

#include "CoreMinimal.h"

namespace GOMGLanding
{
	constexpr double EyeUp = 160.0;      // your eyes over your feet, cm
	constexpr double Same = 60.0;        // a floor this near the spot's height is the spot's own
	constexpr int32 Looks = 3;           // the same landing this often, a tenth of a second apart, and nothing new has come into its way
	constexpr double Level = 150.0;      // a floor this much higher or lower is another level

	/** The landing as it came out, look after look, while the world round it loads */
	struct FLooks
	{
		FVector Feet = FVector::ZeroVector;
		int32 Same = 0;
		bool Add(bool bFound, const FVector& At)
		{
			Same = !bFound ? 0 : Same > 0 && FVector::Dist(At, Feet) < 5.0 ? Same + 1 : 1;
			if (bFound) Feet = At;
			return Same >= Looks;
		}
	};

	/**
	 * A step or two beside the spot. A checked landing is refused now and then: you've built on it, or there's a boulder, a stalagmite or
	 * a fallen trunk you haven't cleared away. Those are solid only with a player near, so our survey, with nobody there, didn't see them
	 * (about one landing in sixty, 14 Dec 2026). Going back to the place itself and looking round that, as 1.3.0 did, undoes the check:
	 * some landings were moved because beside the place is inside a rock.
	 * The big rocks block a step and a look from outside only. So the new spot and the checked one must see each other, both ways: then it's
	 * on the same side of every rock. Floor(X, Y, OutFeet): a floor you can walk on, near the checked spot's height. Fits(Feet): room for
	 * your body, and not on an item stack. Clear(From, To): nothing solid to see in between.
	 */
	template <typename TFloor, typename TFits, typename TClear>
	bool NextTo(const FVector& Checked, double MaxStep, TFloor&& Floor, TFits&& Fits, TClear&& Clear, FVector& OutFeet)
	{
		const FVector Eye(0, 0, EyeUp);
		for (const double R : { 100.0, 200.0, 300.0, 400.0 })
		{
			const int32 Steps = R < 150.0 ? 8 : 16;
			for (int32 S = 0; S < Steps; ++S)
			{
				const double A = (2.0 * PI * S) / Steps;
				FVector Feet;
				if (!Floor(Checked.X + R * FMath::Cos(A), Checked.Y + R * FMath::Sin(A), Feet)) continue;
				if (FMath::Abs(Feet.Z - Checked.Z) > MaxStep || !Fits(Feet)) continue;
				if (!Clear(Feet + Eye, Checked + Eye) || !Clear(Checked + Eye, Feet + Eye)) continue;
				OutFeet = Feet;
				return true;
			}
		}
		return false;
	}

	/**
	 * The spot itself, or the nearest thing to it: exactly there; else a step or two beside it on the same floor; else on top of what's
	 * there now (the floor you've built over it); else beside it, up or down a step. bExactly: the first of these
	 */
	template <typename TFloor, typename TFits, typename TClear>
	bool At(const FVector& Spot, TFloor&& Floor, TFits&& Fits, TClear&& Clear, FVector& OutFeet, bool& bExactly)
	{
		FVector Feet;
		const bool bHere = Floor(Spot.X, Spot.Y, Feet) && Fits(Feet);
		bExactly = bHere && FMath::Abs(Feet.Z - Spot.Z) <= Same;
		if (bExactly) { OutFeet = Feet; return true; }
		if (NextTo(Spot, Same, Floor, Fits, Clear, OutFeet)) return true;
		if (bHere) { OutFeet = Feet; return true; }
		return NextTo(Spot, Level, Floor, Fits, Clear, OutFeet);
	}
}
