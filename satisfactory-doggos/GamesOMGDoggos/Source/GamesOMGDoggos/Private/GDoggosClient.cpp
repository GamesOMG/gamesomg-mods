#include "GDoggos.h"

#include "GDoggoClient.h"
#include "GDoggoText.h"

#include "FGCharacterPlayer.h"
#include "FGPlayerController.h"

namespace
{
	TArray<FGamesOMGDoggo> GList, GComing;   // what the window shows; what of the next one has arrived
	bool GHasList = false;                  // one has arrived, an empty one too

	struct FBringing
	{
		int32 Id = 0;
		FString Name;
		double Sent = 0;
	};
	FBringing GBringing;
	int32 GNextBring = 1;
	constexpr double GiveUp = 20.0;

	UGamesOMGDoggosRCO* DoggoRco()
	{
		AFGPlayerController* PC = GDoggoClient::LocalPlayer();
		return PC ? PC->GetRemoteCallObjectOfClass<UGamesOMGDoggosRCO>() : nullptr;
	}

	void Say(EGamesOMGBring Result, const FString& Name, const FVector& At)
	{
		FVector Me = FVector::ZeroVector;
		float Yaw = 0;
		const bool bMe = GDoggoClient::PlayerFeet(Me, Yaw);
		GDoggoClient::Toast(FText::FromString(GDoggoText::Say(Result, Name, GDoggoText::WhereIs(At, Me, bMe))), GDoggoText::IsBad(Result));
	}

	/** Worth making the rows again? Another doggo, another name, or one that has moved since */
	bool Differs(const TArray<FGamesOMGDoggo>& A, const TArray<FGamesOMGDoggo>& B)
	{
		if (A.Num() != B.Num()) return true;
		for (int32 i = 0; i < A.Num(); ++i)
			if (A[i].Id != B[i].Id || !A[i].Name.Equals(B[i].Name) || FVector::Dist(A[i].At, B[i].At) > 500.0) return true;
		return false;
	}
}

namespace GDoggos
{
	void Ask() { if (UGamesOMGDoggosRCO* R = DoggoRco()) R->Server_ListDoggos(); }   // none: a server that doesn't know them

	void Forget()
	{
		GList.Reset();
		GComing.Reset();
		GHasList = false;
		GBringing = FBringing();
	}

	const TArray<FGamesOMGDoggo>& List() { return GList; }
	bool HasList() { return GHasList; }
	bool CanAsk() { return DoggoRco() != nullptr; }

	const FGamesOMGDoggo* Find(const FString& Id)
	{
		for (const FGamesOMGDoggo& D : GList) if (D.Id == Id) return &D;
		return nullptr;
	}

	bool IsBringing() { return GBringing.Id != 0; }

	void BringHere(const FString& Id)
	{
		const FGamesOMGDoggo* D = Find(Id);
		UGamesOMGDoggosRCO* R = DoggoRco();
		const AFGCharacterPlayer* You = GDoggoClient::LocalBody();
		if (!D || !R || !You) return;
		const FString Name = GDoggoText::NameOf(*D);
		if (GBringing.Id) { Say(EGamesOMGBring::Busy, Name, D->At); return; }
		// its own window, most likely: the name in the box would be written to a doggo that has gone from under it
		if (You->IsInteractWidgetOpen()) { Say(EGamesOMGBring::WindowOpen, Name, D->At); return; }
		GBringing.Id = GNextBring++;
		GBringing.Name = Name;
		GBringing.Sent = FPlatformTime::Seconds();
		GDoggoClient::Toast(FText::FromString(TEXT("Bringing ") + Name + TEXT("…")));
		const FString Which = D->Id;   // the answer can replace the list while this call runs (solo)
		R->Server_BringDoggo(Which, GBringing.Id);
	}

	void OnList(const TArray<FGamesOMGDoggo>& Part, bool bFirst, bool bLast)
	{
		if (bFirst) GComing.Reset();
		for (const FGamesOMGDoggo& D : Part) GComing.Add(D);
		if (!bLast) return;
		const bool bNew = !GHasList || Differs(GList, GComing);
		GHasList = true;
		GList = GComing;
		GComing.Reset();
		if (bNew) GDoggoClient::RebuildPanel();
	}

	void OnBrought(int32 RequestId, EGamesOMGBring Result, const FVector& Where)
	{
		if (RequestId != GBringing.Id) return;
		const FString Name = GBringing.Name;
		GBringing = FBringing();
		Say(Result, Name, Where);
	}

	void ClientTick()
	{
		if (!GBringing.Id || FPlatformTime::Seconds() - GBringing.Sent < GiveUp) return;
		const FString Name = GBringing.Name;
		GBringing = FBringing();
		GDoggoClient::Toast(FText::FromString(TEXT("The server never answered about ") + Name + TEXT(". The list says where it is.")), true);
		Ask();
	}
}
