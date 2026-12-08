// GamesOMG Teleport 0.3.4: the game's side of Pockets.cs. Sector.toDisableOnEnter is read by name (reflection), so one DLL
// runs on build 26411416 (no such field: no pockets, 0.3.3's path) and on the Magnetaris build (26763323 and after).
// Every SectorEnter / SectorExit is read, active or not: a box under a sector root another pocket hides is inactive now,
// and active again at a landing outside that pocket. Collider.bounds is empty on an inactive object, so a BoxCollider's
// box is worked out from its own centre, size and transform (SectorEnter and SectorExit both require one).
// Which rule the lists follow is read from the build too (Pockets.cs PocketRule): the field alone is 26763323's rule (Own);
// the field with Sector.RefreshDisabledOnEnter is the newer one (Shared), where every sector of a world with a list counts.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Reflection;
using SpaceCraft;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace GamesOMG.PlanetCrafterTeleport
{
    internal static class PocketScan
    {
        private static readonly FieldInfo HidesField = typeof(Sector).GetField("toDisableOnEnter", BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic);

        // false on build 26411416: the field is not there, and the mod runs exactly as 0.3.3 did
        public static bool Readable => HidesField != null && typeof(IEnumerable).IsAssignableFrom(HidesField.FieldType);

        // the game's own refresh (static, no arguments): present from build 26923094, where it decides what the lists hide
        private static readonly MethodInfo RefreshMethod = typeof(Sector).GetMethod("RefreshDisabledOnEnter",
            BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic, null, Type.EmptyTypes, null);

        public static readonly PocketRule Rule = !Readable ? PocketRule.None : RefreshMethod != null ? PocketRule.Shared : PocketRule.Own;

        public static string RuleName => Rule == PocketRule.Shared ? "shared (a listed object is hidden while every loaded sector lists it)"
            : Rule == PocketRule.Own ? "own (each loaded sector hides its list)" : "none";

        // Shared: the game's RefreshDisabledOnEnter over what is loaded now, exactly as its own loads, unloads and map run it
        public static bool RunRefresh()
        {
            if (Rule != PocketRule.Shared) return false;
            RefreshMethod.Invoke(null, null);
            return true;
        }

        // Shared: in the game's own set of loaded sectors (what its refresh goes over)
        public static bool InLoadedSectors(Sector s) => s != null && Sector.LoadedSectors.Contains(s.gameObject);

        // one GameObject, the same wrapper for the same object everywhere in one snapshot (the plan compares by reference)
        internal class Go : IPocketObject
        {
            public readonly GameObject Obj;
            public Go(GameObject o) { Obj = o; }
            public bool ActiveSelf => Obj != null && Obj.activeSelf;
            public void SetActive(bool on) { if (Obj != null) Obj.SetActive(on); }
        }

        // Shared: a GameObject that carries a Sector; a list naming it switches its decoys (Pockets.cs IPocketSectorItem)
        internal sealed class SectorGo : Go, IPocketSectorItem
        {
            public IList<IPocketObject> Decoys { get; } = new List<IPocketObject>();
            public SectorGo(GameObject o) : base(o) { }
        }

        internal sealed class Box
        {
            public Sector Sector;
            public Collider Collider;
            public PocketBox Plan;
        }

        // every sector box on the loaded scenes, and every pocket, as they are this frame
        internal sealed class Snapshot
        {
            public readonly List<Box> Boxes = new List<Box>();
            public readonly List<PocketSector> Pockets = new List<PocketSector>();
            public readonly Dictionary<Sector, PocketSector> PocketOf = new Dictionary<Sector, PocketSector>();
            private readonly Dictionary<GameObject, Go> wrappers = new Dictionary<GameObject, Go>();

            public Go Wrap(GameObject o)
            {
                if (o == null) return null;
                if (wrappers.TryGetValue(o, out var w)) return w;
                if (Rule == PocketRule.Shared && o.TryGetComponent<Sector>(out var sector))
                {
                    var item = new SectorGo(o);
                    wrappers[o] = item;
                    foreach (var d in DecoysOf(sector)) item.Decoys.Add(Wrap(d));
                    return item;
                }
                wrappers[o] = w = new Go(o);
                return w;
            }

            public HashSet<PocketSector> Of(IEnumerable<Sector> sectors)
            {
                var set = new HashSet<PocketSector>();
                if (sectors != null) foreach (var s in sectors) if (s != null && PocketOf.TryGetValue(s, out var p)) set.Add(p);
                return set;
            }

            public static HashSet<Sector> SectorsOf(IEnumerable<PocketSector> set)
            {
                var sectors = new HashSet<Sector>();
                if (set != null) foreach (var p in set) if (p.Key is Sector s && s != null) sectors.Add(s);
                return sectors;
            }
        }

        public static List<GameObject> HidesOf(Sector sector)
        {
            var list = new List<GameObject>();
            if (!Readable || sector == null) return list;
            if (HidesField.GetValue(sector) is IEnumerable items)
                foreach (var item in items) if (item is GameObject o && o != null) list.Add(o);
            return list;
        }

        public static List<GameObject> DecoysOf(Sector sector)
        {
            var list = new List<GameObject>();
            if (sector != null && sector.decoyGameObjects != null)
                foreach (var o in sector.decoyGameObjects) if (o != null) list.Add(o);
            return list;
        }

        public static Snapshot Take()
        {
            var snap = new Snapshot();
            foreach (var entry in UnityEngine.Object.FindObjectsByType<SectorEnter>(FindObjectsInactive.Include, FindObjectsSortMode.None))
                if (entry != null && entry.gameObject.scene.IsValid()) Add(snap, entry.sector, entry.collider, false);
            foreach (var exit in UnityEngine.Object.FindObjectsByType<SectorExit>(FindObjectsInactive.Include, FindObjectsSortMode.None))
                if (exit != null && exit.gameObject.scene.IsValid()) Add(snap, exit.sector, exit.collider, true);
            if (!Readable) return snap;
            if (Rule == PocketRule.Shared) return TakeShared(snap);
            var seen = new HashSet<Sector>();
            foreach (var box in snap.Boxes)
            {
                if (box.Sector == null || !seen.Add(box.Sector)) continue;
                var hides = HidesOf(box.Sector);
                if (hides.Count == 0) continue;
                var p = new PocketSector { Name = box.Sector.gameObject.name, Key = box.Sector, Loaded = SceneManager.GetSceneByName(box.Sector.gameObject.name).IsValid() };
                foreach (var o in hides) p.Hides.Add(snap.Wrap(o));
                snap.Pockets.Add(p);
                snap.PocketOf[box.Sector] = p;
            }
            foreach (var box in snap.Boxes)
                if (box.Sector != null && snap.PocketOf.TryGetValue(box.Sector, out var p)) p.Boxes.Add(box.Plan);
            return snap;
        }

        // Shared: when any sector here has a list, every sector is part of the rule (one loaded with an empty list shows what
        // the others hide): each sector with a box, and each in the game's loaded set, with its list, root and own decoys
        private static Snapshot TakeShared(Snapshot snap)
        {
            var sectors = new List<Sector>();
            var seen = new HashSet<Sector>();
            foreach (var box in snap.Boxes) if (box.Sector != null && seen.Add(box.Sector)) sectors.Add(box.Sector);
            foreach (var go in Sector.LoadedSectors)
                if (go != null && go.TryGetComponent<Sector>(out var loaded) && seen.Add(loaded)) sectors.Add(loaded);
            bool any = false;
            var lists = new Dictionary<Sector, List<GameObject>>();
            foreach (var s in sectors) { var hides = HidesOf(s); lists[s] = hides; any |= hides.Count > 0; }
            if (!any) return snap;   // no list on this world (the six older ones): nothing decided, 0.3.3's path
            foreach (var s in sectors)
            {
                var p = new PocketSector { Name = s.gameObject.name, Key = s, Rule = PocketRule.Shared, Loaded = InLoadedSectors(s), Root = snap.Wrap(s.gameObject) };
                foreach (var o in lists[s]) p.Hides.Add(snap.Wrap(o));
                foreach (var d in DecoysOf(s)) p.Decoys.Add(snap.Wrap(d));
                snap.Pockets.Add(p);
                snap.PocketOf[s] = p;
            }
            foreach (var box in snap.Boxes)
                if (box.Sector != null && snap.PocketOf.TryGetValue(box.Sector, out var p)) p.Boxes.Add(box.Plan);
            return snap;
        }

        private static void Add(Snapshot snap, Sector sector, Collider collider, bool exit)
        {
            if (sector == null || collider == null) return;
            var chain = new List<IPocketObject>();
            for (var t = collider.transform; t != null; t = t.parent) chain.Add(snap.Wrap(t.gameObject));
            snap.Boxes.Add(new Box
            {
                Sector = sector, Collider = collider,
                Plan = new PocketBox { Box = BoundsOf(collider), Exit = exit, Enabled = collider.enabled, Chain = chain },
            });
        }

        // the collider's world bounds; worked out by hand while its object is inactive (Unity reports none then)
        public static Box3 BoundsOf(Collider collider)
        {
            if (collider == null) return new Box3(1, 1, 1, 0, 0, 0);
            if (collider.gameObject.activeInHierarchy && collider.enabled) return Of(collider.bounds);
            if (collider is BoxCollider box)
            {
                var m = box.transform.localToWorldMatrix;
                Vector3 c = box.center, h = box.size * .5f;
                float minX = float.PositiveInfinity, minY = float.PositiveInfinity, minZ = float.PositiveInfinity;
                float maxX = float.NegativeInfinity, maxY = float.NegativeInfinity, maxZ = float.NegativeInfinity;
                for (int i = 0; i < 8; i++)
                {
                    var p = m.MultiplyPoint3x4(new Vector3(c.x + ((i & 1) == 0 ? -h.x : h.x), c.y + ((i & 2) == 0 ? -h.y : h.y), c.z + ((i & 4) == 0 ? -h.z : h.z)));
                    minX = Mathf.Min(minX, p.x); minY = Mathf.Min(minY, p.y); minZ = Mathf.Min(minZ, p.z);
                    maxX = Mathf.Max(maxX, p.x); maxY = Mathf.Max(maxY, p.y); maxZ = Mathf.Max(maxZ, p.z);
                }
                return new Box3(minX, minY, minZ, maxX, maxY, maxZ);
            }
            return new Box3(1, 1, 1, 0, 0, 0);   // another collider shape on an inactive object: not read
        }

        public static Box3 Of(Bounds b) => new Box3(b.min.x, b.min.y, b.min.z, b.max.x, b.max.y, b.max.z);

        // the player's standing capsule with its feet (the transform's position) at `feet`
        public static Box3 Capsule(PlayerMainController player, Vector3 feet)
        {
            var body = player != null ? player.GetComponent<CharacterController>() : null;
            if (body == null) return Box3.Around(feet.x, feet.y + 1, feet.z, .5f, 1, .5f);
            Vector3 scale = player.transform.lossyScale;
            float height = body.height * Mathf.Abs(scale.y);
            float radius = body.radius * Mathf.Max(Mathf.Abs(scale.x), Mathf.Abs(scale.z));
            Vector3 center = feet + player.transform.TransformVector(body.center);
            return Box3.Around(center.x, center.y, center.z, radius, Mathf.Max(height / 2, radius), radius);
        }

        // the scene a pocket loads (its colliders leave with it when the player leaves its box)
        public static Scene SceneOf(PocketSector p) => p != null && p.Key is Sector s && s != null ? SceneManager.GetSceneByName(s.gameObject.name) : default;

        // Shared: a sector whose scene is still there but is out of the game's loaded set: its unload has not finished, and
        // its decoys come back on only once it has (SceneUnLoaded)
        public static bool Unloading(Sector s) => s != null && SceneManager.GetSceneByName(s.gameObject.name).IsValid() && !InLoadedSectors(s);
    }
}
