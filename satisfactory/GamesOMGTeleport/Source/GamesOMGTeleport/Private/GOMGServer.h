// GamesOMG Teleport for Satisfactory: the server half (runs on whoever has authority: your own game solo or as host, or the
// dedicated server). Moves only the player who asked; checks the landing in the world as the server sees it.
#pragma once

#include "CoreMinimal.h"
#include "GOMGLanding.h"
#include "GOMGTeleportRCO.h"

class AFGPlayerController;
class ACharacter;

namespace GOMGServer
{
	void StartTeleport(UGOMGTeleportRCO* Rco, FVector Target, FVector Hint, uint8 Flags, int32 RequestId);
	void ClientStreamingDone(UGOMGTeleportRCO* Rco, int32 RequestId);
	void ComputeFound(UWorld* World, TArray<uint8>& OutBits);

	/** How to look for a landing at a place: nodes, wells and starts on the spot itself, collectibles beside it, an item stack
	 *  never on it */
	uint8 FlagsFor(int32 Place);

	/** The landing search: a spot to stand on beside Target, at Target's height. Never from the sky unless FromSky. */
	bool FindLanding(UWorld* World, ACharacter* Character, const FVector& Target, const FVector* Hint, uint8 Flags, FVector& OutFeet,
		FString* OutWhy = nullptr, bool bQuiet = false);

	/** The hold waits until the game calls everything round you loaded, a kilometre off too (2 s as a rule, 3.5 at nine in ten: 108 trips,
	 *  14 Dec 2026). What you stand on is there sooner: every part of the world within 60 m is in, and the landing comes out the same
	 *  three looks running. Both are measured and written in the log; with LetGoEarly the second one lets you go, once it's so on both sides */
	constexpr bool LetGoEarly = false;
	struct FNear { GOMGLanding::FLooks Looks; double After = -1; };
	bool NearReady(FNear& Near, UWorld* World, ACharacter* Character, const FVector& Target, const FVector* Hint, uint8 Flags, double Held);

	/** Called by the module's ticker */
	void Tick(float DeltaSeconds);
	void Shutdown();

	/** Once, at start: nothing hurts a player a teleport holds, nor for five seconds after (GOMGShield.h) */
	void InstallCover();
	bool IsCovered(const class AFGCharacterPlayer* Character);

	/** The world's edges (the map's border box, cm): a target outside is refused */
	bool IsInsideWorld(const FVector& V);

	/** The game's own "has the world around this player streamed in" (AFGPlayerController::IsLevelStreamingComplete, the gate
	 *  respawn and portals use). It is protected in C++ but a Blueprint function, so it is called through reflection. */
	bool LevelStreamingDone(AFGPlayerController* PC);
}
