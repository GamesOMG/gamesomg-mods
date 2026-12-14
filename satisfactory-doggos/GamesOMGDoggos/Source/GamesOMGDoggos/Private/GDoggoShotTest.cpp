// Doggo Recall for Satisfactory: the window drawn offscreen, without the game, to look at before anyone plays it. Needs a renderer:
//   UnrealEditor-Cmd.exe <SML>\FactoryGame.uproject -ExecCmds="Automation RunTests GamesOMGDoggos.Shot;Quit" -unattended -RenderOffscreen -nosplash
// PNGs land in <SML>\Saved\GamesOMGDoggosShots. The starter project has no game assets: names are English, the font is the engine's.
#include "SGamesOMGDoggosWindow.h"

#include "GDoggoClient.h"
#include "GDoggoNames.h"
#include "GDoggos.h"

#include "Engine/TextureRenderTarget2D.h"
#include "ImageUtils.h"
#include "InputCoreTypes.h"
#include "Misc/AutomationTest.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "RenderingThread.h"
#include "Slate/WidgetRenderer.h"
#include "TextureResource.h"

#if WITH_DEV_AUTOMATION_TESTS

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FGamesOMGDoggosShotTest, "GamesOMGDoggos.Shot", EAutomationTestFlags::EditorContext | EAutomationTestFlags::EngineFilter)
IMPLEMENT_SIMPLE_AUTOMATION_TEST(FGamesOMGDoggosKeyTest, "GamesOMGDoggos.Keys", EAutomationTestFlags::EditorContext | EAutomationTestFlags::EngineFilter)

namespace
{
	bool DoggoShot(FAutomationTestBase& Test, const TSharedRef<SWidget>& Widget, const FString& Name, int32 W, int32 H)
	{
		FWidgetRenderer* R = new FWidgetRenderer(false, true);
		UTextureRenderTarget2D* RT = NewObject<UTextureRenderTarget2D>();
		RT->RenderTargetFormat = RTF_RGBA16f;
		RT->ClearColor = FLinearColor(0.10f, 0.127f, 0.09f, 1.f);   // a grey-green stand-in for the game behind it
		RT->InitAutoFormat(W, H);
		RT->UpdateResourceImmediate(true);
		RT->AddToRoot();
		for (int32 k = 0; k < 8; ++k) { R->DrawWidget(RT, Widget, FVector2D(W, H), 0.1f); FlushRenderingCommands(); }
		TArray<FLinearColor> Lin;
		const bool bRead = RT->GameThread_GetRenderTargetResource()->ReadLinearColorPixels(Lin, FReadSurfaceDataFlags(RCM_UNorm, CubeFace_MAX));
		RT->RemoveFromRoot();
		BeginCleanup(R);
		if (!bRead || Lin.Num() != W * H) { Test.AddError(TEXT("could not read the render back")); return false; }
		TArray<FColor> Px;
		Px.Reserve(Lin.Num());
		for (const FLinearColor& C : Lin) { FColor O = C.ToFColor(true); O.A = 255; Px.Add(O); }
		TArray64<uint8> Png;
		FImageUtils::PNGCompressImageArray(W, H, TArrayView64<const FColor>(Px.GetData(), Px.Num()), Png);
		const FString Path = FPaths::ProjectSavedDir() / TEXT("GamesOMGDoggosShots") / Name;
		const bool bSaved = FFileHelper::SaveArrayToFile(Png, *Path);
		Test.AddInfo(FString::Printf(TEXT("%s %s"), bSaved ? TEXT("wrote") : TEXT("could not write"), *FPaths::ConvertRelativePathToFull(Path)));
		return bSaved;
	}
}

bool FGamesOMGDoggosShotTest::RunTest(const FString&)
{
	if (!FApp::CanEverRender()) { AddError(TEXT("needs a renderer: run without -nullrhi")); return false; }
	const FVector Me = GDoggoNames::LocationOf(0);
	auto Dog = [&Me](int32 Id, const TCHAR* Name, double Dx, double Dy, double Dz)
	{
		FGamesOMGDoggo D;
		D.Id = FString::FromInt(Id); D.Name = Name; D.At = Me + FVector(Dx, Dy, Dz);
		return D;
	};
	TSharedRef<SGamesOMGDoggosWindow> W = SNew(SGamesOMGDoggosWindow);
	GDoggos::Forget();
	W->SetOpen(true);
	bool bOk = DoggoShot(*this, W, TEXT("0-no-answer-1080.png"), 1920, 1080);

	GDoggos::OnList({}, true, true);
	W->BuildRows(Me, true);
	bOk &= DoggoShot(*this, W, TEXT("1-none-1080.png"), 1920, 1080);

	GDoggos::OnList({ Dog(1, TEXT("Rex"), 120000, -40000, 900), Dog(2, TEXT(""), 2500, 800, 0), Dog(3, TEXT("Sir Barksalot the Third, keeper of berries"), 310000, 90000, 0),
		Dog(4, TEXT("Max"), 900, 300, 6200) }, true, true);
	W->BuildRows(Me, true);
	W->ShowStatus(FText::FromString(TEXT("Rex is here.")), false);
	bOk &= DoggoShot(*this, W, TEXT("2-four-1080.png"), 1920, 1080);
	W->ShowStatus(FText::FromString(TEXT("No room here. It needs floor within 4 m of you, level with you, in sight and away from an edge. Rex stays where it is.")), true);
	bOk &= DoggoShot(*this, W, TEXT("3-refused-1440.png"), 2560, 1440);

	W->StatusUntil = 0;
	GDoggoClient::ChangeKey([](const FText&, bool) {});
	bOk &= DoggoShot(*this, W, TEXT("4-change-key-1080.png"), 1920, 1080);
	GDoggoClient::CancelChange();

	TArray<FGamesOMGDoggo> Many;
	for (int32 i = 0; i < 40; ++i) Many.Add(Dog(i, *FString::Printf(TEXT("Doggo %d"), i), 1000.0 * i * i, 700.0 * i, 0));
	GDoggos::OnList(Many, true, true);
	W->BuildRows(Me, true);
	bOk &= DoggoShot(*this, W, TEXT("5-forty-720.png"), 1280, 720);
	GDoggos::Forget();
	return bOk;
}

bool FGamesOMGDoggosKeyTest::RunTest(const FString&)
{
	auto Yes = [this](const FKey& K) { TestEqual(K.ToString(), GDoggoClient::WhyNotKey(K, 0), FString()); };
	auto No = [this](const FKey& K, uint32 Typed) { TestFalse(K.ToString() + TEXT(" is refused"), GDoggoClient::WhyNotKey(K, Typed).IsEmpty()); };
	for (const FKey& K : { EKeys::F1, EKeys::F2, EKeys::F3, EKeys::F4, EKeys::F5, EKeys::F6, EKeys::F7, EKeys::F8, EKeys::F12, EKeys::Insert, EKeys::Home, EKeys::End, EKeys::PageUp, EKeys::PageDown, EKeys::Pause }) Yes(K);
	No(EKeys::F9, 0); No(EKeys::F10, 0); No(EKeys::F11, 0);
	No(EKeys::E, 'e'); No(EKeys::One, '1'); No(EKeys::SpaceBar, ' '); No(EKeys::Tab, 9); No(EKeys::Enter, 13); No(EKeys::Escape, 27);
	No(EKeys::Tilde, 0); No(EKeys::Up, 0); No(EKeys::LeftMouseButton, 0); No(EKeys::LeftShift, 0); No(EKeys::Gamepad_FaceButton_Top, 0); No(EKeys::Invalid, 0);
	TestEqual(TEXT("the key it comes with"), GDoggoClient::Key().ToString(), FString(TEXT("F8")));
	return true;
}

#endif
