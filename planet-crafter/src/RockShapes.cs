// GamesOMG Teleport 0.3.6: rocks whose solid shape changes as you come near. The game's PerformancerCreateComplexMesh (on
// thousands of rocks, every planet) gives a rock a collider of its own drawn mesh at Start and then, by the player's distance,
// keeps one of two on: within reach (15 x the rock's largest scale) the drawn mesh; further away the rough hulls it was built with.
// The landing check runs with the player still at the start, so it saw hulls: ore in a hollow was "no standing room", and a
// landing on a hull dropped you onto the rock itself. Here each rock the player will be near gets its near shape for the check
// and the move, through DestinationWake with the other distance switches; a refused teleport puts exactly those back. After a
// move the game's own loop finds them as it would set them itself.
// The set is the game's own (GlobalCoroutineUpdater<PerformancerCreateComplexMesh, PerformancersManager>._components); four
// private members are read by name (the after-patch gate lists the type). Any of them gone: rocks are left as they are.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Reflection;
using SpaceCraft;
using UnityEngine;

namespace GamesOMG.PlanetCrafterTeleport
{
    internal static class RockShapes
    {
        private const BindingFlags Own = BindingFlags.Instance | BindingFlags.NonPublic;
        private static readonly FieldInfo Registered =
            typeof(GlobalCoroutineUpdater<PerformancerCreateComplexMesh, PerformancersManager>).GetField("_components", BindingFlags.Static | BindingFlags.NonPublic);
        private static readonly FieldInfo Mesh = typeof(PerformancerCreateComplexMesh).GetField("complexMeshCollider", Own);
        private static readonly FieldInfo Near = typeof(PerformancerCreateComplexMesh).GetField("_enabled", Own);
        private static readonly FieldInfo Distance = typeof(PerformancerCreateComplexMesh).GetField("disableIfPlayerIsFarerThan", Own);
        private static readonly FieldInfo Hulls = typeof(PerformancerCreateComplexMesh).GetField("_childrenColliders", Own);

        public static bool Available => Registered != null && Mesh != null && Near != null && Distance != null && Hulls != null;

        public static void AddTo(List<IFarSwitch> list)
        {
            if (!Available || !(Registered.GetValue(null) is IEnumerable set)) return;
            foreach (var o in set)
                if (o is PerformancerCreateComplexMesh rock && rock != null) list.Add(new Rock(rock));
        }

        // Is a player standing here (the middle of the capsule, and the head) inside a rock in its near shape? Such a rock is a
        // hollow skin: the standing-room test meets triangles only, so inside one there is "room". Inside = the rock has skin
        // over the head and no underside between, and the player is within its rough hull, which holds all of it (a drawn rock
        // is often open underneath, so a rock overhead alone says nothing). And nothing nearer overhead: under a cave's ceiling
        // you are in the cave, however big the rocks stacked over it are (the in-game survey, 2026-12-13: Humble's caves).
        public static Collider Around(PlayerMainController player, ICollection<int> leaving, Vector3 middle, Vector3 head)
        {
            foreach (var hit in Physics.RaycastAll(new Vector3(head.x, head.y + 400f, head.z), Vector3.down, 400f, ~0, QueryTriggerInteraction.Ignore))
            {
                if (!(hit.collider is MeshCollider mesh) || mesh.convex || !TeleportSafety.Solid(player, mesh, leaving)) continue;
                var rock = mesh.GetComponentInParent<PerformancerCreateComplexMesh>();
                if (rock == null || mesh.Raycast(new Ray(head, Vector3.up), out _, 400f)) continue;
                if (InHull(rock, mesh, middle) && !Roofed(player, leaving, head, LowestSkin(mesh, hit.point, head))) return mesh;
            }
            return null;
        }

        // a ray meets each collider once, at its highest skin there: on down from that one to the skin right over the head
        private static float LowestSkin(Collider mesh, Vector3 top, Vector3 head)
        {
            float y = top.y;
            for (int i = 0; i < 24 && y - .02f > head.y; i++)
            {
                if (!mesh.Raycast(new Ray(new Vector3(head.x, y - .02f, head.z), Vector3.down), out var next, y - .02f - head.y)) break;
                y = next.point.y;
            }
            return y;
        }

        // something solid over the head, its underside towards you, lower than that
        private static bool Roofed(PlayerMainController player, ICollection<int> leaving, Vector3 head, float below)
        {
            foreach (var hit in Physics.RaycastAll(head, Vector3.up, Mathf.Max(0, below - head.y), ~0, QueryTriggerInteraction.Ignore))
                if (hit.distance > 0 && TeleportSafety.Solid(player, hit.collider, leaving)) return true;
            return false;
        }

        // is this the drawn mesh of a rock that changes shape by distance (and not one of its hulls, nor anything else)?
        public static bool IsDrawn(Collider c)
        {
            if (!Available || !(c is MeshCollider mesh) || mesh.convex) return false;
            var rock = mesh.GetComponentInParent<PerformancerCreateComplexMesh>();
            return rock != null && ReferenceEquals(Mesh.GetValue(rock), mesh);
        }

        // the hulls are off while the rock is in its near shape: each is switched on for the one question, and back
        private static bool InHull(PerformancerCreateComplexMesh rock, MeshCollider mesh, Vector3 point)
        {
            if (!Available || !(Hulls.GetValue(rock) is Collider[] hulls)) return false;
            foreach (var hull in hulls)
            {
                if (hull == null || hull == mesh || hull.isTrigger || hull is MeshCollider m && !m.convex) continue;
                bool was = hull.enabled;
                hull.enabled = true;
                bool inside = (hull.ClosestPoint(point) - point).sqrMagnitude < 1e-6f;
                hull.enabled = was;
                if (inside) return true;
            }
            return false;
        }

        private sealed class Rock : IFarSwitch
        {
            private readonly PerformancerCreateComplexMesh rock;
            private readonly Vector3 at;
            private MeshCollider mesh;
            private bool meshWas;
            private List<KeyValuePair<Collider, bool>> was;   // the hulls as they were, while this is switched on

            public Rock(PerformancerCreateComplexMesh rock)
            {
                this.rock = rock;
                at = rock.transform.position;
            }

            public float X => at.x;
            public float Y => at.y;
            public float Z => at.z;
            public float Reach => rock != null && Distance.GetValue(rock) is float f ? f : 0f;
            // the game leaves a rock alone that is switched off, or whose mesh it could not read
            public bool RootActive => rock != null && rock.enabled && rock.gameObject.activeInHierarchy && Mesh.GetValue(rock) is MeshCollider m && m != null;
            public bool ActiveSelf => rock != null && Near.GetValue(rock) is bool near && near;

            public void SetActive(bool on)
            {
                if (on)
                {
                    mesh = Mesh.GetValue(rock) as MeshCollider;
                    if (mesh == null || was != null) return;
                    was = new List<KeyValuePair<Collider, bool>>();
                    meshWas = mesh.enabled;
                    mesh.enabled = true;
                    foreach (var hull in (Collider[])Hulls.GetValue(rock) ?? new Collider[0])
                    {
                        if (hull == null || hull == mesh) continue;
                        was.Add(new KeyValuePair<Collider, bool>(hull, hull.enabled));
                        hull.enabled = false;
                    }
                }
                else if (was != null)
                {
                    foreach (var hull in was) if (hull.Key != null) hull.Key.enabled = hull.Value;
                    if (mesh != null) mesh.enabled = meshWas;
                    was = null;
                }
            }
        }
    }
}
