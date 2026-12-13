// Survey (TEST BUILD ONLY: dotnet build -p:Survey=true; never in a release zip, release.ps1 refuses it).
// The in-game proof of every landing: F9 starts it, F9 again stops it. It walks data/survey-list.tsv (SurveyList.cs) in
// order. For each pin it tries the pin's candidate spots in turn (SurveyList: planned / entrance / rim, then the walkable
// spot nearest the pin), teleports, waits 1.5 s, measures, and keeps the best (Verdict.cs: green, amber, red, none);
// a green or amber spot ends the pin. One row per pin goes to BepInEx/gamesomg-tp-survey.tsv, appended as it goes, so a
// stopped survey resumes where it was. gamesomg-site tools/lord-of-undead-map/tp/survey.py turns it into the map's landings.
//
// ALIVE, OR NO ROW (2026-11-28: run 2 teleported a dead character round for 347 rows and they read as clean landings;
// Jason saw the body jumping and resurrected it by hand). Every row logs the time, HP and IsDead just before its teleport
// and at its measurement, and how many frames of the settle it checked; the character must be alive with HP above 0 at
// both and on every frame between, or the attempt is void and no row is written. A death (any frame) pauses the survey:
// the death goes to gamesomg-tp-survey-deaths.tsv with its time, the mod closes its box and keeps its pause line at the
// top edge (nothing of ours over the game's death screen), and the survey waits until the character has been alive for
// 3 s (resurrect: hold Space), puts god mode back and starts that pin again from its first spot. A pin that kills the
// character twice is left with no row (no button); the deaths file says why.
// F9 stop also drops the pin in flight (no row); F9 starts only on a live character that has stood still and grounded
// for 2 s with its movement free (the 11-28 F9 in the loading screen measured junk).
// What each row measures where it stands: grounded, drop under the landing, drift off it, the game's fall-death flag and
// whether it stands inside one of its fall-death boxes, in water, a walking path to the walkable ground nearest the pin and
// how close that gets you to the pin, whether you can walk out (a complete path 40 m off in some direction), the hostile
// characters within 30 m (the game's own team check, named by their objects), closed doors near the pin.
// gamesomg-tp-survey-state.txt holds one line: what the survey is doing now (the sitting's watcher reads it).
// 12-01 (Walk.cs): where the NavMesh does not reach the pin, the WALK TEST drives the player's own CharacterController
// there and logs how close it got (walk_m, walk_len, walk_stop); where no NavMesh route leads away (and the pin is
// reached), a way out found by the colliders is walked from the landing (out_m, out_len, out_stop). Every walk's frames
// go to gamesomg-tp-survey-walk.tsv. A "floor" spot stands on the physical floor 2.5-4 m beside the pin on the pin's own
// level (a cave floor the NavMesh does not cover); a "cave" pin tries it first. line_m: where the map's whole-metre /tp
// line lands through the release teleport (Teleporter.Resolve, floor allowed), from where it stood. terrain_dy: the
// pin's height over the terrain under it (negative = underground); sky: what a ray straight up meets over the landing
// and over the pin (collider/layer +height), so a "roof" can be named.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using BepInEx;
using BepInEx.Logging;
using UnityEngine;
using UnityEngine.AI;
using _Project.Scripts;
using _Project.Scripts.World;
using Megame;
using GamePlayer = _Project.Scripts.Player.Player;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal sealed class Survey
    {
        const float Settle = 1.5f, WarmUp = 2f, AliveAgain = 3f, HostileM = 30f, WalkOutM = 40f;
        const int AllAreas = -1, Sky = ~(1 << 2);
        internal const string Header = "id\tlayer\tname\tplan\tmode\tplanned\twent\tstood\tt_go\thp_go\tdead_go\tt_meas\thp_meas\tdead_meas\t" +
            "frames_alive\tgrounded\tdrop_m\tdrift_m\tdeath_fall\tdeath_box_m\tin_water\tpath\tpath_m\treach_m\tpin_nav_m\tpin_m\twalk_out\t" +
            "hostiles\thostile_names\tdoors\twalk_m\twalk_len\twalk_stop\twalk_frames\tout_m\tout_len\tout_stop\tline_m\tterrain_dy\tsky\t" +
            "danger\tnote";
        const string WalkHeader = "id\tmode\tkind\tframe\tt\tpos\tpoint\tto_end_m\tgrounded\tours_m";
        const string DeathHeader = "time\tid\tname\tmode\twent\tat\thp_go\tframes_alive\tnote";

        readonly ManualLogSource log;
        readonly Teleporter tp;
        readonly List<SurveyPin> list;
        readonly string file = Path.Combine(Paths.BepInExRootPath, "gamesomg-tp-survey.tsv");
        readonly string deathFile = Path.Combine(Paths.BepInExRootPath, "gamesomg-tp-survey-deaths.tsv");
        readonly string stateFile = Path.Combine(Paths.BepInExRootPath, "gamesomg-tp-survey-state.txt");
        readonly string walkFile = Path.Combine(Paths.BepInExRootPath, "gamesomg-tp-survey-walk.tsv");

        enum Phase { None, Settle, WalkIn, Back, Route, WalkOut }
        Phase phase;
        Walker walker;
        Route route;
        Attempt att;
        bool running, warm, pausedDead;
        float readySince = -1, aliveSince = -1, measureAt;
        int index, rows, frames;
        readonly int[] byDanger = new int[4];
        HashSet<string> done = new HashSet<string>();
        readonly Dictionary<string, int> deaths = new Dictionary<string, int>();
        string deadSince, lastState;

        // the pin in hand
        SurveyPin cur;
        string[] steps;
        int step;
        string mode;
        Vector3 went;
        Alive go;
        Attempt best;
        readonly List<string> skipped = new List<string>();
        readonly List<Vector3> tried = new List<Vector3>();

        // the game's own fall-death boxes and doors, read once per start (static scene objects)
        readonly List<Bounds> deathBoxes = new List<Bounds>();
        readonly List<(Vector3 at, ZigguratDoor door)> pyramidDoors = new List<(Vector3, ZigguratDoor)>();
        readonly List<(Vector3 at, DoorDamagable door)> breakDoors = new List<(Vector3, DoorDamagable)>();

        bool godWas;
        GamePlayer godOn;

        struct Alive { public string T; public float Hp; public bool Dead; }

        sealed class Attempt
        {
            public string Mode, Row, WentS = "", StoodS = "", Names = "", Doors = "", WalkStop = "", OutStop = "", Sky = "";
            public Vector3 Went, Stood;
            public Alive Go, At;
            public int Frames, WalkFrames;
            public Reading R;
            public float Box = 999f, PinNav = 999f, OutLen, TerrainDy = 999f;
            public Danger D;
        }

        public Survey(ManualLogSource log, Teleporter tp, List<SurveyPin> list) { this.log = log; this.tp = tp; this.list = list; }

        public bool PausedDead => running && pausedDead;

        static string Now() => DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff", CultureInfo.InvariantCulture);
        static string F(float v) => v.ToString("0.0", CultureInfo.InvariantCulture);
        static float R1(float v) => float.Parse(F(v), CultureInfo.InvariantCulture);

        static Alive Read(GamePlayer p)
        {
            var a = new Alive { T = Now(), Hp = -1, Dead = true };
            try { a.Hp = p.Stats.CurrentHealth; } catch (Exception) { }
            try { a.Dead = p.Stats == null || p.Stats.IsDead(); } catch (Exception) { }
            return a;
        }
        static bool Ok(Alive a) => !a.Dead && a.Hp > 0f;

        void State(string s)
        {
            if (s == lastState) return;
            lastState = s;
            try { File.WriteAllText(stateFile, Now() + "\t" + s + "\n"); } catch (Exception) { }
        }

        // the game's own god-mode health flag (PlayerStats.InfinityHealth, what its console's "set godmode 1" sets), so a
        // level-1 character survives standing in every bandit camp and troll den; put back when the survey stops
        void God(GamePlayer p, bool on)
        {
            try
            {
                if (on) { if (godOn == null) godWas = p.Stats.InfinityHealth; p.Stats.InfinityHealth = true; godOn = p; }
                else if (godOn != null) { godOn.Stats.InfinityHealth = godWas; godOn = null; }
            }
            catch (Exception e) { log.LogWarning("survey god mode: " + e.Message); }
        }

        public void Toggle(GamePlayer p, Action<string, bool> say)
        {
            if (running)
            {
                walker?.Release(p);
                running = false; phase = Phase.None; pausedDead = false; cur = null; God(p, false);
                State("stopped (F9)");
                say("Survey stopped. F9 resumes where it was (the pin in flight starts again).", false);
                log.LogInfo("survey stopped by F9 at " + Now());
                return;
            }
            if (p == null) { say("Load a world first.", true); return; }
            if (!Ok(Read(p))) { say("You're dead: resurrect first, then F9.", true); return; }
            done = new HashSet<string>();
            if (File.Exists(file))
            {
                var all = File.ReadAllLines(file);
                if (all.Length == 0 || all[0] != Header)
                {
                    string aside = file.Replace(".tsv", "-old-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".tsv");
                    File.Move(file, aside);
                    log.LogWarning("survey: the old file has another header; moved to " + aside);
                    File.WriteAllText(file, Header + "\n");
                }
                else foreach (var l in all.Skip(1)) if (l.Length > 0) done.Add(l.Split('\t')[0]);
            }
            else File.WriteAllText(file, Header + "\n");
            deaths.Clear();
            if (File.Exists(deathFile))
                foreach (var l in File.ReadAllLines(deathFile).Skip(1))
                {
                    var c = l.Split('\t');
                    if (c.Length > 1) deaths[c[1]] = (deaths.TryGetValue(c[1], out int k) ? k : 0) + 1;
                }
            else File.WriteAllText(deathFile, DeathHeader + "\n");
            if (!File.Exists(walkFile)) File.WriteAllText(walkFile, WalkHeader + "\n");
            ReadScene();
            index = 0; rows = 0; Array.Clear(byDanger, 0, 4);
            running = true; warm = false; readySince = -1; phase = Phase.None; pausedDead = false; cur = null;
            God(p, true);
            int left = list.Count(s => !done.Contains(s.P.Id));
            say("Survey started: " + left + " pins to stand on (" + done.Count + " already in the file). F9 stops.", false);
            log.LogInfo("survey -> " + file + " at " + Now() + "; " + left + " to go; fall-death boxes " + deathBoxes.Count +
                        ", pyramid doors " + pyramidDoors.Count + ", breakable doors " + breakDoors.Count);
            State("starting: waiting for 2 s alive, grounded, free to move");
        }

        void ReadScene()
        {
            deathBoxes.Clear(); pyramidDoors.Clear(); breakDoors.Clear();
            try
            {
                var boxes = UnityEngine.Object.FindObjectsOfType<DeathPlayerFallingCollider>();
                for (int i = 0; i < boxes.Length; i++)
                {
                    var bc = boxes[i] != null ? boxes[i].GetComponent<BoxCollider>() : null;
                    if (bc != null) deathBoxes.Add(bc.bounds);
                }
            }
            catch (Exception e) { log.LogWarning("survey: fall-death boxes: " + e.Message); }
            try
            {
                var z = UnityEngine.Object.FindObjectsOfType<ZigguratDoor>();
                for (int i = 0; i < z.Length; i++) if (z[i] != null) pyramidDoors.Add((z[i].transform.position, z[i]));
            }
            catch (Exception e) { log.LogWarning("survey: pyramid doors: " + e.Message); }
            try
            {
                var d = UnityEngine.Object.FindObjectsOfType<DoorDamagable>();
                for (int i = 0; i < d.Length; i++) if (d[i] != null) breakDoors.Add((d[i].transform.position, d[i]));
            }
            catch (Exception e) { log.LogWarning("survey: doors: " + e.Message); }
        }

        public void Update(GamePlayer p, Action<string, bool> say)
        {
            if (!running) return;
            if (p == null) { walker = null; running = false; phase = Phase.None; cur = null; godOn = null; State("stopped: no world"); say("Survey stopped: no world.", true); return; }
            var now = Read(p);
            if (!Ok(now))
            {
                if (!pausedDead)
                {
                    pausedDead = true; deadSince = now.T; aliveSince = -1;
                    string id = cur != null ? cur.P.Id : "-";
                    if (cur != null)
                    {
                        Vector3 at = p.transform.position;
                        bool inSpot = phase != Phase.None;
                        File.AppendAllText(deathFile, string.Join("\t", now.T, cur.P.Id, cur.P.Name, inSpot ? mode + (phase != Phase.Settle ? " (" + phase + ")" : "") : "between spots",
                            inSpot ? Teleporter.Fmt(went) : "", Teleporter.Fmt(at), inSpot ? F(go.Hp) : "", inSpot ? frames.ToString() : "",
                            "dead=" + (now.Dead ? 1 : 0) + " hp=" + F(now.Hp)) + "\n");
                        deaths[id] = (deaths.TryGetValue(id, out int k) ? k : 0) + 1;
                    }
                    walker?.Release(p);
                    phase = Phase.None; att = null; walker = null; route = null;
                    step = 0; best = null; skipped.Clear(); tried.Clear();   // that pin starts again
                    log.LogWarning("survey PAUSED: dead at " + now.T + " (pin " + id + ", hp " + F(now.Hp) + "); no row for it");
                    State("paused-dead since " + now.T + " pin " + id);
                }
                say("SURVEY PAUSED: the character died at " + deadSince.Substring(11, 8) + ". Nothing is measured while dead. " +
                    "Hold Space to resurrect; it carries on 3 s after.", true);
                return;
            }
            if (pausedDead)
            {
                if (aliveSince < 0) aliveSince = Time.unscaledTime;
                if (Time.unscaledTime - aliveSince < AliveAgain) { say("Survey: alive again; carrying on in a moment.", false); return; }
                pausedDead = false;
                God(p, true);
                log.LogInfo("survey resumed: alive since " + F(AliveAgain) + " s, hp " + F(now.Hp) + " at " + now.T);
                if (cur != null && deaths.TryGetValue(cur.P.Id, out int n) && n >= 2)
                {
                    log.LogWarning("survey: " + cur.P.Id + " killed the character twice; no row (the deaths file has both)");
                    done.Add(cur.P.Id); cur = null;
                }
                warm = false; readySince = -1;
            }
            if (phase != Phase.None) { Spotting(p, now); return; }
            if (!warm)
            {
                bool ready = Teleporter.Blocked(p) == null;
                try { ready = ready && p.Movement.IsGrounded; } catch (Exception) { ready = false; }
                if (!ready) { readySince = -1; State("waiting: not grounded / not free to move"); return; }
                if (readySince < 0) readySince = Time.unscaledTime;
                if (Time.unscaledTime - readySince < WarmUp) return;
                warm = true;
            }
            if (cur == null)
            {
                while (index < list.Count && done.Contains(list[index].P.Id)) index++;
                if (index >= list.Count)
                {
                    running = false;
                    God(p, false);
                    string sum = "green " + byDanger[0] + ", amber " + byDanger[1] + ", red " + byDanger[2] + ", none " + byDanger[3];
                    State("done " + sum);
                    say("Survey done: " + rows + " rows (" + sum + "). File: " + file, false);
                    log.LogInfo("survey done at " + Now() + ": " + rows + " rows, " + sum);
                    return;
                }
                cur = list[index++];
                steps = cur.Plan == "try" ? cur.Spots.Select((_, n) => "try" + (n + 1)).ToArray()
                      : cur.Plan == "cave" ? new[] { "floor", "entrance", "nearest", "planned" }
                      : cur.Plan == "entrance" ? new[] { "entrance", "nearest", "planned" }
                      : cur.Plan == "rim" ? new[] { "rim" } : new[] { "planned", "nearest", "floor" };
                step = 0; best = null; skipped.Clear(); tried.Clear();
                if (rows % 25 == 0) say("Survey: " + rows + " rows, " + (list.Count - done.Count) + " to go. F9 stops.", false);
            }
            if (Teleporter.Blocked(p) != null) { State("waiting: " + Teleporter.Blocked(p)); return; }
            while (step < steps.Length)
            {
                string m = steps[step++];
                if (!Spot(p, cur, m, out Vector3 spot, out string why)) { skipped.Add(m + ": " + why); continue; }
                if (tried.Any(t => Vector3.Distance(t, spot) < 1f)) { skipped.Add(m + ": the same spot as before"); continue; }
                tried.Add(spot);
                go = Read(p);
                if (!Ok(go)) return;                                     // paused next frame
                mode = m; went = spot; frames = 0;
                Teleporter.ClearDeathFall(p);
                p.Respawn.TeleportTo(spot);
                measureAt = Time.unscaledTime + Settle;
                phase = Phase.Settle;
                State("running " + rows + "/" + list.Count + " " + cur.P.Id + " " + m);
                return;
            }
            Finish(now);
        }

        // the best attempt is the row; with none (no spot to stand on), a "none" row from the live state now
        void Finish(Alive now)
        {
            string row;
            if (best != null)
            {
                row = best.Row;
                if (skipped.Count > 0) row += "; also: " + string.Join("; ", skipped);
                byDanger[(int)best.D]++;
            }
            else
            {
                // no teleport: the live check of this frame stands for both (alive before, alive "at the measurement")
                var r = new Reading { Refused = true };
                Verdict.Of(r, out string why);
                var pin = new Vector3(cur.P.PX, cur.P.PY, cur.P.PZ);
                var a = new Attempt { Mode = "refused", Go = now, At = now, R = r, D = Danger.None, TerrainDy = TerrainDy(pin), Sky = "pin: " + SkyOver(pin) };
                row = Row(cur, a, why + ": " + string.Join("; ", skipped));
                byDanger[(int)Danger.None]++;
            }
            File.AppendAllText(file, row.Replace('\n', ' ') + "\n");
            rows++;
            done.Add(cur.P.Id);
            cur = null;
        }

        Attempt Measure(GamePlayer p)
        {
            var at = Read(p);
            if (!Ok(at)) return null;
            Vector3 pos = p.transform.position;
            var pin = new Vector3(cur.P.PX, cur.P.PY, cur.P.PZ);
            var r = new Reading { Entrance = mode == "entrance" };
            try { r.Grounded = p.Movement.IsGrounded; } catch (Exception) { }
            try { r.DeathFall = p.Movement.IsFallingInDeathCollider; } catch (Exception) { }
            try { var w = p.WaterStateComp; r.InWater = w != null && w._inWater != null && w._inWater.CurrentValue != null; } catch (Exception) { }
            r.Drop = went.y - pos.y;
            r.Drift = Mathf.Sqrt((pos.x - went.x) * (pos.x - went.x) + (pos.z - went.z) * (pos.z - went.z));
            r.PinM = Vector3.Distance(pos, pin);
            var goal = NearestWalkable(pin, out float pinNav);
            r.Path = PathTo(pos, goal, pin, out r.PathM, out r.ReachM);
            r.WalkOut = WalkOut(pos);
            float box = R1(BoxGap(pos));
            // the verdict reads what the row prints (0.1 m), so survey.py, deciding again from the file, agrees to the letter
            r.Drop = R1(r.Drop); r.Drift = R1(r.Drift); r.PathM = R1(r.PathM); r.ReachM = R1(Math.Min(r.ReachM, 999f)); r.PinM = R1(r.PinM);
            r.InDeathBox = box <= 0f;
            string names = Hostiles(p, pos, out r.Hostiles);
            string doors = Doors(pin);
            // where the map's whole-metre /tp line for this spot lands through the release teleport (the floor allowed: a
            // surveyed landing is a place of the release list)
            var line = new TpTarget(Mathf.Round(pos.x), Mathf.Round(pos.y), Mathf.Round(pos.z));
            string lineNote = "";
            if (tp.Resolve(p, line, out Vector3 lands, out string lineWhy, floorOk: true)) r.LineM = R1(Vector3.Distance(lands, pos));
            else { r.LineM = 999f; lineNote = "the /tp line " + line + " is refused: " + lineWhy; }
            return new Attempt
            {
                Mode = mode, R = r, Went = went, Stood = pos, WentS = Teleporter.Fmt(went), StoodS = Teleporter.Fmt(pos), Go = go, At = at,
                Frames = frames, Box = box, PinNav = pinNav, Names = names, Doors = doors, TerrainDy = TerrainDy(pin),
                Sky = "landing: " + SkyOver(pos) + "; pin: " + SkyOver(pin), OutStop = lineNote,
            };
        }

        // ── after the measurement: the walk test, the way out, then the verdict ───────────────────────────────
        void Spotting(GamePlayer p, Alive now)
        {
            if (phase == Phase.Settle)
            {
                frames++;
                if (Time.unscaledTime < measureAt) return;
                att = Measure(p);
                if (att == null) { phase = Phase.None; return; }        // died at the measurement: paused next frame
                var r = att.R;
                bool mesh = (r.Path == "complete" || r.Path == "partial") && r.ReachM <= Verdict.ReachMax;
                if (mesh) { AfterWalkIn(p, now); return; }
                var pin = new Vector3(cur.P.PX, cur.P.PY, cur.P.PZ);
                walker = new Walker(WalkPoints(att.Stood, pin), 15f, BoxGap, cur.P.Id + "\t" + mode + "\tin");
                phase = Phase.WalkIn;
                State("running " + rows + "/" + list.Count + " " + cur.P.Id + " " + mode + " walk in");
                return;
            }
            if (phase == Phase.WalkIn)
            {
                att.WalkFrames++;
                if (!walker.Step(p)) return;
                Log(walker);
                if (HeldStill(p)) return;
                att.R.Walked = true; att.R.WalkM = R1(Math.Min(walker.Best, 999f)); att.R.WalkLen = R1(walker.Len); att.WalkStop = walker.Stop;
                AfterWalkIn(p, now);
                return;
            }
            if (phase == Phase.Back)
            {
                if (Time.unscaledTime < measureAt) return;
                route = new Route(p, att.Stood, WalkOut);
                phase = Phase.Route;
                State("running " + rows + "/" + list.Count + " " + cur.P.Id + " " + mode + " way out: searching");
                return;
            }
            if (phase == Phase.Route)
            {
                if (!route.Step(250)) return;
                if (!route.Found) { att.OutStop = Join(att.OutStop, route.Why); Conclude(now); return; }
                att.R.OutTried = true; att.OutLen = R1(route.Length);
                walker = new Walker(route.Path, Math.Min(60f, route.Length / 3f + 8f), BoxGap, cur.P.Id + "\t" + mode + "\tout");
                phase = Phase.WalkOut;
                State("running " + rows + "/" + list.Count + " " + cur.P.Id + " " + mode + " way out: walking " + F(route.Length) + " m");
                return;
            }
            if (phase == Phase.WalkOut)
            {
                att.WalkFrames++;
                if (!walker.Step(p)) return;
                Log(walker);
                if (HeldStill(p)) return;
                att.R.OutM = R1(Math.Min(walker.Best, 999f));
                att.OutStop = Join(att.OutStop, walker.Stop + " (" + route.Nodes + " steps searched)");
                Conclude(now);
            }
        }

        // the game undid our moves: from now on every walk pauses the game's movement (Walker.Own), and this pin starts
        // again from its first spot (no row from the walk that could not move)
        bool HeldStill(GamePlayer p)
        {
            if (Walker.Own || walker.Stop == null || !walker.Stop.StartsWith("held still")) return false;
            Walker.Own = true;
            log.LogWarning("survey: the game undid the walk's moves at " + cur.P.Id + "; every walk now pauses the game's movement; the pin starts again");
            phase = Phase.None; att = null; walker = null; route = null;
            step = 0; best = null; skipped.Clear(); tried.Clear();
            return true;
        }

        static string Join(string a, string b) => string.IsNullOrEmpty(a) ? b : a + "; " + b;

        // the way out is walked from the landing, and only where it can change the card: the NavMesh found no route
        // away, and the pin itself is reached (by the NavMesh or the walk), else the card is red whatever it finds
        void AfterWalkIn(GamePlayer p, Alive now)
        {
            var r = att.R;
            bool reach = ((r.Path == "complete" || r.Path == "partial") && r.ReachM <= Verdict.ReachMax) || (r.Walked && r.WalkM <= Verdict.WalkMax);
            if (r.WalkOut || !reach) { Conclude(now); return; }
            if (Horiz(p.transform.position, att.Stood) > 0.5f || Math.Abs(p.transform.position.y - att.Stood.y) > 1f)
            {
                Teleporter.ClearDeathFall(p);
                p.Respawn.TeleportTo(att.Went);
                measureAt = Time.unscaledTime + 1.2f;
                phase = Phase.Back;
                return;
            }
            route = new Route(p, att.Stood, WalkOut);
            phase = Phase.Route;
        }

        void Conclude(Alive now)
        {
            att.D = Verdict.Of(att.R, out string why);
            att.Row = Row(cur, att, why);
            if (best == null || att.D < best.D) best = att;
            phase = Phase.None; walker = null; route = null;
            if (att.D <= Danger.Amber) Finish(now);                    // else the next spot on the next frame
        }

        void Log(Walker w) { try { File.AppendAllText(walkFile, w.Log); } catch (Exception) { } }

        // the walk to the pin: the NavMesh path's corners from the landing toward the walkable ground nearest the pin (as
        // far as it goes), then straight at the pin
        static List<Vector3> WalkPoints(Vector3 from, Vector3 pin)
        {
            var pts = new List<Vector3>();
            var goal = NearestWalkable(pin, out _);
            if (goal != null && NavMesh.SamplePosition(from, out NavMeshHit a, 2f, AllAreas))
            {
                var path = new NavMeshPath();
                if (NavMesh.CalculatePath(a.position, goal.Value, AllAreas, path) && path.status != NavMeshPathStatus.PathInvalid)
                {
                    var c = path.corners;
                    for (int i = 1; i < c.Length; i++) pts.Add(c[i]);
                }
            }
            pts.Add(pin);
            return pts;
        }

        string Row(SurveyPin s, Attempt a, string note)
        {
            var p = s.P;
            var r = a.R;
            return string.Join("\t", p.Id, p.Layer, p.Name, s.Plan, a.Mode, Teleporter.Fmt(new Vector3(p.X, p.Y, p.Z)), a.WentS, a.StoodS,
                a.Go.T, F(a.Go.Hp), a.Go.Dead ? "1" : "0", a.At.T, F(a.At.Hp), a.At.Dead ? "1" : "0", a.Frames.ToString(),
                r.Grounded ? "1" : "0", F(r.Drop), F(r.Drift), r.DeathFall ? "1" : "0", F(Math.Min(a.Box, 999f)), r.InWater ? "1" : "0",
                r.Path, F(r.PathM), F(Math.Min(r.ReachM, 999f)), F(Math.Min(a.PinNav, 999f)), F(r.PinM), r.WalkOut ? "1" : "0",
                r.Hostiles.ToString(), a.Names, a.Doors,
                r.Walked ? F(r.WalkM) : "", r.Walked ? F(r.WalkLen) : "", a.WalkStop, a.WalkFrames.ToString(),
                r.OutTried ? F(r.OutM) : "", r.OutTried ? F(a.OutLen) : "", a.OutStop, F(Math.Min(r.LineM, 999f)),
                F(Math.Min(a.TerrainDy, 999f)), a.Sky,
                Verdict.Name(a.D), (note ?? "").Replace('\t', ' ')).Replace('\n', ' ');
        }

        // ── diagnostics ───────────────────────────────────────────────────────────────────────────────────────
        // what a ray straight up from just over your head meets: "Rock big 03/Default +6.2 m", or open sky
        static string SkyOver(Vector3 at)
        {
            try
            {
                if (Physics.Raycast(at + Vector3.up * 2.2f, Vector3.up, out RaycastHit h, 80f, Sky, QueryTriggerInteraction.Ignore))
                {
                    var g = h.collider != null ? h.collider.gameObject : null;
                    return (g != null ? Clean(g.name) + "/" + LayerMask.LayerToName(g.layer) : "?") + " +" + F(h.distance + 2.2f) + " m";
                }
                return "open sky";
            }
            catch (Exception e) { return "? " + e.Message; }
        }

        // the pin's height over the terrain under it (Terrain.SampleHeight ignores the terrain's holes): below 0 = underground
        static float TerrainDy(Vector3 pin)
        {
            try
            {
                var ts = Terrain.activeTerrains;
                for (int i = 0; ts != null && i < ts.Length; i++)
                {
                    var t = ts[i];
                    if (t == null || t.terrainData == null) continue;
                    Vector3 o = t.transform.position, z = t.terrainData.size;
                    if (pin.x < o.x || pin.x > o.x + z.x || pin.z < o.z || pin.z > o.z + z.z) continue;
                    return pin.y - (t.SampleHeight(pin) + o.y);
                }
            }
            catch (Exception) { }
            return 999f;
        }

        // ── where a spot can be ──────────────────────────────────────────────────────────────────────────────
        bool Spot(GamePlayer p, SurveyPin s, string m, out Vector3 spot, out string why)
        {
            spot = default; why = null;
            var pin = new Vector3(s.P.PX, s.P.PY, s.P.PZ);
            if (m == "planned")
            {
                if (tp.Resolve(p, s.P.Target, out spot, out why)) return true;
                return false;
            }
            if (m.StartsWith("try")) return tp.Resolve(p, s.Spots[int.Parse(m.Substring(3)) - 1], out spot, out why, floorOk: true);
            if (m == "nearest") return Nearest(pin, out spot, out why);
            if (m == "entrance")
            {
                if (Entrance(pin, new Vector3(s.Aux[0], s.Aux[1], s.Aux[2]), out spot, out why)) return true;
                var inside = NearestWalkable(pin, out _);
                why += " (over the cave's walkable point: " + (inside != null ? SkyOver(inside.Value) : "none") + ")";
                return false;
            }
            if (m == "rim") return Rim(pin, out spot, out why);
            if (m == "floor") return Floor(p, pin, out spot, out why);
            why = "unknown plan " + m;
            return false;
        }

        // the physical floor 2.5-4 m beside the pin on the pin's own level, in the open from the pin (no wall between at
        // waist height), flat enough, with room for your capsule: a cave floor the NavMesh does not cover
        static bool Floor(GamePlayer p, Vector3 pin, out Vector3 spot, out string why)
        {
            spot = default; why = null;
            int mask = Teleporter.GroundMask(p);
            if (!Physics.Raycast(pin + Vector3.up * 1.5f, Vector3.down, out RaycastHit under, 6f, mask, QueryTriggerInteraction.Ignore))
            { why = "no floor under the pin within 4.5 m"; return false; }
            float fy = under.point.y;
            int walls = Sky;
            try { walls &= ~(1 << p.gameObject.layer); } catch (Exception) { }
            foreach (float r in new[] { 2.5f, 3f, 3.5f, 4f })
                for (int k = 0; k < 16; k++)
                {
                    float a = k * (float)Math.PI / 8f;
                    var c = new Vector3(pin.x + Mathf.Sin(a) * r, fy, pin.z + Mathf.Cos(a) * r);
                    if (Physics.Linecast(new Vector3(pin.x, fy + 1f, pin.z), c + Vector3.up, out RaycastHit _, walls, QueryTriggerInteraction.Ignore)) continue;
                    if (!Physics.Raycast(c + Vector3.up * 1.5f, Vector3.down, out RaycastHit h, 3.5f, mask, QueryTriggerInteraction.Ignore)) continue;
                    if (Math.Abs(h.point.y - fy) > 1.2f || Vector3.Angle(h.normal, Vector3.up) > 40f) continue;
                    if (!Teleporter.Fits(p, h.point)) continue;
                    spot = h.point + new Vector3(0, 0.05f, 0);
                    return true;
                }
            why = "no open floor 2.5-4 m beside the pin on its level";
            return false;
        }

        // the walkable ground nearest the pin (the game's NavMesh), out to 15 m
        static Vector3? NearestWalkable(Vector3 pin, out float dist)
        {
            foreach (float r in new[] { 2f, 4f, 8f, 15f })
                if (NavMesh.SamplePosition(pin, out NavMeshHit h, r, AllAreas)) { dist = Vector3.Distance(h.position, pin); return h.position; }
            dist = 999f;
            return null;
        }

        static float Horiz(Vector3 a, Vector3 b) => Mathf.Sqrt((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z));

        // stand on that walkable ground (2 m or more off the pin), else beside it on its level with a short path to it
        static bool Nearest(Vector3 pin, out Vector3 spot, out string why)
        {
            spot = default; why = null;
            var g = NearestWalkable(pin, out _);
            if (g == null) { why = "no walkable ground within 15 m of the pin"; return false; }
            var goal = g.Value;
            if (Horiz(goal, pin) >= 2f) { spot = goal + new Vector3(0, 0.05f, 0); return true; }
            foreach (float r in new[] { 2.5f, 3f, 4f, 5f, 6f })
                for (int k = 0; k < 16; k++)
                {
                    float a = k * (float)Math.PI / 8f;
                    var c = goal + new Vector3(Mathf.Sin(a) * r, 0, Mathf.Cos(a) * r);
                    if (!NavMesh.SamplePosition(c, out NavMeshHit h, 1.5f, AllAreas)) continue;
                    if (Math.Abs(h.position.y - goal.y) > 2f || Horiz(h.position, pin) < 2f) continue;
                    if (PathTo(h.position, goal, goal, out float len, out _) != "complete" || len > 2.5f * r + 5f) continue;
                    spot = h.position + new Vector3(0, 0.05f, 0);
                    return true;
                }
            why = "no walkable spot beside the ground nearest the pin";
            return false;
        }

        // a cave: walk the NavMesh path from the walkable ground nearest the pin out to the surface pin; the cave's mouth is
        // where that path first sees the sky after running under a roof; stand 2 m further out
        static bool Entrance(Vector3 pin, Vector3 surface, out Vector3 spot, out string why)
        {
            spot = default; why = null;
            var inside = NearestWalkable(pin, out _);
            var outside = NearestWalkable(surface, out _);
            if (inside == null || outside == null) { why = inside == null ? "no walkable ground near the cave pin" : "no walkable ground near the surface pin"; return false; }
            var path = new NavMeshPath();
            if (!NavMesh.CalculatePath(inside.Value, outside.Value, AllAreas, path) || path.status != NavMeshPathStatus.PathComplete)
            { why = "no walking path from the cave to the surface pin"; return false; }
            var c = path.corners;
            bool covered = false;
            for (int i = 1; i < c.Length; i++)
            {
                float len = Vector3.Distance(c[i - 1], c[i]);
                for (float t = 0; t < len; t += 1f)
                {
                    var q = Vector3.Lerp(c[i - 1], c[i], t / len);
                    bool roof = Physics.Raycast(q + Vector3.up * 1.8f, Vector3.up, 80f, Sky, QueryTriggerInteraction.Ignore);
                    if (roof) { covered = true; continue; }
                    if (!covered) { why = "the cave pin is not under a roof"; return false; }
                    var dir = (c[i] - c[i - 1]).normalized;
                    var o = q + dir * 2f;
                    spot = (NavMesh.SamplePosition(o, out NavMeshHit h, 1.5f, AllAreas) ? h.position : q) + new Vector3(0, 0.05f, 0);
                    return true;
                }
            }
            why = covered ? "the path never leaves the roof" : "no path corners";
            return false;
        }

        // a pin down a fall-death pit: the walkable ground nearest it that is at least 2.5 m outside every fall-death box,
        // not below the pin, and walkable out
        bool Rim(Vector3 pin, out Vector3 spot, out string why)
        {
            spot = default; why = null;
            if (deathBoxes.Count == 0) { why = "the game's fall-death boxes were not found"; return false; }
            for (float r = 3f; r <= 30f; r += 1.5f)
                for (int k = 0; k < 24; k++)
                {
                    float a = k * (float)Math.PI / 12f;
                    var c = pin + new Vector3(Mathf.Sin(a) * r, 5f, Mathf.Cos(a) * r);
                    if (!NavMesh.SamplePosition(c, out NavMeshHit h, 8f, AllAreas)) continue;
                    if (h.position.y < pin.y - 1f || BoxGap(h.position) < 2.5f || !WalkOut(h.position)) continue;
                    spot = h.position + new Vector3(0, 0.05f, 0);
                    return true;
                }
            why = "no walkable ground within 30 m outside the fall-death boxes";
            return false;
        }

        // ── what is measured where you stand ─────────────────────────────────────────────────────────────────
        static string PathTo(Vector3 from, Vector3? goal, Vector3 pin, out float length, out float reach)
        {
            length = 0; reach = 999f;
            if (!NavMesh.SamplePosition(from, out NavMeshHit a, 2f, AllAreas)) return "no navmesh here";
            if (goal == null) return "no navmesh near the pin";
            var path = new NavMeshPath();
            if (!NavMesh.CalculatePath(a.position, goal.Value, AllAreas, path)) return "none";
            var c = path.corners;
            if (c.Length == 0) return "none";
            for (int i = 1; i < c.Length; i++) length += Vector3.Distance(c[i - 1], c[i]);
            reach = Vector3.Distance(c[c.Length - 1], pin);
            return path.status == NavMeshPathStatus.PathComplete ? "complete" : path.status == NavMeshPathStatus.PathPartial ? "partial" : "invalid";
        }

        // you can walk out: a complete path to walkable ground 40 m off in one of eight directions
        static bool WalkOut(Vector3 from)
        {
            if (!NavMesh.SamplePosition(from, out NavMeshHit a, 2f, AllAreas)) return false;
            for (int k = 0; k < 8; k++)
            {
                float ang = k * (float)Math.PI / 4f;
                var t = from + new Vector3(Mathf.Sin(ang) * WalkOutM, 0, Mathf.Cos(ang) * WalkOutM);
                if (!NavMesh.SamplePosition(t, out NavMeshHit b, 12f, AllAreas)) continue;
                var path = new NavMeshPath();
                if (!NavMesh.CalculatePath(a.position, b.position, AllAreas, path) || path.status != NavMeshPathStatus.PathComplete) continue;
                var c = path.corners;
                float len = 0;
                for (int i = 1; i < c.Length; i++) len += Vector3.Distance(c[i - 1], c[i]);
                if (len <= 4f * WalkOutM) return true;
            }
            return false;
        }

        // metres from the spot to the nearest fall-death box, sideways (0 = inside one); boxes far below or above don't count
        float BoxGap(Vector3 q)
        {
            float best = 999f;
            foreach (var b in deathBoxes)
            {
                if (q.y < b.min.y - 2f || q.y > b.max.y + 30f) continue;
                float dx = Math.Max(0f, Math.Max(b.min.x - q.x, q.x - b.max.x));
                float dz = Math.Max(0f, Math.Max(b.min.z - q.z, q.z - b.max.z));
                float d = Mathf.Sqrt(dx * dx + dz * dz);
                if (d < best) best = d;
            }
            return best;
        }

        // the characters within 30 m the game itself counts as your enemies (TeamTag.IsEnemy), not passive wild animals,
        // not dead: "Bandit x3, Poacher" by their objects' names
        static string Hostiles(GamePlayer p, Vector3 pos, out int count)
        {
            count = 0;
            var names = new Dictionary<string, int>();
            try
            {
                var em = EntitiesManager.Instance;
                var tags = em != null ? em.AllTeamTags : null;
                var me = p.Tag;
                if (tags == null) return "?";
                for (int i = 0; i < tags.Count; i++)
                {
                    var t = tags[i];
                    if (t == null || t.gameObject == null || !t.gameObject.activeInHierarchy) continue;
                    if (Vector3.Distance(t.transform.position, pos) > HostileM) continue;
                    if (me != null && !t.IsEnemy(me)) continue;
                    if (t.IsPassiveWildAnimal()) continue;
                    var dm = t.Damagable;
                    if (dm != null && dm.IsDead()) continue;
                    string n = Clean(t.gameObject.name);
                    names[n] = (names.TryGetValue(n, out int k) ? k : 0) + 1;
                    count++;
                }
            }
            catch (Exception) { return "?"; }
            return string.Join(", ", names.OrderByDescending(kv => kv.Value).Select(kv => kv.Value > 1 ? kv.Key + " x" + kv.Value : kv.Key));
        }

        static string Clean(string n)
        {
            n = (n ?? "?").Replace("(Clone)", "").Replace('_', ' ').Replace(',', ' ').Trim();
            while (n.Length > 1 && (char.IsDigit(n[n.Length - 1]) || n[n.Length - 1] == ' ' || n[n.Length - 1] == '(' || n[n.Length - 1] == ')')) n = n.Substring(0, n.Length - 1);
            return n.Length > 0 ? n : "?";
        }

        // closed doors by the pin: the troll pyramid's (ZigguratDoor, opened by the troll artifact quest) within 60 m, a
        // breakable door (DoorDamagable) within 12 m
        string Doors(Vector3 pin)
        {
            var o = new List<string>();
            foreach (var (at, door) in pyramidDoors)
            {
                bool open = true;
                try { open = door.IsOpened; } catch (Exception) { }
                float d = Vector3.Distance(at, pin);
                if (!open && d <= 60f) o.Add("pyramid door closed " + F(d) + " m");
            }
            foreach (var (at, door) in breakDoors)
            {
                bool broken = false;
                try { broken = door.IsDead(); } catch (Exception) { }
                float d = Vector3.Distance(at, pin);
                if (!broken && d <= 12f) o.Add("breakable door " + F(d) + " m");
            }
            return string.Join(", ", o);
        }
    }
}
