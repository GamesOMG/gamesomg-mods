// GamesOMG Teleport 0.3.6: notices when you die. The game says so itself (PlayerStatus.OnPlayerDied, on the dying player's own
// machine and before it moves them), so in co-op it is only ever your own death, host or guest. What the world's setting
// makes of it:
//   · drop some items: the game puts them in a canister on the ground by you. It turns up a moment later, for a guest by way
//     of the host, so the mod looks for it for a few seconds: the canister that wasn't there before.
//   · drop all items (they're gone) or no consequences: there is nothing to fetch, only the spot.
//   · delete the save: there is nothing to go back to. Nothing is kept, nothing is shown.
// Two things that look like a death and aren't a spot to go back to: a portal that closes with you inside its wreck sends you
// home by the same road (nobody was dying), and a wreck you did die in is only reached through its portal.
// The handler runs inside the game's own respawn: it never throws.
using System;
using System.Collections.Generic;
using BepInEx.Logging;
using SpaceCraft;
using Unity.Netcode;
using UnityEngine;

namespace GamesOMG.PlanetCrafterTeleport
{
    internal sealed class DeathWatch
    {
        private const float LookFor = 10f, LookEvery = .5f, ThingsWithin = 4f;
        private readonly ManualLogSource log;
        private PlayerMainController player;
        private PlayerStatus status;
        private PlayerGaugesHandler gauges;
        private float dyingAt = float.NegativeInfinity;

        private DeathSpot fresh, looking;
        private bool inWreck;
        private float lookUntil, lookNext;
        private HashSet<int> thereBefore = new HashSet<int>();

        public DeathWatch(ManualLogSource log) { this.log = log; }

        // every frame: follow the local player, and remember when they were last dying
        public void Tick()
        {
            try
            {
                if (Time.frameCount % 30 == 0 || status == null && player != null) Follow();
                if (gauges != null && gauges.GetPlayerIsDying()) dyingAt = Time.unscaledTime;
            }
            catch (Exception error) when (error is MissingReferenceException || error is NullReferenceException) { Drop(); }
        }

        private void Follow()
        {
            var players = InputHold.SafeManager<PlayersManager>();
            var now = players != null ? players.GetActivePlayerController() : null;
            if (now == player && (now == null || status != null)) return;
            Drop();
            if (now == null || !now.IsOwner || !now.IsSpawned) return;
            player = now;
            status = now.GetPlayerStatus();
            gauges = now.GetGaugesHandler();
            if (status != null) status.OnPlayerDied += Died;
        }

        public void Drop()
        {
            if ((object)status != null) status.OnPlayerDied -= Died;
            player = null; status = null; gauges = null;
        }

        private void Died()
        {
            try
            {
                var consequences = Managers.GetManager<GameSettingsHandler>().GetCurrentGameSettings().GetDyingConsequences();
                if (consequences == DataConfig.GameSettingDyingConsequences.DeleteSaveFile) { log.LogInfo("Death: this world's setting deletes the save, so no way back is kept."); return; }
                var wrecks = ProceduralInstancesHandler.Instance;
                bool inside = wrecks != null && wrecks.IsInsideAnInstance(player.transform.position);
                if (inside && Time.unscaledTime - dyingAt > 1.5f) { log.LogInfo("A portal closed with the player inside its wreck: not a death."); return; }
                var feet = Panel.Feet(player);
                string world = PlaceStore.WorldOf(Managers.GetManager<PlanetLoader>().GetCurrentPlanetData().id);
                inWreck = inside;
                fresh = new DeathSpot { World = world, X = feet.x, Y = feet.y, Z = feet.z };
                looking = null;
                if (!inside && consequences == DataConfig.GameSettingDyingConsequences.DropSomeItems)
                {
                    looking = fresh;
                    lookUntil = Time.unscaledTime + LookFor;
                    lookNext = 0;
                    thereBefore = new HashSet<int>();
                    foreach (var c in Canisters()) thereBefore.Add(c.GetInstanceID());
                }
                log.LogInfo("Death: the spot is kept (" + world + ", setting " + consequences + (inside ? ", inside a portal's wreck" : "") + ").");
            }
            catch (Exception error) { log.LogWarning("Death not kept: " + error.GetType().Name); }
        }

        // a death since the last call, or null
        public DeathSpot Take(out bool wreck)
        {
            var d = fresh;
            fresh = null;
            wreck = inWreck;
            return d;
        }

        // the canister of the latest death, once it has turned up: each death once
        public bool ThingsFound(out DeathSpot death, out Vector3 at)
        {
            death = looking;
            at = default;
            if (looking == null || Time.unscaledTime < lookNext) return false;
            lookNext = Time.unscaledTime + LookEvery;
            if (Time.unscaledTime > lookUntil) { looking = null; return false; }
            var c = Closest(looking.X + .5f, looking.Z + .5f, thereBefore, ThingsWithin);
            if (c == null) return false;
            at = c.position;
            looking = null;
            return true;
        }

        // the canister a death left, if it is still there (emptied, the game takes it away)
        public Transform Things(DeathSpot death)
        {
            try { return death.HasThings ? Closest(death.TX, death.TZ, null, .5f) : null; }
            catch (Exception error) { log.LogWarning("Canister not looked for: " + error.GetType().Name); return null; }
        }

        private Transform Closest(float x, float z, HashSet<int> but, float within)
        {
            Transform best = null;
            float bestD = within;
            foreach (var c in Canisters())
            {
                if (but != null && but.Contains(c.GetInstanceID())) continue;
                var p = c.transform.position;
                float d = Mathf.Sqrt((p.x - x) * (p.x - x) + (p.z - z) * (p.z - z));
                if (d < bestD) { best = c.transform; bestD = d; }
            }
            return best;
        }

        // every canister of the kind the game leaves, out of the objects placed on this planet (a guest has them too)
        private IEnumerable<GroupNetworkBase> Canisters()
        {
            string id = status != null && status.canisterGroup != null ? status.canisterGroup.id : null;
            if (string.IsNullOrEmpty(id)) yield break;
            foreach (var o in UnityEngine.Object.FindObjectsByType<GroupNetworkBase>(FindObjectsSortMode.None))
            {
                if (o == null) continue;
                var group = o.GetGroup();
                if (group != null && group.id == id) yield return o;
            }
        }
    }
}
