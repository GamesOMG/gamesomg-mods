// GamesOMG Teleport for Satisfactory: the Doggos heading. Every tamed Lizard Doggo in the world by name, and a "Bring here" button
// that puts that one on the ground beside you. That and no more: no follow,
// stay, pen, bring-all, healing or naming.
//
// A doggo has 15 health and a dead one is gone with its name, so the rule all through is: look first, move once, look again. The
// same doggo is moved, never removed and made again, so its name, its tameness, what it carries and its spawner stay as they are.
//
// GOMGDoggos.cpp       the server's half: the list, every check, the move, and the look a moment later
// GOMGDoggosClient.cpp the player's half: asks, and says what happened
// GOMGDoggoText.h      the words and the row, no game in them
// satisfactory/tests runs all three outside the game, over a made-up world.
#pragma once

#include "CoreMinimal.h"
#include "GOMGDoggoRCO.h"

class UWorld;

namespace GOMGDoggos
{
	// ── the server's half (whoever runs the game: you solo or as host, or the dedicated server) ──
	/** Each player gets the network object, once: yourself, and a guest whose version of the mod knows it */
	void RegisterPlayers();
	void ListTamed(UWorld* World, TArray<FGOMGDoggo>& Out);
	void SendList(UGOMGDoggoRCO* Rco);
	void Bring(UGOMGDoggoRCO* Rco, const FString& Id, int32 RequestId);
	/** Called by the module's ticker: a moment after each move, is it alive and beside him? */
	void Tick();
	void Shutdown();

	// ── the player's half ──
	void Ask();                                    // at the opening of the panel
	void Forget();                                 // another world: nothing of the last one
	void ClientTick();
	const TArray<FGOMGDoggo>& List();              // empty when the server doesn't send one
	const FGOMGDoggo* Find(const FString& Id);
	void BringHere(const FString& Id);
	bool IsBringing();
	void OnList(const TArray<FGOMGDoggo>& Part, bool bFirst, bool bLast);
	void OnBrought(int32 RequestId, EGOMGBring Result, const FVector& Where);
}
