// SurveyList (survey build only; pure C#, tests/ checks it): the pins the survey stands on, in the order it goes.
// data/survey-list.tsv, written by gamesomg-site tools/lord-of-undead-map/tp/rerun.py: places.tsv's twelve columns (the
// planned landing, then the pin), then
//   plan    planned   the planned landing, then the walkable spot nearest the pin if that one is not green or amber
//           entrance  a cave: the mouth of it (where the walking path from inside to the surface first sees the sky),
//                     then the nearest walkable spot, then the planned one
//           rim       a pin down a fall-death pit: the nearest walkable spot outside every fall-death box, nothing else
//           cave      (12-01 walk list) a cave: the floor beside the pin on its own level first, then the mouth, the
//                     nearest walkable spot, the planned one. Every "planned" pin also tries that floor last
//           try       (12-13, tp/three.py) a list of spots, tried in that order; each is a landing the release would carry,
//                     so a floor the NavMesh does not cover is allowed, as for a surveyed place
//   aux     x y z     entrance / cave: the surface pin the path walks out to (the place pin of the same name)
// The order is the order of the file: the re-run pins first, then every other pin.
using System;
using System.Collections.Generic;
using System.IO;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal sealed class SurveyPin
    {
        public Place P;
        public string Plan;
        public List<TpTarget> Spots;     // plan "try": the /tp lines to stand on, in order
        public float[] Aux;              // null, or x y z
    }

    internal static class SurveyList
    {
        public static readonly string[] Plans = { "planned", "entrance", "rim", "cave", "try" };

        public static List<SurveyPin> Parse(TextReader r)
        {
            var list = new List<SurveyPin>();
            string line;
            int n = 0;
            while ((line = r.ReadLine()) != null)
            {
                if (line.Length == 0 || line[0] == '#') continue;
                var c = line.Split('\t');
                if (c.Length < 13) throw new FormatException("survey-list line " + (n + 1) + ": " + c.Length + " columns, want 13 or 16");
                var s = new SurveyPin { P = Places.FromColumns(c, n++), Plan = c[12] };
                if (Array.IndexOf(Plans, s.Plan) < 0) throw new FormatException("survey-list " + c[0] + ": plan \"" + s.Plan + "\"");
                if (s.Plan == "try")
                {
                    s.Spots = new List<TpTarget>();
                    foreach (var q in (c.Length > 13 ? c[13] : "").Split(';'))
                        s.Spots.Add(TpLine.TryParse("/tp " + q, out var t) && t.Y.HasValue ? t : throw new FormatException("survey-list " + c[0] + ": spot \"" + q + "\""));
                }
                else if (c.Length >= 16 && c[13].Length > 0) s.Aux = new[] { Places.F(c[13]), Places.F(c[14]), Places.F(c[15]) };
                if ((s.Plan == "entrance" || s.Plan == "cave") && s.Aux == null) throw new FormatException("survey-list " + c[0] + ": " + s.Plan + " with no surface point");
                list.Add(s);
            }
            return list;
        }
    }
}
