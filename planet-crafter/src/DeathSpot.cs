// GamesOMG Teleport 0.3.6: back to where you died, once. The mod keeps the last spot you died at in each save (PlaceStore), and
// this file works out where to set you down: beside the canister with your things when the game left one, never on it; else
// beside the spot itself. Nobody has to land where they fell: under the world, in acid, at the foot of a shaft nothing can
// stand in. Then it is the nearest safe ground that is open to the spot, or nothing: no move, and the death is kept.
// "Open to" is what keeps it out of sealed pockets: there is a clear line from the spot, straight or first up and then
// across, to where you'd stand. No Unity here: DeathGround.cs answers for the game's world, tests/Polish036.cs for small
// made-up ones.
using System;
using System.Collections.Generic;

namespace GamesOMG.PlanetCrafterTeleport
{
    internal sealed class DeathSpot
    {
        public string World = "";
        public float X, Y, Z;          // where your feet were
        public bool HasThings;         // the game left your things in a canister (its "drop some items" setting only)
        public float TX, TY, TZ;       // where that lies

        // how far a spot is from the death, or from the things if they're closer
        public float Distance(float x, float y, float z)
        {
            float d = Far(X - x, Y - y, Z - z);
            return HasThings ? Math.Min(d, Far(TX - x, TY - y, TZ - z)) : d;
        }

        private static float Far(float x, float y, float z) => (float)Math.Sqrt(x * x + y * y + z * z);
    }

    // gone back on foot counts as gone back: else Return would keep leading to a spot you have already been to. Someone who
    // comes round right beside where they died isn't there yet: half the way closer than that, at most 6 m from it
    internal sealed class WalkBack
    {
        public const float Near = 6f;
        private DeathSpot of;
        private float reach;

        public bool Check(DeathSpot death, float x, float y, float z)
        {
            if (death == null) { of = null; return false; }
            float d = death.Distance(x, y, z);
            if (death != of) { of = death; reach = Math.Min(Near, d / 2); return false; }
            return d <= reach;
        }
    }

    internal readonly struct Spot3
    {
        public readonly float X, Y, Z;
        public Spot3(float x, float y, float z) { X = x; Y = y; Z = z; }
        public Spot3 Up(float by) => new Spot3(X, Y + by, Z);
        public float Flat(Spot3 o) => (float)Math.Sqrt((X - o.X) * (X - o.X) + (Z - o.Z) * (Z - o.Z));
        public float Far(Spot3 o) => (float)Math.Sqrt((X - o.X) * (X - o.X) + (Y - o.Y) * (Y - o.Y) + (Z - o.Z) * (Z - o.Z));
    }

    // what the search asks of the world
    internal interface IDeathGround
    {
        bool Below(Spot3 from, out float ground);     // the first ground under a spot, a long way down
        bool Above(Spot3 from, out float ground);     // the closest ground over it: you had dropped out of the world
        bool Open(Spot3 a, Spot3 b);                  // nothing solid in the line between them
        // the mod's own landing check from that height down, and nothing there that would hurt you: where you'd stand
        bool Stand(Spot3 from, out Spot3 at);
        // the same once more with the world as it will be with you there (rocks and floors change by distance), and its sectors
        bool Sure(Spot3 at, out Spot3 final);
    }

    internal sealed class DeathLanding
    {
        public Spot3 At, Goal;       // where you stand, and what it is beside: your things, or the ground where you died
        public bool Beside;          // right there; else the nearest safe ground, this far from it:
        public float Away;
    }

    internal static class DeathSearch
    {
        public const float Beside = 1.7f;                     // from the middle of the canister: next to it, clear of it
        public const float Step = 2.5f;                       // "right there" is about level with it
        public const float NearReach = 12f, FarReach = 45f;   // how far round the spot each go looks (and what has to be loaded)
        private const float Chest = 1f;
        private const int Angles = 12, SureMax = 12;
        private static readonly float[] Near = { Beside, 2.4f, 3.2f, 4.5f, 6f, 8f, 11f };
        private static readonly float[] Far = { 15f, 20f, 26f, 33f, 42f };
        private static readonly float[] Lifts = { 1f, 13f, 25f, 37f };   // a landing check looks about 13 m down

        // the ground it happened on: under your things, under where you died, or over it if you had dropped out of the world
        public static bool Goal(IDeathGround world, DeathSpot death, out Spot3 goal)
        {
            goal = death.HasThings ? new Spot3(death.TX, death.TY, death.TZ) : new Spot3(death.X, death.Y, death.Z);
            if (death.HasThings) return true;
            if (!world.Below(goal.Up(.5f), out float ground) && !world.Above(goal, out ground)) return false;
            goal = new Spot3(goal.X, ground, goal.Z);
            return true;
        }

        // far: the second go, once the sectors that far round have loaded. Null: no safe spot.
        public static DeathLanding Find(IDeathGround world, DeathSpot death, bool far)
        {
            if (!Goal(world, death, out var goal)) return null;
            // round it, the side you died on first: you stood there
            double from = death.HasThings ? Math.Atan2(death.Z - goal.Z, death.X - goal.X) : 0;
            foreach (float ring in Near)
            {
                for (int k = 0; k < Angles; k++)
                    if (world.Stand(Round(goal, ring, from, k).Up(1f), out var at) && RightThere(world, goal, at) && Keep(world, goal, at, out var done)
                        && RightThere(world, goal, done))
                        return new DeathLanding { At = done, Goal = goal, Beside = true, Away = done.Flat(goal) };
                // nothing of yours to stand on, and no room beside it (a narrow passage): the spot itself
                if (ring == Near[1] && !death.HasThings && world.Stand(goal.Up(1f), out var on) && Math.Abs(on.Y - goal.Y) <= Step && world.Sure(on, out on))
                    return new DeathLanding { At = on, Goal = goal, Beside = true };
            }
            // the nearest safe ground: from higher up too, as long as the way up is clear
            var spots = new List<Spot3>();
            var rings = new List<float>(Near);
            if (far) rings.AddRange(Far);
            foreach (float lift in Lifts)
            {
                if (lift > Lifts[0] && !world.Open(goal.Up(Chest), goal.Up(lift + Chest))) break;
                foreach (float ring in rings)
                    for (int k = 0; k < Angles; k++)
                        if (world.Stand(Round(goal, ring, from, k).Up(lift), out var at) && at.Flat(goal) >= Beside * .9f
                            && world.Open(goal.Up(lift + Chest), at.Up(Chest))) spots.Add(at);
            }
            spots.Sort((a, b) => a.Far(goal).CompareTo(b.Far(goal)));
            for (int i = 0; i < spots.Count && i < SureMax; i++)
                if (Keep(world, goal, spots[i], out var done)) return new DeathLanding { At = done, Goal = goal, Away = done.Far(goal) };
            return null;
        }

        private static Spot3 Round(Spot3 goal, float ring, double from, int k)
        {
            // 0, 1, -1, 2, -2 …: the closest directions to the first one come first
            double a = from + (k % 2 == 1 ? (k + 1) / 2 : -k / 2) * 2 * Math.PI / Angles;
            return new Spot3(goal.X + ring * (float)Math.Cos(a), goal.Y, goal.Z + ring * (float)Math.Sin(a));
        }

        private static bool RightThere(IDeathGround world, Spot3 goal, Spot3 at) =>
            Math.Abs(at.Y - goal.Y) <= Step && at.Flat(goal) >= Beside * .9f && world.Open(goal.Up(Chest), at.Up(Chest));

        private static bool Keep(IDeathGround world, Spot3 goal, Spot3 at, out Spot3 done) => world.Sure(at, out done) && done.Flat(goal) >= Beside * .9f;
    }
}
