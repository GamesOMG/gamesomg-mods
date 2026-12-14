#include "GamesOMGDoggosModule.h"

#include "Dom/JsonObject.h"
#include "GDoggoClient.h"
#include "GDoggos.h"
#include "Interfaces/IPluginManager.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"

DEFINE_LOG_CATEGORY(LogGamesOMGDoggos);

namespace
{
	bool GAllowGuests = true;

	void ReadServerSettings()
	{
		const FString Path = FPaths::ProjectSavedDir() / TEXT("GamesOMGDoggos") / TEXT("server.json");
		FString Text;
		if (!FFileHelper::LoadFileToString(Text, *Path))
		{
			// write the default once so an admin can find it
			FFileHelper::SaveStringToFile(TEXT("{\n  \"allowGuests\": true\n}\n"), *Path);
			return;
		}
		TSharedPtr<FJsonObject> Obj;
		if (FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Obj) && Obj.IsValid())
			Obj->TryGetBoolField(TEXT("allowGuests"), GAllowGuests);
		UE_LOG(LogGamesOMGDoggos, Log, TEXT("server.json: allowGuests=%d"), GAllowGuests ? 1 : 0);
	}
}

void FGamesOMGDoggosModule::StartupModule()
{
	UE_LOG(LogGamesOMGDoggos, Log, TEXT("%s %s loaded%s"), *DisplayName(), *VersionString(), IsRunningDedicatedServer() ? TEXT(" (dedicated server)") : TEXT(""));
	ReadServerSettings();
	TickHandle = FTSTicker::GetCoreTicker().AddTicker(FTickerDelegate::CreateRaw(this, &FGamesOMGDoggosModule::Tick), 0.1f);
}

void FGamesOMGDoggosModule::ShutdownModule()
{
	FTSTicker::GetCoreTicker().RemoveTicker(TickHandle);
	GDoggos::Shutdown();
	if (!IsRunningDedicatedServer()) GDoggoClient::Shutdown();
}

bool FGamesOMGDoggosModule::AllowGuests() { return GAllowGuests; }

FString FGamesOMGDoggosModule::VersionString()
{
	if (TSharedPtr<IPlugin> P = IPluginManager::Get().FindPlugin(TEXT("GamesOMGDoggos"))) return P->GetDescriptor().VersionName;
	return TEXT("?");
}

FString FGamesOMGDoggosModule::DisplayName()
{
	if (TSharedPtr<IPlugin> P = IPluginManager::Get().FindPlugin(TEXT("GamesOMGDoggos"))) return P->GetDescriptor().FriendlyName;
	return TEXT("?");
}

bool FGamesOMGDoggosModule::Tick(float)
{
	GDoggos::Tick();   // hands each player the network object, too
	if (!IsRunningDedicatedServer()) GDoggoClient::Tick();
	return true;
}

IMPLEMENT_GAME_MODULE(FGamesOMGDoggosModule, GamesOMGDoggos);
