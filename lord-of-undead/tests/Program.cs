// dotnet run --project tests   (exit 0 = every check passed)
using System;
using System.IO;
using System.Linq;
using GamesOMG.LordOfUndeadTeleport;

int fails = 0, checks = 0;
void Check(bool ok, string what) { checks++; if (!ok) { fails++; Console.WriteLine("FAIL " + what); } }
void Line(string s, float x, float? y, float z)
{
    bool ok = TpLine.TryParse(s, out var t);
    Check(ok && Math.Abs(t.X - x) < 1e-3 && Math.Abs(t.Z - z) < 1e-3 && (y.HasValue ? t.Y.HasValue && Math.Abs(t.Y.Value - y.Value) < 1e-3 : !t.Y.HasValue),
          "parse \"" + s + "\" -> " + (ok ? t.ToString() : "no line"));
}
void NoLine(string s) => Check(!TpLine.TryParse(s, out _), "no line in \"" + s + "\"");

// what the map's button copies (tp-copy.js: "/tp {x} {y} {z}", rounded)
Line("/tp 1257 5 860", 1257, 5, 860);
Line("/tp -63 -2 1114", -63, -2, 1114);
Line("  /tp 785 31 795  ", 785, 31, 795);
Line("/tp 785 ~ 795", 785, null, 795);
Line("/tp 785 795", 785, null, 795);
Line("tp 10, 20, 30", 10, 20, 30);
Line("/TP 10.5 2.25 -7.75", 10.5f, 2.25f, -7.75f);
Line("copied: /tp 1 2 3 from the map", 1, 2, 3);
Line("/tp 1257\t5\t860", 1257, 5, 860);
NoLine("");
NoLine("hello");
NoLine("/tp");
NoLine("/tp 12");
NoLine("/tp a b c");
NoLine("/tp 1e9 2 3");
NoLine("/tp 999999 2 3");
NoLine("stop 1 2 3");                // "tp" inside a word is not the command
Check(TpLine.LooksLikeTp("/tp oops"), "a broken /tp line is still seen as one");
Check(!TpLine.LooksLikeTp("copper mine"), "a place name is not a /tp line");
Check(new TpTarget(1.4f, 2.6f, -3.5f).ToString() == "/tp 1 3 -4", "TpTarget prints whole metres: " + new TpTarget(1.4f, 2.6f, -3.5f));
Check(new TpTarget(1, null, 2).ToString() == "/tp 1 ~ 2", "no height prints ~");

// the place list the DLL embeds
string tsv = Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "data", "places.tsv");
var places = Places.Parse(new StringReader(File.ReadAllText(tsv)));
int rows = File.ReadAllLines(tsv).Count(l => l.Length > 0 && l[0] != '#');
Check(places.Count == rows && rows > 0, "every row of places.tsv parses (" + places.Count + " of " + rows + ")");
Check(places.Select(p => p.Id).Distinct().Count() == places.Count, "place ids are unique");
// a cave pin lands at its mouth (2 m out from where the walk first sees the sky) or, when no mouth is found, beside the
// nearest walkable ground (up to 15 m off the pin); the Open mine's fall-death pins land on the pit's rim (rings out to
// 30 m): those two plans may stand farther off; the rest stay beside the pin (11-29). The three pins of the 12-13 list end on a
// spot an earlier survey stood on, up to 16 m off (the Ponds' bank)
var three = SurveyList.Parse(new StringReader(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "data", "survey-list-three.tsv"))));
var planOf = SurveyList.Parse(new StringReader(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "data", "survey-list.tsv"))))
    .ToDictionary(s => s.P.Id, s => s.Plan);
foreach (var p in places)
{
    double d = Math.Sqrt((p.X - p.PX) * (p.X - p.PX) + (p.Z - p.PZ) * (p.Z - p.PZ));
    // the landing rule: beside the pin (rings of 1.5-10 m, /tp rounds to whole metres), never on it
    double max = planOf.TryGetValue(p.Id, out var plan) && (plan == "entrance" || plan == "rim") ? 31.0 : three.Any(x => x.P.Id == p.Id && x.Plan == "try") ? 16.0 : 11.5;
    if (d < 1.0 || d > max) Check(false, "landing of " + p.Id + " " + p.Title + " is " + d.ToString("0.0") + " m from its pin");
    if (string.IsNullOrWhiteSpace(p.Name)) Check(false, p.Id + " has no name");
}
Check(true, "landing distances");

void Top(string q, Func<Place, bool> want, string what)
{
    var r = Places.Search(places, q);
    Check(r.Count > 0 && want(r[0]), "search \"" + q + "\" first = " + (r.Count > 0 ? r[0].Title + " (" + r[0].LayerName + ")" : "nothing") + "; want " + what);
}
Top("copper mine", p => p.Name == "Copper mine", "the Copper mine place");
Top("COPPER mine", p => p.Name == "Copper mine", "case does not matter");
Top("spider queen", p => p.Name.StartsWith("Spider queen"), "the Spider queen");
Top("graveyard", p => p.Name == "Graveyard", "the Graveyard");
Top("rare chest graveyard", p => p.Layer == "rare" && p.Near == "Graveyard", "a rare chest near the Graveyard");
Top("morkanite", p => p.Name.Contains("Morkanite"), "Morkanite");
Check(Places.Search(places, "zzzz").Count == 0, "nonsense finds nothing");
Check(Places.Search(places, "").Count == 0, "an empty search finds nothing (the box then shows the whole list)");
Check(Places.Search(places, "chest").Count > 10, "a layer word finds the layer");

// how far and which way
Check(Places.Away(0, 0, 0, 5) == "here", "under 15 m is here");
Check(Places.Away(0, 0, 0, 1000) == "1.0 km north", "north is +Z: " + Places.Away(0, 0, 0, 1000));
Check(Places.Away(0, 0, 0, 996) == "1.0 km north" && Places.Away(0, 0, 0, 994) == "990 m north", "just short of a kilometre: " + Places.Away(0, 0, 0, 996));
Check(Places.Away(0, 0, 340, 0) == "340 m east", "east is +X: " + Places.Away(0, 0, 340, 0));
Check(Places.Away(0, 0, -100, -100) == "140 m south-west", "south-west: " + Places.Away(0, 0, -100, -100));

// the survey build's list (data/survey-list.tsv, gamesomg-site rerun.py): every pin once, the re-run ones first
string sl = Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "data", "survey-list.tsv");
var survey = SurveyList.Parse(new StringReader(File.ReadAllText(sl)));
Check(survey.Count > places.Count, "the survey list holds every pin, more than the places list (" + survey.Count + ")");
Check(survey.Select(s => s.P.Id).Distinct().Count() == survey.Count, "survey pins are unique");
Check(places.All(p => survey.Any(s => s.P.Id == p.Id)), "every place of the release list is in the survey list");
Check(survey.Take(15).Select(s => s.P.Id).Contains("bgr593") && survey[0].Plan == "rim", "the corpse-measured pins lead, bgr593 on the pit's rim");
Check(survey.Where(s => s.P.Layer == "cave").All(s => s.Plan == "entrance" && s.Aux != null), "every cave stands at its mouth (with its surface pin)");
Check(survey.Count(s => s.Plan == "rim") == 3, "three pins on the Open mine pit's rim");

// the verdict on one landing (Verdict.cs; the site's survey.py decides the same way)
Reading Good() => new Reading { Grounded = true, WalkOut = true, Path = "complete", PathM = 6, ReachM = 1.2f, PinM = 3 };
void V(Reading r, Danger want, string what) { var d = Verdict.Of(r, out string why); Check(d == want, what + ": " + Verdict.Name(d) + " (" + why + ")"); }
V(Good(), Danger.Green, "solid, nothing close");
var am = Good(); am.Hostiles = 3; V(am, Danger.Amber, "enemies close");
var wa = Good(); wa.InWater = true; wa.Hostiles = 2; V(wa, Danger.Red, "in water beats enemies");
var wo = Good(); wo.WalkOut = false; V(wo, Danger.Red, "can't walk out");
var fr = Good(); fr.Path = "partial"; fr.ReachM = 8; V(fr, Danger.Red, "the walkable ground ends 8 m short");
var pa = Good(); pa.Path = "partial"; pa.ReachM = 3; V(pa, Danger.Green, "a partial path that ends beside the pin is a walk to it");
var np = Good(); np.Path = "no navmesh near the pin"; V(np, Danger.Red, "no walkable ground near the pin");
var lw = Good(); lw.PathM = 46; V(lw, Danger.Red, "a long walk");
var en = Good(); en.PathM = 46; en.Entrance = true; V(en, Danger.Green, "a cave's mouth: the walk in is no warning");
V(new Reading { Refused = true }, Danger.None, "no walkable ground: no button");
var ng = Good(); ng.Grounded = false; V(ng, Danger.None, "not on the ground");
var dr = Good(); dr.Drop = 4; V(dr, Danger.None, "dropped");
var sl2 = Good(); sl2.Drift = 3.5f; V(sl2, Danger.None, "slid off");
var df = Good(); df.DeathFall = true; V(df, Danger.None, "the fall-death flag");
var db = Good(); db.InDeathBox = true; V(db, Danger.None, "inside a fall-death box");
var op = Good(); op.PinM = 1; V(op, Danger.None, "on the pin");
var both = Good(); both.InWater = true; both.Grounded = false; V(both, Danger.None, "no ground beats water");

// the 12-01 walk test (Walk.cs): the player's own controller where the NavMesh said no; survey.py decides the same
var wk = Good(); wk.Path = "no navmesh here"; wk.ReachM = 999; wk.Walked = true; wk.WalkM = 1.8f; wk.WalkLen = 2.2f;
V(wk, Danger.Green, "off the NavMesh, but walking reaches the pin");
var ws = Good(); ws.Path = "partial"; ws.ReachM = 6; ws.Walked = true; ws.WalkM = 5.2f; ws.WalkLen = 8;
V(ws, Danger.Red, "walking stops 5 m short");
Check(Verdict.Of(ws, out string wsWhy) == Danger.Red && wsWhy == "walking there stops 5 m short of it", "the card says what the walk measured: " + wsWhy);
var wl = Good(); wl.Path = "none"; wl.Walked = true; wl.WalkM = 2.4f; wl.WalkLen = 31; V(wl, Danger.Red, "reached by a 31 m walk: a long walk");
var w3 = Good(); w3.Path = "none"; w3.Walked = true; w3.WalkM = 3.1f; V(w3, Danger.Red, "3.1 m is not within 3 m");
var ow = Good(); ow.WalkOut = false; ow.OutTried = true; ow.OutM = 1.1f; V(ow, Danger.Green, "no NavMesh route away, but the way out walked");
var os = Good(); os.WalkOut = false; os.OutTried = true; os.OutM = 9; V(os, Danger.Red, "the way out walked stops 9 m short");
Check(Verdict.Of(os, out string osWhy) == Danger.Red && osWhy == "walking out stopped 9 m short of open ground", "its words: " + osWhy);
var on = Good(); on.WalkOut = false; V(on, Danger.Red, "no way out found: the NavMesh words stand");
var lm = Good(); lm.LineM = 3.4f; V(lm, Danger.None, "the /tp line lands 3.4 m off the measured spot: no button");
var lk = Good(); lk.LineM = 0.6f; V(lk, Danger.Green, "the /tp line lands beside it");

// a line copied from the map is a surveyed place (Teleporter.Resolve then allows a floor off the NavMesh)
var cave = places.First(p => p.Layer == "cave");
Check(Places.At(places, new TpTarget((float)Math.Round(cave.X), (float)Math.Round(cave.Y), (float)Math.Round(cave.Z)))?.Id == cave.Id, "a cave's whole-metre line is its place");
Check(Places.At(places, new TpTarget(cave.X + 40, cave.Y, cave.Z)) == null, "40 m off is no place");
Check(Places.At(places, new TpTarget(cave.X, cave.Y + 6, cave.Z)) == null, "6 m above (the roof) is not the place");

// the walk test's own list (data/survey-list-walk.tsv, gamesomg-site rerun.py --walk): red / no-button pins and every cave
string wlist = Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "data", "survey-list-walk.tsv");
var walkList = SurveyList.Parse(new StringReader(File.ReadAllText(wlist)));
Check(walkList.Count > 0 && walkList.Select(x => x.P.Id).Distinct().Count() == walkList.Count, "walk list: " + walkList.Count + " pins, each once");
Check(walkList.All(x => survey.Any(y => y.P.Id == x.P.Id)), "every walk-list pin is a map pin of the survey list");
Check(survey.Where(x => x.P.Layer == "cave").All(c => walkList.Any(x => x.P.Id == c.P.Id && x.Plan == "cave" && x.Aux != null)), "every cave is on the walk list, floor first, with its surface pin");
Check(walkList.Where(x => x.Plan == "planned").All(x => x.P.Layer != "cave"), "no cave on a plain plan");

// the three-pin survey (data/survey-list-three.tsv, gamesomg-site tp/three.py): new spots for the pins with no landing, and
// known ones that must measure where they are
var trying = three.Where(x => x.Plan == "try").ToList();
Check(trying.Select(x => x.P.Id).SequenceEqual(new[] { "llfcau", "491j0b", "hh9cnp" }) && trying.All(x => x.Spots.Count >= 4), "three pins with spots to try: " + string.Join(", ", trying.Select(x => x.P.Id + " " + x.Spots.Count)));
Check(trying.All(x => !places.Any(p => p.Id == x.P.Id) || places.First(p => p.Id == x.P.Id) is var q && x.Spots.Any(s => Math.Abs(s.X - q.X) <= 2 && Math.Abs(s.Z - q.Z) <= 2)), "none of them has a landing that is not one of these spots");
Check(trying.All(x => x.Spots.All(s => { double d = Math.Sqrt((s.X - x.P.PX) * (s.X - x.P.PX) + (s.Z - x.P.PZ) * (s.Z - x.P.PZ)); return d >= 2 && d <= 16 && Math.Abs(s.Y.Value - x.P.PY) < 5; })), "every spot is beside its pin, on the ground there");
Check(three.Where(x => x.Plan == "planned").Count() >= 4 && three.Where(x => x.Plan == "planned").All(x => places.Any(p => p.Id == x.P.Id && p.Target.ToString() == x.P.Target.ToString())), "the control pins stand on the landings the list carries today");

// the F7 box and the found list, through the shipped Behaviour.cs and Panel.cs (PanelTests.cs)
PanelTests.Run(Check, places, args.Length > 1 && args[0] == "--picture" ? args[1] : args.Length > 0 && (args[0] == "--points" || args[0] == "--no-names") ? args[0] : null);

Console.WriteLine((fails == 0 ? "PASS" : "FAIL") + ": " + (checks - fails) + " of " + checks + " checks, " + places.Count + " places");
return fails == 0 ? 0 : 1;
