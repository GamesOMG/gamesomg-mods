// ChatGPT C56: preload only destination sectors, using the game's own streaming API.
// 0.2.6: a sector whose SectorExit box holds the target loads too. The game unloads a sector only when the player leaves
// that box (SectorExit.OnTriggerExit), so a player standing in it past the entry box has it loaded: Toxicity's
// Prison_Interior floor is 14.5 m past its entry box. The landing research does the same (floors.py loaded_at).
// 0.3.4 (Magnetaris): a pocket (a sector with a non-empty toDisableOnEnter, Pockets.cs) loads only when the landing's
// standing capsule is inside its entry or exit box in 3D, never on x/z at any height: loading one hides terrain and other
// sectors' roots at once. Loading it keeps what it hides on (as it was) until the landing check's frame, so the player is
// never left standing on ground the load took away; a box hidden at the landing does not load its sector; a pocket this
// request loaded and the landing does not keep is unloaded again (Reconcile), once its scene has finished loading.
// Build 26923094 on (Pockets.cs PocketRule.Shared): a list hides an object only while every loaded sector lists it, so a
// sector loaded with an empty list shows what the others hide. On a world with any list, every sector is a pocket here:
// one loads only for a landing that stands in it, and none is loaded on x/z alone. A load before the landing check can now
// show as well as hide, and both are put back as they were; after the move the game's own refresh settles what is shown.
using System;
using System.Collections.Generic;
using SpaceCraft;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace GamesOMG.PlanetCrafterTeleport
{
    internal sealed class DestinationSectors
    {
        private readonly List<Sector> sectors = new List<Sector>();
        private readonly List<Sector> requested = new List<Sector>();
        private readonly HashSet<Sector> seen = new HashSet<Sector>();
        private PocketScan.Snapshot snap;
        private HashSet<Sector> landing = new HashSet<Sector>();   // the pockets loaded at the landing (by Sector)
        private float margin;
        private readonly PlayerMainController player;

        // pockets this request asked the game to load (scene not there before): held until a landing keeps or drops them
        public readonly HashSet<Sector> PocketsLoaded = new HashSet<Sector>();

        private DestinationSectors(PlayerMainController player) { this.player = player; }

        public PocketScan.Snapshot Snap => snap;
        public bool HasPockets => snap != null && snap.Pockets.Count > 0;
        public HashSet<Sector> Landing => landing;

        // landingPockets: the pockets the landing will stand in. Null: worked out here from the target (its height when it
        // has one; a ~ height keeps the pockets loaded now).
        // reach (0.3.6, the way back to where you died): the landing may be anywhere this far round the target, so every sector
        // that close loads, not only the ones over it.
        public static bool TryStart(PlayerMainController player, TeleportRequest target,
            out DestinationSectors loading, out string reason, ICollection<Sector> landingPockets = null, float reach = 0)
        {
            reason = null;
            loading = new DestinationSectors(player);
            var body = player.GetComponent<CharacterController>();
            loading.margin = (body != null ? body.bounds.extents.magnitude + 1f : 3f) + reach;
            loading.snap = PocketScan.Take();
            if (landingPockets != null) loading.landing = new HashSet<Sector>(landingPockets);
            else if (!loading.Guess(target)) { reason = L.T("land.pocketEdge"); return false; }
            return loading.Add(target, out reason) >= 0;
        }

        // a first answer before any landing is found: the standing capsule at the target's height
        private bool Guess(TeleportRequest target)
        {
            landing = new HashSet<Sector>();
            if (!HasPockets) return true;
            if (target.AutomaticHeight)
            {
                foreach (var p in PocketPlan.Near(snap.Pockets, target.X, target.Z, margin))
                    if (p.Loaded && p.Key is Sector s) landing.Add(s);
                return true;
            }
            var at = PocketPlan.At(snap.Pockets, PocketScan.Capsule(player, new Vector3(target.X, target.Y, target.Z)));
            if (at == null) return false;
            landing = PocketScan.Snapshot.SectorsOf(at);
            return true;
        }

        // the next pass, when the landing found stands in other pockets than the first answer: load what it adds
        public bool Retarget(TeleportRequest target, ICollection<Sector> landingPockets, out string reason)
        {
            landing = new HashSet<Sector>(landingPockets);
            snap = PocketScan.Take();
            return Add(target, out reason) >= 0;
        }

        // look further round the same target
        public bool Widen(TeleportRequest target, float more, out string reason)
        {
            margin += more;
            snap = PocketScan.Take();
            return Add(target, out reason) >= 0;
        }

        // 0.2.5: a sector's own scene can hold the entry box of another (Selenea's River wreck enters from inside the
        // Hills sector), which does not exist until its parent loads. Once everything requested is loaded, scan again:
        // true when that found a new sector to wait for (the landing research loads them the same way, floors.py).
        public bool Rescan(TeleportRequest target, out string reason)
        {
            snap = PocketScan.Take();
            return Add(target, out reason) > 0;
        }

        private int Add(TeleportRequest target, out string reason, bool capped = true)
        {
            reason = null;
            var added = new List<Sector>();
            var atLanding = snap.Of(landing);
            var hidden = PocketPlan.Hidden(atLanding);
            var shown = PocketPlan.Shown(snap.Pockets, atLanding);
            foreach (var box in snap.Boxes)
            {
                var sector = box.Sector;
                if (sector == null || !box.Plan.Enabled || seen.Contains(sector)) continue;
                if (snap.PocketOf.ContainsKey(sector))
                {
                    // a pocket: only the landing's own, whatever the x/z test says
                    if (!landing.Contains(sector)) continue;
                }
                else if (!PocketPlan.ActiveAt(box.Plan.Chain, hidden, shown) || !box.Plan.Box.HoldsXZ(target.X, target.Z, margin))
                    continue;   // hidden at the landing, or not over it (with no pockets: activeInHierarchy and x/z, as 0.3.3)
                seen.Add(sector);
                added.Add(sector);
            }
            sectors.AddRange(added);
            if (capped && sectors.Count > 16)
            {
                reason = L.T("land.tooManySectors");
                return -1;
            }
            foreach (var sector in added)
            {
                var scene = SceneManager.GetSceneByName(sector.gameObject.name);
                // An existing loading scene belongs to the game, not to this request's cleanup.
                if (!scene.IsValid()) requested.Add(sector);
                if (scene.isLoaded) continue;
                if (snap.PocketOf.TryGetValue(sector, out var pocket) && !scene.IsValid()) LoadPocket(sector, pocket);
                else sector.LoadSector();
            }
            return added.Count;
        }

        // the game's own load, then what it just hid back on: the player is still standing where they were, and the landing
        // check's frame (PocketSwitch) is the one place the pocket's hiding happens before the move
        private void LoadPocket(Sector sector, PocketSector pocket)
        {
            if (pocket.Rule == PocketRule.Shared)
            {
                // the game's refresh after this load goes over every loaded sector's list: whatever it switches either way
                // (objects, listed sectors' decoys) is put back, so the player stands in the world they had until the check
                var before = new List<KeyValuePair<IPocketObject, bool>>();
                foreach (var o in PocketPlan.Touchable(snap.Pockets)) before.Add(new KeyValuePair<IPocketObject, bool>(o, o.ActiveSelf));
                sector.LoadSector();
                foreach (var kv in before) if (kv.Key.ActiveSelf != kv.Value) kv.Key.SetActive(kv.Value);
                pocket.Loaded = PocketScan.InLoadedSectors(sector);
                PocketsLoaded.Add(sector);
                return;
            }
            var was = new List<IPocketObject>();
            foreach (var o in pocket.Hides) if (o != null && o.ActiveSelf) was.Add(o);
            sector.LoadSector();
            foreach (var o in was) if (!o.ActiveSelf) o.SetActive(true);
            pocket.Loaded = true;
            PocketsLoaded.Add(sector);
        }

#if SURVEY
        // The landing survey (test-only build) loads, in one go, the sectors of every spot it will check around a POI:
        // what the mod loads for each of them. No 16-sector cap here; CountFor says what the mod would load for ONE spot.
        // 0.3.4: each spot's pockets by the same 3D rule as a teleport's first answer.
        public int Extend(TeleportRequest target)
        {
            var keep = landing;
            Guess(target);
            landing.UnionWith(keep);
            return Add(target, out _, capped: false);
        }

        public int CountFor(TeleportRequest target)
        {
            var hit = new HashSet<Sector>();
            var at = HasPockets && !target.AutomaticHeight ? PocketPlan.At(snap.Pockets, PocketScan.Capsule(player, new Vector3(target.X, target.Y, target.Z))) : new HashSet<PocketSector>();
            foreach (var box in snap.Boxes)
            {
                if (box.Sector == null || !box.Plan.Enabled) continue;
                if (snap.PocketOf.TryGetValue(box.Sector, out var p)) { if (at != null && at.Contains(p)) hit.Add(box.Sector); continue; }
                if (box.Plan.Box.HoldsXZ(target.X, target.Z, margin) && box.Collider.gameObject.activeInHierarchy) hit.Add(box.Sector);
            }
            return hit.Count;
        }

        // a requested scene that is neither loaded nor loading (unloaded under it as the player left its exit box): ask again
        public void Retry()
        {
            foreach (var sector in sectors)
                if (sector != null && !SceneManager.GetSceneByName(sector.gameObject.name).IsValid()) sector.LoadSector();
        }

        // the entry and exit boxes again (after a load round), without adding anything yet: Extend each spot after it
        public void Refresh()
        {
            snap = PocketScan.Take();
        }

        public int Count => sectors.Count;
#endif

        public bool Ready
        {
            get
            {
                foreach (var sector in sectors)
                    if (sector != null && !SceneManager.GetSceneByName(sector.gameObject.name).isLoaded) return false;
                return true;
            }
        }

        // the pockets loaded at this landing, and the scenes of pockets loaded now that the landing leaves: their colliders
        // go with them (the game unloads a pocket as the player leaves its exit box), so the landing check passes through them
        public HashSet<int> LeavingScenes()
        {
            var scenes = new HashSet<int>();
            if (!HasPockets) return scenes;
            foreach (var p in snap.Pockets)
            {
                if (!(p.Key is Sector s) || s == null || landing.Contains(s)) continue;
                var scene = SceneManager.GetSceneByName(s.gameObject.name);
                if (scene.IsValid()) scenes.Add(scene.handle);
            }
            return scenes;
        }

        // the pockets the standing capsule at this landing is in (null: undecidable), and whether it is within a hair of a
        // box face. A fresh read: the check frame changed what is active.
        public HashSet<Sector> PocketsAt(Vector3 feet, out bool edge)
        {
            edge = false;
            if (!HasPockets) return new HashSet<Sector>();
            // the check frame's world (PocketSwitch applied): a pocket this request loaded counts as loaded, and what it hides
            // counts as shown for any answer without it (Reconcile unloads it then)
            var fresh = PocketScan.Take();
            var capsule = PocketScan.Capsule(player, feet);
            edge = PocketPlan.Edge(fresh.Pockets, capsule);
            var at = PocketPlan.At(fresh.Pockets, capsule);
            return at == null ? null : PocketScan.Snapshot.SectorsOf(at);
        }

        public void ReleaseUnused()
        {
            // Native UnloadSector unloads unconditionally. Another co-op player
            // may have entered a requested scene while this request was failing.
            var occupants = UnityEngine.Object.FindObjectsByType<PlayerMainController>(FindObjectsSortMode.None);
            var local = new[] { player };
            foreach (var sector in requested)
            {
                if (sector == null || !SceneManager.GetSceneByName(sector.gameObject.name).isLoaded) continue;
                // 0.3.4: a pocket follows the local player only, as the game's own triggers do (they read the active player)
                bool pocket = snap != null && snap.PocketOf.ContainsKey(sector);
                bool needed = false;
                foreach (var box in snap != null ? snap.Boxes : new List<PocketScan.Box>())
                    if (box.Sector == sector && box.Collider != null && box.Collider.gameObject.activeInHierarchy
                        && Occupied(box.Collider, pocket ? local : occupants)) { needed = true; break; }
                if (!needed) { sector.UnloadSector(); PocketsLoaded.Remove(sector); }
            }
        }

        // the pockets this request loaded that are still loading: Reconcile them once they have loaded (Plugin.Settle).
        // Shared: also any sector still unloading (its decoys come back only once it has), so the refresh runs after both
        public List<Sector> PendingPockets()
        {
            var list = new List<Sector>();
            foreach (var s in PocketsLoaded)
                if (s != null && !SceneManager.GetSceneByName(s.gameObject.name).isLoaded) list.Add(s);
            if (snap != null && PocketScan.Rule == PocketRule.Shared)
                foreach (var s in snap.PocketOf.Keys)
                    if (s != null && !list.Contains(s) && PocketScan.Unloading(s)) list.Add(s);
            return list;
        }

        // 0.3.4: after the move (or a refusal), make the pockets match where the player stands, as the game's triggers would:
        // a loaded pocket the player is not in is unloaded (only `ours` unless strays too: after a move, the pocket the player
        // left may have lost its exit box to the landing's pocket, and its trigger never fires), then every pocket the player
        // is in hides its list again (an unload above shows its list, which can overlap). Returns what it did, for the log.
        // Shared (26923094 on): the same unloads (the game's UnloadSector, which refreshes by itself), then no hiding of our
        // own at all: the game's RefreshDisabledOnEnter over what is loaded, so nothing is off that the game would show.
        public static string Reconcile(PlayerMainController player, ICollection<Sector> ours, bool strays)
        {
            if (player == null || !PocketScan.Readable) return null;
            var snap = PocketScan.Take();
            if (snap.Pockets.Count == 0) return null;
            var body = player.GetComponent<CharacterController>();
            var capsule = body != null && body.enabled ? PocketScan.Of(body.bounds) : PocketScan.Capsule(player, player.transform.position);
            var keep = PocketPlan.At(snap.Pockets, capsule);
            if (keep == null) return "pockets: undecidable at the player, left as they are";
            var said = new List<string>();
            foreach (var p in snap.Pockets)
            {
                if (keep.Contains(p) || !(p.Key is Sector s) || s == null) continue;
                if (!strays && (ours == null || !ours.Contains(s))) continue;
                var scene = SceneManager.GetSceneByName(s.gameObject.name);
                // in LoadedSectors until its UnloadSector runs: one the game's own exit trigger already let go is not unloaded twice
                if (scene.isLoaded && Sector.LoadedSectors.Contains(s.gameObject)) { s.UnloadSector(); said.Add("unloaded " + p.Name); }
            }
            if (PocketScan.Rule == PocketRule.Shared)
            {
                if (PocketScan.RunRefresh()) said.Add("the game's refresh over " + PocketPlan.Names(LoadedNow(snap)));
                return "pockets: " + string.Join("; ", said.ToArray());
            }
            foreach (var p in keep)
            {
                if (!p.Loaded) continue;   // the game's own trigger loads it (and hides its list) if the player is in its entry box
                int hid = 0;
                foreach (var o in p.Hides) if (o != null && o.ActiveSelf) { o.SetActive(false); hid++; }
                if (hid > 0) said.Add(p.Name + " hid " + hid + " again");
            }
            return said.Count == 0 ? null : "pockets: " + string.Join("; ", said.ToArray());
        }

        // Shared: the sectors in the game's loaded set right now (a fresh read: the unloads above have just run)
        private static List<PocketSector> LoadedNow(PocketScan.Snapshot snap)
        {
            var list = new List<PocketSector>();
            foreach (var p in snap.Pockets) if (p.Key is Sector s && PocketScan.InLoadedSectors(s)) list.Add(p);
            return list;
        }

        private static bool Occupied(Collider box, PlayerMainController[] occupants)
        {
            if (box == null) return false;
            var bounds = box.bounds;
            foreach (var occupant in occupants)
            {
                if (occupant == null) continue;
                var body = occupant.GetComponent<CharacterController>();
                // A remote player's controller can be disabled; its
                // transform still keeps the native scene in use.
                if (bounds.Contains(occupant.transform.position)
                    || (body != null && body.enabled && bounds.Intersects(body.bounds)))
                    return true;
            }
            return false;
        }
    }
}
