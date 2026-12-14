// A made-up world for the doggos' offline tests, on top of ue_shim.h: solid boxes, characters, creatures that fall and die, and
// the calls GOMGDoggos.cpp, GOMGDoggosClient.cpp and GOMGDoggoRCO.cpp make on them. The game's names and signatures are those of
// its published headers (SatisfactoryModLoader v3.12.1), the engine's those of its documentation. What a call DOES here is our
// reading of both, nastier where we weren't sure: that the real ones do the same is for the test in the game.
#pragma once
#include "ue_shim.h"

#define UPROPERTY(...)
#define UFUNCTION(...)
#define UCLASS(...)
#define USTRUCT(...)
#define UENUM(...)
#define GENERATED_BODY()
#define GAMESOMGTELEPORT_API
#define DOREPLIFETIME(a, b)
#define SCENE_QUERY_STAT(x) 0
struct FLifetimeProperty {};

inline double GNow = 1000;
struct FPlatformTime { static double Seconds() { return GNow; } };

template <class T> T* Cast(UObject* O) { return dynamic_cast<T*>(O); }
template <class T> const T* Cast(const UObject* O) { return dynamic_cast<const T*>(O); }
inline bool IsValid(const UObject* O) { return O && !O->bGone; }

template <class D = void> struct TBitArray { std::vector<char> B; TBitArray() {} TBitArray(bool V, int32 N) : B(N, V) {} char& operator[](int32 i) { return B[i]; } bool operator[](int32 i) const { return B[i] != 0; } };

enum ECollisionChannel { ECC_Visibility, ECC_Pawn };
enum EMovementMode { MOVE_None, MOVE_Walking, MOVE_NavWalking, MOVE_Falling, MOVE_Swimming, MOVE_Flying, MOVE_Custom };
enum ENetMode { NM_Standalone, NM_DedicatedServer, NM_ListenServer, NM_Client };
struct FQuat { static const FQuat Identity; };
inline const FQuat FQuat::Identity = FQuat();
struct FCollisionResponseContainer { bool bRight = true; };
struct FCollisionResponseParams { FCollisionResponseContainer C; FCollisionResponseParams(const FCollisionResponseContainer& In = FCollisionResponseContainer()) : C(In) {} };
struct FCollisionShape { float R = 0, H = 0; static FCollisionShape MakeCapsule(float R, float H) { FCollisionShape S; S.R = R; S.H = H; return S; } };

class AActor;
struct FCollisionQueryParams
{
	std::vector<const AActor*> Ignored;
	FCollisionQueryParams(int, bool, const AActor* I = nullptr) { if (I) Ignored.push_back(I); }
	void AddIgnoredActor(const AActor* I) { Ignored.push_back(I); }
	bool Skips(const AActor* A) const { return A && std::find(Ignored.begin(), Ignored.end(), A) != Ignored.end(); }
};
struct FHitResult { FVector ImpactPoint = FVector(0, 0, 0), ImpactNormal = FVector(0, 0, 1); bool bStartPenetrating = false; AActor* Actor = nullptr; AActor* GetActor() const { return Actor; } };

class UWorld;
class AActor : public UObject
{
public:
	FVector Loc = FVector(0, 0, 0); FRotator Rot; FString Name; UWorld* W = nullptr; UClass* Class = nullptr;
	int32 Recreated = 0;
	FVector GetActorLocation() const { return Loc; }
	FRotator GetActorRotation() const { return Rot; }
	FString GetName() const { return Name; }
	UClass* GetClass() const { return Class; }
	UWorld* GetWorld() const { return W; }
	TArray<AActor*> Hung;
	void GetAttachedActors(TArray<AActor*>& Out) const { Out = Hung; }
	virtual bool TeleportTo(const FVector& To, const FRotator& R, bool = false, bool = false) { Loc = To; Rot = R; return true; }
};
class APawn;
class AController : public AActor
{
public:
	APawn* Pawn = nullptr; bool bWalking = false; int32 Stops = 0;
	APawn* GetPawn() const { return Pawn; }
	virtual void StopMovement() { bWalking = false; ++Stops; }
	bool bLocal = true;
	bool IsLocalController() const { return bLocal; }
};
class AAIController : public AController {};
class APawn : public AActor
{
public:
	AController* Controller = nullptr;
	AController* GetController() const { return Controller; }
	virtual FVector GetPawnViewLocation() const { return Loc + FVector(0, 0, 65); }
};
struct UCapsuleComponent
{
	float R = 45, H = 68; bool bRight = true;   // bRight: this body's collision is set up (a sleeping doggo's isn't)
	float GetScaledCapsuleRadius() const { return R; }
	float GetScaledCapsuleHalfHeight() const { return H; }
	ECollisionChannel GetCollisionObjectType() const { return ECC_Pawn; }
	FCollisionResponseContainer GetCollisionResponseToChannels() const { FCollisionResponseContainer C; C.bRight = bRight; return C; }
};
struct UCharacterMovementComponent
{
	EMovementMode MovementMode = MOVE_Walking; FVector Velocity = FVector(0, 0, 0);
	bool IsFalling() const { return MovementMode == MOVE_Falling; }
	bool IsFlying() const { return MovementMode == MOVE_Flying; }
	bool IsSwimming() const { return MovementMode == MOVE_Swimming; }
	bool IsMovingOnGround() const { return MovementMode == MOVE_Walking || MovementMode == MOVE_NavWalking; }
	void StopMovementImmediately() { Velocity = FVector(0, 0, 0); }
	void SetMovementMode(EMovementMode M, uint8 = 0) { MovementMode = M; if (M == MOVE_Walking) Velocity.Z = 0; }
};
class ACharacter : public APawn
{
public:
	UCapsuleComponent Cap; UCharacterMovementComponent Move;
	UCapsuleComponent* GetCapsuleComponent() const { return const_cast<UCapsuleComponent*>(&Cap); }
	UCharacterMovementComponent* GetCharacterMovement() const { return const_cast<UCharacterMovementComponent*>(&Move); }
	bool TeleportTo(const FVector& To, const FRotator& R, bool = false, bool bNoCheck = false) override;
	int32 Teleports = 0; bool bRefuses = false;
};
class AFGDriveablePawn : public APawn {};
class AFGBuildableConveyorBase : public AActor {};
class AFGCharacterBase : public ACharacter
{
public:
	bool bAlive = true, bRagdoll = false;
	double FallVelocity = 0;   // "Velocity we have when falling, update all the time when falling, never cleared" (FGCharacterBase.h)
	bool IsAliveAndWell() const { return bAlive && !bGone; }
	bool IsRagdolled() const { return bRagdoll; }
};
class AFGCharacterPlayer final : public AFGCharacterBase
{
public:
	AFGDriveablePawn* Driven = nullptr; AActor* Best = nullptr; bool bWindow = false;
	AFGCharacterPlayer() { Cap.R = 40; Cap.H = 90; }
	bool IsDrivingVehicle() const { return Driven != nullptr; }
	AActor* GetBestUsableActor() const { return Best; }
	bool IsInteractWidgetOpen() const { return bWindow; }
};
class AFGCreature : public AFGCharacterBase
{
public:
	bool bTamed = false, bAsleep = false; FText Called;   // Called: mDisplayName
	FText DisplayName() const override { return Called; }
	bool IsTamed() { return bTamed; }
	void Sleep() { bAsleep = true; Move.MovementMode = MOVE_None; Move.Velocity = FVector(0, 0, 0); Cap.bRight = false; }
};
class AFGCreatureSubsystem
{
public:
	TArray<AFGCreature*> mAllCreatures;
	static AFGCreatureSubsystem* Get(UWorld* World);
	const TArray<AFGCreature*>& GetAllCreatures() const { return mAllCreatures; }
};

class APlayerController : public AController {};
class AFGPlayerController;
class AFGGameMode;
class UFGRemoteCallObject : public UObject
{
public:
	AFGPlayerController* Owner = nullptr;
	UWorld* GetWorld() const;
	AFGPlayerController* GetOwnerPlayerController() const { return Owner; }
	virtual bool ShouldRegisterRemoteCallObject(const AFGGameMode*) const { return true; }
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>&) const {}
};
struct URcoClass : UClass { std::function<UFGRemoteCallObject*()> Make; };
class AFGPlayerController : public APlayerController
{
public:
	std::vector<UFGRemoteCallObject*> Rcos; bool bTakesNone = false;
	template <class T> T* GetRemoteCallObjectOfClass() const { for (UFGRemoteCallObject* R : Rcos) if (T* X = dynamic_cast<T*>(R)) return X; return nullptr; }
	UFGRemoteCallObject* RegisterRemoteCallObjectClass(UClass* C) { if (bTakesNone) return nullptr; UFGRemoteCallObject* R = static_cast<URcoClass*>(C)->Make(); R->Owner = this; Rcos.push_back(R); return R; }
};
inline UWorld* UFGRemoteCallObject::GetWorld() const { return Owner ? Owner->W : nullptr; }

// what Unreal's header tool would write into the class (run.mjs puts this in place of its GENERATED_BODY). One process plays both
// ends, so a call is the other end's function called at once, as in a solo game
#define GOMG_DOGGO_RCO_BODY() public: typedef UFGRemoteCallObject Super; static UClass* StaticClass(); \
	void Server_ListDoggos_Implementation(); void Server_BringDoggo_Implementation(const FString& Id, int32 RequestId); \
	void Client_Doggos_Implementation(const TArray<FGOMGDoggo>& Part, bool bFirst, bool bLast); \
	void Client_Brought_Implementation(int32 RequestId, EGOMGBring Result, FVector Where);

struct FVersion
{
	int64 Major = 0, Minor = 0, Patch = 0;
	FVersion() {}
	FVersion(int64 A, int64 B, int64 C) : Major(A), Minor(B), Patch(C) {}
	int Compare(const FVersion& O) const { return Major != O.Major ? (Major > O.Major ? 1 : -1) : Minor != O.Minor ? (Minor > O.Minor ? 1 : -1) : Patch != O.Patch ? (Patch > O.Patch ? 1 : -1) : 0; }
};
class USMLRemoteCallObject : public UFGRemoteCallObject
{
public:
	std::map<std::wstring, FVersion> Mods;
	bool IsClientModInstalled(const FString& Id) const { return Mods.count(Id.S) != 0; }
	FVersion GetClientModVersion(const FString& Id) const { auto F = Mods.find(Id.S); return F == Mods.end() ? FVersion() : F->second; }
};
inline bool GAllowGuests = true;
struct FGamesOMGTeleportModule { static bool AllowGuests() { return GAllowGuests; } };

// what GOMGClient.h names and nobody here uses
class UGOMGTeleportRCO;
enum class EGOMGResult : uint8;

// ── the world ──
struct FSolid { FVector Min, Max; AActor* Owner = nullptr; bool bBody = true, bSight = true; double TopNormalZ = 1; };
struct FConstPlayerControllerIterator
{
	const TArray<TWeakObjectPtr<APlayerController>>* L; int32 i = 0;
	explicit operator bool() const { return i < L->Num(); }
	FConstPlayerControllerIterator& operator++() { ++i; return *this; }
	const TWeakObjectPtr<APlayerController>* operator->() const { return &(*L)[i]; }
};
class UWorld : public UObject
{
public:
	std::vector<FSolid> Solids;
	std::vector<ACharacter*> Bodies;
	AFGCreatureSubsystem Creatures;
	TArray<TWeakObjectPtr<APlayerController>> Players;
	ENetMode Net = NM_Standalone;
	int32 Traces = 0;
	ENetMode GetNetMode() const { return Net; }
	FConstPlayerControllerIterator GetPlayerControllerIterator() const { return FConstPlayerControllerIterator{ &Players }; }

	std::vector<FSolid> Everything(ECollisionChannel Ch, const FCollisionQueryParams& P) const
	{
		std::vector<FSolid> O;
		for (const FSolid& S : Solids) if ((Ch == ECC_Visibility ? S.bSight : S.bBody) && !P.Skips(S.Owner)) O.push_back(S);
		if (Ch == ECC_Pawn) for (ACharacter* B : Bodies) if (!B->bGone && B->Cap.bRight && !P.Skips(B))
			O.push_back(FSolid{ B->Loc - FVector(B->Cap.R, B->Cap.R, B->Cap.H), B->Loc + FVector(B->Cap.R, B->Cap.R, B->Cap.H), B });
		return O;
	}

	bool LineTraceSingleByChannel(FHitResult& Hit, const FVector& A, const FVector& B, ECollisionChannel Ch, const FCollisionQueryParams& P,
		const FCollisionResponseParams& Resp = FCollisionResponseParams())
	{
		++Traces;
		Hit = FHitResult();
		if (!Resp.C.bRight) return false;   // a body whose collision is off finds nothing
		double Best = 2;
		const double D[3] = { B.X - A.X, B.Y - A.Y, B.Z - A.Z }, F[3] = { A.X, A.Y, A.Z };
		for (const FSolid& S : Everything(Ch, P))
		{
			const double Lo[3] = { S.Min.X, S.Min.Y, S.Min.Z }, Hi[3] = { S.Max.X, S.Max.Y, S.Max.Z };
			double T0 = 0, T1 = 1; int32 Axis = -1; bool bMiss = false;
			for (int32 k = 0; k < 3 && !bMiss; ++k)
			{
				if (std::fabs(D[k]) < 1e-9) { if (F[k] <= Lo[k] || F[k] >= Hi[k]) bMiss = true; continue; }
				double U = (Lo[k] - F[k]) / D[k], V = (Hi[k] - F[k]) / D[k];
				if (U > V) std::swap(U, V);
				if (U > T0) { T0 = U; Axis = k; }
				T1 = std::min(T1, V);
				if (T0 > T1) bMiss = true;
			}
			if (bMiss || T0 >= Best) continue;
			Best = T0;
			Hit.Actor = S.Owner;
			Hit.bStartPenetrating = Axis < 0;
			Hit.ImpactPoint = A + (B - A) * T0;
			const double N = Axis < 0 ? 1 : D[Axis] > 0 ? -1 : 1;
			Hit.ImpactNormal = Axis < 0 ? FVector(0, 0, 1) : FVector(Axis == 0 ? N : 0, Axis == 1 ? N : 0, Axis == 2 ? N * S.TopNormalZ : 0);
		}
		return Best <= 1;
	}

	bool OverlapBlockingTestByChannel(const FVector& At, const FQuat&, ECollisionChannel Ch, const FCollisionShape& Shape, const FCollisionQueryParams& P,
		const FCollisionResponseParams& Resp = FCollisionResponseParams()) const
	{
		if (!Resp.C.bRight) return false;
		for (const FSolid& S : Everything(Ch, P))
		{
			const double Dx = std::max({ S.Min.X - At.X, 0.0, At.X - S.Max.X }), Dy = std::max({ S.Min.Y - At.Y, 0.0, At.Y - S.Max.Y });
			if (std::hypot(Dx, Dy) < Shape.R && At.Z + Shape.H > S.Min.Z && At.Z - Shape.H < S.Max.Z) return true;
		}
		return false;
	}

	double FloorUnder(const ACharacter* B)
	{
		FHitResult Hit; FCollisionQueryParams P(0, false, B);
		const double Feet = B->Loc.Z - B->Cap.H;
		return LineTraceSingleByChannel(Hit, FVector(B->Loc.X, B->Loc.Y, Feet + 5), FVector(B->Loc.X, B->Loc.Y, Feet - 100000), ECC_Pawn, P) ? Hit.ImpactPoint.Z : -1e9;
	}

	/** Time goes by: the game wakes a doggo with a player within 120 m, and what's in the air falls. A landing costs what the LAST
	 *  WRITTEN fall speed costs, an old one when the fall was too short to write a new one: 15 health, dead from 2,270 cm/s */
	void Step(double Seconds)
	{
		for (double T = 0; T < Seconds - 1e-9; T += 1.0 / 30)
		{
			GNow += 1.0 / 30;
			for (AFGCreature* C : Creatures.mAllCreatures)
			{
				if (C->bGone || !C->bAlive) continue;
				if (C->bAsleep)
				{
					for (int32 i = 0; i < Players.Num(); ++i)
						if (const APawn* P = Players[i].Get() ? Players[i].Get()->GetPawn() : nullptr)
							if (FVector::Dist(P->Loc, C->Loc) < 12000) { C->bAsleep = false; C->Cap.bRight = true; C->Move.SetMovementMode(MOVE_Walking); }
					if (C->bAsleep) continue;
				}
				UCharacterMovementComponent& M = C->Move;
				if (M.MovementMode == MOVE_Walking)
				{
					C->Loc = C->Loc + FVector(M.Velocity.X, M.Velocity.Y, 0) * (1.0 / 30);
					const double F = FloorUnder(C), Gap = C->Loc.Z - C->Cap.H - F;
					if (Gap > 45) M.MovementMode = MOVE_Falling; else C->Loc.Z = F + C->Cap.H + 2.15;   // it steps down, no fall
				}
				else if (M.MovementMode == MOVE_Falling)
				{
					const double F = FloorUnder(C);
					M.Velocity.Z -= 980.0 / 30;
					C->Loc = C->Loc + M.Velocity * (1.0 / 30);
					if (C->Loc.Z - C->Cap.H <= F + 2.4)
					{
						if (F < -1e8) { C->bAlive = false; continue; }
						if (std::fabs(C->FallVelocity) >= 2270) C->bAlive = false;
						C->Loc.Z = F + C->Cap.H + 2.15;
						M.SetMovementMode(MOVE_Walking);
					}
					else C->FallVelocity = M.Velocity.Z;
				}
			}
		}
	}
};
inline AFGCreatureSubsystem* AFGCreatureSubsystem::Get(UWorld* World) { return World ? &World->Creatures : nullptr; }

inline bool ACharacter::TeleportTo(const FVector& To, const FRotator& R, bool, bool bNoCheck)
{
	if (bRefuses) return false;
	// the engine's own look, with this body at its full size (it would push it a little aside first; here it just says no)
	const FCollisionQueryParams P(0, false, this);
	if (!bNoCheck && W->OverlapBlockingTestByChannel(To, FQuat::Identity, ECC_Pawn, FCollisionShape::MakeCapsule(Cap.R - .15f, Cap.H - .15f), P)) return false;
	Loc = To; Rot = R; ++Teleports;
	// a teleport leaves the old floor, and what isn't flying may come out of it falling
	if (Move.MovementMode == MOVE_Walking) Move.MovementMode = MOVE_Falling;
	return true;
}

struct FWorldContext { enum { None }; UWorld* W = nullptr; int32 WorldType = 0; UWorld* World() const { return W; } };
struct EWorldType { enum Type { None, Game, Editor, PIE }; };
struct UEngine { TArray<FWorldContext> Contexts; const TArray<FWorldContext>& GetWorldContexts() const { return Contexts; } };
inline UEngine* GEngine = nullptr;
