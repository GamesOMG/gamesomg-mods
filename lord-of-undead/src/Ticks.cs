// Ticks: the places you ticked as found. One list per world, in plain text files of the mod's own:
//   BepInEx\config\GamesOMGTeleport\found-<world>.txt     (found.txt when the game doesn't say which world is loaded)
// That folder is in no release zip and is not the plugin's folder, so a mod update leaves it alone. The game's saves are
// never written. One line per place: its id, a tab, its name (only there for whoever opens the file).
//   - an id this version of the list doesn't know stays in the file: a place that comes back is still ticked
//   - a save goes to a new file first and then takes the old one's place, and the old one stays beside it as .bak
//   - a file that is empty or damaged (no first line of ours): the .bak is read, plus any id still readable in it
//   - a file that can't be read at all is not written over: the ticks stay in memory until it can be read
// Pure C#: tests/ runs it.
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal sealed class Ticks
    {
        public const string Head = "# GamesOMG Teleport for Lord of Undead: the places you ticked as found";
        readonly string dir;
        readonly Dictionary<string, string> known;                 // id -> the name written beside it
        readonly HashSet<string> ids = new HashSet<string>(StringComparer.Ordinal), strangers = new HashSet<string>(StringComparer.Ordinal);
        string worldName;
        bool loaded, unread, damaged;

        public string FilePath { get; private set; }
        public string World { get; private set; }
        /// <summary>What went wrong with the file, for the box to say, or null.</summary>
        public string Problem { get; private set; }

        public Ticks(string dir, Dictionary<string, string> known) { this.dir = dir; this.known = known; }

        public int Count => ids.Count;
        public bool Has(string id) => ids.Contains(id);

        /// <summary>The loaded world's list (null = the game didn't say: one list for all). True when the list changed.</summary>
        public bool Use(string world, string name = null)
        {
            worldName = name;
            if (loaded && !unread && world == World) return false;
            World = world;
            FilePath = Path.Combine(dir, world == null ? "found.txt" : "found-" + world + ".txt");
            loaded = true;
            ids.Clear(); strangers.Clear();
            Read();
            return true;
        }

        /// <summary>Tick or untick a place and keep it. Returns true when it is ticked now.</summary>
        public bool Toggle(string id)
        {
            bool on = !ids.Remove(id);
            if (on) ids.Add(id);
            Save();
            return on;
        }

        void Read()
        {
            unread = damaged = false; Problem = null;
            try
            {
                if (!File.Exists(FilePath)) return;
                if (Take(FilePath)) return;
                damaged = true;
                if (File.Exists(FilePath + ".bak")) Take(FilePath + ".bak");
            }
            catch (Exception e)
            {
                unread = true;
                Problem = "Couldn't read your found list, so ticks aren't kept right now (" + e.Message + ")";
            }
        }

        // every well-formed id in a file; false when its first line isn't ours
        bool Take(string path)
        {
            var lines = File.ReadAllLines(path);
            foreach (var l in lines)
            {
                int tab = l.IndexOf('\t');
                string id = (tab < 0 ? l : l.Substring(0, tab)).Trim();
                if (!IsId(id)) continue;
                if (known.ContainsKey(id)) ids.Add(id); else strangers.Add(id);
            }
            return lines.Length > 0 && lines[0].StartsWith(Head, StringComparison.Ordinal);
        }

        // the map's pin ids: six of a-z and 0-9
        internal static bool IsId(string s)
        {
            if (s.Length != 6) return false;
            foreach (var c in s) if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))) return false;
            return true;
        }

        void Save()
        {
            if (unread) return;
            try
            {
                var sb = new StringBuilder(Head);
                if (!string.IsNullOrEmpty(worldName)) sb.Append(", in the world \"").Append(worldName.Replace('\r', ' ').Replace('\n', ' ')).Append('"');
                sb.Append("\r\n");
                var all = new List<string>(ids);
                all.AddRange(strangers);
                all.Sort(StringComparer.Ordinal);
                foreach (var id in all) sb.Append(id).Append(known.TryGetValue(id, out var n) ? "\t" + n : "").Append("\r\n");
                Directory.CreateDirectory(dir);
                string tmp = FilePath + ".new";
                File.WriteAllText(tmp, sb.ToString(), new UTF8Encoding(false));
                // a damaged file is not worth keeping as the .bak: that one is the last good copy
                if (File.Exists(FilePath) && !damaged) File.Replace(tmp, FilePath, FilePath + ".bak");
                else File.Move(tmp, FilePath, true);
                damaged = false; Problem = null;
            }
            catch (Exception e) { Problem = "Couldn't save your found list (" + e.Message + ")"; }
        }

        /// <summary>The name of a world's list: its slot and when it was made, so a new world in a deleted one's slot
        /// starts with nothing ticked, and a renamed world keeps its list. null = nothing to go by.</summary>
        public static string WorldKey(int slot, long createdTicksUtc)
        {
            string made = null;
            if (createdTicksUtc > new DateTime(2020, 1, 1).Ticks && createdTicksUtc <= DateTime.MaxValue.Ticks)   // an unset date is year 1
                made = new DateTime(createdTicksUtc, DateTimeKind.Utc).ToString("yyyyMMdd-HHmmss", System.Globalization.CultureInfo.InvariantCulture);
            if (slot < 0 && made == null) return null;
            return "world" + (slot >= 0 ? slot.ToString(System.Globalization.CultureInfo.InvariantCulture) : "") + (made != null ? "-" + made : "");
        }
    }
}
