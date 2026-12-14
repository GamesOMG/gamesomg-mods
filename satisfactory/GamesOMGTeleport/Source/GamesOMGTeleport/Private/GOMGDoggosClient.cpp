#include "GOMGDoggos.h"

#include "GOMGClient.h"
#include "GOMGDoggoText.h"

#include "FGCharacterPlayer.h"
#include "FGPlayerController.h"

namespace
{
	TArray<FGOMGDoggo> GList, GComing;   // what the panel shows; what of the next one has arrived

	struct FBringing
	{
		int32 Id = 0;
		FString Name;
		double Sent = 0;
	};
	FBringing GBringing;
	int32 GNextBring = 1;
	constexpr double GiveUp = 20.0;

	UGOMGDoggoRCO* DoggoRco()
	{
		AFGPlayerController* PC = GOMGClient::LocalPlayer();
		return PC ? PC->GetRemoteCallObjectOfClass<UGOMGDoggoRCO>() : nullptr;
	}

	void Say(EGOMGBring Result, const FString& Name, const FVector& At)
	{
		FVector Me = FVector::ZeroVector;
		float Yaw = 0;
		const bool bMe = GOMGClient::PlayerFeet(Me, Yaw);
		GOMGClient::Toast(FText::FromString(GOMGDoggoText::Say(Result, Name, GOMGDoggoText::WhereIs(At, Me, bMe))), GOMGDoggoText::IsBad(Result));
	}

	/** Worth making the rows again? Another doggo, another name, or one that has moved since */
	bool Differs(const TArray<FGOMGDoggo>& A, const TArray<FGOMGDoggo>& B)
	{
		if (A.Num() != B.Num()) return true;
		for (int32 i = 0; i < A.Num(); ++i)
			if (A[i].Id != B[i].Id || !A[i].Name.Equals(B[i].Name) || FVector::Dist(A[i].At, B[i].At) > 500.0) return true;
		return false;
	}
}

namespace GOMGDoggos
{
	void Ask() { if (UGOMGDoggoRCO* R = DoggoRco()) R->Server_ListDoggos(); }   // none: a server that doesn't know them

	void Forget()
	{
		GList.Reset();
		GComing.Reset();
		GBringing = FBringing();
	}

	const TArray<FGOMGDoggo>& List() { return GList; }

	const FGOMGDoggo* Find(const FString& Id)
	{
		for (const FGOMGDoggo& D : GList) if (D.Id == Id) return &D;
		return nullptr;
	}

	bool IsBringing() { return GBringing.Id != 0; }

	void BringHere(const FString& Id)
	{
		const FGOMGDoggo* D = Find(Id);
		UGOMGDoggoRCO* R = DoggoRco();
		const AFGCharacterPlayer* You = GOMGClient::LocalBody();
		if (!D || !R || !You) return;
		const FString Name = GOMGDoggoText::NameOf(*D);
		// a teleport of yours holds you in the air over there: that first
		if (GBringing.Id || GOMGClient::IsBusy()) { Say(EGOMGBring::Busy, Name, D->At); return; }
		// its own window, most likely: the name in the box would be written to a doggo that has gone from under it
		if (You->IsInteractWidgetOpen()) { Say(EGOMGBring::WindowOpen, Name, D->At); return; }
		GBringing.Id = GNextBring++;
		GBringing.Name = Name;
		GBringing.Sent = FPlatformTime::Seconds();
		GOMGClient::Toast(FText::FromString(TEXT("Bringing ") + Name + TEXT("…")));
		const FString Which = D->Id;   // the answer can replace the list while this call runs (solo)
		R->Server_BringDoggo(Which, GBringing.Id);
	}

	void OnList(const TArray<FGOMGDoggo>& Part, bool bFirst, bool bLast)
	{
		if (bFirst) GComing.Reset();
		for (const FGOMGDoggo& D : Part) GComing.Add(D);
		if (!bLast) return;
		const bool bNew = Differs(GList, GComing);
		GList = GComing;
		GComing.Reset();
		if (bNew) GOMGClient::RebuildPanel();
	}

	void OnBrought(int32 RequestId, EGOMGBring Result, const FVector& Where)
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
		GOMGClient::Toast(FText::FromString(TEXT("The server never answered about ") + Name + TEXT(". The list says where it is.")), true);
		Ask();
	}
}
