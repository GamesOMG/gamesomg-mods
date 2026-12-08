// GamesOMG Teleport 0.3.4 (Magnetaris, DLC 2026-12-08; read from the development branch, build 26763323): sectors that hide
// part of the world while you stand in them. The game's Sector gained a list, toDisableOnEnter: Sector.LoadSector sets every
// object in it inactive the moment the sector loads, Sector.UnloadSector sets them active again (only when the scene is
// loaded; called while it still loads, it does nothing). On Magnetaris three sectors use it: IslandArchive hides all of
// World/Terrains and 21 other sector roots, Rift 28 terrain tiles and 17 roots, Fracture 24 tiles and 17 roots. A hidden
// sector root takes its SectorEnter / SectorExit boxes with it, so those sectors stop loading. Every Sector of the six older
// worlds has the list empty, and 26411416 has no such field: there this file decides nothing and 0.3.3's path runs as it was.
//
// The game loads a sector only on its triggers: SectorEnter.OnTriggerEnter (the local player starts overlapping the entry
// box) loads it, SectorExit.OnTriggerExit (the player stops overlapping the exit box) unloads it. So the state a landing
// meets is set by where the player stands, in 3D: such a "pocket" is loaded at a landing exactly when the standing capsule
// overlaps one of its boxes, and that box is not itself hidden by another pocket loaded there. PocketPlan.At works that set
// out; PocketSwitch puts the world in that state for the one frame of the landing check and takes it back on a refusal.
// No Unity here: PocketScan.cs hands the game's objects in, and tests/Polish034.cs runs this against stand-ins.
//
// Build 26923094 (v2.203) changed what the lists do, not the lists' field (PocketRule.Shared; the rule above is Own):
// LoadSector adds the sector to Sector.LoadedSectors and runs RefreshDisabledOnEnter; UnloadSector (scene loaded) removes it,
// runs EnableDisabledOnEnter (each object of its list that no loaded sector lists comes back on) and Refresh again. Refresh
// goes over every loaded sector's list and sets each object on exactly when some OTHER loaded sector leaves it out of its
// own list; since the sector it came from lists it, that is: off while EVERY loaded sector lists it, on otherwise. So one
// loaded sector with an empty list (or a list without that object) shows it, and a sector counts whether its list is empty
// or not. A listed object that is itself a Sector is never switched: only its decoys are (so its entry and exit boxes stay
// live). Null entries are skipped, and so is a listed sector that is itself loaded (27227092, the Magnetaris release; 26923094
// could switch such a sector's decoys back on): a loaded sector's own decoys are always off. Opening the map shows every listed object of every loaded sector; closing it refreshes.
// On a world where any sector has a list, every sector is part of that rule, so under Shared every sector with a box is a
// PocketSector here (most with Hides empty). The decoys a sector's own load hides (SceneLoaded) and its unload shows again
// (SceneUnLoaded) come in too, so the plan is the world after the loads, their completions and one refresh (Plugin.Settle).
using System;
using System.Collections.Generic;

namespace GamesOMG.PlanetCrafterTeleport
{
    // one GameObject as the plan sees it: a terrain tile, a sector root, or a box's own object or one of its parents
    internal interface IPocketObject
    {
        bool ActiveSelf { get; }
        void SetActive(bool on);
    }

    // what the game does with a sector's toDisableOnEnter, read from the build (PocketScan.Rule): no list at all (26411416),
    // each loaded sector hides its whole list (Own, 26763323), or a listed object is hidden only while every loaded sector
    // lists it, and a listed sector keeps its root and loses only its decoys (Shared, 26923094 on)
    internal enum PocketRule { None, Own, Shared }

    // under Shared, a listed object that carries a Sector: the game switches its decoys, never the object itself
    internal interface IPocketSectorItem : IPocketObject
    {
        IList<IPocketObject> Decoys { get; }
    }

    // an axis-aligned box in world space (a collider's bounds, or the player's standing capsule's)
    internal readonly struct Box3
    {
        public readonly float MinX, MinY, MinZ, MaxX, MaxY, MaxZ;

        public Box3(float minX, float minY, float minZ, float maxX, float maxY, float maxZ)
        {
            MinX = minX; MinY = minY; MinZ = minZ; MaxX = maxX; MaxY = maxY; MaxZ = maxZ;
        }

        public static Box3 Around(float cx, float cy, float cz, float hx, float hy, float hz) =>
            new Box3(cx - hx, cy - hy, cz - hz, cx + hx, cy + hy, cz + hz);

        public bool Empty => !(MaxX >= MinX && MaxY >= MinY && MaxZ >= MinZ);

        // the box grown on every side by d (shrunk when d < 0)
        public Box3 Grow(float d) => new Box3(MinX - d, MinY - d, MinZ - d, MaxX + d, MaxY + d, MaxZ + d);

        public bool Intersects(Box3 o) =>
            !Empty && !o.Empty && MinX <= o.MaxX && MaxX >= o.MinX && MinY <= o.MaxY && MaxY >= o.MinY && MinZ <= o.MaxZ && MaxZ >= o.MinZ;

        // does this box, widened by margin on x and z only, hold the point's x/z at any height (DestinationSectors.Holds)
        public bool HoldsXZ(float x, float z, float margin) =>
            !Empty && !(x < MinX - margin || x > MaxX + margin || z < MinZ - margin || z > MaxZ + margin);
    }

    // one SectorEnter or SectorExit box: its bounds, whether its collider is enabled, and its GameObject's chain up to the
    // scene root (itself first). It counts only while every link of the chain is active.
    internal sealed class PocketBox
    {
        public Box3 Box;
        public bool Exit, Enabled = true;
        public IList<IPocketObject> Chain = new List<IPocketObject>();
    }

    // a sector whose toDisableOnEnter is not empty (Own); under Shared, any sector of a world where one is not empty
    internal sealed class PocketSector
    {
        public string Name = "";
        public readonly List<PocketBox> Boxes = new List<PocketBox>();
        public readonly List<IPocketObject> Hides = new List<IPocketObject>();
        public bool Loaded;   // its scene is loaded or loading: the game's LoadSector has run for it (Shared: in LoadedSectors)
        public object Key;    // the game's Sector, for the caller
        public PocketRule Rule = PocketRule.Own;
        public IPocketObject Root;   // Shared: the sector's own GameObject, as another sector's list names it
        public readonly List<IPocketObject> Decoys = new List<IPocketObject>();   // Shared: its decoyGameObjects
    }

    internal static class PocketPlan
    {
        // how far a standing capsule may be from a box face and still be called in or out: closer, and the trigger the game
        // runs may disagree with this test, so such a landing is refused rather than guessed (Edge)
        public const float Tolerance = .1f;

        public static HashSet<IPocketObject> Hidden(IEnumerable<PocketSector> loadedAtLanding)
        {
            var landing = new List<PocketSector>(loadedAtLanding);
            if (IsShared(landing)) return SharedHidden(landing);
            var set = new HashSet<IPocketObject>();
            foreach (var p in landing) foreach (var o in p.Hides) if (o != null) set.Add(o);
            return set;
        }

        // what a pocket loaded now but not at the landing hides, minus what a pocket loaded at the landing hides: shown there
        public static HashSet<IPocketObject> Shown(IEnumerable<PocketSector> all, ICollection<PocketSector> loadedAtLanding)
        {
            var every = new List<PocketSector>(all);
            if (IsShared(every) || IsShared(loadedAtLanding)) return SharedShown(every, loadedAtLanding);
            var hidden = Hidden(loadedAtLanding);
            var set = new HashSet<IPocketObject>();
            foreach (var p in every)
                if (p.Loaded && !loadedAtLanding.Contains(p))
                    foreach (var o in p.Hides) if (o != null && !hidden.Contains(o)) set.Add(o);
            return set;
        }

        public static bool IsShared(IEnumerable<PocketSector> set)
        {
            if (set != null) foreach (var p in set) if (p != null && p.Rule == PocketRule.Shared) return true;
            return false;
        }

        // Shared, RefreshDisabledOnEnter over the landing's loaded sectors: off are the objects every one of them lists (a
        // listed Sector: its decoys), and the decoys of every landing sector (its scene has loaded: SceneLoaded hid them, and the
        // refresh passes over a listed sector that is loaded)
        private static HashSet<IPocketObject> SharedHidden(IList<PocketSector> landing)
        {
            var set = new HashSet<IPocketObject>();
            if (landing.Count == 0) return set;   // nothing loaded: the refresh goes over nothing
            foreach (var o in landing[0].Hides) if (o != null && ListedByAll(landing, o)) Expand(o, set);
            foreach (var p in landing) foreach (var d in p.Decoys) if (d != null) set.Add(d);
            return set;
        }

        // Shared: on at the landing are the objects a sector loaded now or at the landing lists that not every landing sector
        // lists (the refresh shows them; one only a sector the player leaves lists comes back with its unload), and the decoys
        // of a sector loaded now that the landing leaves and whose root no landing sector lists (SceneUnLoaded shows them)
        private static HashSet<IPocketObject> SharedShown(IList<PocketSector> all, ICollection<PocketSector> landing)
        {
            var at = new List<PocketSector>(landing);
            var hidden = SharedHidden(at);
            var set = new HashSet<IPocketObject>();
            var touched = new List<PocketSector>(at);
            foreach (var p in all) if (p.Loaded && !landing.Contains(p)) touched.Add(p);
            foreach (var p in touched) foreach (var o in p.Hides) if (o != null && !ListedByAll(at, o)) Expand(o, set);
            foreach (var p in all)
                if (p.Loaded && !landing.Contains(p) && (p.Root == null || !ListedByAny(at, p.Root)))
                    foreach (var d in p.Decoys) if (d != null) set.Add(d);
            set.ExceptWith(hidden);
            return set;
        }

        // Shared: the objects the game itself may switch for these sectors (every listed object, a listed Sector's decoys
        // for it, and each sector's own decoys): what a load done before the landing check puts back as it was
        public static HashSet<IPocketObject> Touchable(IEnumerable<PocketSector> all)
        {
            var set = new HashSet<IPocketObject>();
            if (all == null) return set;
            foreach (var p in all)
            {
                foreach (var o in p.Hides) if (o != null) Expand(o, set);
                foreach (var d in p.Decoys) if (d != null) set.Add(d);
            }
            return set;
        }

        // the refresh's test: hidden only while every loaded sector lists it (none loaded: it never runs)
        private static bool ListedByAll(IList<PocketSector> loaded, IPocketObject o)
        {
            if (loaded.Count == 0) return false;
            foreach (var p in loaded) if (!p.Hides.Contains(o)) return false;
            return true;
        }

        private static bool ListedByAny(IList<PocketSector> loaded, IPocketObject o)
        {
            foreach (var p in loaded) if (p.Hides.Contains(o)) return true;
            return false;
        }

        // the objects the game actually switches for one listed object: itself, or a Sector's decoys
        private static void Expand(IPocketObject o, HashSet<IPocketObject> into)
        {
            if (o is IPocketSectorItem sector) { foreach (var d in sector.Decoys) if (d != null) into.Add(d); }
            else into.Add(o);
        }

        // is this chain active once the pockets of the landing are in place: nothing in it hidden there, and everything in it
        // active now or shown there. With no pockets at all this is activeInHierarchy, as 0.3.3's scan read it.
        public static bool ActiveAt(IList<IPocketObject> chain, HashSet<IPocketObject> hidden, HashSet<IPocketObject> shown)
        {
            if (chain == null) return false;
            foreach (var o in chain)
            {
                if (o == null) return false;
                if (hidden.Contains(o)) return false;
                if (!o.ActiveSelf && !shown.Contains(o)) return false;
            }
            return true;
        }

        // the pockets loaded with the player's standing capsule here: those with an enabled box the capsule overlaps that is
        // not hidden by another pocket loaded here. Worked to a fixed point; null when there is none (two pockets that each
        // hide the other's box: which loads first decides, and the game's trigger order is not ours to guess).
        public static HashSet<PocketSector> At(IList<PocketSector> all, Box3 capsule)
        {
            var now = new HashSet<PocketSector>();
            if (all == null || all.Count == 0) return now;
            foreach (var p in all) if (Overlaps(p, capsule, null, null)) now.Add(p);
            for (int round = 0; round < 8; round++)
            {
                var hidden = Hidden(now);
                var shown = Shown(all, now);
                var next = new HashSet<PocketSector>();
                foreach (var p in all) if (Overlaps(p, capsule, hidden, shown)) next.Add(p);
                if (next.SetEquals(now)) return now;
                now = next;
            }
            return null;
        }

        private static bool Overlaps(PocketSector p, Box3 capsule, HashSet<IPocketObject> hidden, HashSet<IPocketObject> shown)
        {
            foreach (var b in p.Boxes)
            {
                if (b == null || !b.Enabled || !b.Box.Intersects(capsule)) continue;
                if (hidden == null || ActiveAt(b.Chain, hidden, shown)) return true;
            }
            return false;
        }

        // is this capsule within Tolerance of a pocket's box face, where the game's trigger and this test may disagree?
        public static bool Edge(IList<PocketSector> all, Box3 capsule)
        {
            var wide = At(all, capsule.Grow(Tolerance));
            var tight = At(all, capsule.Grow(-Tolerance));
            return wide == null || tight == null || !wide.SetEquals(tight);
        }

        // the pockets whose box holds this x/z at any height (with the player's margin): the ones a landing here may meet
        public static List<PocketSector> Near(IList<PocketSector> all, float x, float z, float margin)
        {
            var near = new List<PocketSector>();
            if (all == null) return near;
            foreach (var p in all)
            {
                bool hit = p.Loaded;
                foreach (var b in p.Boxes) if (!hit && b != null && b.Enabled && b.Box.HoldsXZ(x, z, margin)) hit = true;
                if (hit) near.Add(p);
            }
            return near;
        }

        public static string Names(IEnumerable<PocketSector> set)
        {
            if (set == null) return "(undecided)";
            var names = new List<string>();
            foreach (var p in set) names.Add(p.Name);
            names.Sort(StringComparer.Ordinal);
            return names.Count == 0 ? "none" : string.Join(", ", names.ToArray());
        }
    }

    // the landing check's frame: the world as the player will find it at the landing (what the landing's pockets hide off,
    // what the pockets the player leaves hide back on), and exactly that undone again when the teleport does not happen
    internal sealed class PocketSwitch
    {
        private readonly List<KeyValuePair<IPocketObject, bool>> changed = new List<KeyValuePair<IPocketObject, bool>>();

        public int Count => changed.Count;

        public int Apply(IList<PocketSector> all, ICollection<PocketSector> loadedAtLanding)
        {
            if (all == null || all.Count == 0) return 0;
            foreach (var o in PocketPlan.Shown(all, loadedAtLanding))
                if (!o.ActiveSelf) { o.SetActive(true); changed.Add(new KeyValuePair<IPocketObject, bool>(o, false)); }
            foreach (var o in PocketPlan.Hidden(loadedAtLanding))
                if (o.ActiveSelf) { o.SetActive(false); changed.Add(new KeyValuePair<IPocketObject, bool>(o, true)); }
            return changed.Count;
        }

        // no teleport: everything back as it was, last change first
        public int Undo(Action<string> log = null)
        {
            int undone = 0;
            for (int i = changed.Count - 1; i >= 0; i--)
            {
                try { changed[i].Key.SetActive(changed[i].Value); undone++; }
                catch (Exception error) { log?.Invoke("A world object switched for the landing check could not be switched back: " + error.GetType().Name); }
            }
            changed.Clear();
            return undone;
        }

        // the player arrived: this is now the game's own state, and its triggers carry on from here
        public void Keep() => changed.Clear();
    }
}
