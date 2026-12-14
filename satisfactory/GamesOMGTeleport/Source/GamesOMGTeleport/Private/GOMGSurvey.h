// GamesOMG Teleport for Satisfactory: the survey's second list, places that are on the GamesOMG map and not in the mod (deposits,
// plants, creatures, hazards). Only in a build made with GOMG_SURVEY=1, for our own server: a released one has nothing of it.
#pragma once

#include "CoreMinimal.h"

#ifndef GOMG_SURVEY
#define GOMG_SURVEY 0
#endif

#if GOMG_SURVEY
class ACharacter;
namespace GOMGSurvey
{
	/** Reads survey-extra.tsv (id, x, y, z in cm, kind) and what extra-landings.jsonl already has; writes extra-hazards.json */
	void Begin(UWorld* World, const FString& Dir);
	/** Some places further; true when there are none left */
	bool Step(UWorld* World, ACharacter* Probe);
}
#endif
