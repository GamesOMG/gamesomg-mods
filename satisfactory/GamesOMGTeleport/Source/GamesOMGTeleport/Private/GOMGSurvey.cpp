// The survey's second list (GOMGSurvey.h says when this is compiled). For each place: a spot beside it to stand on, or why there's
// none. Stricter than a live teleport's search, because these lines are copied off a web page and nobody looks first:
// beside the thing, never on it or on anything else that isn't ground; level with it, so a place in a cave gets the cave; in its
// sight; room for you; floor all round, so not a step from an edge; no water over your hips; out of gas where there's such a spot.
// Then the line itself is tried: the teleport's own search has to put you on that very spot.
#include "GOMGSurvey.h"

#if GOMG_SURVEY
#include "GOMGServer.h"
#include "GamesOMGTeleportModule.h"

#include "Components/CapsuleComponent.h"
#include "Components/SphereComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Creature/FGCreatureSpawner.h"
#include "Creature/FGCreature.h"
#include "Creature/Enemy/FGCrabHatcher.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "FGDestructibleActor.h"
#include "FGDotComponent.h"
#include "FGItemPickup.h"
#include "FGRadioactivitySubsystem.h"
#include "FGWaterVolume.h"
#include "GameFramework/Character.h"
#include "HAL/FileManager.h"
#include "Misc/FileHelper.h"
#include "Resources/FGResourceDeposit.h"

namespace GOMGSurvey
{
	struct FPoint
	{
		FString Id, Kind;
		FVector At = FVector::ZeroVector;
		TWeakObjectPtr<AActor> Own;   // the thing itself, as this world has it
	};
	struct FGas { FVector At; double R; FString What; };

	static TArray<FPoint> GPoints;
	static TArray<FGas> GGas;
	static TArray<TWeakObjectPtr<AFGWaterVolume>> GWater;
	static int32 GNext = 0;
	static FString GOut;
	static double GStarted = 0;
	static int32 GLanded = 0, GNone = 0;

	static FString NameOf(const UPrimitiveComponent* C)
	{
		const UStaticMeshComponent* M = Cast<UStaticMeshComponent>(C);
		if (M && M->GetStaticMesh()) return M->GetStaticMesh()->GetName();
		return C ? C->GetClass()->GetName() : FString(TEXT("?"));
	}

	static bool Ray(UWorld* W, const ACharacter* Ch, const FVector& A, const FVector& B, FHitResult& Hit)
	{
		const UCapsuleComponent* Cap = Ch->GetCapsuleComponent();
		FCollisionQueryParams P(SCENE_QUERY_STAT(GOMGSurvey), false, Ch);
		return W->LineTraceSingleByChannel(Hit, A, B, Cap->GetCollisionObjectType(), P, FCollisionResponseParams(Cap->GetCollisionResponseToChannels()));
	}

	static bool Room(UWorld* W, const ACharacter* Ch, const FVector& Feet)
	{
		const UCapsuleComponent* Cap = Ch->GetCapsuleComponent();
		const float R = Cap->GetScaledCapsuleRadius(), H = Cap->GetScaledCapsuleHalfHeight();
		FCollisionQueryParams P(SCENE_QUERY_STAT(GOMGSurvey), false, Ch);
		// a little wider than you, so you aren't put against a wall either
		return !W->OverlapBlockingTestByChannel(Feet + FVector(0, 0, H + 12.f), FQuat::Identity, Cap->GetCollisionObjectType(),
			FCollisionShape::MakeCapsule(R + 5.f, H + 2.f), P, FCollisionResponseParams(Cap->GetCollisionResponseToChannels()));
	}

	static bool InWater(const FVector& At)
	{
		for (const TWeakObjectPtr<AFGWaterVolume>& V : GWater)
			if (V.IsValid() && V->GetComponentsBoundingBox(true).IsInsideOrOn(At) && V->EncompassesPoint(At)) return true;
		return false;
	}

	static const FGas* InGas(const FVector& Feet)
	{
		for (const FGas& G : GGas)
			if (FVector::DistSquared(G.At, Feet) < (G.R + 120) * (G.R + 120) && (FMath::Min(FVector::Dist(G.At, Feet), FVector::Dist(G.At, Feet + FVector(0, 0, 180))) < G.R + 40)) return &G;
		return nullptr;
	}

	/** Ground: not the thing, and nothing else that can be picked, broken, eaten or grown */
	static bool IsGround(const FHitResult& Hit, const AActor* Own)
	{
		const AActor* A = Hit.GetActor();
		if (!A || (Own && A == Own)) return false;
		if (A->IsA<AFGResourceDeposit>() || A->IsA<AFGItemPickup>() || A->IsA<APawn>() || A->IsA<AFGDestructibleActor>()) return false;
		return !A->GetClass()->GetName().Contains(TEXT("Foliage")) && !Hit.GetComponent()->GetClass()->GetName().Contains(TEXT("Foliage"));
	}

	static bool Sees(UWorld* W, const ACharacter* Ch, const FVector& Feet, const FPoint& P, double Near)
	{
		FCollisionQueryParams Q(SCENE_QUERY_STAT(GOMGSurvey), false, Ch);
		for (const double Up : { 40., 110. })
		{
			FHitResult Hit;
			const FVector To = P.At + FVector(0, 0, Up);
			if (!W->LineTraceSingleByChannel(Hit, Feet + FVector(0, 0, 160), To, ECC_Visibility, Q)) return true;
			if (Hit.GetActor() == P.Own.Get() || FVector::Dist(Hit.ImpactPoint, To) < Near) return true;
		}
		return false;
	}

	static void Write(const FString& Line)
	{
		FFileHelper::SaveStringToFile(Line + TEXT("\n"), *GOut, FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM, &IFileManager::Get(), FILEWRITE_Append);
	}

	static void Hazards(UWorld* W, const FString& Dir)
	{
		FString J = TEXT("{\"gas\":[\n");
		GGas.Reset();
		int32 N = 0;
		for (TActorIterator<AActor> It(W); It; ++It)
		{
			if (!It->FindComponentByClass<UFGDotComponent>()) continue;
			TArray<USphereComponent*> S;
			It->GetComponents<USphereComponent>(S);
			bool bDamage = false;
			for (const USphereComponent* C : S) bDamage |= C->GetName().Contains(TEXT("Damage"));
			for (const USphereComponent* C : S)
			{
				const FVector L = C->GetComponentLocation();
				J += FString::Printf(TEXT("%s[\"%s\",\"%s\",\"%s\",%.0f,%.0f,%.0f,%.0f]"), N++ ? TEXT(",\n") : TEXT(""), *It->GetClass()->GetName(), *It->GetName(), *C->GetName(), L.X, L.Y, L.Z, C->GetScaledSphereRadius());
				if (!bDamage || C->GetName().Contains(TEXT("Damage"))) GGas.Add(FGas{ L, C->GetScaledSphereRadius(), It->GetClass()->GetName() });
			}
		}
		J += TEXT("],\n\"spawners\":[\n");
		N = 0;
		for (TActorIterator<AFGCreatureSpawner> It(W); It; ++It)
		{
			const UClass* C = It->GetCreatureClass().Get();
			const FVector L = It->GetActorLocation();
			J += FString::Printf(TEXT("%s[\"%s\",\"%s\",%.0f,%.0f,%.0f,%.0f,%d,%d,%d]"), N++ ? TEXT(",\n") : TEXT(""), C ? *C->GetName() : TEXT(""), *It->GetName(), L.X, L.Y, L.Z, It->GetSpawnRadius(),
				It->CanSpawnDuringDay() ? 1 : 0, It->CanSpawnDuringNight() ? 1 : 0, It->GetTotalNumCreatures());
		}
		// how near you wake a hatcher
		J += TEXT("],\n\"hatchers\":[\n");
		N = 0;
		for (TActorIterator<AFGCrabHatcher> It(W); It; ++It)
		{
			TArray<USphereComponent*> S;
			It->GetComponents<USphereComponent>(S);
			for (const USphereComponent* C : S)
			{
				const FVector L = C->GetComponentLocation();
				J += FString::Printf(TEXT("%s[\"%s\",\"%s\",%.0f,%.0f,%.0f,%.0f]"), N++ ? TEXT(",\n") : TEXT(""), *It->GetClass()->GetName(), *C->GetName(), L.X, L.Y, L.Z, C->GetScaledSphereRadius());
			}
		}
		J += TEXT("],\n\"radiation\":[\n");
		N = 0;
		FString Floats;
		if (AFGRadioactivitySubsystem* Rad = AFGRadioactivitySubsystem::Get(W))
			if (const FMapProperty* P = FindFProperty<FMapProperty>(AFGRadioactivitySubsystem::StaticClass(), TEXT("mSources")))
			{
				// the three numbers stand in front of the map in the class: threshold, falloff, shortest distance (and a class pointer)
				const float* F = reinterpret_cast<const float*>(reinterpret_cast<const uint8*>(Rad) + P->GetOffset_ForInternal() - 32);
				for (int32 i = 0; i < 8; ++i) Floats += FString::Printf(TEXT("%s\"%g\""), i ? TEXT(",") : TEXT(""), F[i]);
				const auto* Map = P->ContainerPtrToValuePtr<TMap<TObjectPtr<UObject>, FRadioactiveSource>>(Rad);
				for (const auto& Pair : *Map)
				{
					const AActor* Owner = Cast<AActor>(Pair.Key.Get());
					for (const FRadioactiveEmitter& E : Pair.Value.Emitters)
					{
						const FVector L = Pair.Value.AttachRoot ? Pair.Value.AttachRoot->GetComponentTransform().TransformPosition(E.LocalLocation) : Owner ? Owner->GetActorLocation() : FVector::ZeroVector;
						J += FString::Printf(TEXT("%s[\"%s\",\"%s\",%.0f,%.0f,%.0f,%g,%d]"), N++ ? TEXT(",\n") : TEXT(""), Owner ? *Owner->GetClass()->GetName() : TEXT(""), Owner ? *Owner->GetName() : TEXT(""), L.X, L.Y, L.Z, E.ItemDecay, E.ItemAmount);
					}
				}
			}
		J += TEXT("],\n\"radiationNumbers\":[") + Floats + TEXT("],\n\"intensity\":{");
		// the game's own sum, at a few distances, so ours can be held against it
		N = 0;
		for (const float D : { 100.f, 300.f, 500.f, 1000.f, 2000.f, 4000.f })
			for (const float Falloff : { .1f, .5f, 1.f })
				J += FString::Printf(TEXT("%s\"%g,%g\":%g"), N++ ? TEXT(",") : TEXT(""), D, Falloff, AFGRadioactivitySubsystem::calculateIntensity(100, .5f, D, Falloff));
		J += TEXT("}}\n");
		FFileHelper::SaveStringToFile(J, *(Dir / TEXT("extra-hazards.json")), FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM);
	}

	void Begin(UWorld* W, const FString& Dir)
	{
		GStarted = FPlatformTime::Seconds();
		GPoints.Reset(); GWater.Reset(); GNext = 0; GLanded = GNone = 0;
		GOut = Dir / TEXT("extra-landings.jsonl");
		TSet<FString> Done;
		TArray<FString> Lines;
		if (FFileHelper::LoadFileToStringArray(Lines, *GOut))
			for (const FString& L : Lines) if (L.StartsWith(TEXT("{\"id\":\"")) && L.EndsWith(TEXT("}"))) Done.Add(L.Mid(7, 8));
		Lines.Reset();
		FFileHelper::LoadFileToStringArray(Lines, *(Dir / TEXT("survey-extra.tsv")));
		for (const FString& L : Lines)
		{
			TArray<FString> F;
			if (L.ParseIntoArray(F, TEXT("\t")) < 5 || Done.Contains(F[0])) continue;
			FPoint P;
			P.Id = F[0]; P.At = FVector(FCString::Atod(*F[1]), FCString::Atod(*F[2]), FCString::Atod(*F[3])); P.Kind = F[4].TrimStartAndEnd();
			GPoints.Add(P);
		}
		for (TActorIterator<AFGWaterVolume> It(W); It; ++It) GWater.Add(*It);

		// the thing itself: what this world has at that very spot
		TMultiMap<FIntVector, int32> Cells;
		auto CellOf = [](const FVector& V) { return FIntVector(FMath::FloorToInt(V.X / 200), FMath::FloorToInt(V.Y / 200), FMath::FloorToInt(V.Z / 200)); };
		for (int32 i = 0; i < GPoints.Num(); ++i) Cells.Add(CellOf(GPoints[i].At), i);
		int32 Own = 0, Actors = 0;
		for (TActorIterator<AActor> It(W); It; ++It)
		{
			++Actors;
			const FVector L = It->GetActorLocation();
			const FIntVector C = CellOf(L);
			for (int32 X = -1; X <= 1; ++X) for (int32 Y = -1; Y <= 1; ++Y) for (int32 Z = -1; Z <= 1; ++Z)
			{
				const FIntVector Near = C + FIntVector(X, Y, Z);
				for (auto K = Cells.CreateConstKeyIterator(Near); K; ++K)
					if (FPoint& P = GPoints[K.Value()]; FVector::Dist(P.At, L) < 5.0 && !P.Own.IsValid()) { ++Own; P.Own = *It; }
			}
		}
		Hazards(W, Dir);
		UE_LOG(LogGamesOMGTeleport, Log, TEXT("extra survey: %d places to do (%d done before), %d of them found in this world among %d actors; %d gas spheres, %d waters"),
			GPoints.Num(), Done.Num(), Own, Actors, GGas.Num(), GWater.Num());
		if (Own * 2 < GPoints.Num())   // the server's empty world before a session is up: no ground there, so no answer either
		{
			UE_LOG(LogGamesOMGTeleport, Error, TEXT("extra survey: this isn't the world the places are in. Nothing written"));
			GPoints.Reset();
		}
	}

	static void One(UWorld* W, ACharacter* Ch, const FPoint& P)
	{
		AActor* Own = P.Own.Get();
		// how far off "beside" begins: past the thing's own body, and past the reach of its gas
		double R0 = P.Kind == TEXT("flora") ? 150 : 250, Low = -300, High = 300, Near = 150;
		FVector Mid = P.At, Ext = FVector::ZeroVector;
		if (Own) Own->GetActorBounds(true, Mid, Ext);
		if (P.Kind == TEXT("rock"))
		{
			R0 = FMath::Max(300.0, FMath::Max(Ext.X, Ext.Y) + FVector::Dist2D(Mid, P.At) + 60);
			Low = FMath::Min(-300.0, Mid.Z - Ext.Z - P.At.Z - 200);
			Near = R0;
		}
		if (P.Kind == TEXT("hatcher")) R0 = 350;
		double GasR = 0;
		if (P.Kind == TEXT("gas") || P.Kind == TEXT("spore"))
			for (const FGas& G : GGas) if (FVector::Dist(G.At, P.At) < 600 && G.R > GasR) GasR = G.R + FVector::Dist2D(G.At, P.At);

		const bool bWell = P.Kind == TEXT("well");
		TMap<FString, int32> Things;   // what else stood in the way, by its mesh
		int32 NoFloor = 0, Steep = 0, Level = 0, Thing = 0, NoRoom = 0, Hidden = 0, Edge = 0, Wet = 0, Line = 0;
		struct FSpot { FVector Feet; double Score; FString On; double Nz; double R; };
		TOptional<FSpot> Best;      // clear of gas
		TOptional<FSpot> Gassed;    // the nearest one that isn't
		const double Far = FMath::Max(R0 + 1000, GasR + 900);
		for (double R = R0; R <= Far && !Best.IsSet(); R += R < 400 ? 50 : R < 800 ? 100 : 200)
		{
			const int32 Steps = FMath::Max(16, FMath::CeilToInt(2 * PI * R / 120));
			const double More = FMath::Max(0.0, (R - 800) * .4);   // twenty metres off, round a cloud, the ground may lie some metres higher or lower
			for (int32 S = 0; S < Steps; ++S)
			{
				const double A = 2 * PI * S / Steps, X = P.At.X + R * FMath::Cos(A), Y = P.At.Y + R * FMath::Sin(A);
				bool bFloor = false;
				for (const double Up : { 120., 250., 50., 250 + More })   // from under a low roof too
				{
					FHitResult Hit;
					if (!Ray(W, Ch, FVector(X, Y, P.At.Z + Up), FVector(X, Y, P.At.Z + Low - More - 100), Hit) || Hit.bStartPenetrating) continue;
					bFloor = true;
					const FVector Feet(FMath::RoundToDouble(X), FMath::RoundToDouble(Y), FMath::RoundToDouble(Hit.ImpactPoint.Z));   // as a line writes it: whole centimetres
					if (Hit.ImpactNormal.Z < .75) { ++Steep; continue; }
					if (Feet.Z - P.At.Z < Low - More || Feet.Z - P.At.Z > High + More) { ++Level; continue; }
					// a well's own mesh is an actor beside it
					if (!IsGround(Hit, Own) || (bWell && NameOf(Hit.GetComponent()).Contains(TEXT("Node")))) { ++Thing; ++Things.FindOrAdd(NameOf(Hit.GetComponent())); continue; }
					if (!Room(W, Ch, Feet)) { ++NoRoom; continue; }
					if (InWater(Feet + FVector(0, 0, 90))) { ++Wet; continue; }
					if (!Sees(W, Ch, Feet, P, Near)) { ++Hidden; continue; }
					bool bEdge = false;
					for (int32 K = 0; K < 12 && !bEdge; ++K)
					{
						const double B = 2 * PI * K / 12, D = K % 2 ? 130 : 80;
						FHitResult Under;
						bEdge = !Ray(W, Ch, Feet + FVector(D * FMath::Cos(B), D * FMath::Sin(B), 110), Feet + FVector(D * FMath::Cos(B), D * FMath::Sin(B), -160), Under);
					}
					if (bEdge) { ++Edge; continue; }
					// the line itself, through the teleport's own search
					FVector There;
					if (!GOMGServer::FindLanding(W, Ch, Feet, nullptr, GOMGFlags::ExactFirst, There) || FVector::Dist(There, Feet) > 30) { ++Line; continue; }
					const FSpot Spot{ Feet, FMath::Abs(Feet.Z - P.At.Z) + 200 * (1 - Hit.ImpactNormal.Z), NameOf(Hit.GetComponent()), Hit.ImpactNormal.Z, R };
					if (InGas(Feet)) { if (!Gassed.IsSet()) Gassed = Spot; }
					else if (!Best.IsSet() || Spot.Score < Best->Score) Best = Spot;
					break;
				}
				if (!bFloor) ++NoFloor;
			}
			// out of the gas is worth a few steps, not a walk: a plant in the middle of a cloud stays in the cloud
			if (!Best.IsSet() && Gassed.IsSet() && GasR <= 0 && R > Gassed->R + 400) break;
		}
		if (!Best.IsSet()) Best = Gassed;
		const FString Head = FString::Printf(TEXT("{\"id\":\"%s\",\"kind\":\"%s\",\"own\":\"%s\""), *P.Id, *P.Kind, Own ? *Own->GetClass()->GetName() : TEXT(""));
		const FString Seen = FString::Printf(TEXT("\"seen\":{\"floor\":%d,\"steep\":%d,\"level\":%d,\"thing\":%d,\"room\":%d,\"water\":%d,\"hidden\":%d,\"edge\":%d,\"line\":%d}"), NoFloor, Steep, Level, Thing, NoRoom, Wet, Hidden, Edge, Line);
		if (!Best.IsSet())
		{
			++GNone;
			Things.ValueSort([](int32 A, int32 B) { return A > B; });
			Write(Head + TEXT(",\"at\":null,\"things\":\"") + (Things.Num() ? Things.CreateConstIterator().Key() : FString()) + TEXT("\",") + Seen + TEXT("}"));
			return;
		}
		++GLanded;
		const FVector F = Best->Feet;
		FHitResult Roof, Top;
		const bool bRoof = Ray(W, Ch, F + FVector(0, 0, 200), F + FVector(0, 0, 60000), Roof);
		const bool bTop = Ray(W, Ch, FVector(F.X, F.Y, 200000), F - FVector(0, 0, 200), Top);
		const FGas* G = InGas(F);
		Write(Head + FString::Printf(TEXT(",\"at\":[%.0f,%.0f,%.0f],\"r\":%.0f,\"dz\":%.0f,\"on\":\"%s\",\"nz\":%.2f,\"roof\":%.0f,\"roofOn\":\"%s\",\"top\":%.0f,\"gas\":\"%s\","), F.X, F.Y, F.Z, FVector::Dist2D(F, P.At), F.Z - P.At.Z,
			*Best->On, Best->Nz, bRoof ? Roof.Distance + 200 : -1., bRoof ? *NameOf(Roof.GetComponent()) : TEXT(""), bTop ? Top.ImpactPoint.Z - F.Z : -1., G ? *G->What : TEXT("")) + Seen + TEXT("}"));
	}

	bool Step(UWorld* W, ACharacter* Probe)
	{
		// a twentieth of a second at a time, then the server gets its turn
		const double T = FPlatformTime::Seconds();
		Probe->SetActorLocation(FVector(0, 0, 350000), false, nullptr, ETeleportType::TeleportPhysics);
		while (GNext < GPoints.Num() && FPlatformTime::Seconds() - T < .05)
		{
			One(W, Probe, GPoints[GNext]);
			if (++GNext % 500 == 0) UE_LOG(LogGamesOMGTeleport, Log, TEXT("extra survey: %d of %d, %d landings, %d without"), GNext, GPoints.Num(), GLanded, GNone);
		}
		if (GNext < GPoints.Num()) return false;
		UE_LOG(LogGamesOMGTeleport, Log, TEXT("extra survey: DONE, %d places in %.0f s: %d landings, %d without"), GPoints.Num(), FPlatformTime::Seconds() - GStarted, GLanded, GNone);
		return true;
	}
}
#endif
