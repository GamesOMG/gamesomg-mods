// Doggo Recall for Satisfactory: the one window, drawn with Slate in GamesOMG Teleport's look (its colours, sizes and font).
//   header    gear-G mark · the mod's name · Close
//   rows      every tamed doggo, nearest first: name · how far [Bring here], its region under the name
//   footer    what just happened, then the key and Change key
#pragma once

#include "CoreMinimal.h"
#include "Widgets/SCompoundWidget.h"

struct FGamesOMGDoggo;
class SBorder;
class SBox;
class STextBlock;

class SGamesOMGDoggosWindow : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SGamesOMGDoggosWindow) {}
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);
	virtual void Tick(const FGeometry& AllottedGeometry, const double InCurrentTime, const float InDeltaTime) override;
	virtual bool SupportsKeyboardFocus() const override { return true; }

	void SetOpen(bool bOpen);
	void Rebuild();
	void ShowStatus(const FText& Message, bool bBad);
	void ShowToast(const FText& Message, bool bBad);
	TSharedPtr<SWidget> GetFocusTarget();

private:
	friend class FGamesOMGDoggosShotTest;   // the window drawn without the game (GDoggoShotTest.cpp)
	TSharedRef<SWidget> Row(const FGamesOMGDoggo& D, const FVector& Me, bool bMe);
	void BuildRows(const FVector& Me, bool bMe);
	void Later(TFunction<void()> Act) { Pending = MoveTemp(Act); }

	TSharedPtr<SBorder> ToastBox;
	TSharedPtr<STextBlock> ToastText;
	TSharedPtr<SBox> Holder, List;
	TSharedPtr<FActiveTimerHandle> ToastTimer;
	TFunction<void()> Pending;   // what a click asked for, done on the next tick: the click's own widget may go with it
	FText Status;
	bool bStatusBad = false;
	double StatusUntil = 0;
	float Scale = 1.f;
};
