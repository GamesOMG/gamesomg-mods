// GamesOMG Teleport for Satisfactory: nothing hurts you while a teleport holds you, nor for five seconds after. No engine in here: the
// offline tests run this file.
// While the destination loads you hang over it and can't move: whatever lives there had a free go at you (14 Dec 2026, at a Hard Drive: dead
// before the first step). So where damage comes in, the server asks this list whether you're covered.
// It's a list of times and nothing else. Nothing is switched on at your character, so nothing can be left on, and God Mode, yours or
// anybody's, isn't touched. Every cover ends by itself, whatever happens to the trip. Times are the world's own seconds, which stand
// still with the game paused.
#pragma once

#include "CoreMinimal.h"

namespace GOMGShield
{
	constexpr double After = 5.0;       // seconds after you've landed
	constexpr double Slack = 0.5;       // and what the way to your screen takes: you read "5 seconds" a little later than we count
	constexpr double AgainIn = 60.0;    // land again sooner than this and it's Short: a way out of a fight, not a way through one
	constexpr double Short = 1.0;
	constexpr double Renew = 10.0;      // while held: so far ahead, renewed ten times a second. Nobody renews it any more: it runs out
	constexpr double Moved = 1000.0;    // cm. A trip to where you stand is no trip

	/**
	 * How long nothing can hurt you goes to those who ask for it (GOMGFlags::AsksCover), before the landing itself: the landing's own message
	 * once more, with the request's number below zero and the seconds in Where.X. So the message stays as it was in 1.0.0, and every
	 * version gets along with every other: an old server never sends it, an old game never asks.
	 */
	inline int32 NumberFor(int32 RequestId) { return -RequestId; }

	template <typename TWho>
	class TList
	{
	public:
		/** Held at the destination. Again on every tick of the hold */
		void Hold(const TWho& Who, double Now) { One(Who, Now).Until = Now + Renew; }

		/** Set down. How many seconds you've got now: 5, 1 when the last five began less than a minute ago, none when you haven't moved */
		double Land(const TWho& Who, double Now, double MovedBy)
		{
			FOne& O = One(Who, Now);
			if (MovedBy < Moved) { O.Until = Now; return 0; }
			const bool bFull = Now - O.Full >= AgainIn || Now < O.Full;
			if (bFull) O.Full = Now;
			O.Until = Now + (bFull ? After + Slack : Short);
			return bFull ? After : Short;
		}

		/** No trip after all, or nobody there any more: over at once */
		void End(const TWho& Who, double Now) { for (FOne& O : List) if (O.Who == Who && O.Until > Now) O.Until = Now; }

		bool Covers(const TWho& Who, double Now) const
		{
			for (const FOne& O : List) if (O.Who == Who) return Now < O.Until && O.Until - Now <= Renew;
			return false;
		}

		void Clear() { List.Reset(); }
		int32 Num() const { return List.Num(); }

	private:
		struct FOne { TWho Who; double Until = 0; double Full = -1e9; };
		TArray<FOne> List;

		FOne& One(const TWho& Who, double Now)
		{
			// the ones that are long over go when the next one comes
			List.RemoveAll([&](const FOne& O) { return !(O.Who == Who) && O.Until < Now && Now - O.Full >= AgainIn; });
			for (FOne& O : List) if (O.Who == Who) return O;
			FOne New;
			New.Who = Who;
			List.Add(New);
			return List[List.Num() - 1];
		}
	};
}
