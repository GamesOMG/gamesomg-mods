// GamesOMG Teleport 0.3.6: the game's side of the way back to where you died (DeathSpot.cs does the looking). Every spot it
// offers has passed the same landing check as any other teleport (TeleportSafety), and one thing more: nothing there that
// would kill you again.
using System;
using System.Collections.Generic;
using SpaceCraft;
using UnityEngine;

namespace GamesOMG.PlanetCrafterTeleport
{
    internal sealed class DeathGround : IDeathGround
    {
        private const float Deep = 500f;   // as far down as the game itself looks for the ground to leave your things on
        private readonly PlayerMainController player;
        private readonly DestinationSectors sectors;
        private readonly DestinationWake wake;
        private readonly Transform things;       // the canister, when it is still there: never ground, never in the way of a line
        private readonly ICollection<int> leaving;

        public DeathGround(PlayerMainController player, DestinationSectors sectors, DestinationWake wake, Transform things)
        {
            this.player = player;
            this.sectors = sectors;
            this.wake = wake;
            this.things = things;
            leaving = sectors.LeavingScenes();
        }

        private static Vector3 V(Spot3 s) => new Vector3(s.X, s.Y, s.Z);
        private bool Mine(Collider c) => things != null && c != null && c.transform.IsChildOf(things);
        private bool Solid(Collider c) => !Mine(c) && TeleportSafety.Solid(player, c, leaving);

        public bool Below(Spot3 from, out float ground)
        {
            ground = float.NegativeInfinity;
            foreach (var hit in Physics.RaycastAll(V(from), Vector3.down, Deep, ~0, QueryTriggerInteraction.Ignore))
                if (hit.point.y > ground && Solid(hit.collider)) ground = hit.point.y;
            return !float.IsInfinity(ground);
        }

        public bool Above(Spot3 from, out float ground)
        {
            ground = float.PositiveInfinity;
            foreach (var hit in Physics.RaycastAll(V(from.Up(Deep)), Vector3.down, Deep, ~0, QueryTriggerInteraction.Ignore))
                if (hit.point.y < ground && Solid(hit.collider)) ground = hit.point.y;
            return !float.IsInfinity(ground);
        }

        // both ways: a surface stops a ray only from its front
        public bool Open(Spot3 a, Spot3 b) => Clear(V(a), V(b)) && Clear(V(b), V(a));

        private bool Clear(Vector3 a, Vector3 b)
        {
            Vector3 way = b - a;
            if (way.sqrMagnitude < 1e-4f) return true;
            foreach (var hit in Physics.RaycastAll(a, way.normalized, way.magnitude, ~0, QueryTriggerInteraction.Ignore))
                if (Solid(hit.collider)) return false;
            return true;
        }

        public bool Stand(Spot3 from, out Spot3 at)
        {
            at = default;
            if (!TeleportSafety.TryResolve(player, new TeleportRequest(from.X, from.Y, from.Z, false), out var spot, out _, out var probe, leaving)) return false;
            if (Mine(probe.Ground) || TeleportSafety.Hurts(player, spot)) return false;
            at = new Spot3(spot.x, spot.y, spot.z);
            return true;
        }

        public bool Sure(Spot3 at, out Spot3 final)
        {
            final = at;
            int before = wake.Count;
            wake.Wake(FarSwitches.Now(), new TeleportRequest(at.X, at.Y, at.Z, false));
            if (wake.Count != before)
            {
                Physics.SyncTransforms();
                if (!Stand(at.Up(1f), out final) || Math.Abs(final.Y - at.Y) > 1f) return false;
            }
            if (!sectors.HasPockets) return true;
            var stands = sectors.PocketsAt(V(final), out bool edge);
            return stands != null && !edge && stands.SetEquals(sectors.Landing);
        }
    }
}
