#include "GDoggos.h"

#include "GDoggoText.h"
#include "GDoggoNames.h"
#include "GamesOMGDoggosModule.h"

#include "Buildables/FGBuildableConveyorBase.h"
#include "Components/CapsuleComponent.h"
#include "Creature/FGCreature.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "FGCharacterPlayer.h"
#include "FGCreatureSubsystem.h"
#include "FGDriveablePawn.h"
#include "FGPlayerController.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/Controller.h"
#include "Player/SMLRemoteCallObject.h"
#include "UObject/UnrealType.h"

namespace
{
	// the first version of ours that knows the doggo object. The server gives it to nobody older (RegisterPlayers)
	const int64 KnowsDoggos[3] = { 1, 0, 0 };

	// where a doggo may be put, all from your feet
	constexpr double SameLevel = 100.0;        // within 1 m of your height
	constexpr double StepDown = 100.0;     // it can't climb more than that back up: a drop this deep beside the spot is an edge
	constexpr float FlatEnoughZ = 0.70f;   // about 45 degrees
	constexpr double RestsAt = 2.15;         // a walking body rests 1.9 to 2.4 cm over its floor: put there, it has nothing to fall

	constexpr double LookAgain = 1.0;      // the look after the move: the game has woken it by then
	constexpr double LandBy = 5.0;         // still falling or knocked over at that look: wait for the end of it, this long at most

	/** A doggo on its way: moved, and not looked at again yet */
	struct FMoved
	{
		TWeakObjectPtr<UGamesOMGDoggosRCO> Rco;
		TWeakObjectPtr<AFGCreature> Doggo;
		FString Id;
		int32 RequestId = 0;
		FVector Put = FVector::ZeroVector;   // its feet, where it was put
		double At = 0;
	};
	TArray<FMoved> GMoved;
	double GLastRegister = -1000;

	FVector SolesOf(const ACharacter* Ch)
	{
		return Ch->GetActorLocation() - FVector(0, 0, Ch->GetCapsuleComponent()->GetScaledCapsuleHalfHeight());
	}

	bool IsDoggo(const AFGCreature* C)
	{
		static const FName Doggo(TEXT("Char_SpaceRabbit_C"));   // its class, or one a mod made from it
		for (const UClass* K = C->GetClass(); K; K = K->GetSuperClass()) if (K->GetFName() == Doggo) return true;
		return false;
	}

	/** What somebody named it; empty when nobody did. An unnamed one isn't blank: it holds the class's own leftover word, whatever
	 *  that is in this version of the game, so it's held against the class and not against a word of ours */
	FString NameGiven(const AFGCreature* C)
	{
		const FTextProperty* P = FindFProperty<FTextProperty>(C->GetClass(), TEXT("mDisplayName"));
		if (!P) return FString();
		const FString Name = GDoggoNames::Clean(P->GetPropertyValue_InContainer(C).ToString(), GDoggoText::NameMax);
		const FString Leftover = GDoggoNames::Clean(P->GetPropertyValue_InContainer(C->GetClass()->GetDefaultObject()).ToString(), GDoggoText::NameMax);
		return Name.Equals(Leftover) ? FString() : Name;
	}

	const TArray<AFGCreature*>* Creatures(UWorld* W)
	{
		const AFGCreatureSubsystem* Sub = W ? AFGCreatureSubsystem::Get(W) : nullptr;
		return Sub ? &Sub->GetAllCreatures() : nullptr;
	}

	/** After a load the game calls a body that stands there "falling" until its first step (found in the game, 14 Dec 2026: the button
	 *  said "You're in the air" to somebody at his base). So the floor decides: one right under your soles, and no speed to speak of */
	bool OnAFloor(UWorld* W, const AFGCharacterPlayer* Body)
	{
		if (FVector::Dist(Body->GetCharacterMovement()->Velocity, FVector::ZeroVector) > 50.0) return false;
		const UCapsuleComponent* Cap = Body->GetCapsuleComponent();
		const FVector Soles = SolesOf(Body);
		FHitResult Hit;
		return W->LineTraceSingleByChannel(Hit, Soles + FVector(0, 0, 30), Soles - FVector(0, 0, 20), Cap->GetCollisionObjectType(),
			FCollisionQueryParams(SCENE_QUERY_STAT(GamesOMGDoggos), false, Body), FCollisionResponseParams(Cap->GetCollisionResponseToChannels()))
			&& Hit.ImpactNormal.Z >= FlatEnoughZ;
	}

	/** Can you have one brought now? Body: yours, when yes */
	EGamesOMGBring YouCan(const AFGPlayerController* PC, AFGCharacterPlayer*& Body)
	{
		APawn* Pawn = PC ? PC->GetPawn() : nullptr;
		if (Cast<AFGDriveablePawn>(Pawn)) return EGamesOMGBring::YouInVehicle;   // at the wheel your pawn is the vehicle
		Body = Cast<AFGCharacterPlayer>(Pawn);
		if (!Body || !Body->IsAliveAndWell() || Body->IsRagdolled()) return EGamesOMGBring::YouDown;
		if (Body->IsDrivingVehicle()) return EGamesOMGBring::YouInVehicle;
		const UCharacterMovementComponent* Move = Body->GetCharacterMovement();
		if (Move->IsSwimming()) return EGamesOMGBring::YouSwimming;
		if (Move->IsFalling() || Move->IsFlying()) return OnAFloor(PC->GetWorld(), Body) ? EGamesOMGBring::Here : EGamesOMGBring::YouInAir;
		return Move->IsMovingOnGround() ? EGamesOMGBring::Here : EGamesOMGBring::YouNotStanding;
	}

	/** Has another player it in hand: petting it, or its window open? The game keeps no such thing on the doggo, only which thing
	 *  each player could use now. Within 5 m as well, so that an old answer can't keep it for ever */
	bool InOtherHands(UWorld* W, const AFGCreature* Doggo, const AFGPlayerController* Asking)
	{
		for (FConstPlayerControllerIterator It = W->GetPlayerControllerIterator(); It; ++It)
		{
			const AFGPlayerController* PC = Cast<AFGPlayerController>(It->Get());
			const AFGCharacterPlayer* Ch = PC && PC != Asking ? Cast<AFGCharacterPlayer>(PC->GetPawn()) : nullptr;
			if (Ch && Ch->GetBestUsableActor() == Doggo && FVector::Dist(Ch->GetActorLocation(), Doggo->GetActorLocation()) < 500.0) return true;
		}
		return false;
	}

	/** Looking for a spot. Solid is what's solid to YOU: your body is awake and known to collide right, while a doggo far away is
	 *  asleep, hidden, and may have its collision off. The size is the doggo's, and the game looks once more with the doggo's own
	 *  collision when it moves it */
	struct FSearch
	{
		UWorld* W;
		const AFGCharacterPlayer* You;
		const AFGCreature* Doggo;
		FVector Feet;        // yours
		float R, H;          // the doggo's
		TArray<AActor*> Worn;   // what hangs on you and on it: a tool in your hand is no wall
		int32 NoFloor = 0, Steep = 0, Taken = 0, NoRoom = 0, Edge = 0, Hidden = 0;

		FSearch(UWorld* InW, const AFGCharacterPlayer* InYou, const AFGCreature* InDoggo) : W(InW), You(InYou), Doggo(InDoggo), Feet(SolesOf(InYou))
		{
			R = Doggo->GetCapsuleComponent()->GetScaledCapsuleRadius();
			H = Doggo->GetCapsuleComponent()->GetScaledCapsuleHalfHeight();
			TArray<AActor*> Its;
			You->GetAttachedActors(Worn);
			Doggo->GetAttachedActors(Its);
			Worn.Append(Its);
		}

		FCollisionQueryParams Ignoring() const
		{
			FCollisionQueryParams P(SCENE_QUERY_STAT(GamesOMGDoggos), false, You);
			P.AddIgnoredActor(Doggo);
			for (const AActor* A : Worn) P.AddIgnoredActor(A);
			return P;
		}

		bool Solid(const FVector& From, const FVector& To, FHitResult& Hit) const
		{
			const UCapsuleComponent* Cap = You->GetCapsuleComponent();
			return W->LineTraceSingleByChannel(Hit, From, To, Cap->GetCollisionObjectType(), Ignoring(), FCollisionResponseParams(Cap->GetCollisionResponseToChannels()));
		}

		/** Would a step from there take it off an edge? Sixteen ways round, out to 1.2 m from its middle: something in the way is as
		 *  good as floor. A gap narrower than its body can slip through between two of them; it can't fall into that */
		bool NearEdge(const FVector& At) const
		{
			const FVector Mid = At + FVector(0, 0, H);
			FHitResult Hit;
			for (const double Step : { 50.0, 85.0, 120.0 })
				for (int32 k = 0; k < 16; ++k)
				{
					const double A = 2.0 * PI * k / 16;
					const FVector Side = Mid + FVector(FMath::Cos(A), FMath::Sin(A), 0) * Step;
					if (Solid(Mid, Side, Hit)) continue;
					if (!Solid(Side, FVector(Side.X, Side.Y, At.Z - StepDown), Hit)) return true;
				}
			return false;
		}

		/** Floor at X, Y it can stand on, with all this file asks of it. Middle: where its body's middle goes */
		bool Try(double X, double Y, double MaxDz, FVector& At, FVector& Middle)
		{
			FHitResult Hit;
			if (!Solid(FVector(X, Y, Feet.Z + SameLevel), FVector(X, Y, Feet.Z - SameLevel), Hit)) { ++NoFloor; return false; }
			At = Hit.ImpactPoint;
			if (Hit.bStartPenetrating || FMath::Abs(At.Z - Feet.Z) > MaxDz) { ++NoFloor; return false; }
			if (Hit.ImpactNormal.Z < FlatEnoughZ) { ++Steep; return false; }
			// the back of something alive, a vehicle, or a belt that would carry it off: no floor to leave it on
			if (Cast<APawn>(Hit.GetActor()) || Cast<AFGBuildableConveyorBase>(Hit.GetActor())) { ++Taken; return false; }
			// on a slope a round foot rests higher over the point under its middle; so its whole body is clear of the floor there too
			Middle = At + FVector(0, 0, H + RestsAt + R * (1.0 / Hit.ImpactNormal.Z - 1.0));
			const UCapsuleComponent* Cap = You->GetCapsuleComponent();
			if (W->OverlapBlockingTestByChannel(Middle, FQuat::Identity, Cap->GetCollisionObjectType(), FCollisionShape::MakeCapsule(R, H), Ignoring(),
				FCollisionResponseParams(Cap->GetCollisionResponseToChannels()))) { ++NoRoom; return false; }
			// in your sight, and nothing solid between your body and its: not behind a wall, a window or a railing
			const FVector Seen(Middle.X, Middle.Y, Middle.Z + H * .5);
			if (W->LineTraceSingleByChannel(Hit, You->GetPawnViewLocation(), Seen, ECC_Visibility, Ignoring())
				|| Solid(You->GetActorLocation(), Middle, Hit)) { ++Hidden; return false; }
			if (NearEdge(At)) { ++Edge; return false; }
			return true;
		}

		/** Spots 1.5 to 4 m from you: your own level first, in front before beside before behind */
		void Find(TArray<FVector>& Feets, TArray<FVector>& Middles, int32 Enough)
		{
			const double Yaw = FMath::DegreesToRadians(You->GetActorRotation().Yaw);
			for (const double MaxDz : { 30.0, SameLevel })
				for (const double Turn : { 0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 120.0, -120.0, 150.0, -150.0, 180.0 })
					for (const double Far : { 200.0, 250.0, 300.0, 150.0, 350.0, 400.0 })
					{
						const double A = Yaw + FMath::DegreesToRadians(Turn);
						FVector At, Middle;
						if (!Try(Feet.X + Far * FMath::Cos(A), Feet.Y + Far * FMath::Sin(A), MaxDz, At, Middle)) continue;
						Feets.Add(At);
						Middles.Add(Middle);
						if (Feets.Num() >= Enough) return;
					}
		}
	};

	void Answer(UGamesOMGDoggosRCO* Rco, int32 RequestId, EGamesOMGBring Result, const FVector& Where)
	{
		if (Rco) Rco->Client_Brought(RequestId, Result, Where);
	}

	/** The move itself. False: the game refused, and it's where it was */
	bool Put(AFGCreature* Doggo, const FVector& Middle, const FVector& You)
	{
		UCharacterMovementComponent* Move = Doggo->GetCharacterMovement();
		// its walk and its speed first: one that was falling would keep that speed and die on landing beside you
		if (AController* Mind = Doggo->GetController()) Mind->StopMovement();
		Move->StopMovementImmediately();
		const bool bAsleep = Move->MovementMode == MOVE_None;
		const FRotator Face(0, (You - Middle).GetSafeNormal2D().Rotation().Yaw, 0);
		if (!Doggo->TeleportTo(Middle, Face, false, false)) return false;   // with the engine's own look for room
		Move->StopMovementImmediately();
		// on its feet, not "falling" the last bit (a teleport can leave it so): the game works a fall's damage out from the last speed
		// it wrote down, which may be an old one. One that was asleep is left asleep: the game wakes it, you're near
		Move->SetMovementMode(bAsleep ? MOVE_None : MOVE_Walking);
		return true;
	}
}

namespace GDoggos
{
	void RegisterPlayers()
	{
		const double T = FPlatformTime::Seconds();
		if (!GEngine || T - GLastRegister < 1.0) return;
		GLastRegister = T;
		for (const FWorldContext& Ctx : GEngine->GetWorldContexts())
		{
			UWorld* W = Ctx.World();
			if (!W || (Ctx.WorldType != EWorldType::Game && Ctx.WorldType != EWorldType::PIE) || W->GetNetMode() == NM_Client) continue;
			for (FConstPlayerControllerIterator It = W->GetPlayerControllerIterator(); It; ++It)
			{
				AFGPlayerController* PC = Cast<AFGPlayerController>(It->Get());
				if (!PC || PC->GetRemoteCallObjectOfClass<UGamesOMGDoggosRCO>()) continue;
				if (!PC->IsLocalController())
				{
					// a guest: the loader wrote down which mods he has when he joined. Older than the doggos, or not known: he isn't
					// sent an object his game doesn't know, and has no Doggos heading
					const USMLRemoteCallObject* Loader = PC->GetRemoteCallObjectOfClass<USMLRemoteCallObject>();
					if (!Loader || !Loader->IsClientModInstalled(TEXT("GamesOMGDoggos"))
						|| Loader->GetClientModVersion(TEXT("GamesOMGDoggos")).Compare(FVersion(KnowsDoggos[0], KnowsDoggos[1], KnowsDoggos[2])) < 0) continue;
				}
				if (PC->RegisterRemoteCallObjectClass(UGamesOMGDoggosRCO::StaticClass()))
				{
					UE_LOG(LogGamesOMGDoggos, Log, TEXT("doggos: %s can ask for them"), PC->IsLocalController() ? TEXT("you") : TEXT("a guest"));
					continue;
				}
				static bool bWarned = false;
				if (!bWarned) UE_LOG(LogGamesOMGDoggos, Warning, TEXT("doggos: the game doesn't take their network object, so there's no list"));
				bWarned = true;
			}
		}
	}

	void ListTamed(UWorld* W, TArray<FGamesOMGDoggo>& Out)
	{
		Out.Reset();
		const TArray<AFGCreature*>* All = Creatures(W);
		if (!All) return;
		for (AFGCreature* C : *All)
		{
			if (!IsValid(C) || !IsDoggo(C) || !C->IsAliveAndWell() || !C->IsTamed()) continue;
			FGamesOMGDoggo D;
			D.Id = C->GetName();
			D.Name = NameGiven(C);
			D.At = SolesOf(C);
			Out.Add(D);
		}
	}

	void SendList(UGamesOMGDoggosRCO* Rco)
	{
		if (!Rco) return;
		TArray<FGamesOMGDoggo> All, Part;
		ListTamed(Rco->GetWorld(), All);
		constexpr int32 AtOnce = 50;
		int32 i = 0;
		do
		{
			const bool bFirst = i == 0;
			Part.Reset();
			for (; i < All.Num() && Part.Num() < AtOnce; ++i) Part.Add(All[i]);
			Rco->Client_Doggos(Part, bFirst, i >= All.Num());
		}
		while (i < All.Num());
	}

	void Bring(UGamesOMGDoggosRCO* Rco, const FString& Id, int32 RequestId)
	{
		if (!Rco) return;
		const AFGPlayerController* PC = Rco->GetOwnerPlayerController();
		UWorld* W = PC ? PC->GetWorld() : nullptr;
		for (const FMoved& M : GMoved)
			if (M.Rco.Get() == Rco || M.Id == Id) { Answer(Rco, RequestId, EGamesOMGBring::Busy, M.Put); return; }

		AFGCharacterPlayer* You = nullptr;
		const EGamesOMGBring Can = YouCan(PC, You);
		if (Can != EGamesOMGBring::Here) { Answer(Rco, RequestId, Can, FVector::ZeroVector); return; }

		// the one you pressed, looked up again: a list can be old
		AFGCreature* Doggo = nullptr;
		if (const TArray<AFGCreature*>* All = Creatures(W))
			for (AFGCreature* C : *All) if (IsValid(C) && IsDoggo(C) && C->GetName() == Id) { Doggo = C; break; }
		if (!Doggo) { SendList(Rco); Answer(Rco, RequestId, EGamesOMGBring::ItsGone, FVector::ZeroVector); return; }
		const FVector Was = SolesOf(Doggo);
		const EGamesOMGBring Its = !Doggo->IsAliveAndWell() ? EGamesOMGBring::ItsDead : !Doggo->IsTamed() ? EGamesOMGBring::ItsWild : Doggo->IsRagdolled() ? EGamesOMGBring::ItsDown
			: InOtherHands(W, Doggo, PC) ? EGamesOMGBring::ItsHandled : EGamesOMGBring::Here;
		if (Its != EGamesOMGBring::Here) { SendList(Rco); Answer(Rco, RequestId, Its, Was); return; }

		FSearch Search(W, You, Doggo);
		TArray<FVector> Feets, Middles;
		Search.Find(Feets, Middles, 4);
		if (Feets.Num() == 0)
		{
			UE_LOG(LogGamesOMGDoggos, Log, TEXT("doggo %s: no room (no floor %d, steep %d, on something %d, no space %d, out of sight %d, at an edge %d)"), *Id,
				Search.NoFloor, Search.Steep, Search.Taken, Search.NoRoom, Search.Hidden, Search.Edge);
			Answer(Rco, RequestId, EGamesOMGBring::NoRoom, Was);
			return;
		}
		for (int32 i = 0; i < Feets.Num(); ++i)
		{
			if (!Put(Doggo, Middles[i], You->GetActorLocation())) continue;
			FMoved M;
			M.Rco = Rco;
			M.Doggo = Doggo;
			M.Id = Id;
			M.RequestId = RequestId;
			M.Put = Feets[i];
			M.At = FPlatformTime::Seconds();
			GMoved.Add(M);
			UE_LOG(LogGamesOMGDoggos, Log, TEXT("doggo %s: from %s to %s"), *Id, *Was.ToCompactString(), *SolesOf(Doggo).ToCompactString());
			return;   // the answer comes after the look in Tick
		}
		UE_LOG(LogGamesOMGDoggos, Log, TEXT("doggo %s: the game refused %d spots"), *Id, Feets.Num());
		Answer(Rco, RequestId, EGamesOMGBring::WontMove, SolesOf(Doggo));
	}

	void Tick()
	{
		RegisterPlayers();
		const double T = FPlatformTime::Seconds();
		for (int32 i = GMoved.Num() - 1; i >= 0; --i)
		{
			if (T - GMoved[i].At < LookAgain) continue;
			const FMoved M = GMoved[i];
			const AFGCreature* Doggo = M.Doggo.Get();
			const bool bAlive = Doggo && Doggo->IsAliveAndWell();
			// still in the air or knocked over: the end of that is the answer
			if (bAlive && T - M.At < LandBy && (Doggo->GetCharacterMovement()->IsFalling() || Doggo->IsRagdolled())) continue;
			GMoved.RemoveAt(i);
			const FVector Now = Doggo ? SolesOf(Doggo) : M.Put;
			const EGamesOMGBring Result = !bAlive ? EGamesOMGBring::Died
				: FVector::Dist2D(Now, M.Put) > GDoggoText::Beside || FMath::Abs(Now.Z - M.Put.Z) > 300.0 ? EGamesOMGBring::Strayed : EGamesOMGBring::Here;
			UE_LOG(LogGamesOMGDoggos, Log, TEXT("doggo %s: %.1fs after the move %s at %s"), *M.Id, T - M.At,
				Result == EGamesOMGBring::Here ? TEXT("alive and beside him") : bAlive ? TEXT("alive, not beside him,") : TEXT("DEAD"), *Now.ToCompactString());
			if (UGamesOMGDoggosRCO* Rco = M.Rco.Get())   // else he left meanwhile
			{
				SendList(Rco);
				Answer(Rco, M.RequestId, Result, Now);
			}
		}
	}

	void Shutdown() { GMoved.Reset(); }
}
