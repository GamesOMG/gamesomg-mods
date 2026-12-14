// Behaviour: the one MonoBehaviour (injected into IL2CPP by BepInEx's AddComponent). Keys, the panel, the toast line, the
// landing watch. Keys are read two ways and de-duplicated per press: IMGUI key events (always delivered while the game has
// focus) and the Input System's Keyboard (the game's own input, which the panel switches off while it is open).
using System;
using UnityEngine;
using UnityEngine.InputSystem;
using GamePlayer = _Project.Scripts.Player.Player;

namespace GamesOMG.LordOfUndeadTeleport
{
    public sealed class Behaviour : MonoBehaviour
    {
        public Behaviour(IntPtr ptr) : base(ptr) { }

        internal static Plugin Owner;
        Teleporter tp;
        Panel panel;
        Ticks ticks;
        string world;                     // the loaded one, as far as the game says (World.cs)
        string toast;
        bool toastBad;
        float toastUntil;
        bool f7Held, f10Held;
        int lastF7Frame = -1, lastF10Frame = -1;
        bool devicesOff, wasDead;
        // the box closed on a key press: the game's keyboard comes back when that key is released (or after 1.5 s).
        // Re-enabled while the key is still down, the Input System reads it as a fresh press: Esc opened the game's pause
        // menu behind the closing box (sitting 2026-11-28, build 26969408).
        KeyCode reenableOnUp = KeyCode.None;
        float reenableBy;
        CursorLockMode oldLock;
        bool oldVisible;
#if SURVEY
        Survey survey;
#endif

        void Start()
        {
            var o = Owner;
            tp = new Teleporter(o.Log) { BringSquad = o.BringSquad.Value, SquadRadius = o.SquadRadius.Value, BackKey = o.BackKeyCode.ToString() };
            var names = new System.Collections.Generic.Dictionary<string, string>();
            foreach (var pl in o.PlaceList) names[pl.Id] = pl.Title;
            ticks = new Ticks(System.IO.Path.Combine(BepInEx.Paths.ConfigPath, "GamesOMGTeleport"), names);
            panel = new Panel(o.PlaceList, ticks)
            {
                OnGo = (t, label) => Teleport(t, label, fromPanel: true),
                PlayerPos = () => { var p = Teleporter.FindPlayer(); return p != null ? p.transform.position : (Vector3?)null; },
                OnBack = GoBack,
                OnCopyHere = CopyHere,
                Keys = o.TeleportKeyCode + " open · " + o.BackKeyCode + " back",
                BackKey = o.BackKeyCode.ToString(),
            };
#if SURVEY
            // the survey's own list (data/survey-list.tsv: every pin with its planned spot and plan, re-run pins first),
            // never the release places list
            using (var s = System.Reflection.Assembly.GetExecutingAssembly().GetManifestResourceStream("survey-list.tsv"))
            using (var r = new System.IO.StreamReader(s))
                survey = new Survey(o.Log, tp, SurveyList.Parse(r));
#endif
            o.Log.LogInfo("ready: " + o.TeleportKey.Value + " teleport / panel, " + o.BackKey.Value + " back; " + o.PlaceList.Count + " places");
        }

        void Say(string msg, bool bad = false)
        {
            if (msg == null) return;
            if (panel.Open) panel.Say(msg, bad);
            toast = msg; toastBad = bad; toastUntil = Time.unscaledTime + 5f;
        }

        // F7: a /tp line on the clipboard goes straight there; anything else opens the box
        void PressTeleport()
        {
            if (panel.Open) { ClosePanel(); return; }
            string clip = null;
            try { clip = GUIUtility.systemCopyBuffer; } catch (Exception) { }
            if (TpLine.TryParse(clip, out var t))
            {
                // already standing there (you pressed F7 again after arriving): open the box instead of going nowhere
                var p = Teleporter.FindPlayer();
                if (p != null)
                {
                    var d = p.transform.position;
                    if ((d.x - t.X) * (d.x - t.X) + (d.z - t.Z) * (d.z - t.Z) > 6f * 6f) { Teleport(t, null, fromPanel: false); return; }
                }
                else { Teleport(t, null, fromPanel: false); return; }
            }
            OpenPanel();
        }

        void Teleport(TpTarget t, string label, bool fromPanel)
        {
            var p = Teleporter.FindPlayer();
            string blocked = Teleporter.Blocked(p);
            if (blocked != null) { Say(blocked, true); return; }
            UseWorld();                       // the Return spot set here is this world's
            if (!tp.Resolve(p, t, out var land, out var why, floorOk: Places.At(Owner.PlaceList, t) != null))
            {
                if (!panel.Open) OpenPanel(t.ToString());   // the line stays in the box, the reason under it
                Say(why, true);
                return;
            }
            if (label == null) label = Named(t);
            string msg = tp.Go(p, land, label ?? t.ToString());
            if (panel.Open) ClosePanel();
            Say(msg);
        }

        void GoBack()
        {
            UseWorld();
            var p = Teleporter.FindPlayer();
            bool no = !tp.HasBack || Teleporter.Blocked(p) != null;
            Say(tp.Back(p), no);
        }

        // a line copied from the map names its pin: the place whose landing it is
        static string Named(TpTarget t) => Places.At(Owner.PlaceList, t)?.Title;

        void CopyHere()
        {
            var p = Teleporter.FindPlayer();
            if (p == null) { Say("Load a world first.", true); return; }
            var v = p.transform.position;
            string line = new TpTarget(v.x, v.y, v.z).ToString();
            try { GUIUtility.systemCopyBuffer = line; Say("Copied " + line + ". Paste it to a friend or into F7 later."); }
            catch (Exception) { Say("Couldn't reach the clipboard. You're at " + line + ".", true); }
        }

        // each world has its own found list: which one is loaded is asked every time the box opens
        void UseWorld()
        {
            string key = World.Loaded(out string name, out string how);
            if (key != null) { if (world != null && key != world) tp.OtherWorld(); world = key; }
            if (!ticks.Use(key, name)) return;
            panel.Reset();
            Owner.Log.LogInfo("found list: " + how + "; " + ticks.Count + " ticked, " + ticks.FilePath);
            if (ticks.Problem != null) Owner.Log.LogWarning(ticks.Problem);
        }

        void OpenPanel(string text = null)
        {
            UseWorld();
            panel.Show(text);
            if (ticks.Problem != null) panel.Say(ticks.Problem, true);
            EscGuard.BoxOpen = true;
            reenableOnUp = KeyCode.None;
            if (Owner.BlockGameInput.Value) SetDevices(false);
            oldLock = Cursor.lockState; oldVisible = Cursor.visible;
            Cursor.lockState = CursorLockMode.None; Cursor.visible = true;
        }

        // key: the key whose press closed the box, read BEFORE the event is Used (a Used event reads as EventType.Used, which
        // is why the first version of this never deferred anything: the 16:0x re-test logged the pause opening unguarded)
        void ClosePanel(KeyCode key = KeyCode.None)
        {
            panel.Hide();
            EscGuard.BoxOpen = false;
            if (key == KeyCode.None)
            {
                Event e = null;
                try { e = Event.current; } catch (Exception) { }   // set only inside OnGUI
                if (e != null && e.type == EventType.KeyDown) key = e.keyCode;
            }
            if (key == KeyCode.Escape) EscGuard.Hold(0.5f);
            if (devicesOff && key != KeyCode.None) { reenableOnUp = key; reenableBy = Time.unscaledTime + 1.5f; }
            else SetDevices(true);
            Cursor.lockState = oldLock; Cursor.visible = oldVisible;
        }

        void SetDevices(bool on)
        {
            if (on == !devicesOff) return;
            try
            {
                var k = Keyboard.current; var m = Mouse.current;
                if (on) { if (k != null) InputSystem.EnableDevice(k); if (m != null) InputSystem.EnableDevice(m); }
                else { if (k != null) InputSystem.DisableDevice(k); if (m != null) InputSystem.DisableDevice(m); }
                devicesOff = !on;
            }
            catch (Exception e) { Owner.Log.LogWarning("input devices: " + e.Message); devicesOff = false; }
        }

        void Update()
        {
            if (reenableOnUp != KeyCode.None && !panel.Open && Time.unscaledTime > reenableBy) { reenableOnUp = KeyCode.None; SetDevices(true); }
            EscGuard.Tick();
            // the Input System route (off while the panel is open: then OnGUI's events carry the keys)
            try
            {
                var kb = Keyboard.current;
                if (kb != null && !devicesOff)
                {
                    var k7 = kb[Owner.TeleportInputKey];
                    if (k7 != null && k7.wasPressedThisFrame && Time.frameCount != lastF7Frame) { lastF7Frame = Time.frameCount; f7Held = true; PressTeleport(); }
                    var k10 = kb[Owner.BackInputKey];
                    if (k10 != null && k10.wasPressedThisFrame && Time.frameCount != lastF10Frame) { lastF10Frame = Time.frameCount; f10Held = true; GoBack(); }
                }
            }
            catch (Exception) { /* no Input System keyboard: OnGUI's events still work */ }

            var p = Teleporter.FindPlayer();
            var w = tp.Watch(p);
            if (w != null) Say(w, true);
            // left the world (main menu, loading) with the box open: give the game its input back
            if (panel.Open && p == null) ClosePanel();
            // you died with the box open (most places have enemies): out of the way, or the game's "Hold Space to resurrect" gets no key
            bool isDead = Teleporter.Dead(p);
            if (isDead && !wasDead && panel.Open) ClosePanel();
            wasDead = isDead;
#if SURVEY
            survey.Update(p, Say);
            // dead: nothing of ours over the game's death screen (the 11-28 Esc re-test had the box open over it)
            if (survey.PausedDead && panel.Open) ClosePanel();
#endif
        }

        void OnGUI()
        {
            var e = Event.current;
            if (e == null) return;
            if (e.type == EventType.KeyUp)
            {
                if (reenableOnUp != KeyCode.None && e.keyCode == reenableOnUp && !panel.Open)
                {
                    if (reenableOnUp == KeyCode.Escape) EscGuard.Hold(0.25f);   // the keyboard coming back must not read as a fresh Esc
                    reenableOnUp = KeyCode.None; SetDevices(true);
                }
                if (e.keyCode == Owner.TeleportKeyCode) f7Held = false;
                if (e.keyCode == Owner.BackKeyCode) f10Held = false;
            }
            if (e.type == EventType.KeyDown && e.keyCode != KeyCode.None)
            {
                if (e.keyCode == Owner.TeleportKeyCode)
                {
                    if (!f7Held && Time.frameCount != lastF7Frame) { lastF7Frame = Time.frameCount; f7Held = true; PressTeleport(); }
                    e.Use();
                    return;
                }
                if (e.keyCode == Owner.BackKeyCode)
                {
                    if (!f10Held && Time.frameCount != lastF10Frame) { lastF10Frame = Time.frameCount; f10Held = true; GoBack(); }
                    e.Use();
                    return;
                }
#if SURVEY
                if (e.keyCode == KeyCode.F9 && !panel.Open) { survey.Toggle(Teleporter.FindPlayer(), Say); e.Use(); return; }
#endif
            }
            if (panel.Open)
            {
                bool wasOpen = panel.Open;
                KeyCode pressed = e.type == EventType.KeyDown ? e.keyCode : KeyCode.None;
                if (panel.Key(e, KeyCode.None)) e.Use();
                if (wasOpen && !panel.Open) { ClosePanel(pressed); return; }
                panel.Draw();
            }
            else if (toast != null && Time.unscaledTime < toastUntil)
            {
                DrawToast();
            }
        }

        GUIStyle toastStyle, toastShadow;
        void DrawToast()
        {
            float s = Mathf.Clamp(Screen.height / 1080f, 0.8f, 2.2f);
            if (toastStyle == null || toastStyle.fontSize != (int)(19 * s))
            {
                toastStyle = new GUIStyle(GUI.skin.label) { fontSize = (int)(19 * s), alignment = TextAnchor.UpperCenter, wordWrap = true };
                toastShadow = new GUIStyle(toastStyle);
                toastShadow.normal.textColor = new Color(0, 0, 0, 0.85f);
            }
            toastStyle.normal.textColor = toastBad ? new Color(1f, 0.70f, 0.62f) : new Color(0.92f, 0.96f, 0.92f);
            float w = Mathf.Min(900 * s, Screen.width * 0.9f);
            var r = new Rect((Screen.width - w) / 2, 70 * s, w, 80 * s);
            string text = "GamesOMG Teleport: " + toast;
            GUI.Label(new Rect(r.x + 2, r.y + 2, r.width, r.height), text, toastShadow);
            GUI.Label(r, text, toastStyle);
        }

        void OnDestroy() { SetDevices(true); }
        void OnApplicationFocus(bool focus) { if (!focus && panel != null && panel.Open) ClosePanel(); }
    }
}
