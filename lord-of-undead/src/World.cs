// World: which of your worlds is loaded, so each keeps its own found list. Reads the game, changes nothing.
// The game's GameSaveHandler holds it from the moment a world opens (read offline, builds 26969408 and 27226147):
//   SelectedSlot          the world's slot: 1, 2, 3 …; a new world takes the highest one in use + 1, so deleting the newest
//                         world frees its number for the next one
//   _gameSaveMetaModel    that slot's saveDataMeta.json, read by GameplaySceneEntryPoint.Start: Name, SlotIndex and
//                         CreatedDate (set once, when the world is made)
// Slot + creation time is the key (Ticks.WorldKey). Neither readable = null: one list for every world.
using System;
using Megame;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal static class World
    {
        public static string Loaded(out string name, out string how)
        {
            name = null; how = "the game doesn't say which world this is: one found list for all";
            int slot = -1;
            long made = 0;
            try
            {
                var all = UnityEngine.Object.FindObjectsOfType<GameSaveHandler>(true);
                if (all == null || all.Length == 0 || all[0] == null) return null;
                var h = all[0];
                slot = h.SelectedSlot;
                var m = h._gameSaveMetaModel;
                if (m != null)
                {
                    name = m.Name;
                    var d = m.CreatedDate;
                    try { made = d.ToUniversalTime().Ticks; } catch (Exception) { made = d.Ticks; }
                }
            }
            catch (Exception e) { how += " (" + e.Message + ")"; }
            string key = Ticks.WorldKey(slot, made);
            if (key != null) how = "world \"" + name + "\", slot " + slot + (made > 0 ? "" : ", no creation time");
            return key;
        }
    }
}
