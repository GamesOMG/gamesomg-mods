// The Doggos heading and "Bring here", run on the mod's own source over a made-up world (world_shim.h): GOMGDoggos.cpp,
// GOMGDoggosClient.cpp, GOMGDoggoRCO.cpp and GOMGDoggoText.h whole, and from SGOMGPanel.cpp the functions that build the rows and
// answer a click and Enter, cut out by run.mjs into panel_part.inl as they stand. run.mjs builds and runs it.
#include "world_shim.h"
#include "GOMGClient.h"
#include "GOMGDoggoText.h"
#include "GOMGDoggos.h"
#include "GOMGPlaces.h"
#include "GOMGRowText.h"
#include "GOMGStore.h"
#include "shared.h"

#include <fcntl.h>
#include <io.h>
#include <random>

namespace { constexpr int32 NearestMax = 10, LayerFirst = 15, LayerMore = 25, FindMax = 60; }   // SGOMGPanel.cpp's
template <typename... TArgs> FText Fmt(const TCHAR* S, TArgs&&... Args) { return FText::Format(FText::FromString(S), Forward<TArgs>(Args)...); }
inline FText Tx(const TCHAR* S) { return FText::FromString(S); }
inline FText Tx(const FString& S) { return FText::FromString(S); }
using GOMGRows::Join;

#define GOMG_PART_ROW
#include "panel_part.inl"   // struct FGOMGRow
#undef GOMG_PART_ROW

struct FTextBox { FText T; FText GetText() const { return T; } void SetText(const FText& X) { T = X; } };
struct FRowList { int32 Scrolls = 0; void RequestScrollIntoView(const TSharedPtr<FGOMGRow>&) { ++Scrolls; } };

/** The panel without its widgets: the members its row functions use, by the same names */
class SGOMGRoot
{
public:
	enum class ETab : uint8 { Mine, Map };
	enum class EView : uint8 { Places, Settings, Rename };
	enum class ESel : uint8 { None, Spot, Place };
	TArray<TSharedPtr<FGOMGRow>> Rows;
	ETab Tab = ETab::Mine;
	EView View = EView::Places;
	ESel Sel = ESel::None;
	int32 SelIndex = INDEX_NONE;
	bool bSelRecent = false;
	FString FocusKey, Filter, NoteKey, NoteText, LastClickKey;
	double LastClickAt = 0;
	TMap<FString, int32> Cap;
	TArray<FString> SearchCache;
	TSharedPtr<FTextBox> Search = MakeShared<FTextBox>();
	TSharedPtr<FRowList> List = MakeShared<FRowList>();
	int32 Prompts = 0;

	bool IsOpen(const FString& Key, bool bDefault) const;
	void Flip(const FString& Key);
	FGOMGSpot* SpotOf(const FGOMGRow& R) const;
	TSharedPtr<FGOMGRow> Focused() const;
	void BuildMine(const FVector& Me, bool bMe);
	void BuildMap(const FVector& Me, bool bMe);
	void Go(const TSharedPtr<FGOMGRow>& Row);
	void BringDoggo(const TSharedPtr<FGOMGRow>& Row);
	void Activate(const TSharedPtr<FGOMGRow>& Row);
	void Select(const TSharedPtr<FGOMGRow>& Row);
	void Toggle(const TSharedPtr<FGOMGRow>& Row);
	void MoveFocus(int32 Delta);
	void PrefillLine(const FString& TpLine);
	void Enter();

	void RebuildSelected() {}
	void RebuildPrompts() { ++Prompts; }
	void ShowStatus(const FText&, bool) {}
	void DoRename() {}
	void SaveNote(const FString&) {}
	void Rebuild()
	{
		FVector Me; float Yaw;
		const bool bMe = GOMGClient::PlayerFeet(Me, Yaw);
		if (Tab == ETab::Map)
		{
			SearchCache.SetNum(GOMGPlaces::Num());
			for (int32 i = 0; i < GOMGPlaces::Num(); ++i) SearchCache[i] = GOMGPlaces::PlaceSearchText(i).ToString();
		}
		Rows.Reset();
		if (Tab == ETab::Mine) BuildMine(Me, bMe); else BuildMap(Me, bMe);
		if (!Focused().IsValid()) FocusKey.Reset();
	}

	// what DoggoRow hangs on the row and on the button (run.mjs holds these two against the panel's source)
	void ClickRow(const TSharedPtr<FGOMGRow>& Row) { FocusKey = Row->Key; Activate(Row); }
	void PressButton(const TSharedPtr<FGOMGRow>& Row) { if (GOMGDoggos::IsBringing() || GOMGClient::IsBusy()) return; FocusKey = Row->Key; BringDoggo(Row); }
	void RightClick(const TSharedPtr<FGOMGRow>& Row) { FocusKey = Row->Key; Select(Row); }
};

#define GOMG_PART_CODE
#include "panel_part.inl"
#undef GOMG_PART_CODE

// ── the rest of the mod and the game, as far as the doggos' code asks ──
namespace
{
	struct FSaid { std::wstring Text; bool bBad; double At; };
	std::vector<FSaid> Said;
	int32 Trips = 0;                       // you were sent somewhere
	bool bTeleporting = false, bNetDown = false;
	AFGPlayerController* Me = nullptr;     // the player whose game this is
	SGOMGRoot* Root = nullptr;
	struct FTold { AFGPlayerController* To; EGOMGBring Result; FVector Where; };
	std::vector<FTold> Told;               // answers on the wire, to anyone
	std::vector<int32> Parts;              // how many doggos each message of a list held

	FString Said1() { return Said.empty() ? FString() : FString(Said.back().Text); }
}

namespace GOMGClient
{
	FGOMGWorld& World() { return GOMGStore::World(TEXT("Test World")); }
	FKey PanelKey() { return GOMGStore::Settings().PanelKey; }
	void GoToPlace(int32) { ++Trips; }
	void GoToSpot(const FGOMGSpot&) { ++Trips; }
	bool IsBusy() { return bTeleporting; }
	bool SubmitLine(const FString&) { ++Trips; return true; }
	bool IsLine(const FString& T) { return T.StartsWith(TEXT("/tp ")); }
	void ToggleManualFound(int32) {}
	bool IsFound(int32 i) { return World().Found.Contains(GOMGPlaces::IdOf(i)); }
	bool IsGameFound(int32) { return false; }
	bool IsCapturing() { return false; }
	bool Persist() { return true; }
	bool PlayerFeet(FVector& Out, float& Yaw)
	{
		const AFGCharacterPlayer* B = LocalBody();
		if (!B) return false;
		Out = B->Loc - FVector(0, 0, B->Cap.H); Yaw = (float)B->Rot.Yaw;
		return true;
	}
	void Toast(const FText& T, bool bBad, float, bool) { Said.push_back({ T.ToString().S, bBad, GNow }); }
	AFGPlayerController* LocalPlayer() { return Me; }
	AFGCharacterPlayer* LocalBody() { return Me ? Cast<AFGCharacterPlayer>(Me->Pawn) : nullptr; }
	void RebuildPanel() { if (Root) Root->Rebuild(); }
}

UClass* UGOMGDoggoRCO::StaticClass() { static URcoClass C; if (!C.Make) C.Make = []() -> UFGRemoteCallObject* { return new UGOMGDoggoRCO(); }; return &C; }
void UGOMGDoggoRCO::Server_ListDoggos() { if (!bNetDown) Server_ListDoggos_Implementation(); }
void UGOMGDoggoRCO::Server_BringDoggo(const FString& Id, int32 RequestId) { if (!bNetDown) Server_BringDoggo_Implementation(Id, RequestId); }
void UGOMGDoggoRCO::Client_Doggos(const TArray<FGOMGDoggo>& Part, bool bFirst, bool bLast)
{
	Parts.push_back(Part.Num());
	if (Owner == Me) Client_Doggos_Implementation(Part, bFirst, bLast);
}
void UGOMGDoggoRCO::Client_Brought(int32 RequestId, EGOMGBring Result, FVector Where)
{
	Told.push_back({ Owner, Result, Where });
	if (Owner == Me) Client_Brought_Implementation(RequestId, Result, Where);
}

namespace
{
	UClass* ClassNamed(const TCHAR* Name, UClass* Super = nullptr, const TCHAR* Leftover = nullptr)
	{
		static std::map<std::wstring, UClass*> All;
		UClass*& C = All[Name];
		if (C) return C;
		C = new UClass();
		C->Path = Name; C->Super = Super;
		AFGCreature* D = new AFGCreature();
		D->Class = C;
		if (Leftover) D->Called = FText::FromString(Leftover);
		C->Default = D;
		return C;
	}
	UClass* Doggos() { return ClassNamed(TEXT("Char_SpaceRabbit_C"), ClassNamed(TEXT("BP_Creature_C")), TEXT("DoggoWithLongName")); }
	FVector Home() { return GOMGPlaces::LocationOf(GOMGPlaces::FindById(TEXT("f2acb4d4"))); }

	/** A world with flat ground at a real spot of the map, and you on it */
	struct FScene
	{
		UWorld* W = new UWorld();
		FVector At;                     // your feet
		AFGPlayerController* PC = nullptr;
		AFGCharacterPlayer* You = nullptr;
		SGOMGRoot Panel;
		int32 Made = 0;

		explicit FScene(bool bGround = true, const FVector& InAt = Home()) : At(InAt)
		{
			GOMGDoggos::Shutdown(); GOMGDoggos::Forget();
			Said.clear(); Told.clear(); Parts.clear();
			Trips = 0; bTeleporting = bNetDown = false; GAllowGuests = true;
			GOMGStore::ResetForTest();
			GEngine = new UEngine(); GEngine->Contexts.Add(FWorldContext()); GEngine->Contexts[0].W = W; GEngine->Contexts[0].WorldType = EWorldType::Game;
			if (bGround) Box(At + FVector(-900000, -900000, -100), At + FVector(900000, 900000, 0));
			PC = Join(At, true);
			You = Cast<AFGCharacterPlayer>(PC->Pawn);
			Me = PC; Root = &Panel;
			GNow += 10;
			GOMGDoggos::Tick();        // everybody gets the network object
		}
		~FScene() { Root = nullptr; Me = nullptr; GEngine = nullptr; }

		FSolid& Box(const FVector& Min, const FVector& Max, AActor* Owner = nullptr) { W->Solids.push_back(FSolid{ Min, Max, Owner }); return W->Solids.back(); }

		/** Min and Max from your feet */
		FSolid& Near(double X0, double Y0, double Z0, double X1, double Y1, double Z1, AActor* Owner = nullptr) { return Box(At + FVector(X0, Y0, Z0), At + FVector(X1, Y1, Z1), Owner); }

		/** A room around you: four walls R away */
		void Walls(double R, double Top)
		{
			Near(-R - 20, -R - 20, 0, -R, R + 20, Top); Near(R, -R - 20, 0, R + 20, R + 20, Top);
			Near(-R, -R - 20, 0, R, -R, Top); Near(-R, R, 0, R, R + 20, Top);
		}

		AFGPlayerController* Join(const FVector& Feet, bool bLocal, const FVersion* Mod = nullptr, bool bLoader = true)
		{
			AFGPlayerController* P = new AFGPlayerController();
			AFGCharacterPlayer* B = new AFGCharacterPlayer();
			P->W = B->W = W; P->Pawn = B; B->Controller = P; P->bLocal = bLocal;
			B->Loc = Feet + FVector(0, 0, B->Cap.H);
			if (bLoader) { USMLRemoteCallObject* L = new USMLRemoteCallObject(); L->Owner = P; if (Mod) L->Mods[L"GamesOMGTeleport"] = *Mod; P->Rcos.push_back(L); }
			W->Players.Add(TWeakObjectPtr<APlayerController>(P));
			W->Bodies.push_back(B);
			return P;
		}

		AFGCreature* Creature(const FVector& Feet, UClass* C, bool bTamed, const TCHAR* Name = nullptr)
		{
			AFGCreature* D = new AFGCreature();
			D->W = W; D->Class = C; D->bTamed = bTamed; D->Cap.R = 45; D->Cap.H = 68;
			D->Name = FString::Printf(TEXT("Char_SpaceRabbit_C_%d"), 2147480000 + Made++);
			D->Called = Name ? FText::FromString(Name) : C->GetDefaultObject()->DisplayName();
			D->Loc = Feet + FVector(0, 0, D->Cap.H + 2.15);
			D->Controller = new AAIController(); D->Controller->Pawn = D;
			W->Creatures.mAllCreatures.Add(D);
			W->Bodies.push_back(D);
			return D;
		}
		AFGCreature* Doggo(double X, double Y, const TCHAR* Name = nullptr, bool bTamed = true) { return Creature(At + FVector(X, Y, 0), Doggos(), bTamed, Name); }

		void Open() { GNow += 1; Panel.Rebuild(); GOMGDoggos::Ask(); Panel.Rebuild(); }
		TArray<TSharedPtr<FGOMGRow>> Dogs() const { TArray<TSharedPtr<FGOMGRow>> O; for (const auto& R : Panel.Rows) if (R->Kind == FGOMGRow::EKind::Doggo) O.Add(R); return O; }
		TSharedPtr<FGOMGRow> RowOf(const AFGCreature* D) const { for (const auto& R : Panel.Rows) if (R->Kind == FGOMGRow::EKind::Doggo && R->Doggo == D->Name) return R; return nullptr; }
		bool Heading() const { for (const auto& R : Panel.Rows) if (R->Kind == FGOMGRow::EKind::Head && R->Text.ToString().S == GOMGDoggoText::Heading().S) return true; return false; }
		void Pass(double Seconds) { for (double T = 0; T < Seconds - 1e-9; T += .1) { W->Step(.1); GOMGDoggos::Tick(); GOMGDoggos::ClientTick(); } }
		/** Press the button on its row and let the answer come */
		void Press(const AFGCreature* D, double Wait = 1.2)
		{
			GNow += 1;
			const auto R = RowOf(D);
			if (!Ok(R.IsValid(), L"a doggo without a row", D->Name)) return;
			Panel.PressButton(R);
			Pass(Wait);
		}
	};

	FVector FeetOf(const ACharacter* C) { return C->Loc - FVector(0, 0, C->Cap.H); }
	bool Answered(EGOMGBring R) { return !Told.empty() && Told.back().Result == R; }

	/** Where a brought doggo may stand, looked at apart from the code that chose it, and finer: 48 ways round for an edge, where a
	 *  drop counts from 45 cm wide (it's 90 cm wide itself) */
	void GoodSpot(const FScene& S, const AFGCreature* D, const FVector& Put, const FString& Where)
	{
		const double Flat = FVector::Dist2D(Put, S.At);
		Ok(Flat >= 149 && Flat <= 401, L"not 1.5 to 4 m from you", Where + FString::Printf(TEXT(" %.0f cm"), Flat));
		Ok(std::fabs(Put.Z - S.At.Z) <= 102.5, L"not within 1 m of your height", Where);
		FCollisionQueryParams P(0, false, S.You); P.AddIgnoredActor(D);
		for (const AActor* A : S.You->Hung) P.AddIgnoredActor(A);
		const FVector Mid = D->Loc;
		Ok(!S.W->OverlapBlockingTestByChannel(Mid, FQuat::Identity, ECC_Pawn, FCollisionShape::MakeCapsule(D->Cap.R - 1, D->Cap.H - 1), P), L"put into something solid", Where);
		FHitResult Hit;
		Ok(!S.W->LineTraceSingleByChannel(Hit, S.You->GetPawnViewLocation(), Mid + FVector(0, 0, 34), ECC_Visibility, P), L"put out of your sight", Where);
		Ok(!S.W->LineTraceSingleByChannel(Hit, S.You->Loc, Mid, ECC_Pawn, P), L"put behind something solid", Where);
		Ok(S.W->LineTraceSingleByChannel(Hit, Mid, Put - FVector(0, 0, 10), ECC_Pawn, P), L"put on no floor", Where);
		for (const double R : { 60.0, 110.0 })
		{
			int32 Run = 0, Most = 0;
			for (int32 k = 0; k < 96; ++k)   // twice round, so a run over the start counts whole
			{
				const FVector Side = Mid + FVector(std::cos(PI * k / 24) * R, std::sin(PI * k / 24) * R, 0);
				const bool bDrop = !S.W->LineTraceSingleByChannel(Hit, Mid, Side, ECC_Pawn, P) && !S.W->LineTraceSingleByChannel(Hit, Side, FVector(Side.X, Side.Y, Put.Z - 103), ECC_Pawn, P);
				Run = bDrop ? Run + 1 : 0;
				Most = std::max(Most, Run);
			}
			Ok((Most - 1) * 2 * PI * R / 48 < 45, L"put one step from an edge", Where + FString::Printf(TEXT(" (%d of 48 ways at %.0f cm)"), Most, R));
		}
	}

	/** Refused: the line, and not one thing about the doggo is different */
	struct FStill
	{
		const AFGCreature* D; FVector Loc; FVector V; EMovementMode M; int32 T;
		FStill(const AFGCreature* In) : D(In), Loc(In->Loc), V(In->Move.Velocity), M(In->Move.MovementMode), T(In->Teleports) {}
		void Is(const wchar_t* What) const { Ok(D->Teleports == T && D->Loc.Equals(Loc) && D->Move.MovementMode == M && D->Move.Velocity.Equals(V), L"refused, and the doggo moved all the same", What); }
	};
	void Refused(const FStill& Still, EGOMGBring Why, const wchar_t* Line, const wchar_t* What)
	{
		Ok(Said1().S == Line, L"a refusal with the wrong words", FString(What) + TEXT(": [") + Said1() + TEXT("] wanted [") + Line + TEXT("]"));
		Ok(!Said.empty() && Said.back().bBad, L"a refusal that isn't shown as one", What);
		Ok(Why == EGOMGBring::WindowOpen || Why == EGOMGBring::Busy || Answered(Why), L"refused for another reason", What);
		Ok(!GOMGDoggos::IsBringing(), L"after a refusal the button stays off", What);
		Still.Is(What);
	}

	// ── 1. the list ──
	void Lists()
	{
		FScene S;
		UClass* Hog = ClassNamed(TEXT("Char_Hog_C"), ClassNamed(TEXT("BP_Creature_C")), TEXT("Hog"));
		UClass* Modded = ClassNamed(TEXT("Char_PartyRabbit_C"), Doggos(), TEXT("DoggoWithLongName"));
		AFGCreature* Wild = S.Doggo(300, 0, nullptr, false);
		AFGCreature* NamedWild = S.Doggo(350, 200, TEXT("Stranger"), false);
		AFGCreature* Far = S.Doggo(200000, 0, TEXT("Rex"));
		AFGCreature* Plain = S.Doggo(5000, 0);
		AFGCreature* Rex2 = S.Doggo(90000, 0, TEXT("Rex"));
		AFGCreature* Dead = S.Doggo(400, 500, TEXT("Ghost")); Dead->bAlive = false;
		AFGCreature* Gone = S.Doggo(450, 900, TEXT("Nobody")); Gone->bGone = true;
		AFGCreature* Pig = S.Creature(S.At + FVector(1600, 0, 0), Hog, true, TEXT("Bacon"));
		AFGCreature* Party = S.Creature(S.At + FVector(120000, 0, 0), Modded, true);
		Far->Sleep();
		S.Open();
		const auto D = S.Dogs();
		for (const AFGCreature* No : { Wild, NamedWild }) Ok(!S.RowOf(No).IsValid(), L"a wild doggo is in the list", No->Name);
		for (const AFGCreature* No : { Dead, Gone }) Ok(!S.RowOf(No).IsValid(), L"a dead doggo is in the list", No->Name);
		Ok(!S.RowOf(Pig).IsValid(), L"another animal is in the list");
		if (Ok(D.Num() == 4, L"not every tamed doggo is in the list", FString(std::to_wstring(D.Num()))))
		{
			// nearest first, and the two Rexes are two
			const AFGCreature* Want[] = { Plain, Rex2, Party, Far };
			for (int32 i = 0; i < 4; ++i) Ok(D[i]->Doggo == Want[i]->Name, L"the list isn't nearest first", FString(std::to_wstring(i)));
			GOMGStore::Settings().bByName = true;
			S.Panel.Rebuild();
			Ok(S.Dogs()[0]->Doggo == Plain->Name && S.Dogs()[3]->Doggo == Far->Name, L"A-Z moves the doggos");
			GOMGStore::Settings().bByName = false;
		}
		Ok(S.Heading(), L"no heading over the doggos");
		const auto NameOf = [](const AFGCreature* C) { const FGOMGDoggo* X = GOMGDoggos::Find(C->Name); return X ? GOMGDoggoText::NameOf(*X) : FString(); };
		Ok(NameOf(Plain).S == L"Lizard Doggo", L"a doggo without a name shows the game's leftover word", NameOf(Plain));
		Ok(NameOf(Party).S == L"Lizard Doggo", L"a doggo without a name shows the game's leftover word", NameOf(Party));
		Ok(NameOf(Far).S == L"Rex" && NameOf(Rex2).S == L"Rex", L"a doggo's name isn't the one it was given", NameOf(Far));
		Plain->Called = FText::FromString(TEXT("   ")); Plain->Loc.X += 600; S.Open();
		Ok(NameOf(Plain).S == L"Lizard Doggo", L"a blank name shows blank", NameOf(Plain));
		Plain->Called = FText::FromString(TEXT("  Sir \n Barks\ta  lot ")); S.Open();
		Ok(NameOf(Plain).S == L"Sir Barks a lot", L"a name with line breaks in it", NameOf(Plain));

		// of two by the same name, the one whose button you press comes
		const FVector FarWas = Far->Loc;
		S.Press(Rex2);
		Ok(Rex2->Teleports == 1 && Far->Teleports == 0 && Far->Loc.Equals(FarWas), L"of two by one name, the wrong one came");

		// a search: by name, and no heading when nothing fits
		S.Panel.Filter = TEXT("rex"); S.Panel.Rebuild();
		Ok(S.Dogs().Num() == 2, L"a search for a name finds other doggos");
		// 1.2.0's way of searching: every word, in any order, in the name, the animal's word and the region
		const FString Where = GOMGRows::Lower(GOMGDoggoText::RegionAt(Far->Loc));
		Ok(!Where.IsEmpty(), L"the far Rex stands in no region: the next two lines ask nothing");
		for (const FString& What : { Where + TEXT(" rex"), TEXT("rex ") + Where, TEXT("doggo rex ") + Where })
		{
			S.Panel.Filter = What; S.Panel.Rebuild();
			bool bFar = false;
			for (const auto& R : S.Dogs()) bFar |= R->Doggo == Far->Name;
			Ok(bFar, L"a doggo isn't found by its name and region together", What);
		}
		S.Panel.Filter = TEXT("lizard doggo"); S.Panel.Rebuild();
		Ok(S.Dogs().Num() == 4, L"the animal's own word doesn't find the ones with a name");
		S.Panel.Filter = TEXT("rex nothing"); S.Panel.Rebuild();
		Ok(S.Dogs().Num() == 0, L"a word that isn't there still finds a doggo");
		// a name in another alphabet, with its capital: 1.2.0's search takes it typed small
		{
			FScene R;
			AFGCreature* Rus = R.Doggo(3000, 0, L"\u0428\u0430\u0440\u0438\u043A");
			R.Open();
			R.Panel.Filter = GOMGRows::Lower(FString(L"\u0428\u0410\u0420\u0418\u041A")); R.Panel.Rebuild();
			Ok(R.Dogs().Num() == 1 && R.Dogs()[0]->Doggo == Rus->Name, L"capitals count in a doggo's Russian name");
		}
		S.Open();
		S.Panel.Filter = TEXT("nothing like it"); S.Panel.Rebuild();
		Ok(S.Dogs().Num() == 0 && !S.Heading(), L"a heading over no doggos");
		S.Panel.Filter = TEXT("");

		// not on the other tab: no layer, no Nearest, no Found drawer
		for (int32 C = 0; C < GOMGPlaces::NumCats(); ++C) GOMGStore::Settings().On.Add(GOMGPlaces::Cat(C).Key);
		for (const TCHAR* K : { TEXT("g:0"), TEXT("g:1"), TEXT("found"), TEXT("l:pod") }) GOMGStore::Settings().Flipped.Add(K);
		GOMGClient::World().Found.Add(TEXT("f2acb4d4"));
		S.Panel.Tab = SGOMGRoot::ETab::Map; S.Panel.Rebuild();
		Ok(S.Panel.Rows.Num() > 20 && S.Dogs().Num() == 0, L"a doggo among the map places, in Nearest or in Found");

		{ FScene E; E.Doggo(300, 0, nullptr, false); E.Open(); Ok(!E.Heading() && E.Dogs().Num() == 0, L"a heading over no doggos"); }
		{
			// many: every one arrives, and no message is bigger than 50 of them
			FScene M;
			for (int32 i = 0; i < 173; ++i) M.Doggo(1000 + i * 300, 4000);
			M.Open();
			Ok(M.Dogs().Num() == 173, L"of many doggos some got lost on the way", FString(std::to_wstring(M.Dogs().Num())));
			for (int32 N : Parts) Ok(N <= 50, L"a list message too big for the network", FString(std::to_wstring(N)));
		}
	}

	// ── 2. the row, in every language ──
	void Rows(bool bPrint)
	{
		struct FTrip { double Flat, Up; };
		const FTrip Trips2[] = { { 800, 0 }, { 800, 24000 }, { 88800, 0 }, { 123000, 0 }, { 1080000, 0 } };
		const TCHAR* Names[] = { TEXT(""), TEXT("Rex"), TEXT("DoggoWithLongNam"), TEXT("Sir Barksalot the Third of Northern Forest, keeper of berries"),
			TEXT("WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"), TEXT("トカゲイヌ丸"), TEXT("Пёсоящер Иваныч") };
		std::set<int32> Regions;
		std::vector<int32> Spots;   // one place for each region
		for (int32 i = 0; i < GOMGPlaces::Num(); ++i) if (GOMGPlaces::Get(i).Region >= 0 && Regions.insert(GOMGPlaces::Get(i).Region).second) Spots.push_back(i);
		int32 Laid = 0, LongName = 0, LongUnder = 0, Own = 0;
		const std::set<std::wstring> Few = { L"en-US", L"de", L"fr", L"ru", L"ar", L"ja", L"et", L"th" };   // a planted defect shows in a handful of languages as well as in all
		for (const auto& L : Game().Names)
		{
			if (!bPrint && !Few.count(L.first)) continue;
			Game().Lang = L.first;
			const FString Lang(L.first), Head = GOMGDoggoText::Heading(), Kind = GOMGDoggoText::Kind();
			const std::wstring* Word = Game().Find(L"World_Data::Creatures/LizardDoggo");
			Ok(Word && !Head.IsEmpty() && !Kind.IsEmpty(), L"no word for a doggo", Lang);
			if (Word && *Word != L"Lizard Doggo") { ++Own; Ok(Head.S == *Word && Kind.S == *Word, L"the heading isn't in the game's language", Lang + TEXT(" ") + Head); }
			else Ok(Head.S == L"Doggos" && Kind.S == L"Lizard Doggo", L"the heading in a language the game leaves in English", Lang + TEXT(" ") + Head);
			Ok(Big(Head) <= GOMGRows::InnerW, L"a heading wider than the panel", Lang);
			for (const int32 Spot : Spots)
				for (const TCHAR* N : Names)
					for (const FTrip& T : Trips2)
					{
						FGOMGDoggo D; D.Name = N; D.At = GOMGPlaces::LocationOf(Spot);
						const FVector From = D.At + FVector(T.Flat, 0, -T.Up);
						const GOMGRows::FLook K = GOMGDoggoText::Look(D, From, true, Big, Small);
						const FString Region = GOMGDoggoText::RegionAt(D.At), Name = GOMGDoggoText::NameOf(D);
						const FString At = Lang + TEXT(" [") + Name + TEXT("] [") + K.Side + TEXT("] [") + K.Under + TEXT("]");
						++Laid;
						Ok(!Region.IsEmpty() && K.Under.S.rfind(Region.S, 0) == 0, L"a doggo's row without its region", At);
						Ok(K.Side.S.rfind(GOMGRows::Distance(T.Flat).S, 0) == 0, L"a doggo's row without its distance", At);
						Ok(T.Up == 0 || (K.Side + K.Under).Contains(TEXT("240 m above you")), L"how far up a doggo is went", At);
						// the button's column is kept clear: name, gaps, distance and the column fit in the row side by side
						const float Text = GOMGRows::InnerW - GOMGRows::ScrollW - GOMGDoggoText::LeadW - GOMGDoggoText::BringW - GOMGDoggoText::BringGap;
						Ok(K.NameW >= 60 && K.NameW + Small(K.Side) + GOMGRows::SideGapL + GOMGRows::SideGapR <= Text + .5f, L"a doggo's row runs into its button", At);
						Ok(K.UnderW <= Text - GOMGRows::UnderR + .5f, L"a doggo's region runs into its button", At);
						LongName = std::max(LongName, LinesIn(Name, K.NameW, true));
						const int32 U = LinesIn(K.Under, K.UnderW, false);
						LongUnder = std::max(LongUnder, U);
						Ok(U <= 3, L"a doggo's region takes more than three lines", At);
					}
		}
		Game().Lang = L"en-US";
		Ok(Own >= (bPrint ? 30 : 5), L"hardly a language has its own word: the test's words weren't read", FString(std::to_wstring(Own)));
		Ok(Big(GOMGDoggoText::Bring()) * 12.5f / 15 * GOMGRows::Slack <= GOMGDoggoText::BringW - 12, L"the button's words don't fit the button");
		if (bPrint) std::fwprintf(stdout, L"  %zu languages (%d with their own word for a doggo), %d rows laid out; longest name %d lines, longest region %d\n", Game().Names.size(), Own, Laid, LongName, LongUnder);
	}

	// ── 3. a click, a double click, a right click, Enter, the button ──
	void Clicks()
	{
		for (const bool bClickGoes : { true, false })
		{
			FScene S;
			AFGCreature* D = S.Doggo(50000, 0, TEXT("Rex"));
			// a saved place and a trip in the list, so a row taken for one of them would go somewhere
			GOMGStore::AddSaved(GOMGClient::World(), TEXT("Main base"), S.At, 0, TEXT(""));
			GOMGStore::AddRecent(GOMGClient::World(), TEXT("Coal, Swamp"), S.At + FVector(9000, 0, 0), 0);
			GOMGStore::Settings().bClickTeleports = bClickGoes;
			S.Open();
			const FVector Was = S.You->Loc;
			const FStill Still(D);
			const auto R = S.RowOf(D);
			if (!Ok(R.IsValid(), L"a doggo without a row")) return;
			GNow += 1; S.Panel.ClickRow(R);
			GNow += .1; S.Panel.ClickRow(R);           // a double click
			GNow += 1; S.Panel.RightClick(R);
			S.Panel.Go(R);
			Ok(Trips == 0 && S.You->Loc.Equals(Was), L"a click on a doggo's row takes YOU somewhere", bClickGoes ? TEXT("click teleports") : TEXT("click selects"));
			Still.Is(L"a click on its row");
			Ok(Said.empty() && Told.empty(), L"a click on a doggo's row asks the server for something");
			Ok(S.Panel.Sel == SGOMGRoot::ESel::None, L"a doggo's row opens a place's actions");
			Ok(S.Panel.FocusKey == R->Key, L"a click on a doggo's row doesn't put the ring there");
			// the keyboard: down to its row, Enter
			S.Panel.FocusKey.Reset();
			for (int32 k = 0; k < 10 && S.Panel.FocusKey != R->Key; ++k) S.Panel.MoveFocus(+1);
			Ok(S.Panel.FocusKey == R->Key, L"the arrows don't reach a doggo's row");
			GNow += 1; S.Panel.Enter();
			Ok(D->Teleports == 1 && Trips == 0, L"Enter on a doggo's row doesn't bring it");
			S.Pass(1.2);
			Ok(Said1().S == L"Rex is here.", L"after Enter, no word that it's here", Said1());
			// and the other rows do what they did: Enter on a saved place is a trip
			S.Panel.FocusKey = TEXT("m:0"); GNow += 1; S.Panel.Enter();
			Ok(Trips == 1, L"Enter on a saved place no longer goes there");
			GNow += 1; S.Panel.ClickRow(S.Panel.Focused());
			Ok(Trips == (bClickGoes ? 2 : 1), L"a click on a saved place no longer does what Settings say");
		}
		{
			// typed its name: the first Enter goes to its row, the second brings it. Never a trip
			FScene S;
			AFGCreature* D = S.Doggo(50000, 0, TEXT("Rex"));
			S.Open();
			S.Panel.Filter = TEXT("rex"); S.Panel.Search->SetText(FText::FromString(TEXT("rex"))); S.Panel.Rebuild();
			S.Panel.Enter();
			Ok(D->Teleports == 0 && S.Panel.FocusKey == S.RowOf(D)->Key, L"typing a doggo's name and Enter");
			GNow += 1; S.Panel.Enter();
			Ok(D->Teleports == 1 && Trips == 0, L"typing a doggo's name and Enter twice");
		}
		{
			// found in the game, 14 Dec 2026: a line from the clipboard in the box and last time's ring on a doggo. The keys' line said
			// Bring here, Enter went to the line. Now the line takes the ring away, and a row picked after it has Enter
			FScene S;
			AFGCreature* D = S.Doggo(50000, 0, TEXT("Rex"));
			S.Open();
			S.Panel.ClickRow(S.RowOf(D));
			S.Panel.PrefillLine(TEXT("/tp 1 2 3"));
			Ok(S.Panel.FocusKey.IsEmpty(), L"a line in the box and a ring on a doggo: which one is Enter for?");
			S.Panel.Enter();
			Ok(Trips == 1 && D->Teleports == 0, L"Enter doesn't go to the line in the box");
			GNow += 1; S.Panel.PrefillLine(TEXT("/tp 1 2 3"));
			S.Panel.ClickRow(S.RowOf(D));
			S.Panel.Enter();
			Ok(Trips == 1 && D->Teleports == 1, L"Enter on a doggo with a line in the box goes somewhere else");
			const int32 Was = S.Panel.Prompts;
			GNow += 5; GOMGDoggos::Tick(); GNow += 1; S.Panel.PressButton(S.RowOf(D));
			Ok(S.Panel.Prompts > Was, L"the button puts the ring there and the keys' line stays as it was");
		}
	}

	// ── 4. it comes ──
	void Comes()
	{
		for (const EMovementMode M : { MOVE_Falling, MOVE_Flying })
		{
			// found in the game, 14 Dec 2026: after a load you stand there and the game calls it falling till your first step
			FScene S;
			AFGCreature* D = S.Doggo(50000, 0, TEXT("Rex"));
			S.Open();
			S.You->Move.MovementMode = M;
			S.Press(D);
			Ok(D->Teleports == 1, L"standing there after a load counts as being in the air");
		}
		{
			FScene S;
			AFGCreature* D = S.Doggo(200000, 5000, TEXT("Rex"));
			D->Sleep();
			const UClass* C = D->Class; const int32 Creatures = S.W->Creatures.mAllCreatures.Num();
			S.Open();
			const std::wstring Before = GOMGStore::ToJson().S;
			GNow += 1; S.Panel.PressButton(S.RowOf(D));
			Ok(D->Teleports == 1, L"the button doesn't bring it");
			Ok(Said1().S == L"Bringing Rex…" && !Said.back().bBad, L"no word while it's on its way", Said1());
			const FVector Put = FeetOf(D);
			GoodSpot(S, D, Put, TEXT("open ground"));
			Ok(FVector::Dist2D(Put, S.At) <= 251 && Put.X > S.At.X + 190, L"with room in front of you it isn't put there", Put.ToCompactString());
			Ok(D->Move.MovementMode == MOVE_None, L"a sleeping doggo is touched more than moved");
			Ok(std::fabs(std::fabs(D->Rot.Yaw) - 180) < 1, L"it doesn't face you", FString::Printf(TEXT("%.0f"), D->Rot.Yaw));
			S.Pass(.9);
			Ok(Told.empty(), L"\"is here\" before anybody looked again");
			S.Pass(.3);
			Ok(Told.size() == 1 && Told[0].Result == EGOMGBring::Here, L"no look after the move");
			Ok(Said1().S == L"Rex is here." && !Said.back().bBad, L"no word that it's here", Said1());
			Ok(S.W->Creatures.mAllCreatures.Num() == Creatures && !D->bGone && D->Class == C && D->bTamed && D->Called.ToString().S == L"Rex", L"not the same doggo any more");
			Ok(D->bAlive && !D->bAsleep, L"it didn't wake beside you");
			Ok(S.Dogs().Num() == 1 && GOMGDoggos::Find(D->Name) && FVector::Dist2D(GOMGDoggos::Find(D->Name)->At, S.At) < 500, L"the list still has it where it was");
			Ok(!GOMGDoggos::IsBringing(), L"the button stays off after it came");
			const std::wstring After = GOMGStore::ToJson().S;
			Ok(After == Before && After.find(L"Rex") == std::wstring::npos && After.find(L"SpaceRabbit") == std::wstring::npos && After.find(L"oggo") == std::wstring::npos, L"something about a doggo is in places.json");
			Ok(GOMGClient::World().Recent.Num() == 0 && !GOMGClient::World().bHasBack, L"bringing one counts as a trip of yours");
		}
		{
			// awake and walking away: its walk is off
			FScene S;
			AFGCreature* D = S.Doggo(4000, 0, TEXT("Rex"));
			S.Open();
			D->Controller->bWalking = true; D->Move.Velocity = FVector(300, 0, 0);
			S.Press(D);
			Ok(!D->Controller->bWalking && D->Controller->Stops > 0, L"it goes on with its old walk");
			Ok(Answered(EGOMGBring::Here) && FVector::Dist2D(FeetOf(D), S.At) < 420, L"a walking one isn't beside you");
		}
		{
			// falling to its death when you press: it arrives standing still, alive
			FScene S;
			AFGCreature* D = S.Doggo(90000, 0, TEXT("Rex"));
			S.Open();
			D->Loc.Z += 30000; D->Move.MovementMode = MOVE_Falling; D->Move.Velocity = FVector(50, 0, -3000); D->FallVelocity = -3000;
			S.Press(D);
			Ok(D->bAlive, L"a falling doggo keeps its speed and dies beside you");
			Ok(Answered(EGOMGBring::Here), L"a falling doggo isn't beside you");
		}
		{
			// an old fall in its books (the game never clears it): put down without a fall, so it isn't charged again
			FScene S;
			AFGCreature* D = S.Doggo(90000, 0, TEXT("Rex"));
			S.Open();
			D->FallVelocity = -2400;
			S.Press(D);
			Ok(D->bAlive, L"it's put down with a little fall and pays for an old one");
		}
		{
			// on a slope the round foot stands higher over the point in the middle: not into the ground
			FScene S(false);
			S.Near(-5000, -5000, -100, 5000, 5000, 0).TopNormalZ = .8;
			AFGCreature* D = S.Doggo(3000, 0, TEXT("Rex"));
			S.Open(); GNow += 1; S.Panel.PressButton(S.RowOf(D));
			Ok(D->Teleports == 1 && D->Loc.Z - 68 - S.At.Z > 45 * .24, L"on a slope it's put into the ground");
		}
	}

	// ── 5. every refusal ──
	void Refusals()
	{
		auto With = [](EGOMGBring Why, const wchar_t* Line, const wchar_t* What, const std::function<void(FScene&, AFGCreature*)>& Set)
		{
			FScene S;
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex"));
			S.Open();
			const auto R = S.RowOf(D);
			if (!Ok(R.IsValid(), L"a doggo without a row", What)) return;
			Set(S, D);
			const FStill Still(D);
			GNow += 1;
			S.Panel.PressButton(R);
			Refused(Still, Why, Line, What);
			for (int32 k = 0; k < 15; ++k) { GNow += .1; GOMGDoggos::Tick(); }   // and nothing comes after
			Refused(Still, Why, Line, What);
		};
		using E = EGOMGBring;
		With(E::YouDown, L"You're down or respawning. Rex stays where it is.", L"you're dead", [](FScene& S, AFGCreature*) { S.You->bAlive = false; });
		With(E::YouDown, L"You're down or respawning. Rex stays where it is.", L"you're knocked over", [](FScene& S, AFGCreature*) { S.You->bRagdoll = true; });
		With(E::YouInVehicle, L"Get out of the vehicle first. Rex stays where it is.", L"you're driving", [](FScene& S, AFGCreature*) { S.You->Driven = new AFGDriveablePawn(); });
		With(E::YouInAir, L"You're in the air: stand on the ground first. Rex stays where it is.", L"you're falling", [](FScene& S, AFGCreature*) { S.You->Loc.Z += 120; S.You->Move.MovementMode = MOVE_Falling; });
		With(E::YouInAir, L"You're in the air: stand on the ground first. Rex stays where it is.", L"you're about to land", [](FScene& S, AFGCreature*) { S.You->Loc.Z += 10; S.You->Move.MovementMode = MOVE_Falling; S.You->Move.Velocity = FVector(0, 0, -600); });
		With(E::YouInAir, L"You're in the air: stand on the ground first. Rex stays where it is.", L"you're flying", [](FScene& S, AFGCreature*) { S.You->Loc.Z += 300; S.You->Move.MovementMode = MOVE_Flying; });
		With(E::YouSwimming, L"You're swimming: stand on dry ground first. Rex stays where it is.", L"you're swimming", [](FScene& S, AFGCreature*) { S.You->Move.MovementMode = MOVE_Swimming; });
		With(E::YouNotStanding, L"Stand on the ground first, not on a ladder, in a tube or on a zip line. Rex stays where it is.", L"you're on a ladder", [](FScene& S, AFGCreature*) { S.You->Move.MovementMode = MOVE_Custom; });
		With(E::ItsDead, L"Rex is dead. Nothing moved.", L"it's dead", [](FScene&, AFGCreature* D) { D->bAlive = false; });
		With(E::ItsWild, L"Rex isn't tame any more. Nothing moved.", L"it's wild again", [](FScene&, AFGCreature* D) { D->bTamed = false; });
		With(E::ItsGone, L"Rex isn't in this world any more. Nothing moved.", L"it's gone", [](FScene&, AFGCreature* D) { D->bGone = true; });
		With(E::ItsDown, L"Rex has been knocked over. Try again when it's on its feet. Nothing moved.", L"it's knocked over", [](FScene&, AFGCreature* D) { D->bRagdoll = true; });
		With(E::ItsHandled, L"Another player is busy with Rex. Try again in a moment. Nothing moved.", L"another player has it in hand", [](FScene& S, AFGCreature* D)
		{
			AFGPlayerController* P = S.Join(FeetOf(D) + FVector(200, 0, 0), false);
			Cast<AFGCharacterPlayer>(P->Pawn)->Best = D;
		});
		With(E::WindowOpen, L"Close the game's own window first. Rex stays where it is.", L"one of the game's windows is open", [](FScene& S, AFGCreature*) { S.You->bWindow = true; });
		With(E::Disabled, L"This server has teleporting off for guests. Rex stays where it is.", L"guests off", [](FScene& S, AFGCreature*) { S.PC->bLocal = false; GAllowGuests = false; });
		With(E::NoRoom, L"No room here. It needs floor within 4 m of you, level with you, in sight and away from an edge. Rex stays where it is.", L"no floor", [](FScene& S, AFGCreature*) { S.W->Solids.clear(); });
		{
			const std::wstring Region = GOMGDoggoText::RegionAt(Home() + FVector(40000, 0, 0)).S;
			const std::wstring Line = L"The game wouldn't move Rex. It's still in " + Region + L", 400 m from you.";
			Ok(!Region.empty(), L"no region where the test's doggo stands");
			With(E::WontMove, Line.c_str(), L"the game refuses", [](FScene&, AFGCreature* D) { D->bRefuses = true; });
		}
		{
			// at the wheel the controller's pawn is the vehicle, and between bodies there's none
			FScene S;
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex"));
			S.Open();
			const FStill Still(D);
			APawn* Body = S.PC->Pawn;
			UGOMGDoggoRCO* R = S.PC->GetRemoteCallObjectOfClass<UGOMGDoggoRCO>();
			S.PC->Pawn = new AFGDriveablePawn(); GOMGDoggos::Bring(R, D->Name, 1);
			Ok(Answered(E::YouInVehicle), L"refused for another reason", L"your pawn is a vehicle");
			S.PC->Pawn = nullptr; GOMGDoggos::Bring(R, D->Name, 2);
			Ok(Answered(E::YouDown), L"refused for another reason", L"between bodies");
			Still.Is(L"no body of yours");
			S.PC->Pawn = Body;
			// a teleport of yours still running
			bTeleporting = true; S.Panel.BringDoggo(S.RowOf(D));
			Refused(Still, E::Busy, L"One at a time: the last one is still on its way. Nothing moved.", L"a teleport is running");
			bTeleporting = false;
			// a player who once looked at it and has long gone elsewhere doesn't keep it from you
			AFGPlayerController* P = S.Join(S.At + FVector(0, 90000, 0), false);
			Cast<AFGCharacterPlayer>(P->Pawn)->Best = D;
			S.Press(D);
			Ok(D->Teleports == 1, L"a player far away keeps it from coming");
		}
		{
			// looking at it yourself is no reason
			FScene S;
			AFGCreature* D = S.Doggo(600, 0, TEXT("Rex"));
			S.You->Best = D;
			S.Open(); S.Press(D);
			Ok(D->Teleports == 1, L"looking at it yourself keeps it from coming");
		}
	}

	// ── 6. room ──
	void Room(int32 Worlds)
	{
		auto In = [](const wchar_t* What, bool bRoom, bool bGround, const std::function<void(FScene&)>& Set)
		{
			FScene S(bGround);
			S.Near(39000, -1000, -100, 41000, 1000, 0);   // where the doggo stands
			Set(S);
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex"));
			S.Open();
			const FStill Still(D);
			S.Press(D, .1);
			if (bRoom)
			{
				if (Ok(D->Teleports == 1, L"there is room, and it doesn't come", What)) GoodSpot(S, D, FeetOf(D), What);
			}
			else
			{
				Ok(Answered(EGOMGBring::NoRoom), L"no room beside you, and it's brought all the same", What);
				Still.Is(What);
			}
		};
		In(L"a shaft", false, true, [](FScene& S) { S.Walls(120, 400); });
		In(L"a closed room of 8 x 8 m", true, true, [](FScene& S) { S.Walls(400, 400); });
		In(L"a closed room of 4 x 4 m", true, true, [](FScene& S) { S.Walls(200, 400); });
		In(L"glass all round: in sight, and behind something solid", false, true, [](FScene& S) { S.Walls(120, 400); for (size_t k = S.W->Solids.size() - 4; k < S.W->Solids.size(); ++k) S.W->Solids[k].bSight = false; });
		In(L"a curtain all round: nothing solid, and out of sight", false, true, [](FScene& S) { S.Walls(100, 400); for (size_t k = S.W->Solids.size() - 4; k < S.W->Solids.size(); ++k) S.W->Solids[k].bBody = false; });
		In(L"a ceiling too low for it", false, true, [](FScene& S) { S.Near(-900, -900, 130, -100, 900, 150); S.Near(100, -900, 130, 900, 900, 150); S.Near(-100, 100, 130, 100, 900, 150); S.Near(-100, -900, 130, 100, -100, 150); });
		In(L"a 3 x 3 m platform 20 m up", false, false, [](FScene& S) { S.Near(-150, -150, -100, 150, 150, 0); });
		In(L"a platform 20 m up, the edge 2 m in front of you", true, false, [](FScene& S) { S.Near(-2000, -1000, -100, 200, 1000, 0); });
		In(L"a catwalk 4 m wide", true, false, [](FScene& S) { S.Near(-2000, -200, -50, 2000, 200, 0); });
		In(L"a catwalk 2 m wide", false, false, [](FScene& S) { S.Near(-2000, -100, -50, 2000, 100, 0); });
		In(L"a catwalk 2 m wide with railings", true, false, [](FScene& S) { S.Near(-2000, -110, -50, 2000, 110, 0); S.Near(-2000, -110, 0, 2000, -100, 110); S.Near(-2000, 100, 0, 2000, 110, 110); });
		In(L"the ground 1.2 m down all round", false, false, [](FScene& S) { S.Near(-60, -60, -300, 60, 60, 0); S.Near(-3000, -3000, -300, 3000, 3000, -120); });
		In(L"a terrace 80 cm down all round", true, false, [](FScene& S) { S.Near(-60, -60, -300, 60, 60, 0); S.Near(-3000, -3000, -300, 3000, 3000, -80); });
		In(L"everything 1.2 m higher all round", false, true, [](FScene& S) { S.Near(-3000, -3000, -100, 3000, -130, 120); S.Near(-3000, 130, -100, 3000, 3000, 120); S.Near(-3000, -130, -100, -130, 130, 120); S.Near(130, -130, -100, 3000, 130, 120); });
		In(L"a rock face", false, false, [](FScene& S) { S.Near(-3000, -3000, -100, 3000, 3000, 0).TopNormalZ = .5; });
		In(L"conveyor belts all round", false, false, [](FScene& S) { S.Near(-3000, -3000, -100, 3000, 3000, 0, new AFGBuildableConveyorBase()); });
		In(L"on a truck's roof", false, false, [](FScene& S) { S.Near(-3000, -3000, -100, 3000, 3000, 0, new AFGDriveablePawn()); });
		In(L"a tool in your hand, right in front of your eyes", true, true, [](FScene& S) { AActor* Tool = new AActor(); S.You->Hung.Add(Tool); S.Near(45, -60, 0, 60, 60, 200, Tool); S.Near(-60, -60, 0, -45, 60, 200, Tool); S.Near(-45, 45, 0, 45, 60, 200, Tool); S.Near(-45, -60, 0, 45, -45, 200, Tool); });
		In(L"a wall in front of you", true, true, [](FScene& S) { S.Near(100, -2000, 0, 120, 2000, 400); });
		{
			// the far doggo is asleep and its own collision is off: your body's is asked, so walls still count
			FScene S;
			S.Walls(120, 400);
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex")); D->Sleep();
			S.Open(); S.Press(D, .1);
			Ok(D->Teleports == 0 && Answered(EGOMGBring::NoRoom), L"no room beside you, and it's brought all the same", L"it's asleep");
		}
		// floors, steps, holes and boxes thrown together: wherever it puts one, the spot is good, looked at apart
		std::mt19937 Rng(1214);
		auto Any = [&Rng](double A, double B) { return std::uniform_real_distribution<double>(A, B)(Rng); };
		int32 Came = 0, Stayed = 0;
		for (int32 n = 0; n < Worlds; ++n)
		{
			FScene S(false);
			S.Near(39000, -1000, -100, 41000, 1000, 0);
			S.Near(-60, -60, -100, 60, 60, 0);
			S.You->Rot.Yaw = Any(-180, 180);
			for (int32 k = 0, N = (int32)Any(1, 7); k < N; ++k)
			{
				const double X = Any(-500, 500), Y = Any(-500, 500), Top = Any(0, 1) < .6 ? 0 : Any(-150, 0);
				const double X0 = X - Any(50, 500), Y0 = Y - Any(50, 500), X1 = X + Any(50, 500), Y1 = Y + Any(50, 500);
				S.Near(X0, Y0, -400, X1, Y1, Top);
			}
			for (int32 k = 0, N = (int32)Any(0, 5); k < N; ++k)
			{
				const double X = Any(-450, 450), Y = Any(-450, 450), R = Any(5, 200), Q = Any(5, 200), Z = Any(0, 1) < .7 ? -100 : Any(60, 220), Top = Z + Any(60, 500);
				if (std::fabs(X) < R + 45 && std::fabs(Y) < Q + 45) continue;   // not on you
				S.Near(X - R, Y - Q, Z, X + R, Y + Q, Top);
			}
			AFGCreature* D = S.Doggo(40000, 0);
			S.Open();
			GNow += 1; S.Panel.PressButton(S.RowOf(D));
			if (D->Teleports == 0) { ++Stayed; Ok(Answered(EGOMGBring::NoRoom), L"refused for another reason", L"thrown together"); continue; }
			++Came;
			GoodSpot(S, D, FeetOf(D), FString::Printf(TEXT("thrown together %d"), n));
		}
		Ok(Came > Worlds / 3 && Stayed > Worlds / 15, L"the thrown-together worlds don't test both answers", FString::Printf(TEXT("%d came, %d stayed"), Came, Stayed));
	}

	// ── 7. after the move ──
	void After()
	{
		{
			FScene S;
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex"));
			S.Open(); GNow += 1; S.Panel.PressButton(S.RowOf(D));
			S.W->Step(.5); D->bAlive = false;
			S.Pass(.8);
			Ok(Told.size() == 1 && Told[0].Result == EGOMGBring::Died, L"it died after the move and you're told it's here");
			Ok(Said1().S == L"Rex was moved and then died, in " + GOMGDoggoText::RegionAt(S.At).S + L", 2 m from you." && Said.back().bBad, L"a dead one: the wrong words", Said1());
			Ok(!S.Heading(), L"a dead doggo is in the list");
		}
		{
			FScene S;
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex"));
			S.Open(); GNow += 1; S.Panel.PressButton(S.RowOf(D));
			D->bGone = true;
			S.Pass(1.2);
			Ok(Told.size() == 1 && Told[0].Result == EGOMGBring::Died, L"it vanished after the move and you're told it's here");
		}
		{
			// somewhere else a second later
			FScene S;
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex"));
			S.Open(); GNow += 1; S.Panel.PressButton(S.RowOf(D));
			D->Loc = D->Loc + FVector(3000, 0, 0);
			S.Pass(1.2);
			Ok(Told.size() == 1 && Told[0].Result == EGOMGBring::Strayed, L"it's 30 m off and you're told it's here");
			Ok(Said1().S == L"Rex was moved and didn't stay beside you. It's in " + GOMGDoggoText::RegionAt(S.At).S + L", 32 m from you.", L"a strayed one: the wrong words", Said1());
		}
		for (const double Deep : { 1500.0, 6000.0 })
		{
			// over an edge within that second: the answer waits for the end of the fall
			FScene S(false);
			S.Near(-400, -400, -100, 400, 400, 0);
			S.Near(-90000, -90000, -Deep - 100, 90000, 90000, -Deep);
			AFGCreature* D = S.Creature(S.At + FVector(40000, 0, -Deep), Doggos(), true, TEXT("Rex"));
			S.Open(); GNow += 1; S.Panel.PressButton(S.RowOf(D));
			if (!Ok(D->Teleports == 1, L"there is room, and it doesn't come", L"a platform")) continue;
			D->Loc.X = S.At.X + 390; D->Move.Velocity = FVector(300, 0, 0);
			for (int32 k = 0; k < 60 && Told.empty(); ++k) S.Pass(.1);
			const bool bDies = Deep > 3000;
			if (Ok(Told.size() == 1, L"over an edge: no answer")) Ok(Told[0].Result == (bDies ? EGOMGBring::Died : EGOMGBring::Strayed), L"over an edge: the wrong answer", Said1());
			Ok(Said1().Contains(bDies ? TEXT("60 m lower") : TEXT("15 m lower")), L"over an edge: not said where it lies", Said1());
		}
	}

	// ── 8. other players, other versions, other worlds ──
	void Others()
	{
		const FVersion V120(1, 2, 0), V130(1, 3, 0), V140(1, 4, 0);
		{
			FScene S;
			S.W->Net = NM_DedicatedServer;
			AFGPlayerController* Old = S.Join(S.At, false, &V120);
			AFGPlayerController* Same = S.Join(S.At, false, &V130);
			AFGPlayerController* Newer = S.Join(S.At, false, &V140);
			AFGPlayerController* None = S.Join(S.At, false, nullptr);
			AFGPlayerController* Odd = S.Join(S.At, false, nullptr, false);
			GNow += 2; GOMGDoggos::Tick(); GNow += 2; GOMGDoggos::Tick();
			auto Has = [](AFGPlayerController* P) { int32 N = 0; for (UFGRemoteCallObject* R : P->Rcos) if (dynamic_cast<UGOMGDoggoRCO*>(R)) ++N; return N; };
			Ok(Has(Old) == 0 && Has(None) == 0 && Has(Odd) == 0, L"a guest whose game doesn't know the doggo object is sent one");
			Ok(Has(Same) == 1 && Has(Newer) == 1, L"a guest with this version isn't sent the doggo object, or twice");
			Ok(Has(S.PC) == 1, L"your own game isn't given the doggo object, or twice");
			Ok(!UGOMGDoggoRCO().ShouldRegisterRemoteCallObject(nullptr), L"the game may hand the doggo object to everybody by itself");
		}
		{
			// a server that doesn't have it: no heading, nothing said, nothing broken
			FScene S;
			S.Doggo(5000, 0, TEXT("Rex"));
			S.PC->Rcos.clear(); S.PC->bTakesNone = true;
			GNow += 2; GOMGDoggos::Tick(); GNow += 2; GOMGDoggos::Tick();   // nor one that won't take the object
			GOMGStore::AddSaved(GOMGClient::World(), TEXT("Main base"), S.At, 0, TEXT(""));
			S.Open();
			Ok(!S.Heading() && S.Dogs().Num() == 0 && Said.empty() && S.Panel.Rows.Num() == 2, L"a heading, or a complaint, on a server without doggos");
			GOMGDoggos::BringHere(TEXT("anything")); GOMGDoggos::ClientTick();
			Ok(Said.empty() && Told.empty(), L"a heading, or a complaint, on a server without doggos");
		}
		{
			// a guest, guests allowed: it comes to him, not to the host
			FScene S;
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex"));
			const FVector His = S.At + FVector(0, 8000, 0);
			AFGPlayerController* G = S.Join(His, false, &V130);
			GNow += 2; GOMGDoggos::Tick();
			UGOMGDoggoRCO* R = G->GetRemoteCallObjectOfClass<UGOMGDoggoRCO>();
			if (Ok(R != nullptr, L"a guest with this version isn't sent the doggo object, or twice"))
			{
				R->Server_BringDoggo(D->Name, 7);
				Ok(D->Teleports == 1 && FVector::Dist2D(FeetOf(D), His) < 401, L"a guest's doggo doesn't come to the guest");
				// you press the same one while it's on its way to him
				S.Open();
				const FVector Was = D->Loc;
				S.Panel.PressButton(S.RowOf(D));
				Ok(D->Teleports == 1 && D->Loc.Equals(Was) && Said1().S == L"One at a time: the last one is still on its way. Nothing moved.", L"two players pull at one doggo", Said1());
				S.Pass(1.2);
				Ok(Told.back().To == G && Answered(EGOMGBring::Here), L"the answer goes to the wrong player");
				// guests off: not for him, still for you
				GAllowGuests = false; GNow += 1;
				R->Server_BringDoggo(D->Name, 8);
				Ok(Told.back().To == G && Answered(EGOMGBring::Disabled) && D->Teleports == 1, L"guests are off and a guest still brings one");
				S.Open(); S.Press(D);
				Ok(D->Teleports == 2, L"guests are off and the host can't bring one either");
				// he leaves while one is on its way
				GAllowGuests = true; GNow += 1; R->Server_BringDoggo(D->Name, 9);
				const size_t N = Told.size(); R->bGone = true;
				S.Pass(1.2);
				Ok(Told.size() == N, L"an answer to a player who left");
			}
		}
		{
			// a held key: the second press in a moment is refused, and moves nothing
			FScene S;
			AFGCreature* A = S.Doggo(40000, 0, TEXT("Rex"));
			AFGCreature* B = S.Doggo(41000, 0, TEXT("Max"));
			UGOMGDoggoRCO* R = S.PC->GetRemoteCallObjectOfClass<UGOMGDoggoRCO>();
			GNow += 1; R->Server_BringDoggo(A->Name, 100); R->Server_BringDoggo(B->Name, 101);
			Ok(A->Teleports == 1 && B->Teleports == 0 && Answered(EGOMGBring::Busy), L"two at once");
			GNow += .6; R->Server_BringDoggo(B->Name, 102);
			Ok(B->Teleports == 0 && Answered(EGOMGBring::Busy), L"two at once");
		}
		{
			// one after the other, all beside you, none on another
			FScene T;
			AFGCreature* C = T.Doggo(40000, 0, TEXT("Rex"));
			AFGCreature* D = T.Doggo(41000, 0, TEXT("Max"));
			AFGCreature* E = T.Doggo(42000, 0, TEXT("Bob"));
			T.Open(); T.Press(C); T.Press(D); T.Press(E);
			Ok(C->Teleports == 1 && D->Teleports == 1 && E->Teleports == 1, L"a second doggo doesn't come");
			Ok(FVector::Dist2D(C->Loc, D->Loc) >= 88 && FVector::Dist2D(C->Loc, E->Loc) >= 88 && FVector::Dist2D(D->Loc, E->Loc) >= 88, L"one doggo is put into another");
		}
		{
			// another world: nothing of the last one, and its late answer says nothing
			FScene S;
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex"));
			S.Open(); GNow += 1; S.Panel.PressButton(S.RowOf(D));
			GOMGDoggos::Forget();
			S.Panel.Rebuild();
			Ok(!S.Heading() && !GOMGDoggos::IsBringing(), L"another world still lists the last one's doggos");
			const size_t N = Said.size();
			S.Pass(1.2);
			Ok(Told.size() == 1 && Said.size() == N, L"another world, and a word about the last one");
		}
		{
			// the server never answers: the button comes back, and it says so
			FScene S;
			AFGCreature* D = S.Doggo(40000, 0, TEXT("Rex"));
			S.Open(); GNow += 1; bNetDown = true; S.Panel.PressButton(S.RowOf(D));
			GNow += 5; GOMGDoggos::ClientTick(); Ok(GOMGDoggos::IsBringing(), L"gives up too soon");
			GNow += 20; GOMGDoggos::ClientTick();
			Ok(!GOMGDoggos::IsBringing() && Said1().S == L"The server never answered about Rex. The list says where it is." && Said.back().bBad, L"no answer, and it waits for ever", Said1());
		}
	}

	bool ReadWords(const char* Path)
	{
		std::ifstream F(Path, std::ios::binary);
		std::string Line; int32 N = 0;
		while (std::getline(F, Line))
		{
			while (!Line.empty() && Line.back() == '\r') Line.pop_back();
			if (Line.empty() || Line[0] == '#') continue;
			std::wstring W;
			for (size_t i = 0; i < Line.size();)
			{
				const unsigned char C = Line[i];
				const int K = C < 0x80 ? 1 : C < 0xE0 ? 2 : C < 0xF0 ? 3 : 4;
				uint32 U = K == 1 ? C : C & (0xFF >> (K + 1));
				for (int k = 1; k < K; ++k) U = (U << 6) | (Line[i + k] & 0x3F);
				i += K; W += (wchar_t)U;
			}
			const size_t T = W.find(L'\t');
			if (T == std::wstring::npos || !Game().Names.count(W.substr(0, T))) return false;
			Game().Names[W.substr(0, T)][L"World_Data::Creatures/LizardDoggo"] = W.substr(T + 1);
			++N;
		}
		return N == (int32)Game().Names.size();   // every language the rows are tested in
	}
}

int main(int Argc, char** Argv)
{
	_setmode(_fileno(stdout), _O_U8TEXT);
	if (Argc < 4 || !ReadTsv(Argv[1], Argv[2]) || !ReadWords(Argv[3])) { std::fwprintf(stdout, L"usage: doggo_tests <names.tsv> <widths.tsv> <doggo-words.tsv>\n"); return 2; }
	const bool bPrint = Argc < 5;
	auto Part = [bPrint](const wchar_t* What, const std::function<void()>& Run)
	{
		const int32 C = Checks, F = Fails;
		Run();
		if (bPrint) std::fwprintf(stdout, L"  %s: %d checks%s\n", What, Checks - C, Fails > F ? L", FAILED" : L"");
	};
	Part(L"the list", Lists);
	Part(L"the row in every language", [bPrint]() { Rows(bPrint); });
	Part(L"clicks, Enter and the button", Clicks);
	Part(L"it comes", Comes);
	Part(L"every refusal", Refusals);
	Part(L"room beside you, and worlds thrown together (1,500)", [bPrint]() { Room(bPrint ? 1500 : 400); });
	Part(L"after the move", After);
	Part(L"other players, versions and worlds", Others);
	std::fwprintf(stdout, L"%s: %d checks, %d failed\n", Fails ? L"RED" : L"GREEN", Checks, Fails);
	return Fails ? 1 : 0;
}
