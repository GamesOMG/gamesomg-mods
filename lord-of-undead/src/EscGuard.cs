// EscGuard: Esc belongs to the box while it is open. In the 2026-11-28 sitting the game's pause menu opened behind the box
// that Esc closed. The game reads Esc outside the Input System keyboard the box switches off, so two layers:
//   1. its pause entry points (GameManager.IsCancelPressed / PauseGame / TryPause) skip while the box is open and for a
//      moment after it closes on Esc (they may be compiled inline where a patch can't reach: each logs when it fires)
//   2. if the pause window opens in that moment anyway (PauseWindow.OnOpen), it is closed again the next frame through
//      the game's own GameManager.ClosePauseWindow
// With the box closed, Esc is the game's again.
using System;
using BepInEx.Logging;
using HarmonyLib;
using UnityEngine;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal static class EscGuard
    {
        internal static bool BoxOpen;
        internal static float Until;
        internal static global::GameManager CloseNext;
        static ManualLogSource log;
        internal static bool Eating => BoxOpen || Time.unscaledTime < Until;
        internal static void Hold(float seconds) { Until = Math.Max(Until, Time.unscaledTime + seconds); }
        internal static void Note(string what) { log?.LogInfo("Esc guard: " + what + (Eating ? " (blocked: the box's Esc)" : "")); }

        internal static void Apply(Plugin owner)
        {
            log = owner.Log;
            var h = new Harmony(Plugin.Guid);
            foreach (var t in new[] { typeof(CancelPatch), typeof(PausePatch), typeof(TryPausePatch), typeof(PauseOpenPatch) })
            {
                try { h.PatchAll(t); }
                catch (Exception e) { owner.Log.LogWarning("Esc guard: " + t.Name + " not patched: " + e.Message); }
            }
            owner.Log.LogInfo("Esc guard: GameManager.IsCancelPressed / PauseGame / TryPause, PauseWindow.OnOpen patched");
        }

        /// <summary>Behaviour.Update: close a pause menu the box's Esc opened.</summary>
        internal static void Tick()
        {
            if (CloseNext == null) return;
            var gm = CloseNext; CloseNext = null;
            try { gm.ClosePauseWindow(null); log?.LogInfo("Esc guard: closed the pause menu the box's Esc opened"); }
            catch (Exception e) { log?.LogWarning("Esc guard: couldn't close the pause menu: " + e.Message); }
        }
    }

    [HarmonyPatch(typeof(global::GameManager), nameof(global::GameManager.IsCancelPressed))]
    internal static class CancelPatch
    {
        static void Postfix(ref bool __result) { if (__result && EscGuard.Eating) { EscGuard.Note("IsCancelPressed"); __result = false; } }
    }

    [HarmonyPatch(typeof(global::GameManager), nameof(global::GameManager.PauseGame))]
    internal static class PausePatch
    {
        static bool Prefix() { if (!EscGuard.Eating) return true; EscGuard.Note("PauseGame"); return false; }
    }

    [HarmonyPatch(typeof(global::GameManager), nameof(global::GameManager.TryPause))]
    internal static class TryPausePatch
    {
        static bool Prefix() { if (!EscGuard.Eating) return true; EscGuard.Note("TryPause"); return false; }
    }

    [HarmonyPatch(typeof(global::PauseWindow), nameof(global::PauseWindow.OnOpen))]
    internal static class PauseOpenPatch
    {
        static void Postfix(global::PauseWindow __instance)
        {
            EscGuard.Note("PauseWindow.OnOpen");
            if (!EscGuard.Eating) return;
            try { EscGuard.CloseNext = __instance._gameManager; } catch (Exception) { }
        }
    }
}
