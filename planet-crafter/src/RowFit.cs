// GamesOMG Teleport 0.3.6: a place's name is always readable in full. Rows drew the name in whatever the distance left over and
// cut the rest off without a mark: in a search, 1,492 of the map's 17,258 places lost the end of their name ("Amber Dead
// Forest to Mycellium Cave: mushrooms disappear" showed its first words), and the bar for the picked place cut it too.
// Now a name that fits beside its distance stays on one line, as it was. One that doesn't goes on over as many lines as it
// needs, the grey line (layer, distance) at the right of the last one, or on a line of its own when there is no room there.
// Only the grey line ever gives something up, and in the old order: the height, then the layer name, the distance last.
// No Unity here: Panel hands in how wide a text is in its own fonts and draws exactly these lines, tests/Polish036.cs runs
// every name of every planet through it.
using System;
using System.Collections.Generic;

namespace GamesOMG.PlanetCrafterTeleport
{
    // what one row says, line by line
    internal sealed class RowLines
    {
        public List<string> Name = new List<string>();
        public string Meta = "";      // the grey line ("" = none)
        public bool MetaBelow;        // it has its own line under the name; else it sits at the right of the name's last line
        public bool KeyFits = true;   // the focused row's key label ("Enter") has room there without covering the name
    }

    internal static class RowFit
    {
        public const float MetaShare = .55f;   // beside a one-line name the grey line takes at most this much of the row, as before

        // ── the widths a row has, in the panel's own units (px: what a length at 1080p is on this screen at this text size) ──
        public const float PanelWidth = 360, PanelPad = 16;
        // how far in a place sits: a search match, under a heading, under a layer, under a layer in the Found drawer
        public static float Indent(int depth) => depth >= 3 ? 42 : depth == 2 ? 30 : depth == 1 ? 12 : 0;
        // where the name starts: after the found box, or after the icon
        public static float NameLeft(Func<float, int> px, float indent, bool box) => px(10) + indent + (box ? px(28) : px(16) + px(10));
        // what name and grey line share: up to the + for a note
        public static float NameRoom(Func<float, int> px, float row, float indent, bool box, bool note, bool compact) =>
            row - (note ? px(30) : 0) - NameLeft(px, indent, box) - px(compact ? 4 : 8);
        // the same for a heading: after its tick box and arrow
        public static float HeadLeft(Func<float, int> px, float indent, bool tick) => px(8) + indent + (tick ? px(30) : 0) + px(14) + px(8);
        public static float HeadRoom(Func<float, int> px, float row, float indent, bool tick) => row - HeadLeft(px, indent, tick) - px(10);

        // a text over lines no wider than max: broken at spaces; a word wider than a whole line (or a language that writes
        // none) is broken inside. Nothing is left out but the space at a break.
        public static List<string> Lines(string text, Func<string, float> width, float max)
        {
            var lines = new List<string>();
            string rest = text ?? "";
            while (rest.Length > 0 && width(rest) > max)
            {
                int fits = 1, over = rest.Length;   // the longest start that fits: at least one character, whatever its width
                while (over - fits > 1)
                {
                    int mid = (fits + over) / 2;
                    if (width(rest.Substring(0, mid)) <= max) fits = mid; else over = mid;
                }
                int space = rest.LastIndexOf(' ', Math.Min(fits, rest.Length - 1));
                if (space > 0)
                {
                    lines.Add(rest.Substring(0, space));
                    rest = rest.Substring(space + 1);
                    continue;
                }
                if (char.IsHighSurrogate(rest[fits - 1])) fits = fits > 1 ? fits - 1 : Math.Min(2, rest.Length);   // never half a character
                lines.Add(rest.Substring(0, fits));
                rest = rest.Substring(fits);
            }
            if (rest.Length > 0 || lines.Count == 0) lines.Add(rest);
            return lines;
        }

        // a compact row (and a heading, whose grey text is its count). room = what name and grey line share; gap = between them;
        // key = how wide the key label is that the focused row draws over the grey line: a row too tight for it goes without
        // (the footer says the same), a name never makes way for it
        public static RowLines Compact(string name, string lead, string tail, Func<string, float> nameWidth, Func<string, float> metaWidth, float room, float gap, float key)
        {
            var row = new RowLines();
            string least = RowMeta.Fit(lead, tail, metaWidth, 0);   // the distance alone
            float end = least.Length > 0 ? metaWidth(least) : 0;
            float beside = end > 0 ? gap + end : 0;
            float wide = nameWidth(name ?? "");
            if (wide + beside <= room)
            {
                row.Name.Add(name ?? "");
                if (least.Length > 0) row.Meta = RowMeta.Fit(lead, tail, metaWidth, Math.Min(room * MetaShare, room - gap - wide));
                row.KeyFits = wide + gap + key <= room;
                return row;
            }
            row.Name = Lines(name, nameWidth, room);
            float left = room - gap - nameWidth(row.Name[row.Name.Count - 1]);
            row.KeyFits = key <= left;
            if (least.Length == 0) return row;
            row.MetaBelow = end > left;
            row.KeyFits |= row.MetaBelow;
            row.Meta = RowMeta.Fit(lead, tail, metaWidth, row.MetaBelow ? room : left);
            return row;
        }

        // a comfortable row: the grey line always has its own line
        public static RowLines Comfortable(string name, string lead, string tail, Func<string, float> nameWidth, Func<string, float> metaWidth, float room) =>
            new RowLines { Name = Lines(name, nameWidth, room), Meta = RowMeta.Fit(lead, tail, metaWidth, room), MetaBelow = true };
    }
}
