// GamesOMG Teleport 0.3.4 (Magnetaris), build 26923094 (v2.203): the game's newer rule for Sector.toDisableOnEnter
// (src/Pockets.cs PocketRule.Shared), against stand-ins built from that build's own lists and boxes for seven Magnetaris
// sectors (Planet-Magnetaris level 246): Fracture, Island Archive, Rift, Main City, Desert Attraction, and two with no list,
// Crystal Hills and Planet Core. GameSim below is the game's own Sector code on the same stand-ins, line for line
// (LoadSector, UnloadSector, RefreshDisabledOnEnter, EnableDisabledOnEnter, the scene-loaded and scene-unloaded decoy
// switches), so the plan is checked against what that code does, not against a reading of it. The 11-23 rule (Own) is run
// on the same world and must disagree with it. Each check names what it proves.
using System;
using System.Collections.Generic;
using GamesOMG.PlanetCrafterTeleport;

internal static class Polish034b
{
    private class Obj : IPocketObject
    {
        public readonly string Name;
        public bool On = true;
        public int Switches;
        public Obj(string name) { Name = name; }
        public bool ActiveSelf => On;
        public void SetActive(bool on) { On = on; Switches++; }
        public override string ToString() => Name;
    }

    // a GameObject with a Sector on it: a list that names it switches its decoys (the game's TryGetComponent<Sector>)
    private sealed class SectorObj : Obj, IPocketSectorItem
    {
        public IList<IPocketObject> Decoys { get; } = new List<IPocketObject>();
        public SectorObj(string name) : base(name) { Decoys.Add(new Obj(name + "/Decoys")); }
    }

    private static Box3 B(float x0, float x1, float y0, float y1, float z0, float z1) => new Box3(x0, y0, z0, x1, y1, z1);

    // the player's standing capsule, feet at (x, y, z): 0.4 m radius, 1.9 m tall
    private static Box3 Feet(float x, float y, float z) => Box3.Around(x, y + .95f, z, .4f, .95f, .4f);

    // name, SectorEnter box, SectorExit box, toDisableOnEnter: T<n> = World/Terrains/Terrain_Magnetaris_<n>,
    // S<name> = the sector root World/Sectors/Sector-Magnetaris-<name>, U<path> = an object under such a root
    private static readonly (string Name, Box3 Enter, Box3 Exit, string Hides)[] Real =
    {
            ("Fracture", B(-2828, -1128, 307, 1807, 289, 3189), B(-2928, -1028, 157, 1957, 189, 3289), "SDeepCanyon|SShortcutCanyonsToDumpsite|SMiddleMontain|STradingSpacePort|SUpperCanyon|SSaltedSea|SRift|SDumpsite|SColoredCraters|SDesertAttraction|SDeadFields|SMainCity|T23|T25|T9|T31|T35|T12|T33|T15|T24|T5|T34|T4|T26|T32|T6|T18|T17|T6Bis|T10|T22|T20|T21|T11|T16|T3"),
            ("IslandArchive", B(-4079, -1278, 65, 1880, -1963, 712), B(-4266, -1133, -32, 1981, -2115, 883), "SDeepCanyon|SShortcutCanyonsToDumpsite|SMiddleMontain|STradingSpacePort|SRiftMountain|SUpperCanyon|SSaltedSea|SRift|SDumpsite|SColoredCraters|SDesertAttraction|SDeadFields|SMainCity|T23|UFracture/Terrain_Magnetaris_Fracture_(-2369.01, 882.00, 1895.00)|T7|T25|T9|T2|UFracture/Terrain_Magnetaris_Fracture|T31|T35|T12|T33|T15|T24|T8|T5|T34|T4|T26|T32|T6|T18|T1|T17|T6Bis|T10|T22|T20|T21|T11|T16|T3"),
            ("Rift", B(-89, 788, -500, 508, -1472, 10), B(-220, 891, -600, 587, -1608, 130), "SFracture|SShortcutCanyonsToDumpsite|SMiddleMontain|STradingSpacePort|SIslandArchive|SIslandArchiveEntrance|SUpperCanyon|SDumpsite|SIslandArchiveMainHall|SMainCity|SIslandArchiveLibrary|T13|T14|T23|UFracture/Terrain_Magnetaris_Fracture_(-2369.01, 882.00, 1895.00)|T7|UIslandArchive/Terrain_Magnetaris_IslandArchive|T9|T2|UFracture/Terrain_Magnetaris_Fracture|UFracture/Terrain_Magnetaris_Fracture_(-2369.01, 882.00, -105.00)|T31|T35|T12|T33|T8|T5|T34|T4|T26|T32|T6|T18|T1|T17|T6Bis|T10|T22|T11|T3"),
            ("MainCity", B(680, 1963, -346, 1254, 608, 1788), B(581, 2099, -446, 1354, 504, 1932), "SDeepCanyon|SFracture|SIslandArchive|SIslandArchiveEntrance|SSaltedSea|SRift|SDesertAttraction|SIslandArchiveMainHall|SIslandArchiveLibrary|T13|T14|T23|UFracture/Terrain_Magnetaris_Fracture_(-2369.01, 882.00, 1895.00)|T7|T25|UIslandArchive/Terrain_Magnetaris_IslandArchive|T9|T2|UFracture/Terrain_Magnetaris_Fracture|UFracture/Terrain_Magnetaris_Fracture_(-2369.01, 882.00, -105.00)|T31|T35|T33|T15|T24|T8|T5|T34|T4|T26|T32|T6|T1|T6Bis|T22|T20|T21|T3"),
            ("DesertAttraction", B(5, 1205, -100, 900, -1868, 32), B(-95, 1305, -200, 1000, -1968, 132), "SFracture|SShortcutCanyonsToDumpsite|STradingSpacePort|SIslandArchive|SIslandArchiveEntrance|SUpperCanyon|SDumpsite|SIslandArchiveMainHall|SMainCity|SIslandArchiveLibrary|T13|T14|T23|UFracture/Terrain_Magnetaris_Fracture_(-2369.01, 882.00, 1895.00)|T7|UIslandArchive/Terrain_Magnetaris_IslandArchive|T9|T2|UFracture/Terrain_Magnetaris_Fracture|UFracture/Terrain_Magnetaris_Fracture_(-2369.01, 882.00, -105.00)|T31|T35|T12|T33|T8|T5|T34|T4|T32|T6|T18|T1|T6Bis|T10|T11|T3"),
            ("CrystalHills", B(-1536, -170, 184, 1184, -412, 954), B(-1673, -33, 84, 1284, -549, 1091), ""),
            ("PlanetCore", B(-580, 420, -500, 500, -2704, -1704), B(-680, 520, -600, 600, -2804, -1604), ""),
    };

    private sealed class World
    {
        public readonly Obj Top = new Obj("World"), Sectors = new Obj("World/Sectors");
        public readonly Dictionary<string, Obj> Objects = new Dictionary<string, Obj>();
        public readonly Dictionary<string, PocketSector> By = new Dictionary<string, PocketSector>();
        public readonly List<PocketSector> Pockets = new List<PocketSector>();

        public Obj Item(string token)
        {
            if (Objects.TryGetValue(token, out var o)) return o;
            if (token[0] == 'S') o = new SectorObj("Sector-Magnetaris-" + token.Substring(1));
            else if (token[0] == 'T') o = new Obj("Terrain_Magnetaris_" + token.Substring(1));
            else o = new Obj("Sector-Magnetaris-" + token.Substring(1));
            Objects[token] = o;
            return o;
        }

        public SectorObj Root(string name) => (SectorObj)Item("S" + name);
        public IPocketObject DecoysOf(string name) => Root(name).Decoys[0];

        public IEnumerable<Obj> All()
        {
            foreach (var o in Objects.Values)
            {
                yield return o;
                if (o is SectorObj s) foreach (var d in s.Decoys) yield return (Obj)d;
            }
        }

        public Dictionary<Obj, bool> State()
        {
            var state = new Dictionary<Obj, bool>();
            foreach (var o in All()) state[o] = o.On;
            return state;
        }

        public void Restore(Dictionary<Obj, bool> state) { foreach (var kv in state) kv.Key.On = kv.Value; }
    }

    private static World Magnetaris(PocketRule rule)
    {
        var w = new World();
        foreach (var (name, enter, exit, hides) in Real)
        {
            var root = w.Root(name);
            var p = new PocketSector { Name = "Sector-Magnetaris-" + name, Key = name, Rule = rule, Root = root };
            p.Decoys.AddRange(root.Decoys);
            foreach (var (box, isExit) in new[] { (enter, false), (exit, true) })
                p.Boxes.Add(new PocketBox
                {
                    Box = box, Exit = isExit,
                    Chain = new List<IPocketObject> { new Obj("Sector" + (isExit ? "Exit" : "Enter") + " - " + name), root, w.Sectors, w.Top },
                });
            if (hides.Length > 0) foreach (var t in hides.Split('|')) p.Hides.Add(w.Item(t));
            w.Pockets.Add(p);
            w.By[name] = p;
        }
        return w;
    }

    // The game's own Sector code as the Magnetaris release has it (27227092), on the stand-ins. Loaded = Sector.LoadedSectors.
    // 26923094 (v2.203) lacked the InLoaded test: there a refresh could switch a loaded sector's own decoys back on.
    private sealed class GameSim
    {
        public readonly List<PocketSector> Loaded = new List<PocketSector>();

        // LoadSector: (scene not there yet) LoadedSectors.Add, then RefreshDisabledOnEnter
        private bool InLoaded(IPocketObject item) { foreach (var l in Loaded) if (ReferenceEquals(l.Root, item)) return true; return false; }

        public void Load(PocketSector s) { if (Loaded.Contains(s)) return; Loaded.Add(s); Refresh(); }

        // the scene has loaded (SceneLoaded): HandleDecoyItems(false) on the sector itself
        public void Loaded_(PocketSector s) { foreach (var d in s.Decoys) d.SetActive(false); }

        // UnloadSector (scene loaded): LoadedSectors.Remove, then EnableDisabledOnEnter
        public void Unload(PocketSector s)
        {
            if (!Loaded.Remove(s)) return;
            foreach (var item in s.Hides)
            {
                if (item == null || InLoaded(item)) continue;
                bool flag = false;
                foreach (var l in Loaded) if (l.Hides.Contains(item)) { flag = true; break; }
                if (!flag) Switch(item, true);
            }
            Refresh();
        }

        // the scene has unloaded (SceneUnLoaded): HandleDecoyItems(true) on the sector itself
        public void Unloaded(PocketSector s) { foreach (var d in s.Decoys) d.SetActive(true); }

        public void Refresh()
        {
            foreach (var a in Loaded)
                foreach (var item in a.Hides)
                {
                    if (item == null || InLoaded(item)) continue;
                    bool flag = false;
                    foreach (var b in Loaded) if (b != a && !b.Hides.Contains(item)) { flag = true; break; }
                    Switch(item, flag);
                }
        }

        private static void Switch(IPocketObject item, bool on)
        {
            if (item is IPocketSectorItem s) { foreach (var d in s.Decoys) if (d != null) d.SetActive(on); }
            else item.SetActive(on);
        }
    }

    // Walk into `now` (each loaded and finished loading), then teleport to a landing standing in `at`: the game's world after
    // its triggers (unloads, loads), their completions and one refresh (Reconcile), against the plan's check frame from the
    // same start. Returns the objects on which they disagree ("" when none).
    private static string Compare(PocketRule rule, string[] now, string[] at, bool loadFirst = false)
    {
        var w = Magnetaris(rule);
        var game = new GameSim();
        foreach (var n in now) { game.Load(w.By[n]); game.Loaded_(w.By[n]); }
        var start = w.State();
        var landing = new HashSet<PocketSector>();
        foreach (var n in at) landing.Add(w.By[n]);
        var left = new List<PocketSector>();
        var added = new List<PocketSector>();
        foreach (var n in now) if (!landing.Contains(w.By[n])) left.Add(w.By[n]);
        foreach (var p in landing) if (!game.Loaded.Contains(p)) added.Add(p);
        if (loadFirst) { foreach (var p in added) game.Load(p); foreach (var p in left) game.Unload(p); }
        else { foreach (var p in left) game.Unload(p); foreach (var p in added) game.Load(p); }
        foreach (var p in added) game.Loaded_(p);
        foreach (var p in left) game.Unloaded(p);
        game.Refresh();
        var expected = w.State();

        w.Restore(start);
        foreach (var p in w.Pockets) p.Loaded = Array.IndexOf(now, (string)p.Key) >= 0;
        new PocketSwitch().Apply(w.Pockets, landing);
        var wrong = new List<string>();
        foreach (var o in w.All()) if (o.On != expected[o]) wrong.Add(o.Name + (expected[o] ? " (game: on)" : " (game: off)"));
        wrong.Sort(StringComparer.Ordinal);
        return string.Join(", ", wrong.ToArray());
    }

    private static readonly (string[] Now, string[] At, string Why)[] Moves =
    {
        (new string[0], new[] { "Fracture" }, "into the Fracture from open ground"),
        (new[] { "Fracture" }, new[] { "Rift" }, "Fracture to Rift"),
        (new[] { "Fracture" }, new[] { "Fracture", "CrystalHills" }, "within the Fracture, into the edge it shares with Crystal Hills (no list)"),
        (new[] { "Rift" }, new[] { "Rift", "DesertAttraction" }, "within the Rift, into its overlap with Desert Attraction (two lists)"),
        (new[] { "Rift", "DesertAttraction" }, new[] { "MainCity" }, "Rift and Desert Attraction to Main City"),
        (new[] { "IslandArchive" }, new[] { "Fracture", "IslandArchive" }, "Island Archive into its overlap with the Fracture"),
        (new[] { "Rift", "PlanetCore" }, new string[0], "Rift and Planet Core out to open ground"),
        (new[] { "MainCity" }, new[] { "Rift", "PlanetCore" }, "Main City to the Rift's edge with Planet Core"),
        (new[] { "Fracture", "CrystalHills" }, new[] { "IslandArchive" }, "Fracture and Crystal Hills to Island Archive"),
        (new[] { "Rift" }, new[] { "Fracture", "Rift", "CrystalHills" }, "two loaded sectors that list each other, with one that lists neither"),
    };

    public static List<string> Run()
    {
        var fails = new List<string>();
        void Expect(bool ok, string name) { if (!ok) fails.Add(name); }
        bool Is(HashSet<PocketSector> set, params PocketSector[] want) => set != null && set.SetEquals(want);

        var w = Magnetaris(PocketRule.Shared);
        PocketSector F = w.By["Fracture"], IA = w.By["IslandArchive"], R = w.By["Rift"], MC = w.By["MainCity"],
            DA = w.By["DesertAttraction"], CH = w.By["CrystalHills"], PC = w.By["PlanetCore"];

        // ── A. what one and several loaded sectors hide (RefreshDisabledOnEnter) ──
        var inF = PocketPlan.Hidden(new[] { F });
        Expect(inF.Contains(w.Item("T23")) && inF.Contains(w.DecoysOf("Rift")) && !inF.Contains(w.Root("Rift")),
            "A1 standing in the Fracture alone: its terrain tiles go, and Rift's decoys, but never Rift's root");
        Expect(inF.Contains(w.DecoysOf("Fracture")), "A2 ...and the Fracture's own decoys (its scene has loaded)");
        var inRDA = PocketPlan.Hidden(new[] { R, DA });
        Expect(inRDA.Contains(w.Item("T13")) && !inRDA.Contains(w.Item("T22")),
            "A3 in the Rift and Desert Attraction at once: a tile both list is hidden, one only the Rift lists (T22) is not");
        Expect(inRDA.Contains(w.DecoysOf("Fracture")) && !inRDA.Contains(w.DecoysOf("MiddleMontain")),
            "A4 ...a sector both list loses its decoys; one only the Rift lists keeps them");
        var inFCH = PocketPlan.Hidden(new[] { F, CH });
        int listedOff = 0;
        foreach (var o in F.Hides) if (inFCH.Contains(o) || (o is SectorObj s && inFCH.Contains(s.Decoys[0]))) listedOff++;
        Expect(listedOff == 0, "A5 the Fracture with Crystal Hills (an empty list) loaded too: nothing of the Fracture's list is hidden");
        Expect(PocketPlan.Hidden(new PocketSector[0]).Count == 0, "A6 nothing loaded: nothing hidden");
        var both = PocketPlan.Hidden(new[] { F, R, CH });
        Expect(both.Contains(w.DecoysOf("Fracture")) && both.Contains(w.DecoysOf("Rift")),
            "A8 a loaded sector another one lists: its own decoys stay off (27227092 skips a listed sector that is loaded)");
        var outward = PocketPlan.Shown(w.Pockets, new HashSet<PocketSector>());
        Expect(outward.Count == 0, "A7 nothing loaded now or at the landing: nothing to show");

        // ── B. boxes: a listed sector keeps its root, so its entry and exit boxes stay live ──
        F.Loaded = true;
        var riftBox = R.Boxes[0].Chain;
        Expect(PocketPlan.ActiveAt(riftBox, PocketPlan.Hidden(new[] { F }), PocketPlan.Shown(w.Pockets, new HashSet<PocketSector> { F })),
            "B1 from inside the Fracture (which lists the Rift), the Rift's box still counts");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(-2500, 1000, 2500)), F), "B2 a spot in the Fracture only: the Fracture loads");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(-1080, 700, 1000)), F, CH), "B3 the Fracture's edge with Crystal Hills: both load (a sector with no list counts)");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(-2053, 1057, 500)), F, IA), "B4 the Fracture's overlap with Island Archive: both");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(-150, 0, -700)), R), "B5 the Rift past Desert Attraction's exit box: the Rift alone");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(400, 0, -700)), R, DA), "B6 the Rift inside Desert Attraction's box: both");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(-150, 0, -1606)), R, PC), "B7 the 4 m where the Rift's and Planet Core's exit boxes meet: both");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(1500, 500, 1200)), MC), "B8 Main City");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(3000, 0, 3000))), "B9 open ground: none");
        F.Loaded = false;

        // ── C. the check frame equals the game's own code, move by move (and in either order of its triggers) ──
        foreach (var (now, at, why) in Moves)
        {
            string a = Compare(PocketRule.Shared, now, at), b = Compare(PocketRule.Shared, now, at, loadFirst: true);
            Expect(a.Length == 0, "C " + why + ": the plan's check frame is the game's world (differs on " + a + ")");
            Expect(b.Length == 0, "C " + why + ", loads before unloads: the same (differs on " + b + ")");
        }

        // ── D. planted: the 11-23 rule (Own) on the same lists must disagree with the game's code ──
        int ownWrong = 0;
        foreach (var (now, at, _) in Moves) if (Compare(PocketRule.Own, now, at).Length > 0) ownWrong++;
        Expect(ownWrong > 0, "D1 red first: the 11-23 rule, given these lists, does not match the game's new code on any move");
        var ow = Magnetaris(PocketRule.Own);
        var ownHidden = PocketPlan.Hidden(new[] { ow.By["Fracture"], ow.By["CrystalHills"] });
        Expect(ownHidden.Contains(ow.Item("T23")) && ownHidden.Contains(ow.Root("Rift")) && !inFCH.Contains(w.Item("T23")),
            "D2 the 11-23 rule hides the Fracture's tile and the Rift's root with Crystal Hills loaded; the game hides neither");
        Expect(Compare(PocketRule.Own, new[] { "Fracture" }, new[] { "Fracture", "CrystalHills" }).Contains("Terrain_Magnetaris_23"),
            "D3 ...and the comparison names that tile");

        // ── E. what a load before the check puts back (DestinationSectors.LoadPocket), and the undo ──
        var touch = PocketPlan.Touchable(w.Pockets);
        Expect(touch.Contains(w.Item("T23")) && touch.Contains(w.DecoysOf("Rift")) && touch.Contains(w.DecoysOf("CrystalHills"))
            && !touch.Contains(w.Root("Rift")), "E1 a load may switch listed objects and decoys (its own too), never a sector root");
        var y = Magnetaris(PocketRule.Shared);
        var sim = new GameSim();
        sim.Load(y.By["Fracture"]); sim.Loaded_(y.By["Fracture"]);
        y.By["Fracture"].Loaded = true;
        var before = y.State();
        var sw = new PocketSwitch();
        int n = sw.Apply(y.Pockets, new HashSet<PocketSector> { y.By["Rift"] });
        Expect(n > 0 && y.Item("T25").On && !y.Item("T13").On && !y.Item("T23").On && y.DecoysOf("DeepCanyon").ActiveSelf
            && !y.DecoysOf("Fracture").ActiveSelf,
            "E2 Fracture to Rift, check frame: a tile only the Fracture lists back on, one only the Rift lists off, one both list "
            + "stays off; Deep Canyon's decoys (only the Fracture lists it) back, the Fracture's own stay off (the Rift lists it)");
        sw.Undo();
        bool same = true;
        foreach (var kv in before) if (kv.Key.On != kv.Value) same = false;
        Expect(same && sw.Count == 0, "E3 refused: everything exactly as before the check frame");
        var none = new PocketSwitch();
        Expect(none.Apply(new List<PocketSector>(), new HashSet<PocketSector>()) == 0, "E4 a world with no list (the six older ones): nothing switched");
        return fails;
    }
}
