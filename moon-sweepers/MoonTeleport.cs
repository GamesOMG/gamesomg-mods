using System.Globalization;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using BepInEx;
using BepInEx.Unity.IL2CPP;
using HarmonyLib;
using MoonCleaners;
using UnityEngine;
using UnityEngine.InputSystem;
using V = UnityEngine.Vector3;

namespace GamesOMG.MoonTeleport;

[BepInPlugin(Id, "GamesOMG Moon Sweepers Teleport", "1.1.1")]
public sealed class MoonTeleport : BasePlugin
{
    const string Id = "com.gamesomg.moonsweepers.teleport";
    const string KnownBuild = "9DA89CA821162D63B528F554EF7F6D8D2559BDD018C068D71011D17D75A81E21";
    static int walker, world, frame = -1, expected = -1;
    static V? back, pendingBack;
    static long next, checkAt;
    static bool disabled;
    static BepInEx.Logging.ManualLogSource logger = null!;

    public override void Load()
    {
        logger = Log;
        using var file = File.OpenRead(Path.Combine(Paths.GameRootPath, "GameAssembly.dll"));
        using var sha = SHA256.Create();
        if (Convert.ToHexString(sha.ComputeHash(file)) != KnownBuild)
        {
            Log.LogWarning("Unrecognized game build. Teleport disabled. Check GamesOMG for an update.");
            return;
        }
        AddComponent<Notice>();
        new Harmony(Id).Patch(AccessTools.Method(typeof(MoonWalker), "Update"),
            postfix: new HarmonyMethod(typeof(MoonTeleport), nameof(Tick)));
        Log.LogInfo("Ready for Steam 27515146. F7 sector, F10 return.");
    }

    static void Say(string message)
    {
        logger.LogInfo(message);
        Notice.Show(message);
    }

    static bool Allowed(MoonWalker a) =>
        !a.Travelling && !a.Mounted && !a.Passenger && !a.Knocked && !a.UIBlocked && !a.MenuBlocked && !a.CameraAway;

    static bool PrivateSession() => !MoonSteamLobby.InLobby ||
        MoonSteamLobby.CurrentPrivacy == MoonSteamLobby.Privacy.InviteOnly;

    static bool InIntro(MoonWalker a)
    {
        if (MoonFirstShift.WantsToothbrush) return true;
        var shift = a.GetComponent<MoonFirstShift>();
        return shift != null && shift.isActiveAndEnabled &&
            shift.step is MoonFirstShift.Step.Manual or MoonFirstShift.Step.Toothbrush;
    }

    static int Sector(MoonRegions grid, V point) => grid.Nearest(point.normalized, 0);

    static bool ReadSector(int limit, out int sector)
    {
        sector = -1;
        string? text = GUIUtility.systemCopyBuffer;
        if (text == null || text.Length > 64) return false;
        var match = Regex.Match(text.Trim(), @"^(?:sector\s+)?([0-9]{1,7})$",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        return match.Success && int.TryParse(match.Groups[1].Value, NumberStyles.None,
            CultureInfo.InvariantCulture, out sector) && sector < limit;
    }

    public static void Tick(MoonWalker __instance)
    {
        if (disabled || !Application.isFocused || Time.frameCount == frame) return;
        try
        {
            var keys = Keyboard.current;
            if (keys == null) return;
            bool returning = keys.f10Key.wasPressedThisFrame;
            bool jump = keys.f7Key.wasPressedThisFrame;
            long now = Environment.TickCount64;
            if (!returning && !jump && (expected < 0 || now < checkAt)) return;
            var a = __instance;
            var w = a.world;
            if (w == null || a.body == null || w.Regions == null) return;
            var crew = MoonCrewSession.Instance;
            if (crew != null && crew.local != null && crew.local.GetInstanceID() != a.GetInstanceID()) return;
            frame = Time.frameCount;
            if (walker != a.GetInstanceID() || world != w.GetInstanceID())
            {
                walker = a.GetInstanceID();
                world = w.GetInstanceID();
                back = pendingBack = null;
                expected = -1;
                next = 0;
            }
            var grid = w.Regions;
            int n = grid.Count;
            if (n is not (40962 or 163842 or 1600002)) { Say("Unsupported world size."); expected = -1; return; }
            V pos = a.body.position;
            if (expected >= 0)
            {
                if (now < checkAt) return;
                int actual = Sector(grid, pos);
                logger.LogInfo($"Check requested={expected} actual={actual} grounded={a.Grounded}");
                // The first-shift barrier can move us back after the initial placement.
                // Commit the new return point (or consume F10) only on confirmation.
                if (actual == expected)
                {
                    back = pendingBack;
                    Say(back.HasValue ? $"Sector {actual}. F10 to return." : $"Returned to sector {actual}.");
                }
                else Say($"Now in sector {actual}. Expected {expected}. Return point unchanged.");
                pendingBack = null;
                expected = -1;
                return;
            }
            if (!jump && !returning) return;
            if (!PrivateSession()) { Say("Use an invite-only world."); return; }
            if (!Allowed(a)) { Say("Close menus and return to on-foot control."); return; }
            if (!w.Creative && InIntro(a)) { Say("Finish the manual and pick up the toothbrush at the supply wall first."); return; }
            int sector;
            V dest;
            if (returning)
            {
                if (!back.HasValue) { Say("No return point saved."); return; }
                dest = back.Value;
                sector = Sector(grid, dest);
            }
            else
            {
                if (now < next) { Say($"Try F7 in {(next - now + 999) / 1000}s. F10 returns now."); return; }
                if (!ReadSector(n, out sector)) { Say($"Copy a sector number from 0 to {n - 1}."); return; }
                V direction = grid.Centers[sector];
                if (!float.IsFinite(direction.sqrMagnitude) || Math.Abs(direction.sqrMagnitude - 1) > 0.02f
                    || Sector(grid, direction) != sector) { Say("Sector center unavailable."); return; }
                dest = w.Terrain.SurfacePoint(direction) + direction * 2.5f;
            }
            if (!float.IsFinite(dest.magnitude) || Math.Abs(dest.magnitude - pos.magnitude) > 180f
                || Sector(grid, dest) != sector) { Say("Could not confirm the destination."); return; }
            // A return reuses a real player position. The base floor overlaps
            // the obstruction probe used for new terrain landings.
            if (!returning)
            {
                var cap = a.stepCapsule;
                if (cap == null) cap = a.GetComponent<CapsuleCollider>();
                if (cap == null || a.Blocked(dest, dest.normalized, cap.height * .5f, cap))
                {
                    Say("Landing obstructed. Try a neighboring sector.");
                    return;
                }
            }
            if (w.Creative) a.Teleport(dest, true);
            else
            {
                // Preserve the player's heading relative to the local ground on the spherical map.
                var turn = Quaternion.FromToRotation(pos.normalized, dest.normalized);
                a.Place(dest, turn * a.heading, a.LookPitch);
            }
            if (Sector(grid, a.body.position) != sector) { Say("Jump did not complete."); return; }
            pendingBack = returning ? null : pos;
            expected = sector;
            checkAt = now + 3000;
            if (!returning) next = now + 8000;
            Say($"Checking landing in sector {sector}...");
        }
        catch (Exception e)
        {
            disabled = true;
            logger.LogError(e);
            Notice.Show("Teleport disabled. See the BepInEx log.");
        }
    }
}

public sealed class Notice : MonoBehaviour
{
    static string message = "";
    static long until;
    static GUIStyle? style;
    public Notice(IntPtr ptr) : base(ptr) { }
    internal static void Show(string text)
    {
        message = text;
        until = Environment.TickCount64 + 3600;
    }
    public void OnGUI()
    {
        if (Environment.TickCount64 >= until) return;
        float width = Math.Min(700, Screen.width - 16);
        try
        {
            var rect = new Rect((Screen.width - width) / 2, Screen.height * .76f, width, 54);
            style ??= new GUIStyle(GUI.skin.box) { alignment = TextAnchor.MiddleCenter, wordWrap = true };
            style.fontSize = Math.Clamp(Screen.height / 66, 14, 22);
            style.normal.textColor = Color.white;
            GUI.Label(rect, message, style);
        }
        catch (Exception)
        {
            // A stripped UI function must never interrupt player movement.
            until = 0;
            UnityEngine.Debug.LogWarning("Moon Teleport notice unavailable. Check BepInEx/LogOutput.log.");
        }
    }
}
