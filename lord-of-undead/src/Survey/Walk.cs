// Walk (survey build only): the 12-01 walk test. The 11-29 survey judged "can you walk to the pin" and "can you walk
// away" on the game's NavMesh, the ground its AI paths on, and several cave interiors are not on it at all (the cave
// pins' nearest NavMesh is 4-14 m off, on another level). So where the NavMesh says no, this drives the player's OWN
// CharacterController (PlayerMovement.Controller: the capsule the game moves you with, its collisions, steps and slopes)
// and measures what a walking player gets:
//   Walker  along a list of points at 4 m/s, a Controller.Move each frame; the game's own movement runs as well (its
//           gravity keeps you on the ground; nobody presses a key, so it adds no walking of its own). Stops at the
//           end, on no progress for 0.5 s (after skipping up to 3 corners), a fall of 4 m+, the game's fall-death flag
//           or one of its fall-death boxes under or ahead of you, or the time limit. Best = the closest it got (3D).
//           "held still" = our Move moved you but the next frame you were back: the game fights it (every frame is
//           logged to gamesomg-tp-survey-walk.tsv). Then Own switches on for the rest of the run and the survey starts
//           that pin again: the game's movement is paused for each walk (PlayerMovement.DisableMovement, put back with
//           EnableMovement when the walk ends, the pin is dropped or the survey stops) and the walk applies the game's
//           own gravity value itself
//   Route   a way out found by the colliders alone: a breadth-first search over 0.7 m steps from the landing (a wall
//           check at knee height, the floor under the next step at most 0.65 m up or 2.1 m down, a slope under 50
//           degrees, and room for your capsule there) until it reaches ground the NavMesh leads away from (a complete
//           path 40 m off, Survey.WalkOut). The Walker then walks it.
// Unity's CheckCapsule, slopeLimit and stepOffset are not in the game's stripped build: OverlapCapsule and fixed 0.65 m /
// 50 degrees stand in.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using UnityEngine;
using UnityEngine.AI;
using GamePlayer = _Project.Scripts.Player.Player;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal sealed class Walker
    {
        public const float Speed = 4f, Near = 0.7f, Window = 0.5f, MinStep = 0.15f, FallStop = 4f;
        readonly List<Vector3> pts;
        readonly Vector3 end;
        readonly float limit;
        readonly Func<Vector3, float> boxGap;
        readonly string tag;
        readonly StringBuilder log = new StringBuilder();
        int k, skips, frame;
        float t0 = -1, winT, lastGroundY, oursWin;
        Vector3 lastPos, winPos;
        public float Best = 999f, Len;
        public string Stop;
        public static bool Own;            // drive with the game's movement paused (after a "held still")
        bool paused;
        float vy;

        public Walker(List<Vector3> points, float limitS, Func<Vector3, float> boxGap, string tag)
        {
            pts = points; end = points[points.Count - 1]; limit = limitS; this.boxGap = boxGap; this.tag = tag;
        }

        public string Log => log.ToString();
        static float H(Vector3 a, Vector3 b) => Mathf.Sqrt((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z));
        static string F(float v) => v.ToString("0.00", CultureInfo.InvariantCulture);

        /// <summary>One frame. True when the walk is over (Stop says why).</summary>
        public bool Step(GamePlayer p)
        {
            float now = Time.unscaledTime;
            Vector3 pos = p.transform.position;
            if (t0 < 0)
            {
                t0 = now; winT = now; winPos = pos; lastPos = pos; lastGroundY = pos.y;
                if (Own) { try { p.Movement.DisableMovement(); paused = true; } catch (Exception) { } }
            }
            Len += H(pos, lastPos);
            lastPos = pos;
            Best = Math.Min(Best, Vector3.Distance(pos, end));
            bool grounded = false;
            try { grounded = p.Movement.IsGrounded; } catch (Exception) { }
            if (grounded) lastGroundY = pos.y;
            frame++;
            if (lastGroundY - pos.y >= FallStop) return Done(p, pos, "fell " + (lastGroundY - pos.y).ToString("0", CultureInfo.InvariantCulture) + " m");
            bool df = false;
            try { df = p.Movement.IsFallingInDeathCollider; } catch (Exception) { }
            if (df || boxGap(pos) <= 0.5f) { Teleporter.ClearDeathFall(p); return Done(p, pos, "the fall-death zone"); }
            if (now - t0 > limit) return Done(p, pos, "time (" + limit.ToString("0", CultureInfo.InvariantCulture) + " s)");
            Vector3 target = pts[k];
            if (H(pos, target) < Near)
            {
                if (k == pts.Count - 1) return Done(p, pos, "reached");
                k++; target = pts[k];
            }
            if (now - winT >= Window)
            {
                float moved = H(pos, winPos);
                if (moved < MinStep)
                {
                    if (k < pts.Count - 1 && skips < 3) { k++; skips++; target = pts[k]; }
                    else return Done(p, pos, oursWin > 0.5f ? "held still (our moves undone)" : "no progress");
                }
                winT = now; winPos = pos; oursWin = 0;
            }
            var dir = new Vector3(target.x - pos.x, 0, target.z - pos.z);
            if (dir.sqrMagnitude < 1e-6f) return false;
            dir.Normalize();
            if (boxGap(pos + dir * 0.8f) <= 0f) return Done(p, pos, "the fall-death zone ahead");
            float dt = Mathf.Clamp(Time.unscaledDeltaTime, 0.005f, 0.05f);
            Vector3 before = pos, after = pos;
            try
            {
                var cc = p.Movement.Controller;
                var step = dir * Speed * dt;
                if (paused)
                {
                    float g = 20f;
                    try { g = Math.Max(5f, Math.Abs(p.Movement.gravity)); } catch (Exception) { }
                    vy = cc.isGrounded && vy < 0 ? -2f : vy - g * dt;
                    step += Vector3.up * vy * dt;
                }
                cc.Move(step);
                after = p.transform.position;
            }
            catch (Exception e) { return Done(p, pos, "Controller.Move failed: " + e.Message); }
            float ours = H(after, before);
            oursWin += ours;
            if (frame % 3 == 1)
                log.Append(tag).Append('\t').Append(frame).Append('\t').Append(F(now - t0)).Append('\t')
                   .Append(F(pos.x)).Append(' ').Append(F(pos.y)).Append(' ').Append(F(pos.z)).Append('\t').Append(k).Append('/').Append(pts.Count)
                   .Append('\t').Append(F(Vector3.Distance(pos, end))).Append('\t').Append(grounded ? 1 : 0).Append('\t').Append(F(ours)).Append('\n');
            return false;
        }

        /// <summary>Give the game its movement back (the walk paused it). Safe to call twice.</summary>
        public void Release(GamePlayer p)
        {
            if (!paused) return;
            paused = false;
            try { if (p != null && p.Movement != null) p.Movement.EnableMovement(); } catch (Exception) { }
        }

        bool Done(GamePlayer p, Vector3 pos, string why)
        {
            Release(p);
            Stop = why + (Own ? " [own movement]" : "");
            log.Append(tag).Append('\t').Append(frame).Append("\tSTOP\t").Append(F(pos.x)).Append(' ').Append(F(pos.y)).Append(' ').Append(F(pos.z))
               .Append('\t').Append(why).Append('\t').Append(F(Best)).Append("\tlen ").Append(F(Len)).Append('\n');
            return true;
        }
    }

    internal sealed class Route
    {
        const float Cell = 0.7f, Up = 0.65f, Down = 2.1f, Slope = 50f, MaxR = 250f;
        const int MaxNodes = 30000, MaxTests = 300;
        readonly List<Vector3> at = new List<Vector3>();
        readonly List<int> parent = new List<int>(), depth = new List<int>();
        readonly Dictionary<long, int> seen = new Dictionary<long, int>();
        readonly Queue<int> queue = new Queue<int>();
        readonly Vector3 start;
        readonly int mask;
        readonly float r, h;
        readonly Func<Vector3, bool> walkOut;
        readonly GamePlayer player;
        readonly List<Vector3> testedAt = new List<Vector3>();
        int tests;
        public bool Found;
        public string Why;
        public List<Vector3> Path;
        public Vector3 End;
        public float Length;
        public int Nodes => at.Count;

        public Route(GamePlayer p, Vector3 from, Func<Vector3, bool> walkOut)
        {
            start = from; this.walkOut = walkOut; player = p;
            Teleporter.Capsule(p, out r, out h);
            mask = ~(1 << 2);
            try { mask &= ~(1 << p.gameObject.layer); var cc = p.Movement.Controller; if (cc != null) mask &= ~(1 << cc.gameObject.layer); } catch (Exception) { }
            Add(from, -1, 0);
        }

        static long Key(Vector3 v) =>
            ((long)Mathf.RoundToInt(v.x / Cell) & 0x1FFFFF) << 42 | ((long)Mathf.RoundToInt(v.z / Cell) & 0x1FFFFF) << 21 | ((long)Mathf.FloorToInt(v.y / 1.5f) & 0x1FFFFF);

        void Add(Vector3 v, int par, int d)
        {
            seen[Key(v)] = at.Count;
            at.Add(v); parent.Add(par); depth.Add(d);
            queue.Enqueue(at.Count - 1);
        }

        bool Fits(Vector3 floor)
        {
            return Teleporter.Fits(player, floor);
        }

        bool Goal(Vector3 v, int d)
        {
            if (d == 0 || d % 4 != 0) return false;
            if (!NavMesh.SamplePosition(v, out NavMeshHit m, 1.5f, -1) || Math.Abs(m.position.y - v.y) > 1f) return false;
            // one test per 4 m: a NavMesh island that leads nowhere says so everywhere on it
            foreach (var t in testedAt) if ((t - m.position).sqrMagnitude < 16f) return false;
            testedAt.Add(m.position);
            tests++;
            if (!walkOut(m.position)) return false;
            End = m.position;
            return true;
        }

        /// <summary>Up to budget expansions. True when the search is over (Found, or Why).</summary>
        public bool Step(int budget)
        {
            while (budget-- > 0)
            {
                if (queue.Count == 0) { Why = "no way out found by the colliders (" + at.Count + " steps searched)"; return true; }
                if (tests >= MaxTests) { Why = "no way out among " + tests + " walkable points tested (" + at.Count + " steps searched)"; return true; }
                if (at.Count >= MaxNodes) { Why = "no way out within " + MaxNodes + " steps of searching"; return true; }
                int i = queue.Dequeue();
                Vector3 v = at[i];
                for (int k = 0; k < 8; k++)
                {
                    float a = k * (float)Math.PI / 4f, s = (k & 1) == 1 ? Cell * 1.414f : Cell;
                    var q = new Vector3(v.x + Mathf.Sin(a) * s, v.y, v.z + Mathf.Cos(a) * s);
                    if ((q.x - start.x) * (q.x - start.x) + (q.z - start.z) * (q.z - start.z) > MaxR * MaxR) continue;
                    if (Physics.Linecast(v + Vector3.up * 0.9f, q + Vector3.up * 0.9f, out RaycastHit _, mask, QueryTriggerInteraction.Ignore)) continue;
                    if (!Physics.Raycast(q + Vector3.up * 0.9f, Vector3.down, out RaycastHit hit, 0.9f + Down, mask, QueryTriggerInteraction.Ignore)) continue;
                    var f = hit.point;
                    if (f.y - v.y > Up || Vector3.Angle(hit.normal, Vector3.up) > Slope) continue;
                    if (seen.ContainsKey(Key(f)) || !Fits(f)) continue;
                    Add(f, i, depth[i] + 1);
                    if (Goal(f, depth[i] + 1)) { Build(at.Count - 1); return true; }
                }
            }
            return false;
        }

        void Build(int last)
        {
            var chain = new List<Vector3>();
            for (int i = last; i >= 0; i = parent[i]) chain.Add(at[i]);
            chain.Reverse();
            Path = new List<Vector3>();
            for (int i = 2; i < chain.Count; i += 2) Path.Add(chain[i]);
            if (Path.Count == 0 || Path[Path.Count - 1] != chain[chain.Count - 1]) Path.Add(chain[chain.Count - 1]);
            Path.Add(End);
            for (int i = 1; i < chain.Count; i++) Length += Vector3.Distance(chain[i - 1], chain[i]);
            Found = true;
        }
    }
}
