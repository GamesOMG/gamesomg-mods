#include "GOMGDoggoRCO.h"

#include "FGPlayerController.h"
#include "GOMGDoggos.h"
#include "GamesOMGTeleportModule.h"
#include "Net/UnrealNetwork.h"

void UGOMGDoggoRCO::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(UGOMGDoggoRCO, Dummy);
}

void UGOMGDoggoRCO::Server_ListDoggos_Implementation()
{
	const double T = FPlatformTime::Seconds();
	if (T - LastListTime < 0.5) return;
	LastListTime = T;
	GOMGDoggos::SendList(this);
}

void UGOMGDoggoRCO::Server_BringDoggo_Implementation(const FString& Id, int32 RequestId)
{
	const double T = FPlatformTime::Seconds();
	if (T - LastBringTime < 0.4)   // a held key or a script: one at a time, as a teleport
	{
		Client_Brought(RequestId, EGOMGBring::Busy, FVector::ZeroVector);
		return;
	}
	LastBringTime = T;
	// the same switch as a guest's teleports
	if (!FGamesOMGTeleportModule::AllowGuests() && GetOwnerPlayerController() && !GetOwnerPlayerController()->IsLocalController())
	{
		Client_Brought(RequestId, EGOMGBring::Disabled, FVector::ZeroVector);
		return;
	}
	GOMGDoggos::Bring(this, Id, RequestId);
}

void UGOMGDoggoRCO::Client_Doggos_Implementation(const TArray<FGOMGDoggo>& Part, bool bFirst, bool bLast)
{
	GOMGDoggos::OnList(Part, bFirst, bLast);
}

void UGOMGDoggoRCO::Client_Brought_Implementation(int32 RequestId, EGOMGBring Result, FVector Where)
{
	GOMGDoggos::OnBrought(RequestId, Result, Where);
}
