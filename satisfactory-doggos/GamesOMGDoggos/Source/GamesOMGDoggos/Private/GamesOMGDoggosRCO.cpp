#include "GamesOMGDoggosRCO.h"

#include "FGPlayerController.h"
#include "GDoggos.h"
#include "GamesOMGDoggosModule.h"
#include "Net/UnrealNetwork.h"

void UGamesOMGDoggosRCO::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(UGamesOMGDoggosRCO, Dummy);
}

void UGamesOMGDoggosRCO::Server_ListDoggos_Implementation()
{
	const double T = FPlatformTime::Seconds();
	if (T - LastListTime < 0.5) return;
	LastListTime = T;
	GDoggos::SendList(this);
}

void UGamesOMGDoggosRCO::Server_BringDoggo_Implementation(const FString& Id, int32 RequestId)
{
	const double T = FPlatformTime::Seconds();
	if (T - LastBringTime < 0.4)   // a held key or a script: one at a time, as a teleport
	{
		Client_Brought(RequestId, EGamesOMGBring::Busy, FVector::ZeroVector);
		return;
	}
	LastBringTime = T;
	// the same switch as a guest's teleports
	if (!FGamesOMGDoggosModule::AllowGuests() && GetOwnerPlayerController() && !GetOwnerPlayerController()->IsLocalController())
	{
		Client_Brought(RequestId, EGamesOMGBring::Disabled, FVector::ZeroVector);
		return;
	}
	GDoggos::Bring(this, Id, RequestId);
}

void UGamesOMGDoggosRCO::Client_Doggos_Implementation(const TArray<FGamesOMGDoggo>& Part, bool bFirst, bool bLast)
{
	GDoggos::OnList(Part, bFirst, bLast);
}

void UGamesOMGDoggosRCO::Client_Brought_Implementation(int32 RequestId, EGamesOMGBring Result, FVector Where)
{
	GDoggos::OnBrought(RequestId, Result, Where);
}
