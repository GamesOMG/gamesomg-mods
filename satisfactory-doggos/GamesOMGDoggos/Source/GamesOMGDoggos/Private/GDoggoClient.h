// Doggo Recall for Satisfactory: the player's side around the list: the key, the window, and the line that says what happened.
#pragma once

#include "CoreMinimal.h"
#include "InputCoreTypes.h"

class AFGPlayerController;
class AFGCharacterPlayer;

namespace GDoggoClient
{
	void Shutdown();
	void Tick();

	void ToggleWindow();
	void CloseWindow();
	bool IsWindowOpen();
	void RebuildPanel();                    // the rows again, when the window is open

	FKey Key();
	/** The next key pressed is the new one. Done is told what came of it, in words */
	void ChangeKey(TFunction<void(const FText& Said, bool bBad)> Done);
	void CancelChange();
	bool IsChangingKey();

	AFGPlayerController* LocalPlayer();     // null outside a world
	AFGCharacterPlayer* LocalBody();        // yours, also at the wheel; null while there's none
	bool PlayerFeet(FVector& Out, float& Yaw);
	/** The window's bottom line while it's open, a line at the top of the screen when it isn't */
	void Toast(const FText& Message, bool bBad = false);

	/** Why this key can't be the one, or empty when it can. Typed: the character it makes, 0 for none */
	FString WhyNotKey(const FKey& K, uint32 Typed);
}
