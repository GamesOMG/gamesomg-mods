// PanelTests: the F7 box and the found list, played through Behaviour.cs and Panel.cs as they ship, on the fakes of Fakes.cs.
// tests/plant.py breaks one thing at a time in src/ and wants exactly these checks to notice.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using UnityEngine;
using UnityEngine.InputSystem;
using Megame;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal sealed class Rig
    {
        public readonly Behaviour B = new Behaviour(IntPtr.Zero);
        public readonly Plugin Owner = new Plugin();
        public Panel P => (Panel)Get("panel");
        public Ticks T => (Ticks)Get("ticks");
        object Get(string f) => typeof(Behaviour).GetField(f, BindingFlags.NonPublic | BindingFlags.Instance).GetValue(B);
        void Call(string m) => typeof(Behaviour).GetMethod(m, BindingFlags.NonPublic | BindingFlags.Instance).Invoke(B, null);

        // a game start: a fresh plugin on the same config folder
        public Rig(List<Place> places, KeyCode back = KeyCode.F10)
        {
            Owner.BackKeyCode = back;
            Owner.PlaceList = places;
            Behaviour.Owner = Owner;
            GUIUtility.systemCopyBuffer = ""; Teleporter.Trips.Clear(); Teleporter.Refuse = null; EscGuard.Held = 0; EscGuard.BoxOpen = false;
            Keyboard.current = new Keyboard(); Mouse.current = new Mouse();
            Teleporter.Player = new _Project.Scripts.Player.Player();
            Call("Start");
        }

        public List<Drawn> Send(Event e)
        {
            Time.frameCount++; Time.unscaledTime += 0.02f;
            Call("Update");
            Event.current = e; GUI.Log.Clear();
            Call("OnGUI");
            Event.current = null;
            return GUI.Log.ToList();
        }
        public List<Drawn> Paint() => Send(new Event { type = EventType.Repaint });
        public void Key(KeyCode k, char c = '\0', bool ctrl = false, bool up = true)
        {
            Send(new Event { type = EventType.KeyDown, keyCode = k, character = c, control = ctrl });
            if (up) Send(new Event { type = EventType.KeyUp, keyCode = k });
        }
        public void Text(string s) { foreach (var c in s) Send(new Event { type = EventType.KeyDown, keyCode = KeyCode.A, character = c }); }
        public void Click(float x, float y) { Send(new Event { type = EventType.MouseDown, mousePosition = new Vector2(x, y) }); }
        public void Wheel(int way) { Send(new Event { type = EventType.ScrollWheel, mousePosition = new Vector2(Screen.width - 100, Screen.height / 2), delta = new Vector2(0, way) }); }
        public void Open() { if (!P.Open) Key(KeyCode.F7); }
        public void Again() { Key(KeyCode.F7); Key(KeyCode.F7); }      // closed and opened: the world is asked again

        // what a person would aim at: a drawn text, the tick box left of it
        public Drawn Find(string text) => Paint().FirstOrDefault(d => d.Text == text);
        public bool ClickOn(string text) { var d = Find(text); if (d == null) return false; Click(d.R.x + 4, d.R.y + 4); return true; }
        public bool TickOn(string text)
        {
            var log = Paint();
            var d = log.FirstOrDefault(q => q.Text == text);
            if (d == null) return false;
            var t = Boxes(log).FirstOrDefault(q => q.R.y >= d.R.y - 4 && q.R.y < d.R.y + d.R.height);
            if (t == null) return false;
            Click(t.R.x + t.R.width / 2, t.R.y + t.R.height / 2);
            return true;
        }
        // the tick boxes drawn: 18 high at 1080 lines (the fold marks are 14)
        public static float Scale => Mathf.Clamp(Screen.height / 1080f, 0.8f, 2.2f);
        public static List<Drawn> Boxes(List<Drawn> log) => log.Where(d => d.Kind == "tex" && d.Tex.W == 32 && d.R.width > 17 * Scale).ToList();
        public List<Row> Rows => P.Rows.ToList();
        public List<string> Heads => Rows.Where(r => r.Kind == RowKind.Layer).Select(r => r.Label).ToList();
        public Row Drawer => Rows.FirstOrDefault(r => r.Kind == RowKind.Drawer);
    }

    internal static class PanelTests
    {
        static void World(int slot, string name, DateTime made)
        {
            UnityEngine.Object.Scene.Clear();
            UnityEngine.Object.Scene.Add(new GameSaveHandler { SelectedSlot = slot, _gameSaveMetaModel = new GameSaveMetaModel { Name = name, CreatedDate = made } });
        }

        public static void Run(Action<bool, string> check, List<Place> places, string picture)
        {
            string tmp = Path.Combine(Path.GetTempPath(), "gomg-lou-tests-" + Guid.NewGuid().ToString("N"));
            BepInEx.Paths.ConfigPath = Path.Combine(tmp, "config");
            var made = new DateTime(2026, 12, 10, 22, 23, 1, DateTimeKind.Utc);
            try
            {
                World(1, "My World 1", made);
                List(check, places);
                Found(check, places, made);
                Keys(check, places);
                Windows(check, places);
                if (picture != "--no-names") Names(check, places, made);      // plant.py: the long part, for the breaks it has nothing to say about
                Files(check, places, made);
                Return(check, places, made);
                if (picture == "--points") Points(places, made); else if (picture != null && picture != "--no-names") Picture(places, picture, made);
            }
            finally { if (Directory.Exists(tmp)) Directory.Delete(tmp, true); }       // our own folder, made above
        }

        static void List(Action<bool, string> check, List<Place> places)
        {
            var g = new Rig(places);
            g.Open();
            var rows = g.Rows;
            var layers = places.Select(p => p.LayerName).Distinct().ToList();
            check(g.Heads.SequenceEqual(layers), "nothing typed: the map's headings, in the map's order (" + g.Heads.Count + " of " + layers.Count + ")");
            check(rows.Where(r => r.Kind == RowKind.Caption).Select(r => r.Label).SequenceEqual(new[] { "PLACES", "LOOT", "ORE AND PLANTS", "ENEMIES AND ANIMALS" }), "the headings sit under the map's four groups");
            check(rows.All(r => r.P == null), "every heading starts folded");
            check(rows.Where(r => r.Kind == RowKind.Layer).All(r => r.Count == "0 / " + places.Count(p => p.Layer == r.Layer) + " found"), "each heading has its found / all count");
            check(g.Drawer == null, "nothing ticked: no Found drawer");
            check(Faint(g) == null, "every word is readable on the screen, on the picked row too: " + Faint(g));
            check(g.Find("Rare chests") != null && g.Find("0 / " + places.Count(p => p.Layer == "rare") + " found") != null, "a heading and its count are drawn");

            check(g.ClickOn("Rare chests"), "a heading can be clicked");
            var want = places.Where(p => p.Layer == "rare").Select(p => p.Id).ToList();
            check(g.Rows.Where(r => r.P != null).Select(r => r.P.Id).SequenceEqual(want), "opened: all its places, in the list's own order");
            check(Teleporter.Trips.Count == 0, "opening a heading goes nowhere");
            g.ClickOn("Rare chests");
            check(g.Rows.All(r => r.P == null), "a second click folds it");

            // every heading open: the whole list is in the rows, and only what fits is drawn
            foreach (var l in layers)
            {
                for (int k = 0; k < 900 && g.Find(l) == null; k++) g.Wheel(1);
                g.ClickOn(l);
            }
            check(g.Rows.Count(r => r.P != null) == places.Count, "every heading open: every place is in the list (" + g.Rows.Count(r => r.P != null) + " of " + places.Count + ")");
            var names = new HashSet<string>(places.Select(p => p.Title));
            foreach (var (w, h) in new[] { (1920, 1080), (2560, 1440), (1280, 720), (3840, 2160) })
            {
                Screen.width = w; Screen.height = h;
                g.Paint();
                for (int k = 0; k < 700; k++) g.Wheel(-1);
                check(g.P.Top == 0, w + "x" + h + ": the wheel goes back to the top");
                bool fit = true, full = true, boxed = true; string seen = "";
                for (int turn = 0; turn < 4; turn++)
                {
                    var log = g.Paint();
                    float s = Rig.Scale, foot = log.First(d => d.Text != null && d.Text.StartsWith("Back (")).R.y - 8 * s, start = log.First(d => d.Kind == "box").R.y + 41 * s;
                    var drawn = log.Where(d => d.Kind == "label" && names.Contains(d.Text) && d.Style.fontStyle == FontStyle.Bold && d.R.y > start - 1 && d.R.height < 23 * s).ToList();
                    int fits = 0; float y = start; var all = g.Rows;
                    for (int i = g.P.Top; i < all.Count; i++) { y += g.P.Height(i); if (y > foot + 0.1f) break; if (all[i].P != null) fits++; }
                    fit &= drawn.Count > 8 && drawn.Count < 40 && drawn.All(d => d.R.y + d.R.height <= foot);
                    full &= fits == drawn.Count;
                    boxed &= Rig.Boxes(log).Count == drawn.Count;
                    seen += " " + drawn.Count + "/" + fits + "/" + Rig.Boxes(log).Count;
                    for (int k = 0; k < 90; k++) g.Wheel(1);
                }
                check(fit, w + "x" + h + ": only the rows that fit are drawn, above the footer (drawn/fit/boxes" + seen + ")");
                check(full, w + "x" + h + ": no row that fits is left out (drawn/fit/boxes" + seen + ")");
                check(boxed, w + "x" + h + ": a tick box on every place drawn (drawn/fit/boxes" + seen + ")");
                for (int k = 0; k < 700; k++) g.Wheel(1);
                check(g.Paint().Any(d => d.Text == places[places.Count - 1].Title), w + "x" + h + ": the wheel reaches the last place");
            }
            Screen.width = 1920; Screen.height = 1080;
        }

        static void Found(Action<bool, string> check, List<Place> places, DateTime made)
        {
            World(2, "ticks", made);
            var g = new Rig(places);
            g.Open();
            var rare = places.Where(p => p.Layer == "rare").ToList();
            g.ClickOn("Rare chests");
            string a = rare[3].Title, b = rare[1].Title, c = rare[5].Title;
            check(new[] { a, b, c }.All(t => rare.Count(p => p.Title == t) == 1), "(the test's three chests have names of their own)");
            g.ClickOn(a);
            check(Teleporter.Trips.SequenceEqual(new[] { a }) && !g.P.Open, "a click on a place goes there and closes the box");
            check(g.T.Count == 0, "going there ticks nothing");
            g.Key(KeyCode.F7);
            check(g.P.Open && g.Rows.Any(r => r.P != null), "the box opens again with the heading still open");
            check(g.P.Selected >= 0 && g.Rows[g.P.Selected].Label == a, "the place you went to is still the picked row");
            Teleporter.Trips.Clear();
            float y0 = g.Find("Rare chests").R.y;
            check(g.TickOn(a) && Teleporter.Trips.Count == 0 && g.P.Open, "a click on the tick box ticks, and goes nowhere");
            check(g.T.Count == 1 && g.T.Has(rare[3].Id), "the place is ticked");
            check(g.Rows.All(r => r.P != rare[3]) && g.Paint().All(d => d.Text != a), "a ticked place leaves the list at once");
            check(g.Rows.First(r => r.Layer == "rare").Count == "1 / " + rare.Count + " found", "its heading counts it");
            check(Math.Abs(g.Find("Rare chests").R.y - y0) < 0.5f, "the list stays put under the mouse when a message shows");
            check(g.Paint().Any(d => d.Text == "Found: " + a + "."), "the box says what moved");
            check(g.Drawer != null && !g.Drawer.Open && g.Drawer.Count == "1" && g.Rows.Last().Kind == RowKind.Drawer, "a closed Found drawer at the bottom, with its count");
            g.TickOn(c); g.TickOn(b);
            check(g.Drawer.Count == "3", "three ticked: the drawer says 3");
            check(g.P.Top == 0 && g.Rows.Count > 30 && g.Find("Found") != null && g.Find("3") != null, "the list is longer than the screen: the Found heading still shows on its last line");
            var main = g.Paint(); var off = main.First(d => d.Text == rare[0].Title); var empty = Rig.Boxes(main)[0];
            g.ClickOn("Found");
            check(g.Find("Found") != null && g.Find(b) != null, "a click on the Found heading opens it and goes down to it");
            var inDrawer = g.Rows.SkipWhile(r => r.Kind != RowKind.Drawer).Skip(1).ToList();
            check(inDrawer.Count == 4 && inDrawer[0].Kind == RowKind.DrawerLayer && inDrawer[0].Label == "Rare chests" && inDrawer[0].Count == "3", "the drawer opened: the same heading, only that one");
            check(inDrawer.Skip(1).Select(r => r.P).SequenceEqual(rare.Where(p => p.Title == a || p.Title == b || p.Title == c)), "found places keep their original order, not the order they were ticked");
            var on = g.Paint(); var tick = on.Last(d => d.Text == b);
            check(off.Style == tick.Style, "a found place is drawn like any other: not dimmed, not struck through");
            var boxes = Rig.Boxes(on); float drawerY = on.Last(x => x.Text == "Found").R.y;
            check(boxes.Count(d => d.R.y > drawerY) == 3 && boxes.Where(d => d.R.y > drawerY).All(d => d.Tex != empty.Tex), "its box has the tick in it");
            Teleporter.Trips.Clear();
            g.ClickOn(b);
            check(Teleporter.Trips.SequenceEqual(new[] { b }), "a click on a place in the drawer still goes there");
            g.Open();
            g.TickOn(b);
            check(!g.T.Has(rare[1].Id) && g.Rows.Where(r => r.P != null && !r.InDrawer).Select(r => r.P).SequenceEqual(rare.Where(p => p != rare[3] && p != rare[5])), "unticked: back in the list at its old place");
            check(g.Drawer.Count == "2", "unticked: out of the drawer");

            // a heading with nothing left
            foreach (var p in places.Where(p => p.Layer == "camp")) g.T.Toggle(p.Id);
            g.Again();
            check(!g.Heads.Contains("Camps to destroy") && g.Heads.Count == places.Select(p => p.Layer).Distinct().Count() - 1, "every camp ticked: its heading is gone");
            check(g.Rows.Where(r => r.Kind == RowKind.DrawerLayer).Select(r => r.Label).SequenceEqual(new[] { "Camps to destroy", "Rare chests" }), "the drawer holds only the headings it needs, in the map's order");
            foreach (var p in places.Where(p => new[] { "place", "quest", "cave" }.Contains(p.Layer))) g.T.Toggle(p.Id);
            g.Again();
            check(g.Rows.Where(r => r.Kind == RowKind.Caption).All(r => r.Label != "PLACES"), "a group with no heading left is gone too");
            foreach (var p in places.Where(p => !g.T.Has(p.Id)).ToList()) g.T.Toggle(p.Id);
            g.Again();
            check(g.Rows[0].Label == "Every place is ticked." && g.Drawer.Count == places.Count.ToString(), "everything ticked: the box says so, and all of it is in the drawer");
            foreach (var p in places) g.T.Toggle(p.Id);

            // search
            g.T.Toggle(rare[1].Id); g.Again();
            g.Text("rare chest");
            var hits = g.Rows;
            int d0 = hits.FindIndex(r => r.Kind == RowKind.Drawer);
            check(d0 == rare.Count - 1 && hits.Take(d0).All(r => r.P != null && !g.T.Has(r.P.Id)), "a search lists what is still to find first");
            check(d0 > 0 && hits[d0].Open && hits[d0].Count == "1 matching" && hits[d0 + 1].P == rare[1], "a search finds the place in the drawer");
            check(g.P.Selected == 0, "the best match is picked");
            Teleporter.Trips.Clear();
            g.Key(KeyCode.Return);
            check(Teleporter.Trips.SequenceEqual(new[] { hits[0].Label }), "Enter goes to the best match");
            g.Open(); g.Key(KeyCode.Delete);
            foreach (var p in rare) if (!g.T.Has(p.Id)) g.T.Toggle(p.Id);
            g.Text("rare chest");
            Teleporter.Trips.Clear();
            g.Key(KeyCode.Return);
            check(Teleporter.Trips.Count == 1 && Teleporter.Trips[0].StartsWith("Rare chest"), "every match found already: Enter goes to the first of them");
            g.Open(); g.Key(KeyCode.Delete); g.Text("swamp");
            check(g.Rows.Count(r => r.P != null) == places.Count(p => p.Region == "Swamp") && g.Rows.Count > 300, "a search shows every match, however many (" + g.Rows.Count + ")");
            var longest = places.OrderByDescending(p => p.Title.Length).First();
            g.Key(KeyCode.Delete); g.Text(longest.Name.Split(',')[0]);
            check(longest.Title.Length > 55 && g.Find(longest.Title) == null && g.Find(longest.Name) != null && g.Find("near " + longest.Near) is Drawn near && near.Style == g.Find(longest.Name).Style, "a name too wide for its line goes on over a second one: " + longest.Title);
            check(Faint(g) == null, "a search: every word is readable, on the picked row too: " + Faint(g));
            g.Key(KeyCode.Delete); g.Text("zzzz");
            check(g.Paint().Any(d => d.Text == "No place matches."), "nothing matches: the box says so");
            Teleporter.Trips.Clear(); g.Key(KeyCode.Return);
            check(Teleporter.Trips.Count == 0 && g.P.StatusBad && g.P.Status != null && g.P.Status.Contains("zzzz"), "nothing matches: Enter goes nowhere and says why");
        }

        // a chest, a workbench or the base's window is open: no trip of any kind, and the words say what to do. The others don't mind
        static void Windows(Action<bool, string> check, List<Place> places)
        {
            const string Close = "Close the game's window first. Nothing moved.";
            World(23, "windows", new DateTime(2026, 12, 14, 1, 2, 3, DateTimeKind.Utc));
            var g = new Rig(places); var game = Teleporter.Player.GameManager;
            string Try()                                     // the Return key, a copied line, a place in the box: how many went, and what was said
            {
                Teleporter.Trips.Clear(); var said = new List<string>();
                string Line() => g.Paint().Where(d => d.Text != null && (d.Text.Contains("Nothing moved.") || d.Text.Contains("takes you back.") || d.Text.Contains("swaps back."))).Select(d => d.Text.Replace("GamesOMG Teleport: ", "")).FirstOrDefault();
                g.Key(KeyCode.F10); said.Add(Line());
                GUIUtility.systemCopyBuffer = "/tp 1651 10 996"; Teleporter.Player.transform.position = new Vector3(0, 0, 0); g.Key(KeyCode.F7); GUIUtility.systemCopyBuffer = ""; said.Add(Line());
                g.Open(); g.Key(KeyCode.Delete); g.Text("copper mine"); g.Key(KeyCode.Return); said.Add(g.P.Open ? g.P.Status : Line());
                if (g.P.Open) g.Key(KeyCode.F7);
                return Teleporter.Trips.Count + ": " + string.Join(" / ", said.Distinct());
            }
            // the game locks your movement in these by itself; the end of a stagger lifts that, so each is tried free as well
            foreach (GameState s in Enum.GetValues(typeof(GameState)))
            {
                game.GameState = s; string got = Try();
                if (s == GameState.CraftingMenu || s == GameState.PlayerBaseInfo) check(got == "0: " + Close, "a window that belongs to a place (" + s + "): no trip, stagger or not, and the words say so: " + got);
                else check(got.StartsWith("3: ") && !got.Contains(Close), "nothing that belongs to a place is open (" + s + "): all three trips go: " + got);
            }
            game.GameState = GameState.Inventory; game.CharacterWindow.Bag.Chest = true; string chest = Try();
            check(chest == "0: " + Close, "a chest open beside the bag: no trip, stagger or not: " + chest);
            Teleporter.Player.Movement.EnabledMove = false; chest = Try(); check(chest == "0: " + Close, "a chest, and the game's own lock on: the same words: " + chest);
            game.GameState = GameState.SkillTree; Teleporter.Player.Movement.EnabledMove = true; chest = Try(); check(chest.StartsWith("3: "), "another page of the same window, the chest shut behind it: the trips go: " + chest);
            game.CharacterWindow.Bag.Chest = false; game.GameState = GameState.Pause; Teleporter.Player.Movement.EnabledMove = false; string held = Try();
            check(held.StartsWith("0: The game has your movement locked right now"), "paused or staggered: the words from before: " + held);
            Teleporter.Player.Movement.EnabledMove = true; game.GameState = GameState.CraftingMenu; Teleporter.Player.Dead = true; g.Key(KeyCode.F10);
            check(g.Paint().Any(d => d.Text != null && d.Text.Contains("You're dead. Nothing moved.")), "dead: that is what it says, not the window"); Teleporter.Player.Dead = false;
            Teleporter.Player.GameManager = null; string blind = Try();
            check(blind.StartsWith("3: "), "a game that can't be asked: the trips go, as before: " + blind);
        }

        static void Keys(Action<bool, string> check, List<Place> places)
        {
            World(3, "keys", new DateTime(2026, 12, 11, 1, 2, 3, DateTimeKind.Utc));
            var g = new Rig(places);
            g.Open();
            check(!Keyboard.current.On && !Mouse.current.On && EscGuard.BoxOpen, "the box open: the game gets no keyboard and no mouse");
            check(g.Rows[g.P.Selected].Label == "Places" && g.Rows[g.P.Selected].Folds, "the first heading is picked");
            g.Key(KeyCode.UpArrow);
            check(g.Rows[g.P.Selected].Folds && g.P.Top == 0, "up from the top stays there");
            for (int i = 0; i < 4; i++) g.Key(KeyCode.DownArrow);
            check(g.Rows[g.P.Selected].Label == "Rare chests", "the arrow keys step over the group names");
            g.Key(KeyCode.Return);
            check(g.Rows.Any(r => r.P != null) && g.P.Open && Teleporter.Trips.Count == 0, "Enter on a heading opens it");
            g.Key(KeyCode.DownArrow);
            var first = g.Rows[g.P.Selected].P;
            g.Key(KeyCode.Tab);
            check(first != null && g.T.Has(first.Id), "Tab ticks the picked place");
            check(g.Rows[g.P.Selected].P != null && g.Rows[g.P.Selected].P != first, "Tab picks the next one");
            for (int i = 0; i < 20; i++) g.Key(KeyCode.Tab, up: false);
            g.Send(new Event { type = EventType.KeyUp, keyCode = KeyCode.Tab });
            check(g.T.Count == 2, "Tab held down ticks one place, not a row of them (" + g.T.Count + ")");
            g.Send(new Event { type = EventType.KeyDown, keyCode = KeyCode.Tab, shift = true });
            check(g.T.Count == 2, "Shift+Tab (Steam's overlay) ticks nothing");
            var next = g.Rows[g.P.Selected].P;
            g.Key(KeyCode.Return);
            check(next != null && Teleporter.Trips.SequenceEqual(new[] { next.Title }) && !g.P.Open, "Enter on a place goes there");
            check(Keyboard.current.On && Mouse.current.On, "the box closed: the game has its keyboard and mouse back");

            g.Open(); g.ClickOn("Cobblestone");
            for (int i = 0; i < 60; i++) g.Key(KeyCode.DownArrow);
            check(OnePicked(g), "the picked row is on screen (arrow keys)");
            for (int i = 0; i < 12; i++) g.Wheel(1);
            check(OnePicked(g), "the picked row is on screen (wheel down)");
            for (int i = 0; i < 24; i++) g.Wheel(-1);
            check(OnePicked(g), "the picked row is on screen (wheel up)");

            // a tick in the drawer taken out again: the drawer keeps its place on screen
            g = new Rig(places); g.Open();
            foreach (var p in places.Where(p => p.Layer == "stone").Take(60)) g.T.Toggle(p.Id);
            g.Again(); g.P.Reset(); g.ClickOn("Cobblestone");
            for (int k = 0; k < 600; k++) g.Wheel(1);
            g.ClickOn("Found");
            for (int k = 0; k < 8; k++) g.Wheel(1);
            var log = g.Paint();
            var tickAt = Rig.Boxes(log)[2];
            int before = g.T.Count; string topRow = g.Rows[g.P.Top].Label + g.Rows[g.P.Top].P?.Id;
            g.Click(tickAt.R.x + 5, tickAt.R.y + 5);
            check(g.T.Count == before - 1 && g.Rows[g.P.Top].Label + g.Rows[g.P.Top].P?.Id == topRow && g.Rows[g.P.Top].InDrawer, "unticking in the drawer does not make the list jump");

            // the /tp line
            g = new Rig(places);
            var coffin = places.First(p => p.Name == "Lone coffin");
            GUIUtility.systemCopyBuffer = coffin.Target.ToString();
            g.Key(KeyCode.F7);
            check(Teleporter.Trips.SequenceEqual(new[] { "Lone coffin" }) && !g.P.Open, "F7 with a copied /tp line goes straight there, by the place's name");
            g.Key(KeyCode.F7);
            check(g.P.Open && Teleporter.Trips.Count == 1, "F7 again, standing there: the box opens");
            g.Key(KeyCode.V, 'v', ctrl: true);
            check(g.P.Text == coffin.Target.ToString() && g.Rows.Count == 0 && g.Paint().Any(d => d.Text == "Enter: teleport to " + coffin.Target), "Ctrl+V pastes the line and the box says where it goes");
            g.Key(KeyCode.Return);
            check(Teleporter.Trips.Count == 2 && !g.P.Open, "Enter on a pasted line goes there");
            Teleporter.Refuse = "No walkable ground within 4 m of /tp 5 5 5. Nothing moved.";
            GUIUtility.systemCopyBuffer = "/tp 5 5 5";
            g.Key(KeyCode.F7);
            check(g.P.Open && g.P.Text == "/tp 5 5 5" && g.Paint().Any(d => d.Text == Teleporter.Refuse), "a refused line: the box opens with the line in it and the reason over it");
            g.Text("x");
            check(g.Paint().All(d => d.Text != Teleporter.Refuse), "typing on takes the reason away");
            Teleporter.Refuse = null;

            // Esc: the box only, and the game's keyboard comes back when the key is up
            g = new Rig(places); g.Open();
            g.Key(KeyCode.Escape, up: false);
            check(!g.P.Open && !EscGuard.BoxOpen && EscGuard.Held >= 0.5f, "Esc closes the box and the pause menu is held off");
            check(!Keyboard.current.On, "the game's keyboard stays off while Esc is down");
            g.Send(new Event { type = EventType.KeyUp, keyCode = KeyCode.Escape });
            check(Keyboard.current.On, "the game's keyboard is back when Esc is up");

            // F10, Copy where I stand, Back as a button
            Teleporter.Trips.Clear();
            g.Key(KeyCode.F10);
            check(Teleporter.Trips.SequenceEqual(new[] { "back" }), "F10 goes back with the box closed");
            g.Open(); g.Key(KeyCode.F10);
            check(Teleporter.Trips.Count == 2 && g.P.Open, "F10 goes back with the box open");
            g.ClickOn("Back (F10)");
            check(Teleporter.Trips.Count == 3, "the Back button goes back");
            Teleporter.Player.transform.position = new Vector3(106.2f, 93.4f, 440.9f);
            g.ClickOn("Copy where I stand");
            check(GUIUtility.systemCopyBuffer == "/tp 106 93 441" && g.P.Status != null && g.P.Status.StartsWith("Copied /tp 106 93 441"), "Copy where I stand puts your own /tp line on the clipboard");
            Teleporter.CanGoBack = false; g.ClickOn("Back (F10)");
            check(g.P.StatusBad, "nowhere to go back to: said as a refusal");
            Teleporter.CanGoBack = true; g.ClickOn("Back (F10)");
            check(!g.P.StatusBad, "back: said as good news");
            Teleporter.Player.Dead = true; g.Paint();
            check(!g.P.Open && Keyboard.current.On, "you died with the box open: it closes, so the game gets its Hold Space");
            g.Open(); g.Paint();
            check(g.P.Open, "dead: F7 still opens the list");
            Teleporter.Player.Dead = false; g.Paint();
            check(g.P.Open, "alive again: the box stays as it was");
            Teleporter.Player = null; g.Paint();
            check(!g.P.Open && Keyboard.current.On, "left the world with the box open: it closes and the game has its keys");
        }

        // the hardest text to read, as the game shows it (Html.Seen): null when all of it has 4.5 to 1 on the box, 4 to 1 on the picked row
        static string Faint(Rig g)
        {
            float L(Color c) => 0.2126f * Html.Lin(c.r) + 0.7152f * Html.Lin(c.g) + 0.0722f * Html.Lin(c.b);
            var log = g.Paint();
            var back = log.First(d => d.Kind == "tex").Tex.Px[0];
            var pick = log.FirstOrDefault(d => d.Kind == "tex" && d.Tex.W == 1 && d.R.height > 20 && d.R.height < 60 && d.R.width > 300);
            foreach (var d in log.Where(d => d.Kind == "label" && d.Text.Trim().Length > 0))
            {
                bool on = pick != null && d.R.y >= pick.R.y - 1 && d.R.y < pick.R.y + pick.R.height;
                var p = on ? pick.Tex.Px[0] : back;
                var under = on ? new Color(p.r * p.a + back.r * (1 - p.a), p.g * p.a + back.g * (1 - p.a), p.b * p.a + back.b * (1 - p.a)) : back;
                float ratio = (L(Html.Seen(d.Style.normal.textColor)) + 0.05f) / (L(under) + 0.05f);
                if (ratio < (on ? 4f : 4.5f)) return "\"" + d.Text + "\" " + ratio.ToString("0.0") + " to 1";
            }
            return null;
        }

        // exactly one highlighted row is drawn, so Enter never goes somewhere you can't see
        static bool OnePicked(Rig g)
        {
            var hl = g.Paint().Where(d => d.Kind == "tex" && d.Tex.W == 1 && d.R.height > 20 && d.R.height < 60 && d.R.width > 300).ToList();
            return hl.Count == 1 && g.Paint().Any(d => d.Kind == "label" && d.Text == g.Rows[g.P.Selected].Label && Math.Abs(d.R.y - hl[0].R.y) < 3);
        }

        // every name there is, whole, wherever it can be shown: the list, a search (the layer's name is under it then), the drawer
        // (12 further in), on every kind of screen, from as far away as the distance gets long
        static void Names(Action<bool, string> check, List<Place> places, DateTime made)
        {
            // two worlds: nothing ticked in the one, everything in the other
            World(5, "names, all found", made.AddDays(3));
            var g = new Rig(places);
            g.Open();
            File.WriteAllLines(g.T.FilePath, new[] { Ticks.Head }.Concat(places.Select(p => p.Id)));
            Teleporter.Player.transform.position = new Vector3(-900, 0, -900);
            string cut = null, under = null, over = null, high = null; int two = 0, seen = 0;
            var layers = places.Select(p => p.LayerName).Distinct().ToList();

            void Page(string where)
            {
                var log = g.Paint(); var rows = g.Rows; float s = Rig.Scale;
                float y = log.First(d => d.Kind == "box").R.y + 41 * s, foot = log.First(d => d.Text != null && d.Text.StartsWith("Back")).R.y - 8 * s;
                for (int i = g.P.Top; i < rows.Count && y + g.P.Height(i) <= foot + 0.1f; y += g.P.Height(i), i++)
                {
                    if (rows[i].P == null) continue;
                    string who = where + ": " + rows[i].Label;
                    var mine = log.Where(d => d.Kind == "label" && d.R.y >= y - 0.1f && d.R.y < y + g.P.Height(i) - 0.1f && d.Style.alignment == TextAnchor.UpperLeft).ToList();
                    var name = mine.Where(d => d.Style.fontStyle == FontStyle.Bold).ToList(); var sub = mine.Where(d => d.Style.fontStyle != FontStyle.Bold).ToList();
                    float Wide(Drawn d) => Arial.Width(d.Text, d.Style.fontSize, d.Style.fontStyle == FontStyle.Bold);
                    seen++;
                    if (string.Join(" ", name.Select(d => d.Text)) != rows[i].Label.Replace(name.Count > 1 ? " · near " : "\0", " near ") || name.Any(d => Wide(d) > d.R.width)) cut ??= who;
                    if (sub.Count != 1 || Wide(sub[0]) > sub[0].R.width || !sub[0].Text.Contains(" km ")) under ??= who + " (" + string.Join(" | ", sub.Select(d => d.Text)) + ")";
                    var lines = name.Concat(sub).OrderBy(d => d.R.y).ToList();
                    for (int k = 0; k < lines.Count; k++)
                        if (lines[k].R.y + lines[k].Style.fontSize * 1.15f > (k + 1 < lines.Count ? lines[k + 1].R.y : y + g.P.Height(i)) + 0.1f) over ??= who;
                    bool fits = Arial.Width(rows[i].Label, name.Count > 0 ? name[0].Style.fontSize : 1, true) <= (name.Count > 0 ? name[0].R.width : 0);
                    if (fits != (name.Count == 1) || fits != (Math.Abs(g.P.Height(i) - 44 * s) < 0.1f)) high ??= who;
                    if (name.Count > 1) two++;
                }
            }
            void All(string where)
            {
                for (int k = 0; k < 400; k++)
                {
                    Page(where);
                    int was = g.P.Top;
                    for (int w = 0; w < 4; w++) g.Wheel(1);
                    if (g.P.Top == was) break;
                }
            }

            foreach (var (w, h) in new[] { (1920, 1080), (500, 1080), (1280, 720), (800, 600), (2560, 1440), (3840, 2160) })
            {
                Screen.width = w; Screen.height = h;
                g.Open(); g.P.Reset();
                foreach (bool ticked in new[] { false, true })
                {
                    World(ticked ? 5 : 4, "names", made.AddDays(3));
                    g.T.Use("another"); g.Again();
                    foreach (var l in layers) { g.Key(KeyCode.Delete); g.Text(l); All(w + "x" + h + (ticked ? ", a search in the drawer" : ", a search")); }
                    g.Key(KeyCode.Delete);
                }
            }
            Screen.width = 1920; Screen.height = 1080;
            World(4, "names", made.AddDays(3));
            g.Again(); g.P.Reset();
            foreach (var l in layers) { for (int k = 0; k < 900 && g.Find(l) == null; k++) g.Wheel(1); g.ClickOn(l); }
            for (int k = 0; k < 700; k++) g.Wheel(-1);
            All("the list");
            check(cut == null && seen > places.Count * 10, "no name is cut, in the list, a search or the drawer, on any screen (" + seen + " rows looked at): " + cut);
            check(under == null, "the line under a name is whole too, the distance with it: " + under);
            check(over == null, "no line of a row runs into the next: " + over);
            check(high == null && two > 0, "only a name too wide for its line takes a second one (" + two + " did): " + high);
            float Five(string t) => t.Length * 5;
            check(NameLines.Of("Enraged Berserker Spirit", "Troll pyramid", Five, 100).SequenceEqual(new[] { "Enraged Berserker", "Spirit", "near Troll pyramid" }), "a name too wide even by itself goes on at a space");
            check(string.Concat(NameLines.Of("Donaudampfschifffahrtsgesellschaft", null, Five, 60)) == "Donaudampfschifffahrtsgesellschaft" && NameLines.Of("Donaudampfschifffahrtsgesellschaft", null, Five, 60).All(t => Five(t) <= 60), "one word wider than the box goes on too");
        }

        // the Return spot belongs to its world (seen in the game 13 Dec 2026: F10 in a second world went to the first one's spot), and
        // the words name the key you set
        static void Return(Action<bool, string> check, List<Place> places, DateTime made)
        {
            World(21, "one", made);
            var g = new Rig(places); Teleporter.Left = 0;
            GUIUtility.systemCopyBuffer = "/tp 1651 10 996"; g.Key(KeyCode.F7); GUIUtility.systemCopyBuffer = "";
            g.Key(KeyCode.F10); World(21, "renamed", made); g.Key(KeyCode.F10); UnityEngine.Object.Scene.Clear(); g.Key(KeyCode.F10);
            check(Teleporter.Trips.Count == 4 && Teleporter.Left == 0, "the same world: the Return spot stays (" + Teleporter.Trips.Count + " trips, dropped " + Teleporter.Left + ")");
            World(22, "two", made); g.Key(KeyCode.F10);
            check(Teleporter.Left == 1, "another world: the Return spot of the last one is dropped before F10 goes anywhere (" + Teleporter.Left + ")");
            World(21, "renamed", made); g.Open();
            check(Teleporter.Left == 2, "and before the box offers it"); g.Key(KeyCode.F7);

            g = new Rig(places); Teleporter.Left = 0;           // the box never opened in the first world, only a copied line
            GUIUtility.systemCopyBuffer = "/tp 1651 10 996"; g.Key(KeyCode.F7); GUIUtility.systemCopyBuffer = "";
            World(22, "two", made); g.Key(KeyCode.F10);
            check(Teleporter.Left == 1, "another world after a copied line alone: the Return spot is dropped too (" + Teleporter.Left + ")");

            g = new Rig(places, KeyCode.F9);
            GUIUtility.systemCopyBuffer = "/tp 1651 10 996"; g.Key(KeyCode.F7); GUIUtility.systemCopyBuffer = "";
            check(g.Paint().Any(d => d.Text != null && d.Text.EndsWith("F9 takes you back.")), "a teleport names the Return key you set");
            g.Key(KeyCode.F9); check(g.Paint().Any(d => d.Text != null && d.Text.EndsWith("F9 again swaps back.")), "and so does going back");
        }

        static void Files(Action<bool, string> check, List<Place> places, DateTime made)
        {
            string dir = Path.Combine(BepInEx.Paths.ConfigPath, "GamesOMGTeleport");
            var ids = places.Take(5).Select(p => p.Id).ToArray();
            World(7, "Dead by dawn", made);
            var g = new Rig(places); g.Open();
            check(g.T.FilePath == Path.Combine(dir, "found-world7-20261210-222301.txt"), "the list is the mod's own file in BepInEx\\config, named by the world's slot and its making: " + Path.GetFileName(g.T.FilePath));
            check(!File.Exists(g.T.FilePath), "opening the box writes nothing");
            g.T.Toggle(ids[0]); g.T.Toggle(ids[1]);
            check(File.Exists(g.T.FilePath) && File.ReadAllLines(g.T.FilePath).Skip(1).Select(l => l.Split('\t')[0]).OrderBy(s => s).SequenceEqual(ids.Take(2).OrderBy(s => s)), "a tick is in the file at once, by place id");
            check(g.Owner.Log.Lines.Any(l => l.StartsWith("found list: world \"Dead by dawn\", slot 7; 0 ticked, ")), "the log says which world's list it is");

            g = new Rig(places); g.Open();
            check(g.T.Count == 2 && g.T.Has(ids[0]) && g.T.Has(ids[1]) && g.Drawer?.Count == "2", "after a restart the ticks are still there");
            World(7, "Renamed", made); g.Again();
            check(g.T.Count == 2, "a renamed world keeps its list");
            World(8, "Dead by dawn", made.AddDays(1)); g.Again();
            check(g.T.Count == 0 && g.Drawer == null, "another world has its own list");
            g.T.Toggle(ids[2]);
            World(7, "new one", made.AddDays(2)); g.Again();
            check(g.T.Count == 0, "a new world in a deleted world's slot starts with nothing ticked");
            World(7, "Renamed", made); g.Again();
            check(g.T.Count == 2 && !g.T.Has(ids[2]), "back in the first world: its own two");
            UnityEngine.Object.Scene.Clear(); g.Again();
            check(Path.GetFileName(g.T.FilePath) == "found.txt" && g.T.Count == 0, "a game that doesn't say which world: one list, found.txt");
            check(Ticks.WorldKey(4, 0) == "world4" && Ticks.WorldKey(-1, 0) == null && Ticks.WorldKey(4, new DateTime(1, 1, 1, 5, 0, 0).Ticks) == "world4", "a world with no creation date goes by its slot");

            // the file, hurt
            var names = places.ToDictionary(p => p.Id, p => p.Title);
            string f = Path.Combine(dir, "found-t.txt");
            Ticks Fresh() { var t = new Ticks(dir, names); t.Use("t"); return t; }
            var k = Fresh(); foreach (var i in ids) k.Toggle(i);
            File.AppendAllText(f, "zz9zz9\tA place this version doesn't have\r\n");
            k = Fresh();
            check(k.Count == 5, "an id this version doesn't know is not counted");
            k.Toggle(ids[0]); k.Toggle(ids[0]);
            check(File.ReadAllText(f).Contains("zz9zz9"), "an id this version doesn't know stays in the file");
            foreach (var (what, bytes) in new (string, byte[])[] { ("empty", new byte[0]), ("all zeros (a power cut)", new byte[300]), ("rubbish", Enumerable.Range(0, 4000).Select(i => (byte)(i * 37 + i / 7)).ToArray()) })
            {
                k.Toggle(places[9].Id);                      // the sixth: the copy beside the file holds the five before it
                File.WriteAllBytes(f, bytes);
                k = Fresh();
                check(k.Count == 5 && ids.All(k.Has) && k.Problem == null, "damaged file, " + what + ": the copy from before the last tick is read (" + k.Count + " of 5)");
                k.Toggle(ids[0]);
                check(File.ReadAllLines(f + ".bak").FirstOrDefault()?.StartsWith(Ticks.Head) == true, "damaged file, " + what + ": the good copy beside it is kept");
                k.Toggle(ids[0]);
                check(Fresh().Count == 5 && File.ReadAllLines(f)[0].StartsWith(Ticks.Head), "damaged file, " + what + ": the next tick writes a good one again");
            }
            File.WriteAllBytes(f, new byte[300]); File.WriteAllBytes(f + ".bak", new byte[10]);
            k = Fresh();
            check(k.Count == 0 && k.Problem == null, "both copies damaged: an empty list, no error");
            File.Delete(f); File.Delete(f + ".bak");
            check(Fresh().Count == 0, "no file: an empty list");
            k = Fresh(); foreach (var i in ids) k.Toggle(i);
            foreach (var i in ids) k.Toggle(i);
            check(Fresh().Count == 0, "everything unticked stays unticked");
            foreach (var i in ids) k.Toggle(i);
            using (new FileStream(f, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
            {
                k = Fresh();
                check(k.Problem != null && k.Problem.StartsWith("Couldn't read"), "a file another program holds: the box says ticks aren't kept");
                check(k.Toggle(ids[0]) && k.Has(ids[0]), "a file another program holds: ticking still works");
            }
            k.Toggle(ids[1]);                                // free again, but not read yet
            check(File.ReadAllLines(f).Length == 6, "a file that couldn't be read is not written over");
            check(k.Use("t") && k.Problem == null && k.Count == 5, "opened again once it is free: the list is back");
        }

        // a drawing of the box, to look at: dotnet run --project tests -- --picture <file.html>
        static void Picture(List<Place> places, string file, DateTime made)
        {
            World(9, "picture", made.AddDays(5));
            var g = new Rig(places);
            Teleporter.Player.transform.position = new Vector3(630, 60, 560);
            var shots = new List<(string, List<Drawn>)>();
            g.Open(); shots.Add(("Opened", g.Paint()));
            g.ClickOn("Rare chests");
            var rare = places.Where(p => p.Layer == "rare").ToList();
            g.TickOn(rare[1].Title); g.TickOn(rare[4].Title);
            shots.Add(("Rare chests open, two ticked", g.Paint()));
            foreach (var p in places.Where(p => p.Layer == "camp").Take(3)) g.T.Toggle(p.Id);
            g.Again(); g.ClickOn("Rare chests");
            for (int k = 0; k < 40; k++) g.Wheel(1);
            g.ClickOn("Found"); for (int k = 0; k < 40; k++) g.Wheel(1);
            Time.unscaledTime += 10; shots.Add(("The Found drawer, open", g.Paint()));
            g.Text("rare chest"); shots.Add(("A search", g.Paint()));
            g.Key(KeyCode.Delete); Teleporter.Refuse = "No walkable ground within 4 m of /tp 706 97 89. Nothing moved."; g.Text("/tp 706 97 89"); g.Key(KeyCode.Return);
            shots.Add(("A refused line", g.Paint())); Teleporter.Refuse = null;
            File.WriteAllText(file, Html.Page(shots, Screen.width, Screen.height));
            Console.WriteLine("picture: " + file);
        }

        // where to click on a 2560 x 1440 screen, for an in-game run driven from a shell: dotnet run --project tests -- --points
        static void Points(List<Place> places, DateTime made)
        {
            Screen.width = 2560; Screen.height = 1440;
            World(10, "points", made.AddDays(6));
            var g = new Rig(places);
            void At(string what, Rect r) => Console.WriteLine("point " + what + ": " + (int)(r.x + Math.Min(r.width, 40) / 2) + " " + (int)(r.y + r.height / 2));
            g.Open();
            At("heading Rare chests", g.Find("Rare chests").R);
            At("Back (F10)", g.Find("Back (F10)").R);
            At("Copy where I stand", g.Find("Copy where I stand").R);
            g.ClickOn("Rare chests");
            var rare = places.Where(p => p.Layer == "rare").ToList();
            for (int i = 0; i < 2; i++)
            {
                At("tick box of \"" + rare[i].Title + "\"", Rig.Boxes(g.Paint())[0].R);
                g.TickOn(rare[i].Title);
            }
            At("Found, on the last line", g.Find("Found").R);
            g.ClickOn("Found");
            At("Found, opened", g.Find("Found").R);
            foreach (var b in Rig.Boxes(g.Paint()).Where(b => b.R.y > g.Find("Found").R.y)) At("tick box in the drawer", b.R);
            Screen.width = 1920; Screen.height = 1080;
        }
    }
}
