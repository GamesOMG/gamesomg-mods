// What GOMGClient.cpp's line functions call, for tests.cpp: a request and a message are written down instead of sent.
#pragma once
inline double GNow = 1000;
struct FPlatformTime { static double Seconds() { return GNow; } };
namespace
{
	struct FSent { int32 N = 0; FVector Target = FVector(0, 0, 0); bool bHint = false; FVector Hint = FVector(0, 0, 0); uint8 Flags = 0; FString Label, After, Said; bool bHurts = false; };
	FSent Sent;
	void Send(const FVector& Target, const FVector* Hint, uint8 Flags, const FText& Label, const FString& After = FString(), const FGOMGHurtDef& Hurt = { "", 0, 0, 0 })
	{
		++Sent.N; Sent.Target = Target; Sent.bHint = Hint != nullptr; if (Hint) Sent.Hint = *Hint;
		Sent.Flags = Flags; Sent.Label = Label.ToString(); Sent.After = After; Sent.bHurts = (Hurt.What & GOMGHurts::Harm) != 0;
	}
}
namespace GOMGClient
{
	inline float ToastFor = 0; inline bool bToastRed = false;
	inline void Toast(const FText& T, bool = false, float Seconds = 0, bool bHurts = false) { Sent.Said = T.ToString(); ToastFor = Seconds; bToastRed = bHurts; }
	inline FText LastStatus() { return FText::FromString(Sent.Said); }
	struct FAfterCover { FString Said, Rest; double At = 0; bool bHurts = false; };
	inline FAfterCover GAfterCover;
	inline FString NameNear(const FVector& At, double) { return At.Z == 12300.0 ? FString(TEXT("Iron Ore, Grass Fields")) : FString(); }
}
