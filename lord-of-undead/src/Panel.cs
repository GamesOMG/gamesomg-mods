// Panel: the F7 box, drawn with IMGUI on the right side of the screen, full height, see-through.
// Its text box is ours (key events read one by one), not GUI.TextField: the game's build strips TextField, and the
// interop this mod compiles against is the stripped one (tools/interop-gen), so nothing here relies on a method the game
// may not carry. Ctrl+V pastes. While it is open the game gets no keyboard or mouse (the Input System devices are switched
// off, then back on when it closes), so typing "wood" never walks you forward.
// 0.2.0: the list. PlaceRows says what the rows are, Ticks which places are found; this draws the rows that fit, from
// `top` down, and nothing else. The tick, the fold marks and the box lines are pictures made here, so no font has to carry
// them. What you did last is in the two lines over the text box, never between the box and the list: the rows must not
// move under the mouse while you tick.
// 0.2.1: a name too wide for its line goes on over a second one (NameLines), so a row can be higher than the others.
using System;
using System.Collections.Generic;
using UnityEngine;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal sealed class Panel
    {
        const float CaptionH = 24f, HeadH = 27f, PlaceH = 44f, NameH = 19f, TickW = 32f;
        public bool Open { get; private set; }
        public string Text = "";
        public string Status { get; private set; }
        public bool StatusBad { get; private set; }
        float statusUntil;
        public int Selected = -1;          // -1 = the first one worth picking
        int top;
        List<Row> rows;                    // null = build them again
        readonly List<float> heights = new List<float>();
        int drawer = -1;                   // the Found heading's row
        float room = 600f;                 // how high the list is, from the last drawing
        float inner = 444f;                // how wide it is
        readonly Dictionary<string, List<string>> names = new Dictionary<string, List<string>>();      // a name's lines, at this size
        readonly PlaceRows list;
        readonly Ticks ticks;
        KeyCode held = KeyCode.None;
        Texture2D bg, rowSel, line, thumb, tickOff, tickOn, shut, opened;
        GUIStyle title, body, caption, head, count, box, row, rowSub, status, statusBad, hint, small;
        float scale = 1f;

        public Action<TpTarget, string> OnGo;     // a place picked or a /tp line entered
        public Func<Vector3?> PlayerPos;
        public Action OnCopyHere;
        public Action OnBack;
        public string Keys = "F7 open · F10 back";
        public string BackKey = "F10";

        public Panel(List<Place> places, Ticks ticks) { this.ticks = ticks; list = new PlaceRows(places, ticks.Has); }

        /// <summary>The rows as they stand (tests read them).</summary>
        internal IReadOnlyList<Row> Rows { get { Refresh(); return rows; } }
        internal int Top => top;
        internal float Height(int i) { Refresh(); return heights[i]; }

        // opened again, the list is where you left it: the place you went to is still the picked row, ready to be ticked
        public void Show(string text = null)
        {
            Open = true;
            if (text != null && text != Text) Type(text);
            Status = null;
            rows = null;
            held = KeyCode.None;
        }

        public void Hide() { Open = false; }

        /// <summary>Another world's ticks are loaded: the list starts from its top.</summary>
        public void Reset() { rows = null; Selected = -1; top = 0; }

        public void Say(string msg, bool bad = false) { Status = msg; StatusBad = bad; statusUntil = Time.unscaledTime + 6f; }

        void Type(string text) { Text = text; rows = null; Selected = -1; top = 0; Status = null; }

        // the game's build keeps only the long DrawTexture overload
        static void Tex(Rect r, Texture2D t) => GUI.DrawTexture(r, t, ScaleMode.StretchToFill, true, 0f);

        static Texture2D Solid(Color c) => Picture(1, (x, y) => c);

        static Texture2D Picture(int size, Func<float, float, Color> at)
        {
            var t = new Texture2D(size, size);
            for (int y = 0; y < size; y++)
                for (int x = 0; x < size; x++)
                    t.SetPixel(x, size - 1 - y, at((x + 0.5f) / size, (y + 0.5f) / size));      // a texture's row 0 is its bottom
            t.Apply();
            t.hideFlags = HideFlags.HideAndDontSave;
            return t;
        }

        // how far a point is from a line piece, all in shares of the picture (0 to 1, y down)
        static float Far(float x, float y, float ax, float ay, float bx, float by)
        {
            float dx = bx - ax, dy = by - ay, t = Math.Max(0f, Math.Min(1f, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)));
            float ex = x - ax - t * dx, ey = y - ay - t * dy;
            return (float)Math.Sqrt(ex * ex + ey * ey);
        }

        static Color Ink(Color c, float a) => new Color(c.r, c.g, c.b, Math.Max(0f, Math.Min(1f, a)) * c.a);

        // The game draws in linear colour: a picture comes out as made, but IMGUI's text colour is taken for a linear value, so a
        // grey of 0.66 landed on the screen at 0.39 (seen 2026-12-13: the counts and the line under a name were hard to read).
        // This is what to ask for to get the colour you want.
        internal static Color Ask(Color c) => new Color(Srgb(c.r), Srgb(c.g), Srgb(c.b), c.a);
        static float Srgb(float v) => v <= 0.0031308f ? v * 12.92f : 1.055f * (float)Math.Pow(v, 1 / 2.4) - 0.055f;

        static Texture2D TickBox(bool on)
        {
            var edge = new Color(0.70f, 0.75f, 0.82f, 1f); var fill = new Color(0.16f, 0.55f, 0.30f, 1f); var mark = new Color(1f, 1f, 1f, 1f);
            return Picture(32, (x, y) =>
            {
                float border = Math.Min(Math.Min(x, 1f - x), Math.Min(y, 1f - y));
                if (!on) return border < 0.09f ? edge : new Color(0f, 0f, 0f, 0.35f);
                float d = Math.Min(Far(x, y, 0.22f, 0.52f, 0.42f, 0.72f), Far(x, y, 0.42f, 0.72f, 0.79f, 0.28f));
                return d < 0.085f ? mark : fill;
            });
        }

        static Texture2D Arrow(bool down)
        {
            var c = new Color(0.94f, 0.50f, 0.05f, 1f);       // the site's orange
            return Picture(32, (x, y) =>
            {
                float u = down ? y : x, v = down ? x : y;     // the point is along u
                float half = (0.80f - u) * 0.62f;
                return Ink(c, u < 0.22f ? 0f : (half - Math.Abs(v - 0.5f)) * 24f);
            });
        }

        void Styles()
        {
            float s = Mathf.Clamp(Screen.height / 1080f, 0.8f, 2.2f);
            if (title != null && Math.Abs(s - scale) < 0.01f && bg != null) return;
            scale = s;
            bg = Solid(new Color(0.07f, 0.08f, 0.10f, 0.93f));
            rowSel = Solid(new Color(0.24f, 0.45f, 0.80f, 0.55f));
            line = Solid(new Color(1f, 1f, 1f, 0.10f));
            thumb = Solid(new Color(1f, 1f, 1f, 0.35f));
            tickOff = TickBox(false); tickOn = TickBox(true); shut = Arrow(false); opened = Arrow(true);
            GUIStyle L(int size, Color c, FontStyle f = FontStyle.Normal, bool wrap = true, TextAnchor a = TextAnchor.UpperLeft)
            {
                var st = new GUIStyle(GUI.skin.label) { fontSize = (int)(size * scale), fontStyle = f, wordWrap = wrap, richText = false, alignment = a };
                st.normal.textColor = Ask(c);
                return st;
            }
            var white = new Color(0.95f, 0.96f, 0.98f); var grey = new Color(0.62f, 0.66f, 0.72f);
            title = L(22, white, FontStyle.Bold);
            body = L(16, new Color(0.88f, 0.90f, 0.93f));
            small = L(13, grey);
            hint = L(15, grey);
            caption = L(13, new Color(0.94f, 0.58f, 0.20f), FontStyle.Bold, false, TextAnchor.LowerLeft);
            head = L(16, white, FontStyle.Bold, false, TextAnchor.MiddleLeft);
            count = L(14, new Color(0.66f, 0.70f, 0.76f), FontStyle.Normal, false, TextAnchor.MiddleRight);
            row = L(16, white, FontStyle.Bold, false);
            rowSub = L(13, new Color(0.66f, 0.70f, 0.76f), FontStyle.Normal, false);
            status = L(15, new Color(0.55f, 0.85f, 0.60f));
            statusBad = L(15, new Color(1f, 0.62f, 0.55f));
            box = new GUIStyle(GUI.skin.box) { fontSize = (int)(18 * scale), alignment = TextAnchor.MiddleLeft };
            box.normal.textColor = Color.white;
            box.padding = new RectOffset((int)(10 * scale), (int)(10 * scale), 0, 0);
        }

        float HeightOf(Row r) => (r.Kind == RowKind.Place ? PlaceH + (Name(r).Count - 1) * NameH : r.Kind == RowKind.Caption ? CaptionH : HeadH) * scale;

        float Inset(Row r) => r.InDrawer && r.Kind != RowKind.Drawer ? 12 * scale : 0f;
        float NameRoom(Row r) => inner - Inset(r) - TickW * scale - 8 * scale;

        // the lines a place's name takes here. Before the first drawing there is no font to measure with: one line, asked again then
        List<string> Name(Row r)
        {
            string key = r.InDrawer ? r.P.Id + "+" : r.P.Id;
            if (names.TryGetValue(key, out var l)) return l;
            if (row == null) return new List<string> { r.Label };
            return names[key] = NameLines.Of(r.P.Name, r.Label.Length > r.P.Name.Length ? r.P.Near : null, t => row.CalcSize(new GUIContent(t)).x, NameRoom(r));
        }

        void Refresh()
        {
            if (rows != null) return;
            rows = list.Build(Text);
            heights.Clear();
            foreach (var r in rows) heights.Add(HeightOf(r));
            drawer = rows.FindIndex(r => r.Kind == RowKind.Drawer);
            if (Selected < 0) Selected = rows.FindIndex(r => r.P != null && Text.Trim().Length > 0 || r.Picks && Text.Trim().Length == 0);
            Selected = Stop(Math.Min(Selected, rows.Count - 1), 1);
            top = Math.Max(0, Math.Min(top, PlaceRows.LastTop(heights, room)));
        }

        // the nearest row the arrow keys may stand on, from i on in that direction, else the other way
        int Stop(int i, int dir)
        {
            for (int k = i; k >= 0 && k < rows.Count; k += dir) if (rows[k].Picks) return k;
            for (int k = i; k >= 0 && k < rows.Count; k -= dir) if (rows[k].Picks) return k;
            return 0;
        }

        void Move(int by)
        {
            Refresh();
            if (rows.Count == 0) return;
            Selected = Stop(Math.Max(0, Math.Min(rows.Count - 1, Selected + by)), by < 0 ? -1 : 1);
            top = PlaceRows.Reveal(heights, top, Selected, room, drawer);
            if (Selected == 1 && top == 1) top = 0;           // the first heading brings its caption along
        }

        void Wheel(int by)
        {
            Refresh();
            if (rows.Count == 0) return;
            top = Math.Max(0, Math.Min(PlaceRows.LastTop(heights, room), top + by));
            // the picked row stays on screen: Enter never goes somewhere you can't see
            int last = PlaceRows.End(heights, top, room, drawer) - 1;
            if (Selected < top) Selected = Stop(top, 1);
            else if (Selected > last) Selected = Stop(last, -1);
        }

        void Fold(int i)
        {
            bool opening = !rows[i].Open;
            list.Fold(rows[i]);
            rows = null; Selected = i;
            Refresh();
            if (!opening) return;
            // an opened heading near the bottom comes up until its rows show, at most to the top
            int last = i;
            while (last + 1 < rows.Count && last < i + 12 && rows[last + 1].Kind != RowKind.Layer && rows[last + 1].Kind != RowKind.Caption &&
                   rows[last + 1].Kind != RowKind.Drawer) last++;
            top = Math.Min(i, PlaceRows.Reveal(heights, top, last, room, drawer));
        }

        void Tick(int i)
        {
            var r = rows[i];
            if (r.P == null) return;
            int was = drawer;
            bool on = ticks.Toggle(r.P.Id);
            rows = null; Selected = i;
            Refresh();
            // unticked in the drawer: the place is back above it, so the whole drawer sits lower; keep it where it was on screen
            if (!on && r.InDrawer && drawer >= 0)
            {
                Selected = Stop(Math.Min(rows.Count - 1, i + drawer - was), 1);
                top = Math.Max(0, Math.Min(PlaceRows.LastTop(heights, room), top + drawer - was));
            }
            if (ticks.Problem != null) Say(ticks.Problem, true);
            else Say((on ? "Found: " : "Back in the list: ") + r.P.Title + ".");
        }

        /// <summary>Feeds one IMGUI event to the box. Returns true when it used it.</summary>
        public bool Key(Event e, KeyCode closeKey)
        {
            if (e.type == EventType.KeyUp && e.keyCode == held) held = KeyCode.None;
            if (!Open || e.type != EventType.KeyDown) return false;
            var k = e.keyCode;
            // a key held down repeats: one press is one tick, or one heading opened. Shift+Tab is Steam's overlay
            if (k == KeyCode.Tab && (e.shift || e.alt || e.control)) return true;
            if (k == KeyCode.Tab || k == KeyCode.Return || k == KeyCode.KeypadEnter) { if (held == k) return true; held = k; }
            if (k == KeyCode.Escape || (k == closeKey && k != KeyCode.None)) { Hide(); return true; }
            if (k == KeyCode.Return || k == KeyCode.KeypadEnter) { Enter(); return true; }
            if (k == KeyCode.Tab) { Refresh(); if (Selected >= 0 && Selected < rows.Count) Tick(Selected); return true; }
            if (k == KeyCode.UpArrow) { Move(-1); return true; }
            if (k == KeyCode.DownArrow) { Move(1); return true; }
            if (k == KeyCode.PageUp) { Move(-8); return true; }
            if (k == KeyCode.PageDown) { Move(8); return true; }
            if (k == KeyCode.Backspace) { if (Text.Length > 0) Type(e.control ? "" : Text.Substring(0, Text.Length - 1)); return true; }
            if (k == KeyCode.Delete) { Type(""); return true; }
            if (k == KeyCode.V && (e.control || e.command)) { Paste(GUIUtility.systemCopyBuffer); return true; }
            char ch = e.character;
            if (ch != '\0' && !char.IsControl(ch) && !e.control && !e.alt)
            {
                if (Text.Length < 160) Type(Text + ch);
                return true;
            }
            return k != KeyCode.None;   // swallow the rest (the game has no keyboard while the box is open anyway)
        }

        public void Paste(string clip)
        {
            if (string.IsNullOrEmpty(clip)) return;
            clip = clip.Replace("\r", " ").Replace("\n", " ").Replace("\t", " ").Trim();
            if (clip.Length > 160) clip = clip.Substring(0, 160);
            Type(clip);
        }

        void Enter()
        {
            if (TpLine.TryParse(Text, out var t)) { OnGo?.Invoke(t, null); return; }
            Refresh();
            var r = Selected >= 0 && Selected < rows.Count ? rows[Selected] : null;
            if (r != null && r.P != null) { OnGo?.Invoke(r.P.Target, r.P.Title); return; }
            if (r != null && r.Folds) { Fold(Selected); return; }
            Say(TpLine.LooksLikeTp(Text) ? "That /tp line has no x and z in it. Copy one from the map again." :
                "No place matches \"" + Text.Trim() + "\".", true);
        }

        public void Draw()
        {
            if (!Open) return;
            Styles();
            float w = Mathf.Min(480f * scale, Screen.width * 0.9f), h = Screen.height, x0 = Screen.width - w, pad = 18f * scale;
            Tex(new Rect(x0, 0, w, h), bg);
            float x = x0 + pad, iw = w - 2 * pad, y = pad - 4 * scale;
            if (Math.Abs(iw - inner) > 0.5f) { inner = iw; names.Clear(); rows = null; }      // another screen size: other letters, other line ends
            GUI.Label(new Rect(x, y, iw, 32 * scale), "GamesOMG Teleport", title); y += 33 * scale;
            if (Status != null && !StatusBad && Time.unscaledTime > statusUntil) Status = null;
            if (Status != null) GUI.Label(new Rect(x, y, iw, 40 * scale), Status, StatusBad ? statusBad : status);
            else GUI.Label(new Rect(x, y, iw, 40 * scale), "Open a heading or type a place: Enter or a click takes you there. Or paste a /tp line from gamesomg.com/lord-of-undead-map.", hint);
            y += 41 * scale;
            // the box, with a caret that blinks
            bool caret = ((int)(Time.unscaledTime * 2)) % 2 == 0;
            GUI.Box(new Rect(x, y, iw, 36 * scale), new GUIContent(Text + (caret ? "|" : " ")), box);
            y += 41 * scale;

            if (TpLine.TryParse(Text, out var line1))
                GUI.Label(new Rect(x, y, iw, 26 * scale), "Enter: teleport to " + line1 + (line1.Y.HasValue ? "" : " (the ground there)"), body);

            float footer = 78 * scale, listTop = y;
            if (Math.Abs(room - (h - footer - listTop)) > 0.5f) { room = h - footer - listTop; rows = null; }
            Refresh();
            var e = Event.current;
            DrawRows(e, x, y, iw);

            if (e != null && e.type == EventType.ScrollWheel && new Rect(x0, 0, w, h).Contains(e.mousePosition))
            {
                Wheel(e.delta.y > 0 ? 3 : -3);
                e.Use();
            }

            // footer: the keys, Back and Copy where you stand as buttons too
            float fy = h - footer + 8 * scale;
            Tex(new Rect(x, fy - 6 * scale, iw, 1), line);
            float bw = (iw - 10 * scale) / 2, bh = 34 * scale;
            var rb = new Rect(x, fy, bw, bh); var rc = new Rect(x + bw + 10 * scale, fy, bw, bh);
            GUI.Box(rb, new GUIContent("Back (" + BackKey + ")"), box); GUI.Box(rc, new GUIContent("Copy where I stand"), box);
            if (e != null && e.type == EventType.MouseDown && e.button == 0)
            {
                if (rb.Contains(e.mousePosition)) { OnBack?.Invoke(); e.Use(); }
                else if (rc.Contains(e.mousePosition)) { OnCopyHere?.Invoke(); e.Use(); }
            }
            GUI.Label(new Rect(x, fy + bh + 6 * scale, iw, 20 * scale), "Enter go · Tab found · ↑ ↓ pick · Esc close · " + Keys, small);
        }

        // the rows that fit, from `top` down; a click is acted on after the loop (it changes the rows)
        void DrawRows(Event e, float x, float y, float iw)
        {
            bool click = e != null && e.type == EventType.MouseDown && e.button == 0;
            int hit = -1; bool hitTick = false;
            Vector3? me = PlayerPos?.Invoke();
            int end = PlaceRows.End(heights, top, room, drawer);
            float at = y;
            for (int i = top; i < end; i++) { if (DrawRow(i, x, at, iw, me, click, e, ref hitTick)) hit = i; at += heights[i]; }
            if (drawer >= end)
            {
                // the Found heading is further down: shown on the last line all the same
                at = y + room - heights[drawer];
                Tex(new Rect(x, at - 1 * scale, iw, 1), line);
                if (DrawRow(drawer, x, at, iw, me, click, e, ref hitTick)) hit = drawer;
            }
            // how far down the list you are
            if (end - top < rows.Count)
            {
                float all = 0, above = 0, shown = 0;
                for (int i = 0; i < rows.Count; i++) { all += heights[i]; if (i < top) above += heights[i]; else if (i < end) shown += heights[i]; }
                Tex(new Rect(x + iw + 2 * scale, y, 4 * scale, room), line);
                Tex(new Rect(x + iw + 2 * scale, y + room * above / all, 4 * scale, Math.Max(16 * scale, room * shown / all)), thumb);
            }
            if (hit < 0) return;
            e.Use();
            var r = rows[hit];
            bool below = hit >= end;
            if (r.Picks) Selected = hit;
            if (hitTick) Tick(hit);
            else if (r.P != null) OnGo?.Invoke(r.P.Target, r.P.Title);
            else if (r.Folds && !(below && r.Open)) Fold(hit);
            else if (below) top = Math.Min(hit, PlaceRows.LastTop(heights, room));      // open already: go down to it
        }

        // one row at y; true = the click is on it
        bool DrawRow(int i, float x, float y, float iw, Vector3? me, bool click, Event e, ref bool onTick)
        {
            var r = rows[i];
            float rh = heights[i] - 2 * scale, inset = Inset(r);
            var at = new Rect(x - 6 * scale, y, iw + 4 * scale, rh);
            if (i == Selected && r.Picks) Tex(at, rowSel);
            bool hit = click && at.Contains(e.mousePosition);
            if (r.Kind == RowKind.Caption) GUI.Label(new Rect(x, y, iw, rh), r.Label, caption);
            else if (r.P != null)
            {
                Tex(new Rect(x + inset, y + 4 * scale, 18 * scale, 18 * scale), r.InDrawer ? tickOn : tickOff);
                float tx = x + inset + TickW * scale, tw = NameRoom(r), ty = y + 1 * scale;
                foreach (var part in Name(r)) { GUI.Label(new Rect(tx, ty, tw, 22 * scale), part, row); ty += NameH * scale; }
                // under its own heading the layer's name would say it twice
                string sub = string.Join(" · ", Parts(Text.Trim().Length > 0 ? r.P.LayerName : null, r.P.Region,
                    me.HasValue ? Places.Away(me.Value.x, me.Value.z, r.P.X, r.P.Z) : null));
                GUI.Label(new Rect(tx, ty + 1 * scale, tw, 20 * scale), sub, rowSub);
                if (hit) onTick = e.mousePosition.x < tx - 4 * scale;
            }
            else
            {
                if (r.Folds) Tex(new Rect(x + inset, y + (rh - 14 * scale) / 2, 14 * scale, 14 * scale), r.Open ? opened : shut);
                GUI.Label(new Rect(x + inset + 20 * scale, y, iw - inset - 20 * scale, rh), r.Label, head);
                GUI.Label(new Rect(x, y, iw - 8 * scale, rh), r.Count, count);
            }
            return hit;
        }

        static IEnumerable<string> Parts(params string[] s) { foreach (var t in s) if (!string.IsNullOrEmpty(t)) yield return t; }
    }
}
