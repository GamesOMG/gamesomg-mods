#include "GOMGServer.h"

#include "GOMGFacing.h"
#include "GOMGHurts.h"
#include "GOMGLanding.h"
#include "GOMGPlaces.h"
#include "GOMGShield.h"
#include "GOMGSurvey.h"
#include "GamesOMGTeleportModule.h"

#include "Components/CapsuleComponent.h"
#include "Engine/Engine.h"
#include "Engine/OverlapResult.h"
#include "HAL/FileManager.h"
#include "HAL/IConsoleManager.h"
#include "GameFramework/GameModeBase.h"
#include "WorldPartition/WorldPartitionSubsystem.h"
#include "WorldPartition/WorldPartitionRuntimeCell.h"
#include "Components/WorldPartitionStreamingSourceComponent.h"
#include "Engine/World.h"
#include "Engine/TargetPoint.h"
#include "EngineUtils.h"
#include "FGCharacterPlayer.h"
#include "FGCrate.h"
#include "DamageTypes/FGDamageType.h"
#include "Engine/DamageEvents.h"
#include "FGDropPod.h"
#include "FGItemPickup.h"
#include "FGObjectReference.h"
#include "FGPlayerController.h"
#include "FGSaveSession.h"
#include "FGScannableSubsystem.h"
#include "FGSchematicManager.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Dom/JsonObject.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Patching/NativeHookManager.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "Serialization/JsonWriter.h"

namespace
{
	// how a teleport runs on the server
	enum class EJobState : uint8 { Holding, Done };

	struct FStop
	{
		FVector At = FVector::ZeroVector;
		uint8 Flags = 0;
	};

	struct FJob
	{
		TWeakObjectPtr<UGOMGTeleportRCO> Rco;
		TWeakObjectPtr<AFGPlayerController> PC;
		TWeakObjectPtr<AFGCharacterPlayer> Character;
		FVector Target = FVector::ZeroVector;
		FVector Hint = FVector::ZeroVector;
		uint8 Flags = 0;
		int32 RequestId = 0;
		FVector OriginLocation = FVector::ZeroVector;
		FRotator OriginRotation = FRotator::ZeroRotator;
		double Started = 0;
		// A local player's camera must stay in the original area while the
		// destination streams. Otherwise the two sets of volumes churn together.
		TWeakObjectPtr<ATargetPoint> Warmup;
		bool bPreparing = false;
		void ReleaseSource()
		{
			if (ATargetPoint* A = Warmup.Get()) A->Destroy();
			Warmup.Reset();
		}
		bool bClientDone = false;
		bool bSurvey = false;
		bool bAsksCover = false;
		GOMGServer::FNear Near;
		TArray<FStop> More;   // where to look next when there's no landing at Target (the trip back to where you died)
		EJobState State = EJobState::Holding;
	};

	TArray<FJob> GJobs;

	// who can't be hurt just now (GOMGShield.h)
	GOMGShield::TList<TWeakObjectPtr<const AFGCharacterPlayer>> GShield;
	double WorldNow(const AActor* A) { const UWorld* W = A ? A->GetWorld() : nullptr; return W ? W->GetTimeSeconds() : 0.0; }

	// ── deaths ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
	// What the game does: a death leaves the body possessed until you respawn. Respawning (AFGPlayerController::StartRespawn)
	// drops what you lose in an AFGCrate of type CT_DeathCrate, on the last safe ground it saw you on (GetLastSafePlayerPosition:
	// walkable ground within 50 m under you, not over water), or puts it in a death crate already within 10 m, and destroys the body. No crate when you keep everything or carried nothing. A crate has no clock: it
	// is in the save and goes when it's emptied.
	struct FDeathWatch
	{
		TWeakObjectPtr<AFGPlayerController> PC;
		TWeakObjectPtr<AFGCharacterPlayer> Dead;
		FVector Spot = FVector::ZeroVector;     // feet
		FVector Things = FVector::ZeroVector;   // the last safe ground
	};
	TArray<FDeathWatch> GDeaths;

	// ── the landing survey (a solo world; Saved/GamesOMGTeleport/survey.on turns it on) ──────────────────────────────────────
	struct FSurvey
	{
		bool bActive = false;
		bool bLoaded = false;
		bool bMissing = false;                       // survey.on says "missing": only the places with no checked landing
		TMap<FString, TOptional<FVector>> Results;   // place id → feet, or unset = no landing
		TMap<FString, FString> How;                  // place id → "ring", "next to <id>" (a landing already stood on) or "wide"
		int32 SinceSave = 0;
		int32 Current = INDEX_NONE;
		double StartedAt = 0;
	};
	FSurvey GSurvey;
	FString SurveyDir() { return FPaths::ProjectSavedDir() / TEXT("GamesOMGTeleport"); }

	constexpr double MinHoldSeconds = 0.6;   // give collision a moment even when streaming reports done at once
	constexpr double MaxHoldSeconds = 25.0;  // a very slow disk; after this we try anyway, then give up
	constexpr float HoldAbove = 250.f;       // where you wait while the destination streams in (cm over the target)

	double Now() { return FPlatformTime::Seconds(); }

	void Reply(UGOMGTeleportRCO* Rco, int32 RequestId, EGOMGResult Result, const FVector& Where)
	{
		if (Rco) Rco->Client_TeleportState(RequestId, Result, Where);
	}

	FCollisionQueryParams Params(const AActor* Ignore)
	{
		FCollisionQueryParams P(SCENE_QUERY_STAT(GOMGLanding), false, Ignore);
		P.bReturnPhysicalMaterial = false;
		return P;
	}

	/** Feet on a floor at (X, Y), searched downward from just above RefZ. */
	bool FloorAt(UWorld* W, const ACharacter* Ch, double X, double Y, double FromZ, double ToZ, FVector& OutFeet, FVector& OutNormal)
	{
		const UCapsuleComponent* Cap = Ch->GetCapsuleComponent();
		FHitResult Hit;
		const FCollisionResponseParams Resp(Cap->GetCollisionResponseToChannels());
		if (!W->LineTraceSingleByChannel(Hit, FVector(X, Y, FromZ), FVector(X, Y, ToZ), Cap->GetCollisionObjectType(), Params(Ch), Resp))
			return false;
		if (Hit.bStartPenetrating) return false;   // begun inside a boulder or a machine: that's no floor, it's where the look began
		OutFeet = Hit.ImpactPoint;
		OutNormal = Hit.ImpactNormal;
		return true;
	}

	bool RoomToStand(UWorld* W, const ACharacter* Ch, const FVector& Feet)
	{
		const UCapsuleComponent* Cap = Ch->GetCapsuleComponent();
		const float R = Cap->GetScaledCapsuleRadius(), H = Cap->GetScaledCapsuleHalfHeight();
		const FVector Center = Feet + FVector(0, 0, H + 6.f);
		const FCollisionShape Shape = FCollisionShape::MakeCapsule(FMath::Max(R - 2.f, 10.f), FMath::Max(H - 2.f, 20.f));
		return !W->OverlapBlockingTestByChannel(Center, FQuat::Identity, Cap->GetCollisionObjectType(), Shape, Params(Ch),
			FCollisionResponseParams(Cap->GetCollisionResponseToChannels()));
	}

	/** What takes the room there, for the log */
	FString InTheWay(UWorld* W, const ACharacter* Ch, const FVector& Feet)
	{
		const UCapsuleComponent* Cap = Ch->GetCapsuleComponent();
		const float R = Cap->GetScaledCapsuleRadius(), H = Cap->GetScaledCapsuleHalfHeight();
		TArray<FOverlapResult> Hits;
		W->OverlapMultiByChannel(Hits, Feet + FVector(0, 0, H + 6.f), FQuat::Identity, Cap->GetCollisionObjectType(),
			FCollisionShape::MakeCapsule(FMath::Max(R - 2.f, 10.f), FMath::Max(H - 2.f, 20.f)), Params(Ch), FCollisionResponseParams(Cap->GetCollisionResponseToChannels()));
		for (const FOverlapResult& O : Hits) if (O.bBlockingHit) return GetNameSafe(O.GetActor()) + TEXT(" ") + GetNameSafe(O.GetComponent());
		return TEXT("nothing named");
	}

	/** Can you see the place from there? (a wall between = probably the other side of a cave wall) */
	bool Sees(UWorld* W, const ACharacter* Ch, const FVector& Feet, const FVector& Target)
	{
		FHitResult Hit;
		const FVector Eye = Feet + FVector(0, 0, 160.f);
		const FVector To = Target + FVector(0, 0, 40.f);
		if (!W->LineTraceSingleByChannel(Hit, Eye, To, ECC_Visibility, Params(Ch))) return true;
		return FVector::Dist(Hit.ImpactPoint, To) < 150.f;   // the thing itself (a shrine, a pod) is in the way: fine
	}

	FVector ClampToWorldZ(const FVector& V) { return FVector(V.X, V.Y, FMath::Clamp(V.Z, -100000.0, 400000.0)); }

	/** The item stacks around a spot: a crash site has them lying metres apart, so beside one can be on top of the next */
	TArray<FVector> StacksNear(const FVector& At, double Radius)
	{
		TArray<FVector> Out;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
			if (GOMGPlaces::IsStack(i) && FVector::Dist2D(GOMGPlaces::LocationOf(i), At) < Radius) Out.Add(GOMGPlaces::LocationOf(i));
		return Out;
	}

	bool OnAStack(const TArray<FVector>& Stacks, const FVector& Feet)
	{
		for (const FVector& S : Stacks) if (FVector::Dist2D(S, Feet) < 90.0 && FMath::Abs(S.Z - Feet.Z) < 150.0) return true;
		return false;
	}

	/** The crate your things are in: the nearest death crate within 12 m of where the game puts one (it joins a death crate up to
	 *  10 m off), or of where you died and up to 60 m under it (it looks 50 m down for ground) */
	const AFGCrate* FindDeathCrate(UWorld* W, const FVector& Things, const FVector& Spot)
	{
		const AFGCrate* Best = nullptr;
		double BestD = 1200.0;
		if (!W) return nullptr;
		for (TActorIterator<AFGCrate> It(W); It; ++It)
		{
			if (It->GetCrateType() != EFGCrateType::CT_DeathCrate) continue;
			const FVector L = It->GetActorLocation();
			for (const FVector& At : { Things, Spot })
			{
				const double D = FVector::Dist2D(L, At);
				if (D < BestD && L.Z < At.Z + 1200.0 && L.Z > At.Z - 6000.0) { Best = *It; BestD = D; }
			}
		}
		return Best;
	}

	void TellDeath(AFGPlayerController* PC, const FVector& Spot, const FVector& Things, bool bNew)
	{
		if (UGOMGTeleportRCO* Rco = PC ? PC->GetRemoteCallObjectOfClass<UGOMGTeleportRCO>() : nullptr) Rco->Client_Death(Spot, Things, bNew);
	}

	/** Ten times a second, on whoever runs the game: has someone died, and has he got up again? Each player hears only of his own */
	void WatchDeaths()
	{
		if (!GEngine) return;
		for (const FWorldContext& Ctx : GEngine->GetWorldContexts())
		{
			UWorld* W = Ctx.World();
			if (!W || (Ctx.WorldType != EWorldType::Game && Ctx.WorldType != EWorldType::PIE) || W->GetNetMode() == NM_Client) continue;
			for (FConstPlayerControllerIterator It = W->GetPlayerControllerIterator(); It; ++It)
			{
				AFGPlayerController* PC = Cast<AFGPlayerController>(It->Get());
				AFGCharacterPlayer* Ch = PC ? Cast<AFGCharacterPlayer>(PC->GetPawn()) : nullptr;
				if (!Ch || Ch->IsAliveAndWell()) continue;
				if (GDeaths.ContainsByPredicate([Ch](const FDeathWatch& D) { return D.Dead.Get() == Ch; })) continue;
				FDeathWatch D;
				D.PC = PC;
				D.Dead = Ch;
				D.Spot = Ch->GetActorLocation() - FVector(0, 0, Ch->GetCapsuleComponent()->GetScaledCapsuleHalfHeight());
				const FVector Safe = Ch->GetLastSafePlayerPosition();
				D.Things = Safe.IsNearlyZero() ? D.Spot : Safe;
				GDeaths.Add(D);
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("death: at %s, last safe ground %s"), *D.Spot.ToCompactString(), *D.Things.ToCompactString());
				TellDeath(PC, D.Spot, D.Things, true);
			}
		}
		for (int32 i = GDeaths.Num() - 1; i >= 0; --i)
		{
			const FDeathWatch D = GDeaths[i];
			AFGPlayerController* PC = D.PC.Get();
			if (!PC) { GDeaths.RemoveAt(i); continue; }   // left the game while dead: his own file has the spot
			AFGCharacterPlayer* Ch = Cast<AFGCharacterPlayer>(PC->GetPawn());
			if (!Ch) continue;                            // between bodies
			if (!Ch->IsAliveAndWell()) { if (Ch != D.Dead.Get()) GDeaths.RemoveAt(i); continue; }
			if (Ch != D.Dead.Get())
			{
				// on his feet again, so the crate is out by now
				const AFGCrate* Crate = FindDeathCrate(Ch->GetWorld(), D.Things, D.Spot);
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("death: respawned; %s"), Crate ? *(TEXT("crate at ") + Crate->GetActorLocation().ToCompactString()) : TEXT("no crate"));
				if (Crate) TellDeath(PC, D.Spot, Crate->GetActorLocation(), false);
			}
			GDeaths.RemoveAt(i);
		}
	}
}

namespace GOMGServer
{
	bool LevelStreamingDone(AFGPlayerController* PC)
	{
		if (!PC) return false;
		static const FName Name(TEXT("IsLevelStreamingComplete"));
		UFunction* Fn = PC->FindFunction(Name);
		const FBoolProperty* Ret = Fn ? CastField<FBoolProperty>(Fn->GetReturnProperty()) : nullptr;
		if (!Fn || !Ret)
		{
			static bool bWarned = false;
			if (!bWarned) { bWarned = true; UE_LOG(LogGamesOMGTeleport, Warning, TEXT("the game has no IsLevelStreamingComplete: waiting by time only")); }
			return true;   // the hold still has its minimum time, and a landing needs a floor
		}
		TArray<uint8, TInlineAllocator<16>> Params;
		Params.SetNumZeroed(FMath::Max<int32>(Fn->ParmsSize, 1));
		PC->ProcessEvent(Fn, Params.GetData());
		return Ret->GetPropertyValue_InContainer(Params.GetData());
	}

	bool IsInsideWorld(const FVector& V)
	{
		// the map's playable box (tools/satisfactory-map border, metres x100) plus a margin
		return V.X > -400000.0 && V.X < 500000.0 && V.Y > -420000.0 && V.Y < 400000.0 && V.Z > -100000.0 && V.Z < 400000.0
			&& !V.ContainsNaN();
	}

	bool NearReady(FNear& N, UWorld* W, ACharacter* Ch, const FVector& Target, const FVector* Hint, uint8 Flags, double Held)
	{
		if (N.After >= 0) return true;
		if (!W || !Ch || (Flags & GOMGFlags::FromSky)) return false;   // from the sky down, everything has to be there
		const UWorldPartitionSubsystem* WP = W->GetSubsystem<UWorldPartitionSubsystem>();
		if (!WP) return false;
		FWorldPartitionStreamingQuerySource Q(Hint ? *Hint : Target);
		Q.Radius = 6000.f;
		Q.bUseGridLoadingRange = false;
		FVector Feet;
		const bool bFound = WP->IsStreamingCompleted(EWorldPartitionRuntimeCellState::Activated, { Q }, false) && FindLanding(W, Ch, Target, Hint, Flags, Feet, nullptr, true);
		if (!N.Looks.Add(bFound, Feet)) return false;
		N.After = Held;
		return true;
	}

	bool FindLanding(UWorld* W, ACharacter* Ch, const FVector& TargetIn, const FVector* Hint, uint8 Flags, FVector& OutFeet, FString* OutWhy, bool bQuiet)
	{
		if (!W || !Ch || !Ch->GetCapsuleComponent()) return false;
		FVector Target = TargetIn;
		FVector Feet, Normal;
		constexpr float MinWalkableZ = 0.70f;   // about 45 degrees
		const bool bWide = (Flags & GOMGFlags::Wide) != 0;
		// a landing more than 8 m under the place is a different level (a cave below it). The survey's second look goes 60 m down:
		// the finds nothing near will do sit on rock arches and in treetops, 24 m up and more, and the ground you see them from is a
		// candidate somebody looks at first
		const double MaxDrop = bWide ? 6000.0 : 800.0;

		// "~": the top surface at X, Y, then search around that as usual
		if (Flags & GOMGFlags::FromSky)
		{
			if (!FloorAt(W, Ch, Target.X, Target.Y, 400000.0, -100000.0, Feet, Normal)) return false;
			Target.Z = Feet.Z;
		}

		// 1. one exact spot: a landing checked ahead of time (the survey), or the spot of a line, of your own place or of a Return. Looked
		//    at again here: you may have built on it, and a boulder is solid only once you're near. Else right beside it (GOMGLanding.h)
		const bool bExact = (Flags & GOMGFlags::ExactFirst) != 0, bBeside = (Flags & GOMGFlags::Beside) != 0;
		const FVector* Spot = Hint ? Hint : bExact && !(Flags & GOMGFlags::FromSky) ? &Target : nullptr;
		if (Spot)
		{
			const TArray<FVector> Near = bBeside ? StacksNear(*Spot, 600.0) : TArray<FVector>();
			bool bExactly = false;
			const bool bThere = GOMGLanding::At(*Spot,
				[&](double X, double Y, FVector& Out) { FVector N; return FloorAt(W, Ch, X, Y, Spot->Z + 120.0, Spot->Z - 400.0, Out, N) && N.Z >= MinWalkableZ; },
				[&](const FVector& F) { return !OnAStack(Near, F) && RoomToStand(W, Ch, F); },
				[&](const FVector& A, const FVector& B) { FHitResult Hit; return !W->LineTraceSingleByChannel(Hit, A, B, ECC_Visibility, Params(Ch)); }, OutFeet, bExactly);
			if (!bExactly && !bQuiet)
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("%s won't do: %s. %s"), *Spot->ToCompactString(),
					!FloorAt(W, Ch, Spot->X, Spot->Y, Spot->Z + 120.0, Spot->Z - 400.0, Feet, Normal) ? TEXT("no floor")
					: Normal.Z < MinWalkableZ ? *FString::Printf(TEXT("too steep (%.2f)"), Normal.Z)
					: !RoomToStand(W, Ch, Feet) ? *(TEXT("no room, ") + InTheWay(W, Ch, Feet)) : *FString::Printf(TEXT("the floor is %.0f cm off"), Feet.Z - Spot->Z),
					bThere ? *(TEXT("Beside it: ") + OutFeet.ToCompactString()) : TEXT("Nothing beside it"));
			if (bThere) return true;
			// a landing we moved off its place: round the place is what it was moved away from
			if (Hint && GOMGPlaces::IsOnlyThere(GOMGHurts::PlaceAt(*Hint)))
			{
				if (OutWhy) *OutWhy = TEXT("only its checked landing will do, and there's no room");
				return false;
			}
		}

		// 2. rings beside the place. The trace starts just above the place's own height, never from the sky, so a place in a cave
		//    or under a factory lands on that floor, not on the roof above it.
		//    A collectible: stand beside it (from 2.5 m out); only if nothing beside it will do, on its own spot (a slug on a
		//    ledge). Nodes, wells, starts and pasted lines: the spot itself first. An item stack and your crate: beside it,
		//    1.5 m off at the closest, never on it or on another stack.
		const float Radii[] = { 0.f, 150.f, 250.f, 400.f, 600.f, 900.f, 1200.f, 1600.f, 2000.f, 2500.f, 3000.f };
		const int32 NumRadii = bWide ? UE_ARRAY_COUNT(Radii) : 8;   // 16 m out; the survey's second look goes to 30
		TArray<int32, TInlineAllocator<12>> Order;
		for (int32 Ring = bExact ? 0 : 2; Ring < NumRadii; ++Ring) Order.Add(Ring);
		if (!bExact) { if (!bBeside) Order.Add(0); Order.Add(1); }
		const TArray<FVector> Stacks = bBeside ? StacksNear(Target, Radii[NumRadii - 1] + 100.0) : TArray<FVector>();
		const double StartZ = Target.Z + 250.0;
		bool bHaveFallback = false;
		FVector Fallback = FVector::ZeroVector;
		int32 NoHit = 0, Steep = 0, Drop = 0, NoRoom = 0, Blind = 0;
		for (const int32 Ring : Order)
		{
			const float R = Radii[Ring];
			const int32 Steps = R <= 0.f ? 1 : FMath::Max(12, FMath::CeilToInt(2.0 * PI * R / 250.0));   // a point every 2.5 m at most
			for (int32 S = 0; S < Steps; ++S)
			{
				const double A = (2.0 * PI * S) / Steps;
				const double X = Target.X + R * FMath::Cos(A), Y = Target.Y + R * FMath::Sin(A);
				if (!FloorAt(W, Ch, X, Y, StartZ, Target.Z - MaxDrop - 100.0, Feet, Normal)) { ++NoHit; continue; }
				if (Normal.Z < MinWalkableZ) { ++Steep; continue; }
				if (Target.Z - Feet.Z > MaxDrop) { ++Drop; continue; }
				if (bBeside && OnAStack(Stacks, Feet)) { ++NoRoom; continue; }
				if (!RoomToStand(W, Ch, Feet)) { ++NoRoom; continue; }
				if (Sees(W, Ch, Feet, Target)) { OutFeet = Feet; return true; }
				++Blind;
				if (!bHaveFallback && FMath::Abs(Feet.Z - Target.Z) <= 300.0) { bHaveFallback = true; Fallback = Feet; }
			}
		}
		if (bHaveFallback) { OutFeet = Fallback; return true; }
		if (OutWhy) *OutWhy = FString::Printf(TEXT("no floor %d, steep %d, too far down %d, no room %d, can't see it %d"), NoHit, Steep, Drop, NoRoom, Blind);
		return false;
	}

	uint8 FlagsFor(int32 Place)
	{
		if (GOMGPlaces::Cat(GOMGPlaces::Get(Place).Cat).Group >= 3) return GOMGFlags::ExactFirst;   // nodes, wells, starts: you stand on them
		return GOMGPlaces::IsStack(Place) ? GOMGFlags::Beside : 0;
	}

	static void StartJob(AFGPlayerController* PC, UGOMGTeleportRCO* Rco, FVector Target, FVector Hint, uint8 Flags, int32 RequestId, bool bSurvey);

	void StartTeleport(UGOMGTeleportRCO* Rco, FVector Target, FVector Hint, uint8 Flags, int32 RequestId)
	{
		StartJob(Rco ? Rco->GetOwnerPlayerController() : nullptr, Rco, Target, Hint, Flags, RequestId, false);
	}

	static void StartJob(AFGPlayerController* PC, UGOMGTeleportRCO* Rco, FVector Target, FVector Hint, uint8 Flags, int32 RequestId, bool bSurvey)
	{
		const bool bAsksCover = (Flags & GOMGFlags::AsksCover) != 0;
		Flags = (uint8)(Flags & ~GOMGFlags::AsksCover);
		AFGCharacterPlayer* Ch = PC ? Cast<AFGCharacterPlayer>(PC->GetPawn()) : nullptr;
		if (!PC || !Ch) { Reply(Rco, RequestId, EGOMGResult::NotNow, FVector::ZeroVector); return; }
		TArray<FStop> More;
		if (Flags & GOMGFlags::ToDeath)
		{
			// Target is where you died, Hint where the game left your things. The crate, when it's there: beside it. No crate: the
			// spot itself, and when nothing there will do (a pit, the air), the last safe ground
			if (const AFGCrate* Crate = FindDeathCrate(Ch->GetWorld(), Hint, Target))
			{
				Target = Crate->GetActorLocation();
				Flags = GOMGFlags::ToDeath | GOMGFlags::Beside;
			}
			else
			{
				Flags = GOMGFlags::ToDeath | GOMGFlags::ExactFirst;
				if (!IsInsideWorld(Target)) Target = Hint;
				else if (IsInsideWorld(Hint)) More.Add(FStop{ Hint, Flags });
			}
		}
		if (!IsInsideWorld(Target)) { Reply(Rco, RequestId, EGOMGResult::BadTarget, FVector::ZeroVector); return; }
		if (Ch->IsDrivingVehicle() || !Ch->IsAliveAndWell() || Ch->IsRagdolled())
		{
			Reply(Rco, RequestId, EGOMGResult::NotNow, FVector::ZeroVector);
			return;
		}
		for (const FJob& J : GJobs)
			if (J.PC.Get() == PC && J.State == EJobState::Holding) { Reply(Rco, RequestId, EGOMGResult::Busy, FVector::ZeroVector); return; }

		FJob Job;
		Job.Rco = Rco; Job.PC = PC; Job.Character = Ch;
		Job.Target = Target; Job.Hint = Hint; Job.Flags = Flags; Job.RequestId = RequestId;
		Job.OriginLocation = Ch->GetActorLocation(); Job.OriginRotation = Ch->GetActorRotation();
		Job.Started = Now();
		Job.bClientDone = PC->IsLocalController();   // solo / host: one world, one check
		Job.bSurvey = bSurvey;
		Job.bAsksCover = bAsksCover;
		Job.More = MoveTemp(More);

		// Hold the player at the destination while it streams in, on the server and (through the RCO) on the client. Covered from here on:
		// he can't move, and whatever lives there can
		GShield.Hold(Job.Character, WorldNow(Ch));
		UCharacterMovementComponent* Move = Ch->GetCharacterMovement();
		Move->StopMovementImmediately();
		Move->SetMovementMode(MOVE_Flying);
		const FVector HoldAt = ClampToWorldZ((Flags & GOMGFlags::FromSky) ? FVector(Target.X, Target.Y, Target.Z + 2000.0) : Target + FVector(0, 0, HoldAbove));
		if (PC->IsLocalController() && !bSurvey && Ch->GetWorld()->GetSubsystem<UWorldPartitionSubsystem>())
		{
			FActorSpawnParameters Params;
			Params.ObjectFlags |= RF_Transient;
			Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
			if (ATargetPoint* A = Ch->GetWorld()->SpawnActor<ATargetPoint>(ATargetPoint::StaticClass(), HoldAt, FRotator::ZeroRotator, Params))
			{
				auto* Source = NewObject<UWorldPartitionStreamingSourceComponent>(A);
				Source->RegisterComponent();
				Job.Warmup = A;
				Job.bPreparing = true;
				GJobs.Add(Job);
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("request %d: preloading %s before camera move"), RequestId, *A->GetActorLocation().ToCompactString());
				Reply(Rco, RequestId, EGOMGResult::Holding, HoldAt);
				return;
			}
		}
		Ch->TeleportTo(HoldAt, Ch->GetActorRotation(), false, true);
		GJobs.Add(Job);
		UE_LOG(LogGamesOMGTeleport, Log, TEXT("request %d: holding at %s (flags %d)"), RequestId, *HoldAt.ToCompactString(), Flags);
		Reply(Rco, RequestId, EGOMGResult::Holding, HoldAt);
	}

	void ClientStreamingDone(UGOMGTeleportRCO* Rco, int32 RequestId)
	{
		for (FJob& J : GJobs)
			if (J.Rco.Get() == Rco && J.RequestId == RequestId) J.bClientDone = true;
	}

	static void SaveSurvey(bool bFinal)
	{
		TSharedRef<FJsonObject> Root = MakeShared<FJsonObject>();
		Root->SetStringField(TEXT("listHash"), FString::Printf(TEXT("%08x"), GOMGPlaces::ListHash()));
		TSharedRef<FJsonObject> L = MakeShared<FJsonObject>();
		for (const auto& Pair : GSurvey.Results)
		{
			if (!Pair.Value.IsSet()) { L->SetField(Pair.Key, MakeShared<FJsonValueNull>()); continue; }
			const FVector V = Pair.Value.GetValue();
			TArray<TSharedPtr<FJsonValue>> A;
			A.Add(MakeShared<FJsonValueNumber>(FMath::RoundToDouble(V.X)));
			A.Add(MakeShared<FJsonValueNumber>(FMath::RoundToDouble(V.Y)));
			A.Add(MakeShared<FJsonValueNumber>(FMath::RoundToDouble(V.Z)));
			L->SetArrayField(Pair.Key, A);
		}
		Root->SetObjectField(TEXT("landings"), L);
		TSharedRef<FJsonObject> H = MakeShared<FJsonObject>();
		for (const auto& Pair : GSurvey.How) H->SetStringField(Pair.Key, Pair.Value);
		Root->SetObjectField(TEXT("how"), H);
		FString Out;
		FJsonSerializer::Serialize(Root, TJsonWriterFactory<>::Create(&Out));
		FFileHelper::SaveStringToFile(Out, *(SurveyDir() / TEXT("survey.json")));
		GSurvey.SinceSave = 0;
		if (bFinal) UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey: %d results written to %s"), GSurvey.Results.Num(), *(SurveyDir() / TEXT("survey.json")));
	}

	/** Still to do in this survey? */
	static bool SurveyWants(int32 Place)
	{
		return !(GSurvey.bMissing && GOMGPlaces::HasCheckedLanding(Place)) && !GSurvey.Results.Contains(GOMGPlaces::IdOf(Place));
	}

	/** A landing the survey already stood on for another place, close enough to see this one from */
	static bool FindNextTo(UWorld* W, const ACharacter* Ch, int32 Place, FVector& OutFeet, FString& OutId)
	{
		const FVector At = GOMGPlaces::LocationOf(Place);
		const TArray<FVector> Stacks = StacksNear(At, 2600.0);
		double BestD = 2500.0;
		bool bFound = false;
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			if (!GOMGPlaces::HasCheckedLanding(i)) continue;
			const FVector L = GOMGPlaces::LandingOf(i);
			const double D = FVector::Dist2D(L, At);
			FVector Feet, Normal;
			if (D < 150.0 || D >= BestD || FMath::Abs(L.Z - At.Z) > 800.0) continue;
			if (!FloorAt(W, Ch, L.X, L.Y, L.Z + 120.0, L.Z - 400.0, Feet, Normal) || Normal.Z < 0.70f || OnAStack(Stacks, Feet)
				|| !RoomToStand(W, Ch, Feet) || !Sees(W, Ch, Feet, At)) continue;
			BestD = D; OutFeet = Feet; OutId = GOMGPlaces::IdOf(i); bFound = true;
		}
		return bFound;
	}

	/** What the game itself says is in every level pickup and what every pod asks for (survey-truth.json): the list is built
	 *  from files, and the stacks' items are matched there by their mesh. check-survey.mjs holds one against the other */
	static void SaveTruth(UWorld* W)
	{
		TSharedRef<FJsonObject> Root = MakeShared<FJsonObject>(), Pick = MakeShared<FJsonObject>(), Pods = MakeShared<FJsonObject>();
		for (TActorIterator<AFGItemPickup> It(W); It; ++It)
		{
			if (!It->GetItemPickupGuid().IsValid()) continue;
			const UClass* Item = It->GetPickupItemClass().Get();
			TSharedRef<FJsonObject> O = MakeShared<FJsonObject>();
			O->SetStringField(TEXT("actor"), It->GetName());
			O->SetStringField(TEXT("item"), Item ? Item->GetPathName() : FString());
			O->SetNumberField(TEXT("n"), It->GetNumItems());
			Pick->SetObjectField(It->GetItemPickupGuid().ToString(EGuidFormats::Digits), O);
		}
		for (TActorIterator<AFGDropPod> It(W); It; ++It)
		{
			const FFGDropPodUnlockCost Cost = It->GetUnlockCost();
			const UClass* Item = Cost.ItemCost.ItemClass.Get();
			TSharedRef<FJsonObject> O = MakeShared<FJsonObject>();
			O->SetNumberField(TEXT("type"), (int32)Cost.CostType);
			O->SetStringField(TEXT("item"), Item ? Item->GetPathName() : FString());
			O->SetNumberField(TEXT("n"), Cost.ItemCost.Amount);
			O->SetNumberField(TEXT("mw"), Cost.PowerConsumption);
			Pods->SetObjectField(It->GetDropPodGuid().ToString(EGuidFormats::Digits), O);
		}
		Root->SetObjectField(TEXT("pickups"), Pick);
		Root->SetObjectField(TEXT("pods"), Pods);
		FString Out;
		FJsonSerializer::Serialize(Root, TJsonWriterFactory<>::Create(&Out));
		FFileHelper::SaveStringToFile(Out, *(SurveyDir() / TEXT("survey-truth.json")));
		UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey: the game's own %d pickups and %d pods written to survey-truth.json"), Pick->Values.Num(), Pods->Values.Num());
	}

	static void LoadSurvey()
	{
		GSurvey.bLoaded = true;
		FString Mode;
		GSurvey.bMissing = FFileHelper::LoadFileToString(Mode, *(SurveyDir() / TEXT("survey.on"))) && Mode.Contains(TEXT("missing"));
		FString Text;
		if (!FFileHelper::LoadFileToString(Text, *(SurveyDir() / TEXT("survey.json")))) return;
		TSharedPtr<FJsonObject> Root;
		if (!FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Root) || !Root.IsValid()) return;
		const TSharedPtr<FJsonObject>* L;
		if (!Root->TryGetObjectField(TEXT("landings"), L)) return;
		for (const auto& Pair : (*L)->Values)
		{
			const TArray<TSharedPtr<FJsonValue>>* A;
			if (Pair.Value->TryGetArray(A) && A->Num() == 3)
				GSurvey.Results.Add(Pair.Key, FVector((*A)[0]->AsNumber(), (*A)[1]->AsNumber(), (*A)[2]->AsNumber()));
			else
				GSurvey.Results.Add(Pair.Key, TOptional<FVector>());
		}
		UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey: resuming with %d results"), GSurvey.Results.Num());
	}

	/**
	 * The survey on a dedicated server, no client needed: a stand-in character with the player's own capsule and collision
	 * (from the game mode's pawn class) is moved to each place and the same FindLanding runs on it. If the server streams
	 * its world (wp.Runtime.EnableServerStreaming), the stand-in carries a streaming source and each hop waits for it.
	 */
	static TWeakObjectPtr<ACharacter> GProbe;
	static double GProbeArrived = 0;
	static int32 GProbePlace = INDEX_NONE;

	static void SurveyOnServer()
	{
		UWorld* W = nullptr;
		if (GEngine)
			for (const FWorldContext& Ctx : GEngine->GetWorldContexts())
				if (Ctx.WorldType == EWorldType::Game && Ctx.World() && Ctx.World()->GetAuthGameMode() && Ctx.World()->HasBegunPlay())
					W = Ctx.World();
		if (!W) return;
		AGameModeBase* GM = W->GetAuthGameMode();
		static bool bStreams = false;
#if GOMG_SURVEY
		static bool bExtra = false;   // survey.on says "extra": the map's own pins (GOMGSurvey.cpp)
#endif
		if (!GProbe.IsValid())
		{
			const IConsoleVariable* CV = IConsoleManager::Get().FindConsoleVariable(TEXT("wp.Runtime.EnableServerStreaming"));
			bStreams = CV && CV->GetInt() != 0;
			FActorSpawnParameters SP;
			SP.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
			ACharacter* Probe = W->SpawnActor<ACharacter>(ACharacter::StaticClass(), FVector(0, 0, 200000), FRotator::ZeroRotator, SP);
			if (!Probe) return;
			const ACharacter* PawnCDO = GM->DefaultPawnClass ? Cast<ACharacter>(GM->DefaultPawnClass->GetDefaultObject()) : nullptr;
			const UCapsuleComponent* Src = PawnCDO ? PawnCDO->GetCapsuleComponent() : nullptr;
			UCapsuleComponent* Cap = Probe->GetCapsuleComponent();
			if (Src)
			{
				Cap->SetCapsuleSize(Src->GetUnscaledCapsuleRadius(), Src->GetUnscaledCapsuleHalfHeight());
				Cap->SetCollisionProfileName(Src->GetCollisionProfileName());
			}
			Probe->GetCharacterMovement()->SetMovementMode(MOVE_None);
			if (bStreams)
			{
				UWorldPartitionStreamingSourceComponent* Source = NewObject<UWorldPartitionStreamingSourceComponent>(Probe);
				Source->RegisterComponent();
			}
			GProbe = Probe;
			GSurvey.bActive = true;
			GSurvey.StartedAt = Now();
			UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey (server): started; stand-in capsule %.0f x %.0f, profile %s; server streaming %s"),
				Cap->GetUnscaledCapsuleRadius(), Cap->GetUnscaledCapsuleHalfHeight(), *Cap->GetCollisionProfileName().ToString(),
				bStreams ? TEXT("ON (waiting per hop)") : TEXT("off (whole world loaded)"));
#if GOMG_SURVEY
			FString Mode;
			bExtra = FFileHelper::LoadFileToString(Mode, *(SurveyDir() / TEXT("survey.on"))) && Mode.Contains(TEXT("extra"));
			if (bExtra) GOMGSurvey::Begin(W, SurveyDir());
			else
#endif
			if (!bStreams) SaveTruth(W);
		}
		ACharacter* Probe = GProbe.Get();
#if GOMG_SURVEY
		if (bExtra)
		{
			if (!GOMGSurvey::Step(W, Probe)) return;
			IFileManager::Get().Delete(*(SurveyDir() / TEXT("survey.on")));
			Probe->Destroy();
			GProbe.Reset();
			GSurvey.bActive = false;
			return;
		}
#endif

		// whole world loaded: a batch per tick; streaming: one hop at a time, waiting for the cells around the stand-in
		for (int32 Batch = 0; Batch < (bStreams ? 1 : 40); ++Batch)
		{
			if (GProbePlace == INDEX_NONE)
			{
				const FVector From = Probe->GetActorLocation();
				double BestD = TNumericLimits<double>::Max();
				for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
				{
					if (!SurveyWants(i)) continue;
					const double D = FVector::DistSquared(From, GOMGPlaces::LocationOf(i));
					if (D < BestD) { BestD = D; GProbePlace = i; }
				}
				if (GProbePlace == INDEX_NONE)
				{
					SaveSurvey(true);
					IFileManager::Get().Delete(*(SurveyDir() / TEXT("survey.on")));
					UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey (server): DONE, %d places in %.0f s"), GSurvey.Results.Num(), Now() - GSurvey.StartedAt);
					Probe->Destroy();
					GSurvey.bActive = false;
					return;
				}
				Probe->SetActorLocation(GOMGPlaces::LocationOf(GProbePlace) + FVector(0, 0, HoldAbove), false, nullptr, ETeleportType::TeleportPhysics);
				GProbeArrived = Now();
			}
			if (bStreams)
			{
				const UWorldPartitionSubsystem* WP = W->GetSubsystem<UWorldPartitionSubsystem>();
				UWorldPartitionStreamingSourceComponent* Source = Probe->FindComponentByClass<UWorldPartitionStreamingSourceComponent>();
				const bool bReady = !WP || !Source || WP->IsStreamingCompleted(Source);
				if ((!bReady || Now() - GProbeArrived < MinHoldSeconds) && Now() - GProbeArrived < MaxHoldSeconds) return;
			}
			const int32 i = GProbePlace;
			const uint8 Flags = FlagsFor(i);
			const FVector At = GOMGPlaces::LocationOf(i);
			FVector Feet;
			FString Why, How = TEXT("ring"), Other;
			bool bFound = FindLanding(W, Probe, At, nullptr, Flags, Feet, &Why);
			// nothing near will do: a landing already stood on that sees it, then farther out and deeper down. Both are only
			// candidates: check-survey.mjs lists them to be looked at in the game before the list takes one
			if (!bFound && FindNextTo(W, Probe, i, Feet, Other)) { bFound = true; How = TEXT("next to ") + Other; }
			if (!bFound && FindLanding(W, Probe, At, nullptr, Flags | GOMGFlags::Wide, Feet)) { bFound = true; How = TEXT("wide"); }
			const FString Id = GOMGPlaces::IdOf(i);
			if (bFound) GSurvey.How.Add(Id, How);
			if (bFound && How != TEXT("ring")) UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey %s (%s): %s, %s; the usual search: %s"), *Id,
				GOMGPlaces::Cat(GOMGPlaces::Get(i).Cat).Key, *How, *Feet.ToCompactString(), *Why);
			if (bFound) GSurvey.Results.Add(Id, Feet); else GSurvey.Results.Add(Id, TOptional<FVector>());
			UE_LOG(LogGamesOMGTeleport, Verbose, TEXT("survey %s: %s"), *Id, bFound ? *Feet.ToCompactString() : TEXT("NO LANDING"));
			if (!bFound) UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey %s (%s) at %s: NO LANDING (%s)"), *Id, GOMGPlaces::Cat(GOMGPlaces::Get(i).Cat).Key,
				*GOMGPlaces::LocationOf(i).ToCompactString(), *Why);
			GProbePlace = INDEX_NONE;
			if (++GSurvey.SinceSave >= 50) SaveSurvey(false);
		}
	}

	/** One place at a time, nearest first, through the same hold-and-search a real teleport uses. */
	static void SurveyTick()
	{
		const bool bOn = FPaths::FileExists(SurveyDir() / TEXT("survey.on"));
		if (!bOn)
		{
			if (GSurvey.bActive) { SaveSurvey(true); GSurvey.bActive = false; UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey: stopped")); }
			return;
		}
		if (!GSurvey.bLoaded) LoadSurvey();
		if (IsRunningDedicatedServer()) { SurveyOnServer(); return; }
		UWorld* W = nullptr;
		AFGPlayerController* PC = nullptr;
		if (GEngine)
			for (const FWorldContext& Ctx : GEngine->GetWorldContexts())
				if (Ctx.WorldType == EWorldType::Game && Ctx.World() && Ctx.World()->GetNetMode() == NM_Standalone)
				{
					W = Ctx.World();
					PC = Cast<AFGPlayerController>(W->GetFirstPlayerController());
				}
		AFGCharacterPlayer* Ch = PC ? Cast<AFGCharacterPlayer>(PC->GetPawn()) : nullptr;
		if (!Ch || !LevelStreamingDone(PC)) return;
		for (const FJob& J : GJobs) if (J.State == EJobState::Holding) return;
		if (!GSurvey.bActive) { GSurvey.bActive = true; GSurvey.StartedAt = Now(); UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey: started")); }
		if (GSurvey.SinceSave >= 10) SaveSurvey(false);

		// next: the nearest place not surveyed yet
		const FVector From = Ch->GetActorLocation();
		int32 Best = INDEX_NONE;
		double BestD = TNumericLimits<double>::Max();
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i)
		{
			if (!SurveyWants(i)) continue;
			const double D = FVector::DistSquared(From, GOMGPlaces::LocationOf(i));
			if (D < BestD) { BestD = D; Best = i; }
		}
		if (Best == INDEX_NONE)
		{
			SaveSurvey(true);
			IFileManager::Get().Delete(*(SurveyDir() / TEXT("survey.on")));
			UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey: DONE, %d places in %.0f s"), GSurvey.Results.Num(), Now() - GSurvey.StartedAt);
			UCharacterMovementComponent* Move = Ch->GetCharacterMovement();
			Move->SetMovementMode(MOVE_Walking);
			GSurvey.bActive = false;
			return;
		}
		StartJob(PC, nullptr, GOMGPlaces::LocationOf(Best), FVector::ZeroVector, FlagsFor(Best), Best, true);
	}

	void Tick(float)
	{
		SurveyTick();
		WatchDeaths();
		const double T = Now();
		for (FJob& J : GJobs)
		{
			if (J.State != EJobState::Holding) continue;
			AFGPlayerController* PC = J.PC.Get();
			AFGCharacterPlayer* Ch = J.Character.Get();
			UGOMGTeleportRCO* Rco = J.Rco.Get();
			if (!PC || !Ch || PC->GetPawn() != Ch) { GShield.End(J.Character, WorldNow(Ch)); J.State = EJobState::Done; continue; }   // left, died, respawned
			// a paused world doesn't stream, and the game still calls it complete: the landing search then finds no ground there, or
			// what lies under it (F10 in the pause menu set you down inside a hill, 13 Dec 2026). The trip goes on when the game does
			if (Ch->GetWorld()->IsPaused()) { J.Started = T; continue; }
			GShield.Hold(J.Character, WorldNow(Ch));
			UCharacterMovementComponent* Move = Ch->GetCharacterMovement();
			Move->Velocity = FVector::ZeroVector;

			const double Held = T - J.Started;
			if (J.bPreparing)
			{
				ATargetPoint* A = J.Warmup.Get();
				auto* Source = A ? A->FindComponentByClass<UWorldPartitionStreamingSourceComponent>() : nullptr;
				auto* WP = Ch->GetWorld()->GetSubsystem<UWorldPartitionSubsystem>();
				if (!Source || !WP || Held > MaxHoldSeconds)
				{
					GShield.End(J.Character, WorldNow(Ch));
					Move->SetMovementMode(MOVE_Walking);
					J.State = EJobState::Done;
					Reply(Rco, J.RequestId, EGOMGResult::NoLanding, J.OriginLocation);
					continue;
				}
				if (Held < MinHoldSeconds || !WP->IsStreamingCompleted(Source)) continue;
				J.bPreparing = false;
				const FVector At = A->GetActorLocation();
				Ch->TeleportTo(At, Ch->GetActorRotation(), false, true);
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("request %d: camera moved after %.2fs preload"), J.RequestId, Held);
				J.Started = T;
				continue;
			}
			const bool bNear = !J.bSurvey && NearReady(J.Near, Ch->GetWorld(), Ch, J.Target, (J.Flags & GOMGFlags::HasHint) ? &J.Hint : nullptr, J.Flags, Held);
			const bool bServerReady = LevelStreamingDone(PC) || (LetGoEarly && bNear);
			const bool bTimedOut = Held > MaxHoldSeconds;
			if (Held < MinHoldSeconds || (!(bServerReady && J.bClientDone) && !bTimedOut)) continue;

			FVector Feet;
			const bool bHint = (J.Flags & GOMGFlags::HasHint) != 0;
			const bool bFound = FindLanding(Ch->GetWorld(), Ch, J.Target, bHint ? &J.Hint : nullptr, J.Flags, Feet);
			const float HalfH = Ch->GetCapsuleComponent()->GetScaledCapsuleHalfHeight();
			if (J.bSurvey)
			{
				// record and move on; the player stays held, the next place starts from here
				const FString Id = GOMGPlaces::IdOf(J.RequestId);
				if (bFound) GSurvey.Results.Add(Id, Feet); else GSurvey.Results.Add(Id, TOptional<FVector>());
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("survey %s: %s (%.1fs%s)"), *Id, bFound ? *Feet.ToCompactString() : TEXT("NO LANDING"), Held,
					bTimedOut ? TEXT(", stream wait timed out") : TEXT(""));
				++GSurvey.SinceSave;
				J.State = EJobState::Done;
				continue;
			}
			if (bFound)
			{
				const FVector Dest = Feet + FVector(0, 0, HalfH + 4.f);
				const double Yaw = GOMGFacing::Yaw(GOMGFacing::Thing(J.Target, bHint), Dest, J.OriginRotation.Yaw, (J.Flags & GOMGFlags::IsBack) != 0);
				Ch->TeleportTo(Dest, FRotator(0, Yaw, 0), false, true);
				Move->StopMovementImmediately();
				Move->SetMovementMode(MOVE_Walking);
				PC->ClientSetRotation(FRotator(0, Yaw, 0), true);   // the owning client steers its own view
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("request %d: landed at %s after %.1fs%s%s"), J.RequestId, *Dest.ToCompactString(), Held,
					bTimedOut ? TEXT(" (stream wait timed out)") : TEXT(""), J.Near.After < 0 ? TEXT("") : *FString::Printf(TEXT(" (round it all there after %.1fs, %s)"),
						J.Near.After, FVector::Dist(J.Near.Looks.Feet, Feet) < 5.0 ? TEXT("the same spot") : *(TEXT("another spot: ") + J.Near.Looks.Feet.ToCompactString())));
				const double Safe = GShield.Land(J.Character, WorldNow(Ch), FVector::Dist(J.OriginLocation, Dest));
				if (J.bAsksCover) Reply(Rco, GOMGShield::NumberFor(J.RequestId), EGOMGResult::Ok, FVector(Safe, 0, 0));   // before the landing: he reads both at once
				Reply(Rco, J.RequestId, EGOMGResult::Ok, Dest);
			}
			else if (J.More.Num() > 0)
			{
				// nothing to stand on there: hold at the next spot, on your side too, and look again
				const FStop Next = J.More[0];
				J.More.RemoveAt(0);
				J.Target = Next.At;
				J.Flags = Next.Flags;
				J.Started = T;
				J.bClientDone = PC->IsLocalController();
				J.Near = FNear();
				const FVector HoldAt = ClampToWorldZ(J.Target + FVector(0, 0, HoldAbove));
				Ch->TeleportTo(HoldAt, Ch->GetActorRotation(), false, true);
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("request %d: no landing there, holding at %s"), J.RequestId, *HoldAt.ToCompactString());
				Reply(Rco, J.RequestId, EGOMGResult::Holding, HoldAt);
				continue;
			}
			else
			{
				GShield.End(J.Character, WorldNow(Ch));   // no trip, no cover
				Ch->TeleportTo(J.OriginLocation, J.OriginRotation, false, true);
				Move->StopMovementImmediately();
				Move->SetMovementMode(MOVE_Walking);
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("request %d: no landing near %s, sent back"), J.RequestId, *J.Target.ToCompactString());
				Reply(Rco, J.RequestId, EGOMGResult::NoLanding, J.OriginLocation);
			}
			J.State = EJobState::Done;
		}
		for (FJob& J : GJobs) if (J.State == EJobState::Done) J.ReleaseSource();
		GJobs.RemoveAll([](const FJob& J) { return J.State == EJobState::Done; });
	}

	bool IsCovered(const AFGCharacterPlayer* Ch) { return Ch && GShield.Covers(TWeakObjectPtr<const AFGCharacterPlayer>(Ch), WorldNow(Ch)); }

	void InstallCover()
	{
#if !WITH_EDITOR
		// the one place where the game asks whether a player takes damage at all: creatures, gas, radiation and falls come through it, and
		// God Mode answers there too. We only ever say no, and only for somebody on the list. Everything else is the game's own answer
		SUBSCRIBE_METHOD_VIRTUAL(AFGCharacterPlayer::ShouldTakeDamage, GetMutableDefault<AFGCharacterPlayer>(),
			[](TCallScope<bool(*)(const AFGCharacterPlayer*, float, FDamageEvent const&, AController*, AActor*)>& Scope, const AFGCharacterPlayer* Self, float Damage, FDamageEvent const& Event, AController*, AActor* From)
			{
				if (!IsCovered(Self)) return;
				// what the game lets through even God Mode (Respawn in the pause menu) it gets through here too
				const UFGDamageType* Type = Event.DamageTypeClass ? Cast<UFGDamageType>(Event.DamageTypeClass->GetDefaultObject()) : nullptr;
				if (Type && Type->mPlayerIsAlwaysVulnerable) return;
				Scope.Override(false);
				UE_LOG(LogGamesOMGTeleport, Log, TEXT("covered: %.1f of %s from %s doesn't count"), Damage, *GetNameSafe(Event.DamageTypeClass), *GetNameSafe(From));
			});
#endif
	}

	void Shutdown() { for (FJob& J : GJobs) J.ReleaseSource(); GJobs.Reset(); GDeaths.Reset(); GShield.Clear(); }

	void ComputeFound(UWorld* World, TArray<uint8>& OutBits)
	{
		const int32 N = GOMGPlaces::Num();
		OutBits.SetNumZeroed((N + 7) / 8);
		if (!World) return;
		AFGScannableSubsystem* Scan = AFGScannableSubsystem::Get(World);
		AFGSchematicManager* Schematics = AFGSchematicManager::Get(World);

		// the save's own record: every level pickup it has destroyed (picked up) and every drop pod looted
		const TSet<FGuid>* Destroyed = nullptr;
		if (Scan)
			if (const FSetProperty* P = FindFProperty<FSetProperty>(AFGScannableSubsystem::StaticClass(), TEXT("mDestroyedPickups")))
				Destroyed = P->ContainerPtrToValuePtr<TSet<FGuid>>(Scan);
		// pickups that are loaded right now and empty (picked up but not destroyed)
		TSet<FGuid> EmptyLoaded;
		for (TActorIterator<AFGItemPickup> It(World); It; ++It)
			if (It->IsPickedUp()) EmptyLoaded.Add(It->GetItemPickupGuid());
		// item stacks never get into that set. What the save keeps of them is each level's list of actors taken from it, by name, loaded or not: "…PersistentLevel.<actor>"
		TSet<FString> Taken;
		auto AddTaken = [&Taken](const TArray<FObjectReferenceDisc>& List)
		{
			for (const FObjectReferenceDisc& R : List)
			{
				int32 Dot = INDEX_NONE;
				if (R.PathName.FindLastChar(TEXT('.'), Dot)) Taken.Add(R.PathName.Mid(Dot + 1));
			}
		};
		if (const UFGSaveSession* Save = UFGSaveSession::Get(World))
		{
			for (const auto& Level : Save->GetPerLevelDataMap()) if (Level.Value.IsValid()) AddTaken(Level.Value->DestroyedActors);
			AddTaken(Save->GetUnresolvedWorldSaveData().DestroyedActors);
		}

		for (int32 i = 0; i < N; ++i)
		{
			bool bFound = false;
			switch (GOMGPlaces::TickOf(i))
			{
			case EGOMGTick::Pickup:
			{
				const FGuid G = GOMGPlaces::GuidOf(i);
				bFound = (Destroyed && Destroyed->Contains(G)) || EmptyLoaded.Contains(G);
				break;
			}
			case EGOMGTick::Taken:
				bFound = Taken.Contains(FString(ANSI_TO_TCHAR(GOMGPlaces::StackActor(i)))) || EmptyLoaded.Contains(GOMGPlaces::GuidOf(i));
				break;
			case EGOMGTick::DropPod:
				bFound = Scan && Scan->HasDropPodBeenLooted(GOMGPlaces::GuidOf(i));
				break;
			case EGOMGTick::Schematic:
				if (Schematics)
					if (UClass* Sch = GOMGPlaces::PathClass(GOMGPlaces::Get(i).Aux1))
						bFound = Schematics->IsSchematicPurchased(Sch);
				break;
			default:
				break;
			}
			if (bFound) OutBits[i / 8] |= (uint8)(1u << (i % 8));
		}
	}
}
