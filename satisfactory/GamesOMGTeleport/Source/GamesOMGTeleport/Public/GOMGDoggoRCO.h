// GamesOMG Teleport for Satisfactory: the doggos' network object. The list of tamed Lizard Doggos comes from whoever runs the game
// (a guest's own game only holds what's near him), and "Bring here" runs there too.
//
// It is an object of its own, not three more calls on UGOMGTeleportRCO, for the versions before it: Unreal numbers a network
// object's calls, so new ones there would move the old ones' numbers and a 1.2 player could no longer teleport on this server.
// And a game that doesn't know this class may not be sent one: ShouldRegister… says no to the game's own "every class for
// everybody", and GOMGDoggos::RegisterPlayers hands it out, player by player. No object, no list, so no Doggos heading.
#pragma once

#include "CoreMinimal.h"
#include "FGRemoteCallObject.h"
#include "GOMGDoggoRCO.generated.h"

class AFGGameMode;

/** One tamed Lizard Doggo, as the server sees it */
USTRUCT()
struct FGOMGDoggo
{
	GENERATED_BODY()

	UPROPERTY()
	FString Id;      // the game's own name for this one object, good until the world is left. Never kept

	UPROPERTY()
	FString Name;    // what somebody named it; empty: nobody did

	UPROPERTY()
	FVector At = FVector::ZeroVector;   // its feet, when the list was made
};

/** What came of "Bring here". Everything from YouDown to WontMove: nothing has moved */
UENUM()
enum class EGOMGBring : uint8
{
	Here,            // moved, and a moment later it was alive and beside you
	YouDown,         // you: dead, knocked over, or between bodies
	YouInVehicle,
	YouInAir,        // falling or flying
	YouSwimming,
	YouNotStanding,  // on a ladder, in a tube, on a zip line, hovering
	NoRoom,          // no floor beside you with room for it, in your sight, away from an edge
	ItsGone,         // no such doggo in this world any more
	ItsDead,
	ItsWild,         // alive, and no longer tame
	ItsDown,         // knocked over
	ItsHandled,      // another player has it in hand
	WindowOpen,      // you have one of the game's own windows open (said on your side, nothing was asked)
	Busy,            // one at a time
	Disabled,        // the server turned it off for guests, with teleporting
	WontMove,        // the game itself refused
	Died,            // moved, and then it died
	Strayed,         // moved, alive, and not beside you
};

UCLASS(NotBlueprintable)
class GAMESOMGTELEPORT_API UGOMGDoggoRCO final : public UFGRemoteCallObject
{
	GENERATED_BODY()

public:
	/** Ask for the tamed doggos in this world */
	UFUNCTION(Server, Reliable)
	void Server_ListDoggos();

	/** Put this one on the ground beside me */
	UFUNCTION(Server, Reliable)
	void Server_BringDoggo(const FString& Id, int32 RequestId);

	/** The list, 50 at a time (one network message has a size limit, and some people keep a lot of them) */
	UFUNCTION(Client, Reliable)
	void Client_Doggos(const TArray<FGOMGDoggo>& Part, bool bFirst, bool bLast);

	/** Where: the doggo's feet now */
	UFUNCTION(Client, Reliable)
	void Client_Brought(int32 RequestId, EGOMGBring Result, FVector Where);

	virtual bool ShouldRegisterRemoteCallObject(const AFGGameMode* GameMode) const override { return false; }
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

private:
	// an RCO needs one replicated property for its channel to open reliably
	UPROPERTY(Replicated)
	int32 Dummy = 0;

	double LastListTime = -1000.0;
	double LastBringTime = -1000.0;
};
