// GamesOMG Teleport for Satisfactory: the player's side. Keys, the panel, ticks, Return, your own places, and the requests
// to the server.
#pragma once

#include "CoreMinimal.h"
#include "InputCoreTypes.h"
#include "GOMGStore.h"
#include "GOMGTeleportRCO.h"

class AFGPlayerController;
class AFGCharacterPlayer;

namespace GOMGClient
{
	void Startup();
	void Shutdown();
	void Tick(float DeltaSeconds);

	// from the server
	void OnTeleportState(UGOMGTeleportRCO* Rco, int32 RequestId, EGOMGResult Result, const FVector& Where);
	void OnFound(uint32 ListHash, const TArray<uint8>& Bits);
	void OnDeath(const FVector& Spot, const FVector& Things, bool bNew);

	// from the panel
	void TogglePanel();
	void ClosePanel();
	bool IsPanelOpen();
	void GoToPlace(int32 Index);
	void GoToSpot(const FGOMGSpot& Spot);
	void GoBack();
	bool HasBack();
	void GoToDeath();                       // beside the crate with your things, or where you died when there is none
	bool HasDeath();                        // you died in this world and haven't been back
	void ReturnKey();                       // what the Return key does: back to where you died while there's one, else Return
	bool IsBusy();
	bool SubmitLine(const FString& Line);   // coordinates (in-game map metres, with or without /tp and a height) or a place id; false if it's neither
	bool IsLine(const FString& Text);
	void FromClipboard();
	void ToggleManualFound(int32 Index);
	bool IsFound(int32 Index);
	bool IsGameFound(int32 Index);
	bool HasGameState();                    // the found bits from this save have arrived
	FKey PanelKey();
	FKey BackKey();
	bool PlayerLocation(FVector& Out);      // the character's centre
	bool PlayerFeet(FVector& Out, float& Yaw);
	/** bBad: refused, red and in the log as that. bHurts: you've arrived, and it takes your health there: red too */
	void Toast(const FText& Message, bool bBad = false, float Seconds = 0, bool bHurts = false);
	FText LastStatus();
	bool IsServerMissingMod();
	AFGPlayerController* LocalPlayer();     // null outside a world
	AFGCharacterPlayer* LocalBody();        // yours, also at the wheel; null while there's none
	void RebuildPanel();                    // the rows again, when the panel is open

	// 1.1.0: your own places, the model's way
	FGOMGWorld& World();                    // this world's part of places.json
	FString SessionLabel();                 // the header's second line: this session's name (a guest: "· co-op")
	int32 SaveHere();                       // where you stand, into My places; its index, or INDEX_NONE
	bool Persist();                         // writes places.json; says on screen why when it can't
	FText PlaceLabel(int32 Index);          // "Iron Ore, Grass Fields"
	FString NameNear(const FVector& Feet, double RadiusCm);   // one of your places, else a map place, within the radius; "" if none
	void OpenUrl(const FString& Url);
	FString MapUrl();
	/** The next key pressed goes to Done (Esc: EKeys::Invalid), instead of the game or the panel */
	void CaptureKey(TFunction<void(FKey)> Done);
	bool IsCapturing();
	void CancelCapture();
}
