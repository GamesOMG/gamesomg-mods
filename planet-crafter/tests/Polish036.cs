// GamesOMG Teleport 0.3.6, its two promises. One: a place's name is readable in full, every real name of every planet, in a
// search, under its layer, in the Found drawer and on the bar for the picked place, at every text size. Two: back to where
// you died, once: what the places file keeps of it, and where it sets you down (small made-up worlds; the game's own are
// DeathGround.cs). The row check is also given the old rows and three near misses, and has to see each of them.
using System;
using System.Collections.Generic;
using System.Linq;
using GamesOMG.PlanetCrafterTeleport;

internal static class Polish036
{
    private static readonly string[] Worlds = { "prime", "humble", "selenea", "aqualis", "toxicity", "skeo", "magnetaris" };

    // the panel's font has Arial's widths (checked on a capture of the panel: "Storage crate" at 20 px is 120 px wide, this
    // table says 120.07); 2048 to the em, from the space to ~. Anything else counts as a full em, as Chinese or Japanese is.
    private static readonly int[] Plain = {
        569,569,727,1139,1139,1821,1366,391,682,682,797,1196,569,682,569,569,1139,1139,1139,1139,1139,1139,1139,1139,1139,1139,569,569,1196,1196,1196,1139,
        2079,1366,1366,1479,1479,1366,1251,1593,1479,569,1024,1366,1139,1706,1479,1593,1366,1593,1479,1366,1251,1479,1366,1933,1366,1366,1251,569,569,569,961,1139,
        682,1139,1139,1024,1139,1139,569,1139,1139,455,455,1024,455,1706,1139,1139,1139,1139,682,1024,569,1139,1024,1479,1024,1024,1024,684,532,684,1196 };
    private static readonly int[] Bold = {
        569,682,971,1139,1139,1821,1479,487,682,682,797,1196,569,682,569,569,1139,1139,1139,1139,1139,1139,1139,1139,1139,1139,682,682,1196,1196,1196,1251,
        1997,1479,1479,1479,1479,1366,1251,1593,1479,569,1139,1479,1251,1706,1479,1593,1366,1593,1479,1366,1251,1479,1366,1933,1366,1366,1251,682,569,682,1196,1139,
        682,1139,1251,1139,1251,1139,682,1251,1251,569,569,1139,569,1821,1251,1251,1251,1251,797,1139,682,1251,1139,1593,1139,1139,1024,797,573,797,1196 };

    // whole = each letter's width rounded to a pixel, as a hinted font draws it
    private static Func<string, float> Ruler(int[] table, int size, bool whole) => text =>
    {
        double w = 0;
        foreach (char c in text ?? "")
        {
            double one = (c >= 32 && c < 127 ? table[c - 32] : c == '·' ? 682 : 2048) * size / 2048.0;
            w += whole ? Math.Round(one) : one;
        }
        return (float)w;
    };

    private sealed class Look
    {
        public string Name = "";
        public bool Whole;
        public float S, Inner;
        public int Px(float v) => (int)Math.Round(v * S);
        public float Row => Inner - 16;   // the scroll bar and its margin: 16 px at every size
        public Func<string, float> Text(float size, int[] table = null) => Ruler(table ?? Plain, Math.Max(8, (int)Math.Round(size * S)), Whole);
    }

    // the panel's own sizes: the default first, then the text size from 70 to 160 % on screens from a small window to 4K
    private static List<Look> Looks()
    {
        var looks = new List<Look>();
        foreach (bool whole in new[] { false, true })
            foreach (var (w, h) in new[] { (1920, 1080), (800, 600), (1280, 720), (1280, 800), (2560, 1440), (3440, 1440), (3840, 2160) })
                foreach (int percent in new[] { 100, 70, 85, 115, 130, 160 })
                {
                    var look = new Look { Name = w + " x " + h + " at " + percent + " %" + (whole ? ", whole pixels" : ""), Whole = whole, S = Math.Clamp(h / 1080f, .7f, 3f) * percent / 100f };
                    look.Inner = (float)Math.Min(Math.Round(RowFit.PanelWidth * look.S), w - look.Px(16) * 2) - look.Px(RowFit.PanelPad * 2);
                    looks.Add(look);
                }
        return looks;
    }

    private delegate RowLines Fit(string name, string lead, string tail, Func<string, float> nameWidth, Func<string, float> metaWidth, float room, float gap, float key);

    private static string Spaceless(string s) => s.Replace(" ", "");

    // null when every word of the name is on screen and nothing is on top of it, else what is wrong
    private static string Cut(RowLines row, string name, Func<string, float> nameWidth, Func<string, float> metaWidth, float room, float gap, float key)
    {
        if (Spaceless(string.Concat(row.Name)) != Spaceless(name)) return "shows \"" + string.Join(" / ", row.Name) + "\"";
        for (int i = 0; i < row.Name.Count; i++)
        {
            float w = nameWidth(row.Name[i]);
            if (w > room + .01f) return "line " + (i + 1) + " is " + w.ToString("0") + " px in " + room.ToString("0");
            bool beside = i == row.Name.Count - 1 && !row.MetaBelow;
            float end = beside ? Math.Max(metaWidth(row.Meta), row.KeyFits ? key : 0) : 0;
            if (beside && end > 0 && w + gap + end > room + .01f) return "its last line runs under the distance or the key label";
        }
        if (metaWidth(row.Meta) > room + .01f) return "the grey line is wider than the row: " + row.Meta;
        return null;
    }

    public static List<string> Run(Func<string, PoiWorld> pack)
    {
        var fails = new List<string>();
        void Expect(bool ok, string name) { if (!ok) fails.Add(name); }
        Rows(pack, Expect);
        Dangers(pack, Expect);
        Store(Expect);
        Search(Expect);
        return fails;
    }

    private sealed class Sort { public string World, Name; public PoiCat Layer; public bool Landing; public int Pins; }

    private static void Rows(Func<string, PoiWorld> pack, Action<bool, string> Expect)
    {
        var looks = Looks();
        // every different (name, layer) there is, with how many places it stands for
        int pins = 0;
        var all = new List<Sort>();
        foreach (var w in Worlds)
        {
            var pw = pack(w);
            foreach (var g in pw.Pins.GroupBy(p => (Name: pw.NameOf(p), p.Cat, p.HasLanding)))
            {
                all.Add(new Sort { World = w, Name = g.Key.Name, Layer = pw.Cats[g.Key.Cat], Landing = g.Key.HasLanding, Pins = g.Count() });
                pins += g.Count();
            }
        }
        Expect(pins > 17000 && all.Count > 600 && all.Any(a => a.Name == "Amber Dead Forest to Mycellium Cave: mushrooms disappear"),
            "NM0 every place of all seven planets is here (" + pins + " places, " + all.Count + " different rows)");

        // one go over every row and every size with a given fit: how many were cut, the first of them, how many lost the distance
        (int Cut, string First, int NoDistance) Go(Fit fit, List<Look> sizes)
        {
            int cut = 0, lost = 0;
            string first = null;
            foreach (var look in sizes)
            {
                var name = look.Text(15);
                var meta = look.Text(12);
                float enter = look.Text(11, Bold)("Enter") + look.Px(6) * 2 + look.Px(4);
                foreach (var a in all)
                {
                    bool under = RowMeta.Underground(a.Name, a.Layer.Name);
                    for (int depth = 0; depth <= 3; depth++)
                    {
                        if (depth == 3 && !a.Layer.Findable) continue;   // only what can be ticked is ever in the Found drawer
                        float room = RowFit.NameRoom(look.Px, look.Row, look.Px(RowFit.Indent(depth)), a.Layer.Findable, true, true);
                        foreach (var far in a.Landing ? new[] { "5 m", "115 m", "888 m", "12.8 km" } : new[] { "" })
                        {
                            string lead = a.Landing ? RowMeta.Join(depth >= 2 ? null : a.Layer.Name, far) : L.T("poi.noLandingShort");
                            string tail = a.Landing && under ? L.T("meta.below", 126) : null;
                            float key = a.Landing ? enter : 0;
                            var row = fit(a.Name, lead, tail, name, meta, room, look.Px(8), key);
                            string why = Cut(row, a.Name, name, meta, room, look.Px(8), key);
                            if (why != null) { cut++; first ??= a.World + ", " + look.Name + ", depth " + depth + ", \"" + a.Name + "\": " + why; }
                            if (!row.Meta.EndsWith(far, StringComparison.Ordinal) && !row.Meta.Contains(far + RowMeta.Sep)) lost++;
                        }
                    }
                }
            }
            return (cut, first, lost);
        }

        var now = Go(RowFit.Compact, looks);
        Expect(now.Cut == 0, "NM1 a name is cut: " + now.Cut + " rows, the first " + now.First);
        Expect(now.NoDistance == 0, "NM2 " + now.NoDistance + " rows lost their distance (there is room for both)");
        // the same check has to see the old row (the name in what the grey line leaves over), and three near misses
        var one = new List<Look> { looks[0] };
        Expect(Go((n, lead, tail, nw, mw, room, gap, key) => new RowLines { Name = { n }, Meta = RowMeta.Fit(lead, tail, mw, room * RowFit.MetaShare) }, one).Cut > 100,
            "NM3 the check sees 0.3.5's rows: names cut short");
        Expect(Go((n, l, t, nw, mw, room, gap, key) => { var r = RowFit.Compact(n, l, t, nw, mw, room, gap, key); if (r.Name.Count > 1) r.Name.RemoveAt(1); return r; }, one).Cut > 0,
            "NM4 the check sees a second line gone");
        Expect(Go((n, l, t, nw, mw, room, gap, key) => { var r = RowFit.Compact(n, l, t, nw, mw, room, gap, key); r.MetaBelow = false; return r; }, one).Cut > 0,
            "NM5 the check sees a distance on top of a name");
        Expect(Go((n, l, t, nw, mw, room, gap, key) => RowFit.Compact(n, l, t, nw, mw, room + 20, gap, key), one).Cut > 0,
            "NM6 the check sees a row taken for 20 px wider than it is");

        // how it reads at the default size
        var d = looks[0];
        float search = RowFit.NameRoom(d.Px, d.Row, 0, false, true, true);
        var longest = RowFit.Compact("Amber Dead Forest to Mycellium Cave: mushrooms disappear", "Melts or opens · 1.2 km", null, d.Text(15), d.Text(12), search, d.Px(8), 44);
        Expect(longest.Name.Count == 2 && longest.Meta == "1.2 km" && !longest.MetaBelow,
            "NM7 the longest name: two lines, the distance at the end of the second (" + string.Join(" / ", longest.Name) + " | " + longest.Meta + ")");
        var crate = RowFit.Compact("Storage crate", "Storage crates · 155 m", null, d.Text(15), d.Text(12), RowFit.NameRoom(d.Px, d.Row, 0, true, true, true), d.Px(8), 44);
        Expect(crate.Name.Count == 1 && crate.Meta == "Storage crates · 155 m", "NM8 a short name's row is as it was");
        int tall = all.Count(a => RowFit.Compact(a.Name, "115 m", null, d.Text(15), d.Text(12), RowFit.NameRoom(d.Px, d.Row, d.Px(30), a.Layer.Findable, true, true), d.Px(8), 44).Name.Count > 2);
        Expect(tall <= 3, "NM9 under its layer hardly a name needs a third line at the default size (" + tall + ")");

        if (Environment.GetEnvironmentVariable("ROWS") != null)   // ROWS=1: how the rows come out at the default size
            foreach (int depth in new[] { 0, 1, 2, 3 })
            {
                var shape = new SortedDictionary<string, int>();
                foreach (var a in all.Where(a => depth < 3 || a.Layer.Findable))
                {
                    var row = RowFit.Compact(a.Name, a.Landing ? RowMeta.Join(depth >= 2 ? null : a.Layer.Name, "888 m") : L.T("poi.noLandingShort"), null, d.Text(15), d.Text(12),
                        RowFit.NameRoom(d.Px, d.Row, d.Px(RowFit.Indent(depth)), a.Layer.Findable, true, true), d.Px(8), a.Landing ? 44 : 0);
                    string key = row.Name.Count + " line(s)" + (row.MetaBelow ? " + the grey line under it" : "");
                    shape[key] = (shape.TryGetValue(key, out int n) ? n : 0) + a.Pins;
                }
                Console.WriteLine("rows at depth " + depth + ": " + string.Join(", ", shape.Select(kv => kv.Key + ": " + kv.Value)));
            }

        // the comfortable row, the headings (layer and group names, in the list and in the drawer), and the picked place's bar
        string bad = null;
        foreach (var look in looks)
        {
            var strong = look.Text(14.5f, Bold);
            foreach (var a in all)
            {
                for (int depth = 0; depth <= 3; depth++)
                {
                    float room = RowFit.NameRoom(look.Px, look.Row, look.Px(RowFit.Indent(depth)), a.Layer.Findable, true, false);
                    var row = RowFit.Comfortable(a.Name, a.Layer.Name + " · 12.8 km", L.T("meta.above", 126), look.Text(15), look.Text(12), room);
                    string why = Cut(row, a.Name, look.Text(15), look.Text(12), room, 0, 0);
                    if (why != null) bad ??= "comfortable, " + look.Name + ", \"" + a.Name + "\": " + why;
                    if (!row.Meta.Contains("12.8 km")) bad ??= "comfortable, " + look.Name + ", \"" + a.Name + "\": no distance in \"" + row.Meta + "\"";
                }
                string cut = Cut(new RowLines { Name = RowFit.Lines(a.Name, strong, look.Inner) }, a.Name, strong, strong, look.Inner, 0, 0);
                if (cut != null) bad ??= "the picked place's bar, " + look.Name + ", \"" + a.Name + "\": " + cut;
            }
            foreach (var layer in all.Select(a => a.Layer).Distinct())
                foreach (var (text, count, indent, tick, head) in new[] {
                    (layer.Name, L.T("tree.foundOf", 1888, 1888), 12f, true, false), (layer.Name, "1888", 24f, false, false),
                    (layer.Group.ToUpperInvariant(), L.T("tree.foundOf", 1888, 1888), 0f, false, true), (layer.Group.ToUpperInvariant(), "1888", 12f, false, true),
                    (L.T("tree.nearest").ToUpperInvariant(), L.N("tree.onLayers", 28), 0f, false, true), (L.T("tree.found").ToUpperInvariant(), L.T("tree.matching", 1888), 0f, false, true) })
                {
                    var width = head ? look.Text(11.5f, Bold) : look.Text(14.5f);
                    float room = RowFit.HeadRoom(look.Px, look.Row, look.Px(indent), tick);
                    string why = Cut(RowFit.Compact(text, count, null, width, look.Text(12), room, look.Px(6), 0), text, width, look.Text(12), room, look.Px(6), 0);
                    if (why != null) bad ??= "a heading, " + look.Name + ", \"" + text + "\": " + why;
                }
        }
        Expect(bad == null, "NM10 " + bad);

        // your own names and notes: any language, words longer than a row, up to the longest the mod keeps
        bad = null;
        foreach (var text in new[] {
            new string('W', PlaceStore.NameMax), string.Concat(Enumerable.Repeat("矿石储藏室", 12)), "Forschungsstationsversorgungstunnel am Uraniumschluchteingang Nord",
            "Пещера Радужная: лёд растает, когда станет теплее", string.Concat(Enumerable.Repeat("\U0001F680", 30)), "a  b " + new string('i', 55), "", "x" })
            foreach (var look in looks)
                foreach (float max in new[] { look.Inner, RowFit.NameRoom(look.Px, look.Row, look.Px(42), true, true, true), 3 })
                {
                    var width = look.Text(15);
                    var lines = RowFit.Lines(text, width, max);
                    if (Spaceless(string.Concat(lines)) != Spaceless(text)) bad ??= look.Name + ": \"" + text + "\" became \"" + string.Join(" / ", lines) + "\"";
                    if (max > 99 && lines.Any(l => width(l) > max)) bad ??= look.Name + ": a line of \"" + text + "\" is too wide";
                    if (lines.Any(l => l.Length > 0 && (char.IsLowSurrogate(l[0]) || char.IsHighSurrogate(l[^1])))) bad ??= look.Name + ": half a character in \"" + text + "\"";
                }
        Expect(bad == null, "NM11 own names in any language: " + bad);
    }

    // ── places where standing at the landing costs health ──
    // these the game itself named during the landing survey of 13 December 2026 (its DamageZone, read where the player stood)
    private static readonly (string World, string Id, int Kind)[] Named = {
        ("prime", "w102599228", Danger.Lava), ("prime", "w105371127", Danger.Lava), ("prime", "w107980605", Danger.Lava),
        ("prime", "w106736069", Danger.LavaRock), ("prime", "w104015383", Danger.ToxicWater) };

    private static void Dangers(Func<string, PoiWorld> pack, Action<bool, string> Expect)
    {
        // one row, as a pack has it
        PoiWorld One(string tail)
        {
            var bytes = System.Text.Encoding.UTF8.GetBytes("{\"v\":1,\"world\":\"prime\",\"build\":1,\"map\":\"m\",\"made\":\"d\",\"cats\":[[\"crate\",\"Storage crates\",\"Loot\",1,1]],\"pins\":[[\"a\",0,\"\",1,2,3,4,5" + tail + "]]}");
            using var to = new System.IO.MemoryStream();
            using (var z = new System.IO.Compression.DeflateStream(to, System.IO.Compression.CompressionMode.Compress, true)) z.Write(bytes, 0, bytes.Length);
            return PoiWorld.Read(to.ToArray());
        }
        var hot = One(",0,0,31").ById["a"];
        Expect(hot.Harm == 31 && !hot.Later && hot.Over == 0 && One(",1,7").ById["a"].Harm == 0 && One("").ById["a"].Harm == 0, "HZ1 the danger is read off its own column, and is none where there is none");
        bool Refuses(int code) { try { One(",0,0," + code); return false; } catch (FormatException) { return true; } }
        Expect(Refuses(50) && Refuses(13) && Refuses(5) && Refuses(-11) && !Refuses(0), "HZ2 a danger this version has no words for stops the pack, it isn't dropped");
        Expect(Danger.Seconds(10, 1.5f) == 14 && Danger.Seconds(5, 1.5f) == 28 && Danger.Seconds(100, 1.5f) == 0 && Danger.Seconds(0, 1.5f) == 0, "HZ3 14 s at 10 every 1.5 s, 28 s at 5");
        Expect(Danger.Row(0) == null && Danger.Bar(0) == null, "HZ4 a place without a danger says nothing");

        var codes = new HashSet<int>();
        int marked = 0, lost = 0;
        foreach (var w in Worlds)
            foreach (var p in pack(w).Pins)
            {
                if (p.Harm == 0) continue;
                marked++;
                codes.Add(p.Harm);
                if (!p.HasLanding) lost++;
            }
        Expect(marked > 100 && lost == 0, "HZ5 the packs mark their hot landings (" + marked + ", " + lost + " of them with no landing)");
        foreach (var (w, id, kind) in Named)
        {
            var p = pack(w).ById.TryGetValue(id, out var got) ? got : null;
            Expect(p != null && p.HasLanding && p.Harm / 10 == kind, "HZ6 " + w + " " + id + ": the game hurts you there and the pack " + (p == null ? "has no such place" : p.Harm == 0 ? "doesn't say so" : "says " + Danger.Row(p.Harm)));
        }
        string bad = null;
        var looks = Looks();
        for (int kind = 1; kind <= 4; kind++)
            for (int when = 0; when <= 2; when++)
            {
                int code = kind * 10 + when;
                string row = Danger.Row(code), bar = Danger.Bar(code), s = Danger.SecondsOf(code).ToString();
                if (!row.Contains(" " + s + " s") || !bar.Contains(s + " seconds") || row.Contains("danger.") || bar.Contains("danger.") || row.Contains("{") || bar.Contains("{")) bad ??= code + ": \"" + row + "\" / \"" + bar + "\"";
                if (when == Danger.WithTerraforming != (row.Contains("later on") && bar.Contains("as you terraform")) || when == Danger.UntilTerraformed != bar.Contains("gone once")) bad ??= code + " has another time's words: " + bar;
                // whole at every size, at every depth, beside its sign
                foreach (var look in looks)
                    for (int depth = 0; depth <= 3; depth++)
                    {
                        float room = RowFit.NameRoom(look.Px, look.Row, look.Px(RowFit.Indent(depth)), true, true, true) - look.Px(16);
                        var width = look.Text(12.5f);
                        var lines = RowFit.Lines(row, width, room);
                        if (Spaceless(string.Concat(lines)) != Spaceless(row) || lines.Any(l => width(l) > room)) bad ??= look.Name + ", depth " + depth + ": \"" + string.Join(" / ", lines) + "\"";
                        if (look == looks[0] && lines.Count > (when == Danger.WithTerraforming ? 2 : 1)) bad ??= "too many lines at the default size: \"" + string.Join(" / ", lines) + "\"";
                    }
            }
        Expect(bad == null, "HZ7 " + bad);
        Expect(Danger.Here(10, 1.5f).Contains("14 seconds"), "HZ8 and on arrival, from what the game has there");
    }

    // ── what is kept of a death ──
    private static void Store(Action<bool, string> Expect)
    {
        var s = new PlaceStore();
        s.Use("Standard-1", 11u, _ => true);
        s.Teleported("prime", 10, 20, 30, "Iridium base");
        Expect(s.Death("prime") == null, "DK1 nobody died: nothing to go back to");
        var first = new DeathSpot { World = "Prime", X = 1.234f, Y = 2, Z = 3 };
        s.Died(first);
        Expect(s.Death("Prime") == first && s.Death("prime").X == 1.23f, "DK2 a death is kept, by planet");
        Expect(s.Back("prime")?.Name == "Iridium base" && s.Back("prime").X == 10, "DK3 Return's own spot is as it was after a death");
        var second = new DeathSpot { World = "prime", X = 100, Y = 50, Z = -100 };
        s.Died(second);
        Expect(s.Death("prime") == second, "DK4 a second death takes the first one's place");
        Expect(!s.ThingsAt(first, 1, 1, 1) && s.Death("prime") == second && !second.HasThings, "DK5 the first one's canister turning up late changes nothing");
        Expect(s.ThingsAt(second, 100.5f, 49.9f, -99.5f) && second.HasThings, "DK6 its own canister is kept with it");

        // another planet, another save
        Expect(s.Death("humble") == null && s.Death("prime") == second, "DK7 not offered on another planet, and still there on its own");
        s.Use("Standard-2", 12u, _ => true);
        Expect(s.Death("prime") == null, "DK8 another save doesn't have it");
        s.Use("Standard-1", 99u, _ => true);
        Expect(s.Death("prime") == null, "DK9 nor does a new world under the old one's file name");
        s = new PlaceStore();
        s.Use("Standard-1", 11u, _ => true);
        s.Teleported("prime", 10, 20, 30, "Iridium base");
        s.Died(second);
        s.Use("Standard-2", 12u, _ => true);
        s.Use("Standard-1", 11u, _ => true);
        Expect(s.Death("prime") == second, "DK9b back in its own save it is there");

        // the file: there and back, nothing lost
        string json = s.ToJson();
        var read = PlaceStore.FromJson(json);
        read.Use("Standard-1", 11u, _ => true);
        var kept = read.Death("prime");
        Expect(kept != null && kept.X == 100 && kept.Y == 50 && kept.Z == -100 && kept.HasThings && kept.TX == 100.5f && kept.TY == 49.9f && kept.TZ == -99.5f && read.Unreadable == 0,
            "DK10 the places file carries it");
        Expect(read.Back("prime")?.Name == "Iridium base", "DK11 ...and Return's spot beside it");
        // 0.3.5 writes only over a file whose "v" is at most 4, and passes over a line it doesn't know
        Expect(json.Contains("\"v\":4"), "DK12 the file still says v 4: 0.3.5 goes on reading and writing it");
        var bare = PlaceStore.FromJson(json);
        bare.Use("Standard-1", 11u, _ => true);
        bare.Died(null);
        string cut = System.Text.RegularExpressions.Regex.Replace(json, ",\"death\":\\{[^}]*\\}", "");
        Expect(json != cut && cut == bare.ToJson(), "DK13 the death is one entry of its own in it, and nothing else differs");

        // gone back: done with, and Return is where it was; with no Return spot here, it leads to where you came from
        s.WentBack("prime", 7, 8, 9, "Pod");
        Expect(s.Death("prime") == null, "DK14 going back clears it");
        Expect(s.Back("prime")?.Name == "Iridium base", "DK15 ...and the old Return spot outlives that too");
        s.Use("Standard-2", 12u, _ => true);
        s.Died(new DeathSpot { World = "prime", X = 5, Y = 5, Z = 5 });
        s.WentBack("prime", 7, 8, 9, "Pod");
        Expect(s.Back("prime")?.Name == "Pod" && s.Back("prime").Y == 8, "DK16 no Return spot yet: where you came from is one now");

        // a save that holds nothing but a death is still written
        var only = new PlaceStore();
        only.Use("Standard-3", 13u, _ => true);
        only.Died(new DeathSpot { World = "selenea", X = 1, Y = 2, Z = 3 });
        var again = PlaceStore.FromJson(only.ToJson());
        again.Use("Standard-3", 13u, _ => true);
        Expect(again.Death("selenea") != null && !again.Death("selenea").HasThings, "DK17 a save with only a death in it keeps it");

        // older files, and damaged ones
        string v35 = "{\"v\":4,\"saves\":{\"Standard-1\":{\"seed\":11,\"planets\":{\"prime\":{\"saved\":[{\"n\":\"base\",\"x\":4,\"y\":5,\"z\":6}],\"recent\":[],\"visited\":[\"w5\"]}},\"back\":{\"w\":\"prime\",\"x\":1,\"y\":2,\"z\":3}}}}";
        var older = PlaceStore.FromJson(v35);
        older.Use("Standard-1", 11u, _ => true);
        Expect(older.Unreadable == 0 && older.Death("prime") == null && older.For("prime").Saved.Count == 1 && older.Back("prime") != null, "DK18 0.3.5's file reads whole, with no death in it");
        foreach (var (what, value, death, things) in new[] {
            ("no numbers", "{\"w\":\"prime\",\"x\":\"a\",\"y\":null,\"z\":3}", false, false), ("a word", "\"here\"", false, false), ("a list", "[1,2,3]", false, false),
            ("no planet", "{\"x\":1,\"y\":2,\"z\":3}", false, false), ("far outside any world", "{\"w\":\"prime\",\"x\":1e30,\"y\":2,\"z\":3}", false, false),
            ("half its things", "{\"w\":\"prime\",\"x\":1,\"y\":2,\"z\":3,\"tx\":4}", true, false), ("its things a word", "{\"w\":\"prime\",\"x\":1,\"y\":2,\"z\":3,\"tx\":4,\"ty\":\"up\",\"tz\":5}", true, false) })
        {
            var hurt = PlaceStore.FromJson(v35.Replace("\"back\":", "\"death\":" + value + ",\"back\":"));
            hurt.Use("Standard-1", 11u, _ => true);
            var got = hurt.Death("prime");
            Expect(got != null == death && (got == null || got.HasThings == things) && hurt.Unreadable == 1 && hurt.For("prime").Saved.Count == 1 && hurt.For("prime").Visited.Count == 1 && hurt.Back("prime") != null,
                "DK19 a damaged death (" + what + ") costs nothing but itself, and the file is set aside before it is written over");
        }
        Expect(PlaceStore.FromJson(v35.Replace("\"back\":", "\"death\":null,\"back\":")).Unreadable == 0, "DK20 a null death is none");

        // a whole copy (replace) takes it along, a merge leaves yours
        var source = new PlaceStore();
        source.Use("Standard-1", 11u, _ => true);
        source.Save("prime", "base", 1, 2, 3);
        source.Died(new DeathSpot { World = "prime", X = 1, Y = 2, Z = 3, HasThings = true, TX = 4, TY = 5, TZ = 6 });
        var file = Transfer.Read(Transfer.Export(source, "0.3.6", DateTime.UtcNow, null));
        var into = new PlaceStore();
        into.Use("Standard-1", 11u, _ => true);
        into.Died(new DeathSpot { World = "prime", X = 9, Y = 9, Z = 9 });
        Transfer.Apply(Transfer.Plan(file, "Standard-1", into, "Standard-1"), into, false);
        Expect(into.Death("prime")?.X == 9, "DK21 a merge leaves your own last death");
        Transfer.Apply(Transfer.Plan(file, "Standard-1", into, "Standard-1"), into, true);
        Expect(into.Death("prime")?.X == 1 && into.Death("prime").TZ == 6, "DK22 a replace takes the file's");

        // back on foot
        var walk = new WalkBack();
        var spot = new DeathSpot { World = "prime", X = 0, Y = 0, Z = 0 };
        Expect(!walk.Check(spot, 200, 0, 0) && !walk.Check(spot, 20, 0, 0) && !walk.Check(spot, 0, 40, 0) && walk.Check(spot, 5, 0, 0), "DK23 walked back to within 6 m: been there (40 m over it is not)");
        walk = new WalkBack();
        Expect(!walk.Check(spot, 4, 0, 0) && !walk.Check(spot, 4, 0, 0) && !walk.Check(spot, 3, 0, 0) && walk.Check(spot, 1.5f, 0, 0), "DK24 coming round 4 m from it isn't going back; walking over is");
        var next = new DeathSpot { World = "prime", X = 50, Y = 0, Z = 0, HasThings = true, TX = 60, TY = 0, TZ = 0 };
        Expect(!walk.Check(next, 1.5f, 0, 0) && walk.Check(next, 63, 0, 0), "DK25 a new death starts over, and its things count as much as the spot");
        Expect(!walk.Check(null, 0, 0, 0), "DK26 nothing kept, nothing reached");

        // the lines a player reads
        foreach (var id in new[] { "death.line", "death.lineList", "death.padLine", "death.padList", "death.key", "death.done", "death.doneThings", "death.doneNear", "death.noSpot", "death.wreck", "act.toDeath", "return.swapsNoKey", "help.death" })
            Expect(L.Has(id), "DK27 a line for " + id);
        Expect(L.T("death.line", KeyCheck.Label("<Keyboard>/f10", false)) == "Press F10 to go back to where you died.", "DK28 the line names the key as it is set");
    }

    // ── where it sets you down ──
    // a small world: one ground height per (x, z) (NaN = none), solid blocks on or over it, what hurts, what fails on a second look
    private sealed class Box
    {
        public float X0, Y0, Z0, X1, Y1, Z1;
        public bool Over(float x, float z) => x > X0 && x < X1 && z > Z0 && z < Z1;
        public bool Has(float x, float y, float z) => Over(x, z) && y > Y0 && y < Y1;
    }

    private sealed class Mini : IDeathGround
    {
        public Func<float, float, float> Ground = (x, z) => 0;
        public readonly List<Box> Blocks = new List<Box>();
        public Func<Spot3, bool> Hurts = _ => false, NotSure = _ => false;
        public int Stands;

        private float Top(float x, float z, float from)
        {
            float best = float.NegativeInfinity, g = Ground(x, z);
            if (g <= from) best = g;
            foreach (var b in Blocks) if (b.Over(x, z) && b.Y1 <= from && b.Y1 > best) best = b.Y1;
            return best;
        }

        public bool Below(Spot3 from, out float ground)
        {
            ground = Top(from.X, from.Z, from.Y);
            return !float.IsInfinity(ground) && from.Y - ground <= 500;
        }

        public bool Above(Spot3 from, out float ground)
        {
            float g = Ground(from.X, from.Z);
            ground = g > from.Y ? g : float.PositiveInfinity;
            foreach (var b in Blocks) if (b.Over(from.X, from.Z) && b.Y1 > from.Y && b.Y1 < ground) ground = b.Y1;
            return !float.IsInfinity(ground);
        }

        public bool Open(Spot3 a, Spot3 b)
        {
            int n = Math.Max(1, (int)(a.Far(b) / .05f));
            for (int i = 0; i <= n; i++)
            {
                float t = i / (float)n, x = a.X + (b.X - a.X) * t, y = a.Y + (b.Y - a.Y) * t, z = a.Z + (b.Z - a.Z) * t;
                foreach (var box in Blocks) if (box.Has(x, y, z)) return false;
                if (y < Ground(x, z)) return false;
            }
            return true;
        }

        public bool Stand(Spot3 from, out Spot3 at)
        {
            Stands++;
            at = default;
            float g = Top(from.X, from.Z, from.Y + .5f);
            if (float.IsNaN(g) || float.IsInfinity(g) || from.Y + .5f - g > 14) return false;
            at = new Spot3(from.X, g, from.Z);
            for (int k = 0; k < 8; k++)
            {
                float x = from.X + .4f * (float)Math.Cos(k * Math.PI / 4), z = from.Z + .4f * (float)Math.Sin(k * Math.PI / 4);
                if (Ground(x, z) - g > .4f) return false;                                                       // up against the rock
                foreach (var b in Blocks) if (b.Has(x, g + .2f, z) || b.Has(x, g + 1.7f, z)) return false;   // no room
            }
            return !Hurts(at);
        }

        public bool Sure(Spot3 at, out Spot3 final) { final = at; return !NotSure(at); }
    }

    private static void Search(Action<bool, string> Expect)
    {
        DeathSpot Fell(float x, float y, float z) => new DeathSpot { World = "prime", X = x, Y = y, Z = z };
        // the game drops the canister half a metre off on each side
        DeathSpot Left(float x, float y, float z) { var d = Fell(x - .5f, y, z - .5f); d.HasThings = true; d.TX = x; d.TY = y - .1f; d.TZ = z; return d; }
        string At(DeathLanding l) => l == null ? "nowhere" : l.At.X.ToString("0.0") + ", " + l.At.Y.ToString("0.0") + ", " + l.At.Z.ToString("0.0") + (l.Beside ? " beside" : " near");

        // open ground
        var flat = new Mini();
        var l = DeathSearch.Find(flat, Left(0, 0, 0), false);
        Expect(l != null && l.Beside && l.At.Flat(l.Goal) >= 1.5f && l.At.Flat(l.Goal) <= 2, "DS1 open ground, a canister: right beside it, not on it (" + At(l) + ")");
        Expect(l != null && l.At.X < 0 && l.At.Z < 0, "DS2 ...on the side you died on");
        l = DeathSearch.Find(flat, Fell(0, 0, 0), false);
        Expect(l != null && l.Beside && l.At.Flat(l.Goal) <= 2, "DS3 no canister: beside the spot where you died (" + At(l) + ")");
        l = DeathSearch.Find(flat, Fell(0, 80, 0), false);
        Expect(l != null && l.Beside && l.At.Y == 0, "DS4 died high in the air: on the ground under it");

        // a wall right beside it, good ground behind it and none on your side: that isn't "beside your things"
        var wall = new Mini { Hurts = s => s.X > -1 };
        wall.Blocks.Add(new Box { X0 = -1.2f, X1 = -1f, Y0 = -1, Y1 = 60, Z0 = -50, Z1 = 50 });
        l = DeathSearch.Find(wall, Left(0, 0, 0), false);
        Expect(l == null, "DS5 never through a wall (" + At(l) + ")");

        // a room sealed inside the rock beside a crawl space: only the crawl space is open to the spot, and it is too low to stand in
        var cave = new Mini { Ground = (x, z) => Math.Abs(z) < .3f && Math.Abs(x) < 30 || Math.Abs(x) < 3 && z > 1.2f && z < 6 ? 0 : 60 };
        l = DeathSearch.Find(cave, Left(0, 0, 0), true);
        Expect(l == null, "DS6 never into a pocket sealed in the rock (" + At(l) + ")");

        // a passage with no room to either side
        var tight = new Mini { Ground = (x, z) => Math.Abs(x) < .6f && Math.Abs(z) < .6f ? 0 : 3 };
        l = DeathSearch.Find(tight, Fell(0, 0, 0), false);
        Expect(l != null && l.Beside && l.At.Flat(l.Goal) == 0, "DS7 no canister and no room beside the spot: the spot itself (" + At(l) + ")");
        l = DeathSearch.Find(tight, Left(0, 0, 0), false);
        Expect(l != null && !l.Beside && l.At.Y == 3, "DS8 a canister there: never on it, the nearest ground over the edge (" + At(l) + ")");

        // a pit that kills: up and out of it, to the nearest edge
        var pit = new Mini { Ground = (x, z) => x * x + z * z < 49 ? -20 : 0, Hurts = s => s.Y < -10 };
        l = DeathSearch.Find(pit, Fell(1, -20, 0), false);
        Expect(l != null && !l.Beside && l.At.Y == 0 && l.Away < 25, "DS9 a pit: the nearest safe ground at its edge (" + At(l) + ")");
        // a pit with a good floor is just ground: your things are down there
        l = DeathSearch.Find(new Mini { Ground = pit.Ground }, Left(1, -20, 0), false);
        Expect(l != null && l.Beside && l.At.Y == -20, "DS10 a pit with a floor: beside your things, down there (" + At(l) + ")");
        // a cave under good ground: not out through its roof
        var roof = new Mini { Ground = (x, z) => -20, Hurts = s => s.Y < -10 };
        roof.Blocks.Add(new Box { X0 = -99, X1 = 99, Z0 = -99, Z1 = 99, Y0 = -12, Y1 = 0 });
        l = DeathSearch.Find(roof, Fell(0, -20, 0), true);
        Expect(l == null, "DS11 never up through a roof (" + At(l) + ")");

        // an acid lake wider than the first look: nothing the first time, its shore the second
        var lake = new Mini { Ground = (x, z) => x * x + z * z < 18 * 18 ? -6 : 0, Hurts = s => s.Y < -1 };
        l = DeathSearch.Find(lake, Left(0, -6, 0), false);
        Expect(l == null, "DS12 a lake too wide for the first look: nothing yet (" + At(l) + ")");
        l = DeathSearch.Find(lake, Left(0, -6, 0), true);
        Expect(l != null && !l.Beside && l.At.Y == 0 && l.Away > 18 && l.Away < 23, "DS13 the second look finds its shore (" + At(l) + ")");

        // dropped out of the world: the ground over it
        l = DeathSearch.Find(flat, Fell(0, -150, 0), false);
        Expect(l != null && l.At.Y == 0 && l.At.Flat(new Spot3(0, 0, 0)) <= 2, "DS14 fell through the world: back on top (" + At(l) + ")");

        // nothing to stand on, or everything hurts: nowhere, and that is an answer
        Expect(DeathSearch.Find(new Mini { Ground = (x, z) => float.NaN }, Fell(0, 0, 0), true) == null, "DS15 no ground at all: nowhere");
        var lava = new Mini { Hurts = _ => true };
        Expect(DeathSearch.Find(lava, Fell(0, 0, 0), true) == null && lava.Stands < 1200, "DS16 every spot hurts: nowhere, after " + lava.Stands + " looks");

        // a spot that stops being one with you there is passed over
        l = DeathSearch.Find(new Mini { NotSure = s => s.X < 0 }, Left(0, 0, 0), false);
        Expect(l != null && l.At.X >= 0, "DS17 a spot that fails the second look is passed over (" + At(l) + ")");
    }
}
