// GamesOMG Teleport 0.3.4 (Magnetaris): the Unity-free half of the pocket rule (src/Pockets.cs), against stand-ins built from
// the development branch's own boxes (build 26763323, Planet-Magnetaris level 246): Rift, Fracture and Island Archive, which
// hide terrain and each other's sector roots while you stand in them. Each check names what it proves.
using System;
using System.Collections.Generic;
using GamesOMG.PlanetCrafterTeleport;

internal static class Polish034
{
    private sealed class Obj : IPocketObject
    {
        public readonly string Name;
        public bool On;
        public int Switches;
        public Obj(string name, bool on = true) { Name = name; On = on; }
        public bool ActiveSelf => On;
        public void SetActive(bool on) { On = on; Switches++; }
        public override string ToString() => Name;
    }

    private sealed class World
    {
        public readonly Obj Root = new Obj("World"), Sectors = new Obj("World/Sectors"), Terrains = new Obj("World/Terrains");
        public readonly Dictionary<string, Obj> SectorRoot = new Dictionary<string, Obj>();
        public readonly Dictionary<int, Obj> Tile = new Dictionary<int, Obj>();
        public readonly List<PocketSector> Pockets = new List<PocketSector>();

        public Obj RootOf(string name)
        {
            if (!SectorRoot.TryGetValue(name, out var o)) SectorRoot[name] = o = new Obj("Sector-Magnetaris-" + name);
            return o;
        }

        public Obj TileOf(int i)
        {
            if (!Tile.TryGetValue(i, out var o)) Tile[i] = o = new Obj("Terrain_Magnetaris_" + i);
            return o;
        }

        public PocketSector Pocket(string name, Box3 enter, Box3 exit, IEnumerable<IPocketObject> hides)
        {
            var p = new PocketSector { Name = name, Key = name };
            p.Boxes.Add(Box(name, enter, false));
            p.Boxes.Add(Box(name, exit, true));
            p.Hides.AddRange(hides);
            Pockets.Add(p);
            return p;
        }

        private PocketBox Box(string sector, Box3 b, bool exit) => new PocketBox
        {
            Box = b, Exit = exit,
            Chain = new List<IPocketObject> { new Obj("Sector" + (exit ? "Exit" : "Enter") + " - " + sector), RootOf(sector), Sectors, Root },
        };
    }

    private static Box3 B(float x0, float x1, float y0, float y1, float z0, float z1) => new Box3(x0, y0, z0, x1, y1, z1);

    // the player's standing capsule, feet at (x, y, z): 0.4 m radius, 1.9 m tall (PlayerMovable's shape, near enough)
    private static Box3 Feet(float x, float y, float z) => Box3.Around(x, y + .95f, z, .4f, .95f, .4f);

    // 0.3.3's rule, kept here only to show what it did: any sector box holding the x/z at any height (3 m margin) loads
    private static bool OldRuleLoads(PocketSector p, float x, float z)
    {
        foreach (var b in p.Boxes) if (b.Box.HoldsXZ(x, z, 3)) return true;
        return false;
    }

    private static World Magnetaris(out PocketSector rift, out PocketSector fracture, out PocketSector archive)
    {
        var w = new World();
        var riftHides = new List<IPocketObject>();
        for (int i = 0; i < 28; i++) riftHides.Add(w.TileOf(i));
        foreach (var n in new[] { "IslandArchive", "IslandArchiveEntrance", "Fracture", "MainCity", "LostCity" }) riftHides.Add(w.RootOf(n));
        var fractureHides = new List<IPocketObject>();
        for (int i = 20; i < 44; i++) fractureHides.Add(w.TileOf(i));
        foreach (var n in new[] { "Rift", "MainCity", "DesertAttraction", "PlanetCore" }) fractureHides.Add(w.RootOf(n));
        var archiveHides = new List<IPocketObject> { w.Terrains };
        foreach (var n in new[] { "Rift", "RiftMountain", "MainCity", "DesertAttraction", "LostCity", "PlanetCore" }) archiveHides.Add(w.RootOf(n));
        rift = w.Pocket("Rift", B(-89, 788, -500, 508, -1472, 10), B(-220, 891, -600, 587, -1608, 130), riftHides);
        fracture = w.Pocket("Fracture", B(-2828, -1128, 307, 1807, 289, 3189), B(-2928, -1028, 157, 1957, 189, 3289), fractureHides);
        archive = w.Pocket("IslandArchive", B(-4079, -1278, 65, 1880, -1963, 712), B(-4266, -1133, -32, 1981, -2115, 883), archiveHides);
        return w;
    }

    public static List<string> Run()
    {
        var fails = new List<string>();
        void Expect(bool ok, string name) { if (!ok) fails.Add(name); }
        bool Is(HashSet<PocketSector> set, params PocketSector[] want) => set != null && set.SetEquals(want);

        // ── A. the 3D rule, where 0.3.3 went wrong ──
        var w = Magnetaris(out var rift, out var fracture, out var archive);
        // DesertAttraction's golden container: x/z over the Rift box, 46 m above its exit box (raw-Magnetaris.json, 26763323)
        Expect(OldRuleLoads(rift, 742.43f, -1242.77f), "A1 red first: 0.3.3's x/z rule loads Rift for the golden container on the mesa above it");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(742.43f, 633.36f, -1242.77f))), "A2 the 3D rule: the container stands above Rift's boxes, so no pocket loads");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(400, 0, -700)), rift), "A3 a spot in the canyon, inside Rift's entry box: Rift loads");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(850, 0, -700)), rift), "A4 inside Rift's exit box only: Rift is loaded there too (the game unloads it only on leaving the exit box)");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(900, 0, -700))), "A5 past the exit box: no pocket");
        Expect(Is(PocketPlan.At(new List<PocketSector>(), Feet(400, 0, -700))), "A6 no pockets on this world (all six older worlds, build 26411416): nothing decided");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(-2000, 900, 500)), fracture, archive),
            "A7 where Fracture's and Island Archive's boxes overlap (neither hides the other's root): both load");

        // ── B. what is hidden and shown at a landing ──
        var hidden = PocketPlan.Hidden(new[] { rift });
        Expect(hidden.Contains(w.TileOf(0)) && hidden.Contains(w.RootOf("IslandArchive")) && !hidden.Contains(w.Terrains), "B1 Rift hides its own list, nothing more");
        rift.Loaded = true;   // the player stands in the Rift: the game loaded it and its list is off
        foreach (var o in rift.Hides) ((Obj)o).On = false;
        var shown = PocketPlan.Shown(w.Pockets, new HashSet<PocketSector>());
        Expect(shown.Contains(w.TileOf(3)) && shown.Contains(w.RootOf("Fracture")), "B2 leaving the Rift: everything it hides is back on at the landing");
        var archiveBox = archive.Boxes[0].Chain;
        Expect(!PocketPlan.ActiveAt(archiveBox, new HashSet<IPocketObject>(), new HashSet<IPocketObject>()),
            "B3 from inside the Rift, Island Archive's box is off now (its root is in Rift's list)");
        Expect(PocketPlan.ActiveAt(archiveBox, new HashSet<IPocketObject>(), shown), "B4 ...and on at a landing outside the Rift");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(-2000, 900, -500)), archive),
            "B5 Rift to Island Archive: the Archive loads at the landing (its box counts, the Rift's list being back on there)");
        var shownToArchive = PocketPlan.Shown(w.Pockets, new HashSet<PocketSector> { archive });
        Expect(!shownToArchive.Contains(w.RootOf("MainCity")) && shownToArchive.Contains(w.RootOf("Fracture")),
            "B6 a root both hide stays hidden at the Archive; one only the Rift hides comes back");
        Expect(Is(PocketPlan.At(w.Pockets, Feet(400, 0, -700)), rift), "B7 Rift to Rift: it stays");

        // ── C. two pockets that each hide the other's box: no single answer ──
        var x = new World();
        var a = x.Pocket("A", B(0, 100, 0, 100, 0, 100), B(-5, 105, -5, 105, -5, 105), new IPocketObject[] { x.RootOf("B") });
        var b = x.Pocket("B", B(50, 150, 0, 100, 0, 100), B(45, 155, -5, 105, -5, 105), new IPocketObject[] { x.RootOf("A") });
        Expect(PocketPlan.At(x.Pockets, Feet(75, 10, 50)) == null, "C1 mutual hiding in an overlap: refused, not guessed");
        Expect(Is(PocketPlan.At(x.Pockets, Feet(25, 10, 50)), a) && Is(PocketPlan.At(x.Pockets, Feet(125, 10, 50)), b), "C2 outside the overlap each loads alone");

        // ── D. the edge band ──
        Expect(PocketPlan.Edge(w.Pockets, Feet(891.35f, 0, -700)), "D1 a capsule 0.05 m past the exit box's face: too close to call");
        Expect(!PocketPlan.Edge(w.Pockets, Feet(889, 0, -700)) && !PocketPlan.Edge(w.Pockets, Feet(893, 0, -700)), "D2 a metre or more either side: decided");

        // ── E. the check frame and its undo ──
        var y = Magnetaris(out var rift2, out _, out var archive2);
        rift2.Loaded = true;
        foreach (var o in rift2.Hides) ((Obj)o).On = false;
        archive2.Loaded = true;   // this teleport loaded the Archive; its list was put back on at once (DestinationSectors.LoadPocket)
        var sw = new PocketSwitch();
        int n = sw.Apply(y.Pockets, new HashSet<PocketSector> { archive2 });
        Expect(!y.Terrains.On && !y.RootOf("Rift").On && y.RootOf("Fracture").On && y.TileOf(5).On && !y.RootOf("MainCity").On,
            "E1 Rift to Archive, check frame: terrain and Rift's root off, Fracture's root and Rift's tiles back on, a root both hide stays off");
        int switched = 0;
        foreach (var o in y.SectorRoot.Values) switched += o.Switches;
        Expect(y.RootOf("MainCity").Switches == 0, "E2 nothing already as the landing wants it is touched");
        sw.Undo();
        bool back = y.Terrains.On && y.RootOf("Rift").On && !y.RootOf("Fracture").On && !y.TileOf(5).On && !y.RootOf("MainCity").On;
        Expect(back && sw.Count == 0, "E3 refused: everything exactly as before the check frame");
        var keep = new PocketSwitch();
        keep.Apply(y.Pockets, new HashSet<PocketSector> { archive2 });
        keep.Keep();
        Expect(keep.Undo() == 0 && !y.Terrains.On, "E4 moved: the switch lets go and the landing's state stays");
        Expect(new PocketSwitch().Apply(new List<PocketSector>(), new HashSet<PocketSector>()) == 0, "E5 no pockets: the check frame switches nothing (0.3.3's path)");
        Expect(n > 0 && switched > 0, "E6 the check frame did switch something on this world");

        // ── F. which pockets a target may meet before its landing is known ──
        var z = Magnetaris(out var rift3, out _, out var archive3);
        Expect(PocketPlan.Near(z.Pockets, 742.43f, -1242.77f, 3).Contains(rift3) && !PocketPlan.Near(z.Pockets, 742.43f, -1242.77f, 3).Contains(archive3),
            "F1 x/z near a pocket's box: it is one to decide about");
        archive3.Loaded = true;
        Expect(PocketPlan.Near(z.Pockets, 742.43f, -1242.77f, 3).Contains(archive3), "F2 a pocket loaded now is always one to decide about (the player may be leaving it)");
        var hold = Box3.Around(0, 0, 0, 10, 10, 10);
        Expect(hold.HoldsXZ(12.9f, 0, 3) && !hold.HoldsXZ(13.1f, 0, 3) && hold.HoldsXZ(0, 0, 0) && !new Box3(1, 1, 1, 0, 0, 0).HoldsXZ(0, 0, 100),
            "F3 the x/z test keeps 0.3.3's margin semantics; an empty box holds nothing");
        Expect(Feet(0, 10, 0).Intersects(B(-1, 1, 11.8f, 20, -1, 1)) && !Feet(0, 10, 0).Intersects(B(-1, 1, 12, 20, -1, 1)),
            "F4 the standing capsule reaches 1.9 m above the feet, no further");
        Expect(PocketPlan.Names(new[] { rift3, archive3 }) == "IslandArchive, Rift" && PocketPlan.Names(null) == "(undecided)", "F5 the log names pockets in order");
        return fails;
    }
}
