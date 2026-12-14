#include "SGamesOMGDoggosWindow.h"

#include "GDoggoClient.h"
#include "GDoggoText.h"
#include "GDoggoTheme.h"
#include "GDoggos.h"
#include "GamesOMGDoggosModule.h"

#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SDPIScaler.h"
#include "Widgets/Layout/SScrollBox.h"
#include "Widgets/Layout/SSpacer.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

using namespace GDoggoTheme;

namespace
{
	constexpr float RowH = 32, RowTopH = 28, WindowW = 360, ListMaxH = 560;   // at 1080p, as GamesOMG Teleport's panel

	FText Tx(const TCHAR* S) { return FText::FromString(S); }
	FText Tx(const FString& S) { return FText::FromString(S); }

	TSharedRef<STextBlock> Txt(const TAttribute<FText>& T, float Px, bool bBold, const TAttribute<FSlateColor>& C = FSlateColor::UseForeground())
	{
		return SNew(STextBlock).Text(T).Font(Font(Px, bBold)).ColorAndOpacity(C);
	}

	TSharedRef<SWidget> Img(const FSlateBrush* B, float Size, const TAttribute<FSlateColor>& C = FSlateColor::UseForeground())
	{
		return SNew(SBox).WidthOverride(Size).HeightOverride(Size)[ SNew(SImage).Image(B).ColorAndOpacity(C) ];
	}

	/** Something to click: a plate, another under the mouse, another while it's off */
	class SGDoggoHit : public SCompoundWidget
	{
	public:
		SLATE_BEGIN_ARGS(SGDoggoHit) : _Normal(nullptr), _Hover(nullptr), _Off(nullptr), _Fg(FSlateColor::UseForeground()) {}
			SLATE_DEFAULT_SLOT(FArguments, Content)
			SLATE_ARGUMENT(const FSlateBrush*, Normal)
			SLATE_ARGUMENT(const FSlateBrush*, Hover)
			SLATE_ARGUMENT(const FSlateBrush*, Off)
			SLATE_ARGUMENT(FSlateColor, Fg)
			SLATE_EVENT(FSimpleDelegate, OnClick)
		SLATE_END_ARGS()

		void Construct(const FArguments& A)
		{
			Normal = A._Normal; Hover = A._Hover; Off = A._Off; Fg = A._Fg; OnClick = A._OnClick;
			ChildSlot
			[
				SNew(SBorder).Padding(FMargin(0))
				.BorderImage_Lambda([this]() { return !IsEnabled() && Off ? Off : IsEnabled() && IsHovered() && Hover ? Hover : Normal ? Normal : None(); })
				.ForegroundColor_Lambda([this]() { return !IsEnabled() ? FSlateColor(Muted) : IsHovered() ? FSlateColor(Ink) : Fg; })
				[ A._Content.Widget ]
			];
		}

		virtual FReply OnMouseButtonDoubleClick(const FGeometry& G, const FPointerEvent& E) override { return OnMouseButtonDown(G, E); }
		virtual FReply OnMouseButtonDown(const FGeometry&, const FPointerEvent& E) override
		{
			if (!IsEnabled() || E.GetEffectingButton() != EKeys::LeftMouseButton) return FReply::Unhandled();
			OnClick.ExecuteIfBound();
			return FReply::Handled();
		}

	private:
		const FSlateBrush *Normal = nullptr, *Hover = nullptr, *Off = nullptr;
		FSlateColor Fg;
		FSimpleDelegate OnClick;
	};
}

void SGamesOMGDoggosWindow::Construct(const FArguments&)
{
	SetVisibility(EVisibility::SelfHitTestInvisible);

	const TSharedRef<SWidget> Header = SNew(SHorizontalBox)
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)[ Img(Mark(), 32, FSlateColor(FLinearColor::White)) ]
		+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center).Padding(FMargin(10, 0, 6, 0))
		[ Txt(Tx(FGamesOMGDoggosModule::DisplayName()), 19, true, Ink) ]
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
		[
			SNew(SBox).WidthOverride(34).HeightOverride(34)
			.ToolTipText_Lambda([]() { return Tx(GDoggoNames::GameText(TEXT("Gamepads_UI"), TEXT("GamepadHints/aCommon/Close"), TEXT("Close")).ToString() + TEXT(" (Esc)")); })
			[
				SNew(SGDoggoHit).Hover(Plate(Raised, 8)).Fg(FSlateColor(Muted))
				.OnClick_Lambda([this]() { Later([]() { GDoggoClient::CloseWindow(); }); })
				[ SNew(SBox).HAlign(HAlign_Center).VAlign(VAlign_Center)[ Img(Icon(EGDoggoIcon::Close), 18) ] ]
			]
		];

	const TSharedRef<SWidget> Footer = SNew(SVerticalBox)
		+ SVerticalBox::Slot().AutoHeight()
		[
			SNew(SBox).Padding(FMargin(0, 8, 0, 0))
			.Visibility_Lambda([this]() { return FPlatformTime::Seconds() < StatusUntil ? EVisibility::Visible : EVisibility::Collapsed; })
			[
				SNew(STextBlock).Font(Font(13)).AutoWrapText(true).Text_Lambda([this]() { return Status; })
				.ColorAndOpacity_Lambda([this]() { return FSlateColor(bStatusBad ? BadText : Good); })
			]
		]
		+ SVerticalBox::Slot().AutoHeight().Padding(FMargin(0, 8, 0, 0))
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
			[
				SNew(SBox).HeightOverride(18).VAlign(VAlign_Center).Visibility_Lambda([]() { return GDoggoClient::IsChangingKey() ? EVisibility::Collapsed : EVisibility::Visible; })
				[
					SNew(SBorder).BorderImage(Plate(Raised, 4)).Padding(FMargin(6, 0)).VAlign(VAlign_Center)
					[ Txt(TAttribute<FText>::CreateLambda([]() { return GDoggoClient::Key().GetDisplayName(); }), 11, true, Ink) ]
				]
			]
			+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center).Padding(FMargin(6, 0, 6, 0))
			[
				SNew(STextBlock).Font(Font(12)).AutoWrapText(true)
				.Text_Lambda([]() { return Tx(GDoggoClient::IsChangingKey() ? TEXT("Press the new key. Esc cancels.") : TEXT("opens and closes this")); })
				.ColorAndOpacity_Lambda([]() { return FSlateColor(GDoggoClient::IsChangingKey() ? Blue : Muted); })
			]
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
			[
				SNew(SBox).WidthOverride(GDoggoText::BringW).HeightOverride(26)
				[
					SNew(SGDoggoHit).IsEnabled_Lambda([]() { return !GDoggoClient::IsChangingKey(); })
					.Normal(Plate(Raised, 6)).Hover(Plate(Hex(0x2a313c), 6)).Off(Plate(Surface, 6)).Fg(FSlateColor(Ink))
					.OnClick_Lambda([this]() { Later([this]()
					{
						StatusUntil = 0;
						GDoggoClient::ChangeKey([this](const FText& Said, bool bBad) { ShowStatus(Said, bBad); });
					}); })
					[ SNew(SBox).HAlign(HAlign_Center).VAlign(VAlign_Center)[ Txt(Tx(TEXT("Change key")), 12.5f, false) ] ]
				]
			]
		];

	ChildSlot
	[
		SNew(SDPIScaler).DPIScale_Lambda([this]() { return Scale; }).Visibility(EVisibility::SelfHitTestInvisible)
		[
			SNew(SOverlay).Visibility(EVisibility::SelfHitTestInvisible)
			// under the place of GamesOMG Teleport's own line, so two at once can both be read
			+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Top).Padding(FMargin(0, 144, 0, 0))
			[
				SAssignNew(ToastBox, SBorder).Visibility(EVisibility::Collapsed)
				.BorderImage(PlateLined(Alpha(GDoggoTheme::Panel, .96f), 10, GDoggoTheme::Line, 1)).Padding(FMargin(12, 8, 16, 8))
				[
					SNew(SHorizontalBox)
					+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(FMargin(0, 0, 10, 0))[ Img(Mark(), 22, FSlateColor(FLinearColor::White)) ]
					+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)[ SAssignNew(ToastText, STextBlock).Font(Font(14.5f)).ColorAndOpacity(Ink) ]
				]
			]
			+ SOverlay::Slot().HAlign(HAlign_Right).VAlign(VAlign_Center).Padding(16)
			[
				SAssignNew(Holder, SBox).WidthOverride(WindowW).Visibility(EVisibility::Collapsed)
				[
					SNew(SBorder).BorderImage(Plate(Alpha(GDoggoTheme::Panel, .96f), 14)).Padding(0)
					[
						SNew(SOverlay)
						+ SOverlay::Slot().VAlign(VAlign_Top).Padding(FMargin(14, 0))
						[ SNew(SBox).HeightOverride(2.5f)[ SNew(SImage).Image(Plate(Orange, 0)) ] ]
						+ SOverlay::Slot().Padding(FMargin(16, 14))
						[
							SNew(SVerticalBox)
							+ SVerticalBox::Slot().AutoHeight()[ Header ]
							+ SVerticalBox::Slot().AutoHeight().Padding(FMargin(0, 12, 0, 0))[ SAssignNew(List, SBox).MaxDesiredHeight(ListMaxH) ]
							+ SVerticalBox::Slot().AutoHeight()[ Footer ]
						]
					]
				]
			]
		]
	];
}

TSharedPtr<SWidget> SGamesOMGDoggosWindow::GetFocusTarget() { return AsShared(); }

void SGamesOMGDoggosWindow::Tick(const FGeometry& AllottedGeometry, const double InCurrentTime, const float InDeltaTime)
{
	SCompoundWidget::Tick(AllottedGeometry, InCurrentTime, InDeltaTime);
	// screen height / 1080, whatever the game's own UI scale makes of 1080
	const float Outer = FMath::Max(AllottedGeometry.Scale, 0.01f);
	Scale = FMath::Clamp(AllottedGeometry.GetLocalSize().Y * AllottedGeometry.Scale / 1080.f, .7f, 3.f) / Outer;
	if (Pending)
	{
		const TFunction<void()> Act = MoveTemp(Pending);
		Pending = nullptr;
		Act();
	}
}

void SGamesOMGDoggosWindow::SetOpen(bool bOpen)
{
	Holder->SetVisibility(bOpen ? EVisibility::Visible : EVisibility::Collapsed);
	StatusUntil = 0;
	if (!bOpen) return;
	ToastBox->SetVisibility(EVisibility::Collapsed);
	Rebuild();
}

void SGamesOMGDoggosWindow::Rebuild()
{
	FVector Me = FVector::ZeroVector;
	float Yaw = 0;
	const bool bMe = GDoggoClient::PlayerFeet(Me, Yaw);
	BuildRows(Me, bMe);
}

void SGamesOMGDoggosWindow::BuildRows(const FVector& Me, bool bMe)
{
	const TArray<FGamesOMGDoggo>& Dogs = GDoggos::List();
	if (Dogs.Num() == 0)
	{
		const TCHAR* Why = GDoggos::HasList() ? TEXT("No tamed doggos in this world yet.")
			: GDoggos::CanAsk() ? TEXT("Looking for your doggos…") : TEXT("Whoever runs this world hasn't got this mod, so there's no list.");
		List->SetContent(SNew(SBox).Padding(FMargin(0, 4, 0, 8))[ SNew(STextBlock).Font(Font(14)).ColorAndOpacity(Muted).AutoWrapText(true).Text(Tx(Why)) ]);
		return;
	}
	TSharedRef<SScrollBox> Box = SNew(SScrollBox);
	for (const int32 i : GDoggoText::Order(Dogs, FString(), Me, bMe)) Box->AddSlot()[ Row(Dogs[i], Me, bMe) ];
	List->SetContent(Box);
}

TSharedRef<SWidget> SGamesOMGDoggosWindow::Row(const FGamesOMGDoggo& D, const FVector& Me, bool bMe)
{
	const FSlateFontInfo NameFont = Font(15), SmallFont = Font(12);
	const GDoggoRows::FLook Look = GDoggoText::Look(D, Me, bMe,
		[&NameFont](const FString& S) { return Measure(S, NameFont); }, [&SmallFont](const FString& S) { return Measure(S, SmallFont); });
	const bool bUnder = !Look.Under.IsEmpty();
	const FString Id = D.Id;

	TSharedRef<SVerticalBox> Lines = SNew(SVerticalBox)
		+ SVerticalBox::Slot().AutoHeight()
		[
			SNew(SBox).MinDesiredHeight(bUnder ? RowTopH : RowH)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(FMargin(10, 0, 10, 0))
				[
					SNew(SBox).WidthOverride(16).HeightOverride(16).HAlign(HAlign_Center).VAlign(VAlign_Center)
					[ SNew(SBox).WidthOverride(9).HeightOverride(9)[ SNew(SImage).Image(Plate(Good, 4.5f)) ] ]
				]
				+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
				[ SNew(STextBlock).Text(Tx(GDoggoText::NameOf(D))).Font(NameFont).ColorAndOpacity(Ink).WrapTextAt(Look.NameW).WrappingPolicy(ETextWrappingPolicy::AllowPerCharacterWrapping) ]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(FMargin(GDoggoRows::SideGapL, 0, GDoggoRows::SideGapR, 0))[ Txt(Tx(Look.Side), 12, false, Muted) ]
			]
		];
	if (bUnder)
		Lines->AddSlot().AutoHeight().Padding(FMargin(GDoggoText::LeadW, 0, GDoggoRows::UnderR, 6))
			[
				SNew(STextBlock).Text(Tx(Look.Under)).Font(SmallFont).ColorAndOpacity(Muted).WrapTextAt(Look.UnderW)
				.WrappingPolicy(ETextWrappingPolicy::AllowPerCharacterWrapping)
			];

	return SNew(SHorizontalBox)
		+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)[ Lines ]
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(FMargin(0, 0, GDoggoText::BringGap, 0))
		[
			SNew(SBox).WidthOverride(GDoggoText::BringW).HeightOverride(26)
			.ToolTipText(Tx(TEXT("Puts it on the ground beside you. It can walk off again: bring it somewhere flat or walled")))
			[
				SNew(SGDoggoHit).IsEnabled_Lambda([]() { return !GDoggos::IsBringing(); })
				.Normal(Plate(Raised, 6)).Hover(Plate(Hex(0x2a313c), 6)).Off(Plate(Surface, 6)).Fg(FSlateColor(Ink))
				.OnClick_Lambda([this, Id]() { Later([Id]() { GDoggos::BringHere(Id); }); })
				[ SNew(SBox).HAlign(HAlign_Center).VAlign(VAlign_Center)[ Txt(Tx(GDoggoText::Bring()), 12.5f, false) ] ]
			]
		];
}

void SGamesOMGDoggosWindow::ShowStatus(const FText& Message, bool bBad)
{
	Status = Message;
	bStatusBad = bBad;
	StatusUntil = FPlatformTime::Seconds() + (bBad ? 6.0 : 4.0);
}

void SGamesOMGDoggosWindow::ShowToast(const FText& Message, bool bBad)
{
	ToastText->SetText(Message);
	ToastText->SetColorAndOpacity(bBad ? BadText : Ink);
	ToastBox->SetVisibility(EVisibility::HitTestInvisible);
	if (ToastTimer.IsValid()) UnRegisterActiveTimer(ToastTimer.ToSharedRef());
	ToastTimer = RegisterActiveTimer(bBad ? 6.f : 4.f, FWidgetActiveTimerDelegate::CreateLambda([this](double, float)
	{
		ToastBox->SetVisibility(EVisibility::Collapsed);
		ToastTimer.Reset();
		return EActiveTimerReturnType::Stop;
	}));
}
