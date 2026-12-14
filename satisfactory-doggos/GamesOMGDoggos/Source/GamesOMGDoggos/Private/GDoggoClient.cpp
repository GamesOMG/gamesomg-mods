#include "GDoggoClient.h"

#include "GDoggos.h"
#include "GamesOMGDoggosModule.h"
#include "SGamesOMGDoggosWindow.h"

#include "Components/CapsuleComponent.h"
#include "Dom/JsonObject.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/World.h"
#include "FGCharacterPlayer.h"
#include "FGDriveablePawn.h"
#include "FGGameState.h"
#include "FGPlayerController.h"
#include "Framework/Application/IInputProcessor.h"
#include "Framework/Application/SlateApplication.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"

namespace
{
	TSharedPtr<IInputProcessor> GInput;
	TSharedPtr<SGamesOMGDoggosWindow> GWindow;
	TWeakObjectPtr<UWorld> GWindowWorld;
	bool GOpen = false;
	TFunction<void(const FText&, bool)> GChanging;

	// ── the key, kept in Saved/GamesOMGDoggos/settings.json ─────────────────────────────────────────────────────────────────────
	FKey GKey = EKeys::F8;
	bool GKeyRead = false;

	FString SettingsPath() { return FPaths::ProjectSavedDir() / TEXT("GamesOMGDoggos") / TEXT("settings.json"); }

	TSharedPtr<FJsonObject> ReadJson(const FString& Path)
	{
		FString Text;
		TSharedPtr<FJsonObject> Obj;
		if (FFileHelper::LoadFileToString(Text, *Path)) FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Obj);
		return Obj;
	}

	void ReadKey()
	{
		if (GKeyRead) return;
		GKeyRead = true;
		FString K;
		const TSharedPtr<FJsonObject> Obj = ReadJson(SettingsPath());
		if (Obj.IsValid() && Obj->TryGetStringField(TEXT("key"), K) && FKey(*K).IsValid()) GKey = FKey(*K);
	}

	bool SaveKey()
	{
		return FFileHelper::SaveStringToFile(FString::Printf(TEXT("{\n  \"key\": \"%s\"\n}\n"), *GKey.ToString()), *SettingsPath());
	}

	/** GamesOMG Teleport's two keys, when it has ever run here: its own file says which they are now */
	bool IsTeleportsKey(const FKey& K)
	{
		if (K == EKeys::F9 || K == EKeys::F10) return true;
		const TSharedPtr<FJsonObject> Obj = ReadJson(FPaths::ProjectSavedDir() / TEXT("GamesOMGTeleport") / TEXT("places.json"));
		const TSharedPtr<FJsonObject>* Its = nullptr;
		if (!Obj.IsValid() || !Obj->TryGetObjectField(TEXT("settings"), Its)) return false;
		FString A, B;
		(*Its)->TryGetStringField(TEXT("panelKey"), A);
		(*Its)->TryGetStringField(TEXT("backKey"), B);
		return K.ToString() == A || K.ToString() == B;
	}

	// ── the world and you ───────────────────────────────────────────────────────────────────────────────────────────────────────
	UWorld* GameWorld()
	{
		if (!GEngine) return nullptr;
		for (const FWorldContext& Ctx : GEngine->GetWorldContexts())
			if ((Ctx.WorldType == EWorldType::Game || Ctx.WorldType == EWorldType::PIE) && Ctx.World() && Ctx.World()->GetGameState<AFGGameState>())
				return Ctx.World();
		return nullptr;
	}

	/** GamesOMG Teleport's panel is open: its root hangs beside ours in the game's viewport, its panel in the second slot */
	bool TeleportPanelOpen()
	{
		const TSharedPtr<SWidget> Over = GWindow.IsValid() ? GWindow->GetParentWidget() : nullptr;
		FChildren* Roots = Over.IsValid() ? Over->GetChildren() : nullptr;
		for (int32 i = 0; Roots && i < Roots->Num(); ++i)
		{
			TSharedRef<SWidget> W = Roots->GetChildAt(i);
			if (W->GetType() != FName(TEXT("SGOMGRoot"))) continue;
			for (int32 k = 0; k < 2; ++k)   // the scaler, then the overlay in it
			{
				if (W->GetChildren()->Num() != 1) return false;
				W = W->GetChildren()->GetChildAt(0);
			}
			return W->GetChildren()->Num() == 2 && W->GetChildren()->GetChildAt(1)->GetVisibility() != EVisibility::Collapsed;
		}
		return false;
	}

	void SetWindowInput(bool bOpen)
	{
		AFGPlayerController* PC = GDoggoClient::LocalPlayer();
		if (!PC) return;
		if (bOpen)
		{
			FInputModeUIOnly Mode;
			if (GWindow.IsValid()) Mode.SetWidgetToFocus(GWindow->GetFocusTarget());
			Mode.SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock);
			PC->SetInputMode(Mode);
			PC->SetShowMouseCursor(true);
		}
		else
		{
			PC->SetInputMode(FInputModeGameOnly());
			PC->SetShowMouseCursor(false);
		}
	}

	void EnsureWindow()
	{
		UWorld* W = GameWorld();
		if (!W || !GEngine || !GEngine->GameViewport) return;
		if (GWindow.IsValid() && GWindowWorld.Get() == W) return;
		if (GWindow.IsValid()) GEngine->GameViewport->RemoveViewportWidgetContent(GWindow.ToSharedRef());
		GChanging = nullptr;
		GWindow = SNew(SGamesOMGDoggosWindow);
		GEngine->GameViewport->AddViewportWidgetContent(GWindow.ToSharedRef(), 51);
		GWindowWorld = W;
		GOpen = false;
		GDoggos::Forget();
	}

	/** bKeepInput: another window has taken the keyboard and the mouse, so they stay with it */
	void Close(bool bKeepInput)
	{
		if (!GOpen) return;
		GOpen = false;
		GChanging = nullptr;
		if (GWindow.IsValid()) GWindow->SetOpen(false);
		if (!bKeepInput) SetWindowInput(false);
	}

	// ── keys ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
	class FGamesOMGDoggosKeys : public IInputProcessor
	{
	public:
		virtual void Tick(const float, FSlateApplication&, TSharedRef<ICursor>) override {}
		virtual const TCHAR* GetDebugName() const { return TEXT("GamesOMGDoggos"); }

		virtual bool HandleKeyDownEvent(FSlateApplication& App, const FKeyEvent& E) override
		{
			if (!GDoggoClient::LocalPlayer() || !GWindow.IsValid()) return false;
			const FKey K = E.GetKey();
			if (GOpen && GChanging)
			{
				if (K.IsMouseButton() || K.IsModifierKey() || E.IsRepeat()) return true;
				const TFunction<void(const FText&, bool)> Done = MoveTemp(GChanging);
				GChanging = nullptr;
				if (K == EKeys::Escape) { Done(FText::FromString(TEXT("Nothing changed.")), false); return true; }
				const FString Why = GDoggoClient::WhyNotKey(K, E.GetCharacter());
				if (!Why.IsEmpty()) { Done(FText::FromString(Why + TEXT(" Nothing changed.")), true); return true; }
				GKey = K;
				const bool bSaved = SaveKey();
				Done(FText::FromString(K.GetDisplayName().ToString() + (bSaved ? TEXT(" opens this window now.") : TEXT(" opens this window until you quit: the file it's kept in couldn't be written."))), !bSaved);
				return true;
			}
			if (GOpen)
			{
				if (K == EKeys::Escape || (K == GKey && !E.IsRepeat())) { GDoggoClient::CloseWindow(); return true; }
				return false;
			}
			if (K != GKey || E.IsRepeat()) return false;
			if (const UWorld* W = GameWorld(); W && W->IsPaused()) return false;   // the pause menu: nothing in the world moves
			// somebody typing in the chat or on a sign keeps the key
			const TSharedPtr<SWidget> Focus = App.GetKeyboardFocusedWidget();
			if (Focus.IsValid() && (Focus->GetType() == FName(TEXT("SEditableText")) || Focus->GetType() == FName(TEXT("SMultiLineEditableText")))) return false;
			if (TeleportPanelOpen()) return false;
			GDoggoClient::ToggleWindow();
			return true;
		}
	};
}

namespace GDoggoClient
{
	void Shutdown()
	{
		if (GInput.IsValid() && FSlateApplication::IsInitialized()) FSlateApplication::Get().UnregisterInputPreProcessor(GInput);
		GInput.Reset();
		GWindow.Reset();
	}

	void Tick()
	{
		if (!GInput.IsValid() && FSlateApplication::IsInitialized())
		{
			ReadKey();
			GInput = MakeShared<FGamesOMGDoggosKeys>();
			// first in line: while a new key is being asked for, no other mod may act on the one that's pressed
			FSlateApplication::Get().RegisterInputPreProcessor(GInput, 0);
			UE_LOG(LogGamesOMGDoggos, Log, TEXT("key: %s opens the window"), *GKey.ToString());
		}
		if (!LocalPlayer()) return;
		EnsureWindow();
		if (GOpen && TeleportPanelOpen()) Close(true);   // F9 pressed over ours: one of the two at a time, the last one
		GDoggos::ClientTick();
	}

	void ToggleWindow()
	{
		if (GOpen) { CloseWindow(); return; }
		EnsureWindow();
		if (!GWindow.IsValid()) return;
		GOpen = true;
		GWindow->SetOpen(true);
		SetWindowInput(true);
		GDoggos::Ask();
	}

	void CloseWindow() { Close(false); }
	bool IsWindowOpen() { return GOpen; }
	void RebuildPanel() { if (GWindow.IsValid() && GOpen) GWindow->Rebuild(); }

	FKey Key() { return GKey; }
	void ChangeKey(TFunction<void(const FText&, bool)> Done) { GChanging = MoveTemp(Done); }
	void CancelChange() { GChanging = nullptr; }
	bool IsChangingKey() { return (bool)GChanging; }

	AFGPlayerController* LocalPlayer()
	{
		UWorld* W = GameWorld();
		AFGPlayerController* PC = W ? Cast<AFGPlayerController>(W->GetFirstPlayerController()) : nullptr;
		return (PC && PC->IsLocalController()) ? PC : nullptr;
	}

	AFGCharacterPlayer* LocalBody()
	{
		AFGPlayerController* PC = LocalPlayer();
		APawn* Pawn = PC ? PC->GetPawn() : nullptr;
		if (AFGCharacterPlayer* Ch = Cast<AFGCharacterPlayer>(Pawn)) return Ch;
		if (const AFGDriveablePawn* Vehicle = Cast<AFGDriveablePawn>(Pawn)) return Vehicle->GetDriver();   // at the wheel the pawn is the vehicle
		return nullptr;
	}

	bool PlayerFeet(FVector& Out, float& Yaw)
	{
		const AFGCharacterPlayer* Ch = LocalBody();
		if (!Ch) return false;
		Out = Ch->GetActorLocation() - FVector(0, 0, Ch->GetCapsuleComponent()->GetScaledCapsuleHalfHeight());
		Yaw = Ch->GetActorRotation().Yaw;
		return true;
	}

	void Toast(const FText& Message, bool bBad)
	{
		UE_LOG(LogGamesOMGDoggos, Log, TEXT("%s%s"), bBad ? TEXT("[refused] ") : TEXT(""), *Message.ToString());
		if (!GWindow.IsValid()) return;
		if (GOpen) GWindow->ShowStatus(Message, bBad);
		else GWindow->ShowToast(Message, bBad);
	}

	FString WhyNotKey(const FKey& K, uint32 Typed)
	{
		if (!K.IsValid() || K == EKeys::AnyKey || K.IsMouseButton() || K.IsModifierKey() || K.IsGamepadKey())
			return TEXT("That can't be the key. Pick one on the keyboard, like F6 or Insert.");
		if (IsTeleportsKey(K)) return K.GetDisplayName().ToString() + TEXT(" belongs to GamesOMG Teleport. Pick another, like F6 or Insert.");
		// the game's own: every letter, digit and sign, Tab, Enter, Esc and Space in its key maps, F11 for full screen. The arrows and
		// the keys that edit are in its text boxes
		static const FKey Taken[] = { EKeys::Enter, EKeys::Escape, EKeys::Tab, EKeys::SpaceBar, EKeys::BackSpace, EKeys::Delete, EKeys::F11, EKeys::Tilde, EKeys::Section,
			EKeys::Left, EKeys::Right, EKeys::Up, EKeys::Down };
		bool bTaken = Typed >= 32;
		for (const FKey& T : Taken) bTaken |= K == T;
		return bTaken ? FString(TEXT("The game uses that key, or types with it. Pick another, like F6 or Insert.")) : FString();
	}
}
