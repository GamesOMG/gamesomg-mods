#pragma once

#include "CoreMinimal.h"
#include "Modules/ModuleManager.h"
#include "Containers/Ticker.h"

DECLARE_LOG_CATEGORY_EXTERN(LogGamesOMGDoggos, Log, All);

class FGamesOMGDoggosModule : public IModuleInterface
{
public:
	virtual void StartupModule() override;
	virtual void ShutdownModule() override;

	/** Server setting: may players other than the host bring doggos? (Saved/GamesOMGDoggos/server.json, "allowGuests") */
	static bool AllowGuests();
	static FString VersionString();
	/** The name players see: the uplugin's FriendlyName, written down nowhere else in here */
	static FString DisplayName();

private:
	bool Tick(float DeltaSeconds);
	FTSTicker::FDelegateHandle TickHandle;
};
