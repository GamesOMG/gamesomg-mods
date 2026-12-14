// PlaceRows: what the F7 box lists, as rows from the top. The box draws the ones that fit (Panel.cs), so the list's length
// costs nothing.
//   nothing typed   the map's layers under the map's four groups, folded, each with its "found / all" count; an open one
//                   shows its places in the list's own order (places.tsv: the map's order, then the name)
//   something typed every place that matches, best first
//   Found           a ticked place is in none of that: it sits in the drawer at the bottom, closed until you open it, under
//                   the same heading, in the same order (Jason 2026-11-20: move them, don't darken or strike them). Unticked,
//                   it goes back. A heading with nothing left is gone; the drawer holds only the headings it needs. While you
//                   search, the drawer shows its own matches, open. Its heading never scrolls out of sight below (End)
// Pure C#: tests/ runs it.
using System;
using System.Collections.Generic;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal enum RowKind { Caption, Layer, Place, Drawer, DrawerLayer }

    internal sealed class Row
    {
        public RowKind Kind;
        public string Layer;               // Layer, DrawerLayer, Place: the map layer's key
        public string Label;
        public string Count = "";
        public Place P;
        public bool Open, Folds, InDrawer;
        public bool Picks => P != null || Folds;           // the arrow keys stop here
    }

    // A place's name is never cut. One that fits its line stays on it; one that doesn't gives its "near" a line of its own, and a
    // name too wide even so goes on over the next line, at a space.
    internal static class NameLines
    {
        public static List<string> Of(string name, string near, Func<string, float> wide, float room)
        {
            var lines = new List<string>();
            string whole = near == null ? name : name + " · near " + near;
            if (wide(whole) <= room) { lines.Add(whole); return lines; }
            Break(name, wide, room, lines);
            if (near != null) Break("near " + near, wide, room, lines);
            return lines;
        }

        static void Break(string text, Func<string, float> wide, float room, List<string> lines)
        {
            string line = "";
            foreach (var word in text.Split(' '))
            {
                string more = line.Length == 0 ? word : line + " " + word;
                if (line.Length > 0 && wide(more) > room) { lines.Add(line); more = word; }
                line = more;
                while (line.Length > 1 && wide(line) > room)      // one word wider than the box: on over the next line all the same
                {
                    int n = line.Length - 1;
                    while (n > 1 && wide(line.Substring(0, n)) > room) n--;
                    lines.Add(line.Substring(0, n));
                    line = line.Substring(n);
                }
            }
            lines.Add(line);
        }
    }

    internal sealed class PlaceRows
    {
        sealed class LayerOf { public string Key, Name, Group; public readonly List<Place> Places = new List<Place>(); }
        readonly List<Place> all;
        readonly List<LayerOf> layers = new List<LayerOf>();
        readonly Func<string, bool> ticked;
        readonly HashSet<string> open = new HashSet<string>(StringComparer.Ordinal), drawerShut = new HashSet<string>(StringComparer.Ordinal);
        bool drawerOpen;

        // the map's own groups (gamesomg.com/lord-of-undead-map/, its layer panel)
        internal static string GroupOf(string layer)
        {
            switch (layer)
            {
                case "place": case "camp": case "quest": case "cave": return "Places";
                case "rare": case "mid": case "low": case "lootbox": case "gear": case "pickup": return "Loot";
                case "copper": case "morkanite": case "stone": case "gem": case "moldcap": case "toadstool": case "meadowflare":
                case "firebloom": case "thorn": return "Ore and plants";
                case "boss": case "humans": case "knights": case "bandits": case "undead": case "spiders": case "trolls":
                case "animals": return "Enemies and animals";
                default: return "More";
            }
        }

        public PlaceRows(List<Place> places, Func<string, bool> ticked)
        {
            all = places; this.ticked = ticked;
            var by = new Dictionary<string, LayerOf>(StringComparer.Ordinal);
            foreach (var p in places)
            {
                if (!by.TryGetValue(p.Layer, out var l)) layers.Add(by[p.Layer] = l = new LayerOf { Key = p.Layer, Name = p.LayerName, Group = GroupOf(p.Layer) });
                l.Places.Add(p);
            }
        }

        public List<Row> Build(string typed)
        {
            string q = (typed ?? "").Trim();
            if (q.Length == 0) return List();
            if (TpLine.TryParse(typed, out _) || TpLine.LooksLikeTp(typed)) return new List<Row>();
            var rows = new List<Row>();
            var found = new List<Row>();
            foreach (var p in Places.Search(all, q))
                (ticked(p.Id) ? found : rows).Add(new Row { Kind = RowKind.Place, Layer = p.Layer, Label = p.Title, P = p, InDrawer = ticked(p.Id) });
            if (rows.Count + found.Count == 0) rows.Add(new Row { Kind = RowKind.Caption, Label = "No place matches." });
            if (found.Count > 0) rows.Add(new Row { Kind = RowKind.Drawer, Label = "Found", Count = found.Count + " matching", Open = true, InDrawer = true });
            rows.AddRange(found);
            return rows;
        }

        List<Row> List()
        {
            var rows = new List<Row>();
            int total = 0;
            string group = null;
            foreach (var l in layers)
            {
                int f = 0;
                foreach (var p in l.Places) if (ticked(p.Id)) f++;
                total += f;
                if (f == l.Places.Count) continue;
                if (l.Group != group) { group = l.Group; rows.Add(new Row { Kind = RowKind.Caption, Label = group.ToUpperInvariant() }); }
                bool o = open.Contains(l.Key);
                rows.Add(new Row { Kind = RowKind.Layer, Layer = l.Key, Label = l.Name, Count = f + " / " + l.Places.Count + " found", Open = o, Folds = true });
                if (!o) continue;
                foreach (var p in l.Places) if (!ticked(p.Id)) rows.Add(new Row { Kind = RowKind.Place, Layer = l.Key, Label = p.Title, P = p });
            }
            if (rows.Count == 0) rows.Add(new Row { Kind = RowKind.Caption, Label = "Every place is ticked." });
            if (total == 0) return rows;
            rows.Add(new Row { Kind = RowKind.Drawer, Label = "Found", Count = total.ToString(), Open = drawerOpen, Folds = true, InDrawer = true });
            if (!drawerOpen) return rows;
            foreach (var l in layers)
            {
                int head = rows.Count, f = 0;
                bool o = !drawerShut.Contains(l.Key);
                foreach (var p in l.Places)
                {
                    if (!ticked(p.Id)) continue;
                    f++;
                    if (o) rows.Add(new Row { Kind = RowKind.Place, Layer = l.Key, Label = p.Title, P = p, InDrawer = true });
                }
                if (f > 0) rows.Insert(head, new Row { Kind = RowKind.DrawerLayer, Layer = l.Key, Label = l.Name, Count = f.ToString(), Open = o, Folds = true, InDrawer = true });
            }
            return rows;
        }

        public void Fold(Row r)
        {
            if (!r.Folds) return;
            if (r.Kind == RowKind.Drawer) drawerOpen = !drawerOpen;
            else Flip(r.Kind == RowKind.DrawerLayer ? drawerShut : open, r.Layer);
        }

        static void Flip(HashSet<string> set, string key) { if (!set.Remove(key)) set.Add(key); }

        // ── which rows fit (heights differ: a heading is lower than a place) ──
        /// <summary>How many whole rows fit from `top`; at least one.</summary>
        public static int Fit(IList<float> h, int top, float room)
        {
            int n = 0;
            for (int i = top; i < h.Count; i++) { room -= h[i]; if (room < -0.01f) break; n++; }
            return Math.Max(1, n);
        }

        /// <summary>One past the last row shown from `top`. While the Found heading is further down, the box's last line is
        /// kept for it: you always see where a ticked place went.</summary>
        public static int End(IList<float> h, int top, float room, int drawer)
        {
            int e = Math.Min(h.Count, top + Fit(h, top, room));
            return drawer >= e ? Math.Min(h.Count, top + Fit(h, top, room - h[drawer])) : e;
        }

        /// <summary>The last `top` that still fills the box: scrolling stops there.</summary>
        public static int LastTop(IList<float> h, float room)
        {
            int t = h.Count;
            while (t > 0 && (room -= h[t - 1]) >= -0.01f) t--;
            return Math.Min(t, Math.Max(0, h.Count - 1));
        }

        /// <summary>`top` moved as little as it takes to have row `i` whole in the box.</summary>
        public static int Reveal(IList<float> h, int top, int i, float room, int drawer)
        {
            if (i < top) return i;
            while (top < i && End(h, top, room, drawer) <= i) top++;
            return top;
        }
    }
}
