// Verdict (survey build only; pure C#, tests/ checks it): what one measured landing means for the map's button.
// Jason 2026-11-28 16:15: danger "is no reason to not have the tp command, people should just be warned … color code them,
// and have a legend on what the danger is or whats required". So only two things take the button away: a landing that
// kills you, and one with no ground. Everything else keeps it, coloured:
//   green  solid landing, nothing hostile close
//   amber  solid landing, enemies close (the card names them)
//   red    the landing itself is risky: in water, no walking route away, the walkable ground stops short of the pin (or
//          no path to it), or the walk is long. "Walkable" = the game's navigation mesh, so the words say what was
//          measured, never "you can't" (11-29; survey.py words it the same)
//   none   no button: no ground (refused, not grounded, dropped, slid off), the game's fall-death zone, or on the pin itself
// gamesomg-site tools/lord-of-undead-map/tp/survey.py reads the same columns and decides the same way (the site's copy is
// the one the map shows; this one lets a sitting read the verdict live and picks between a pin's candidate spots).
using System.Collections.Generic;
using System.Globalization;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal enum Danger { Green = 0, Amber = 1, Red = 2, None = 3 }

    internal sealed class Reading
    {
        public bool Refused, Grounded, DeathFall, InDeathBox, InWater, WalkOut;
        public bool Entrance;            // a cave's mouth: the walk in is the point, so a long one is no warning
        public float Drop, Drift, PathM, ReachM, PinM;
        public string Path = "none";     // complete / partial / invalid / none / no navmesh here / no navmesh near the pin
        public int Hostiles;
    }

    internal static class Verdict
    {
        public const float DropMax = 1.5f, DriftMax = 3f, ReachMax = 4.5f, LongWalk = 25f, OnPin = 1.5f;

        public static string Name(Danger d) => d == Danger.Green ? "green" : d == Danger.Amber ? "amber" : d == Danger.Red ? "red" : "none";

        public static Danger Of(Reading r, out string why)
        {
            var none = new List<string>();
            if (r.Refused) none.Add("no walkable ground there");
            else
            {
                if (!r.Grounded) none.Add("not on the ground");
                if (r.Drop >= DropMax) none.Add("dropped " + M(r.Drop));
                if (r.Drift >= DriftMax) none.Add("slid " + M(r.Drift) + " off the spot");
                if (r.DeathFall || r.InDeathBox) none.Add("the game's fall-death zone");
                if (r.PinM < OnPin) none.Add("on top of the pin");
            }
            if (none.Count > 0) { why = string.Join("; ", none); return Danger.None; }
            var red = new List<string>();
            if (r.InWater) red.Add("in water");
            if (!r.WalkOut) red.Add("no walking route away from the landing");
            bool reach = (r.Path == "complete" || r.Path == "partial") && r.ReachM <= ReachMax;
            if (!reach) red.Add(r.Path == "complete" || r.Path == "partial"
                ? "the walkable ground stops " + M(r.ReachM) + " short of it"
                : "no walking path to it");
            else if (r.PathM > LongWalk && !r.Entrance) red.Add("a long walk to it (" + M(r.PathM) + ")");
            if (red.Count > 0) { why = string.Join("; ", red); return Danger.Red; }
            if (r.Hostiles > 0) { why = "enemies close"; return Danger.Amber; }
            why = "";
            return Danger.Green;
        }

        static string M(float v) => v.ToString("0", CultureInfo.InvariantCulture) + " m";
    }
}
