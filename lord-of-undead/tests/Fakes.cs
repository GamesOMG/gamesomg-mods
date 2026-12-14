// Fakes: just enough of Unity, the Input System, BepInEx and the game for Panel.cs, Behaviour.cs and World.cs to run here as
// they are, with every drawing written down. The real ones are checked by the compiler (the game's own interop) and by
// tools/ref-check; how they behave is checked in the game.
using System;
using System.Collections.Generic;

namespace UnityEngine
{
    public struct Vector2 { public float x, y; public Vector2(float x, float y) { this.x = x; this.y = y; } }
    public struct Vector3 { public float x, y, z; public Vector3(float x, float y, float z) { this.x = x; this.y = y; this.z = z; } }
    public struct Color
    {
        public float r, g, b, a;
        public Color(float r, float g, float b, float a = 1f) { this.r = r; this.g = g; this.b = b; this.a = a; }
        public static Color white => new Color(1, 1, 1);
    }
    public struct Rect
    {
        public float x, y, width, height;
        public Rect(float x, float y, float w, float h) { this.x = x; this.y = y; width = w; height = h; }
        public bool Contains(Vector2 p) => p.x >= x && p.x < x + width && p.y >= y && p.y < y + height;
    }
    public enum FontStyle { Normal, Bold }
    public enum TextAnchor { UpperLeft, UpperCenter, UpperRight, MiddleLeft, MiddleCenter, MiddleRight, LowerLeft }
    public enum ScaleMode { StretchToFill }
    public enum HideFlags { None, HideAndDontSave }
    public enum CursorLockMode { None, Locked }
    public enum EventType { Repaint, Layout, KeyDown, KeyUp, MouseDown, MouseUp, ScrollWheel, Used }
    public enum KeyCode
    {
        None, Backspace, Tab, Return, KeypadEnter, Escape, Space, Delete, UpArrow, DownArrow, PageUp, PageDown, A, C, V, F7, F9, F10,
    }
    public static class Mathf
    {
        public static float Clamp(float v, float a, float b) => Math.Max(a, Math.Min(b, v));
        public static float Min(float a, float b) => Math.Min(a, b);
    }
    public static class Time { public static float unscaledTime = 100f; public static int frameCount = 1; }
    public static class Screen { public static int width = 1920, height = 1080; }
    public static class Cursor { public static CursorLockMode lockState = CursorLockMode.Locked; public static bool visible; }
    public static class GUIUtility { public static string systemCopyBuffer = ""; }
    public class Object
    {
        public HideFlags hideFlags;
        public static readonly List<object> Scene = new List<object>();
        public static T[] FindObjectsOfType<T>(bool includeInactive = false) => Scene.FindAll(o => o is T).ConvertAll(o => (T)o).ToArray();
    }
    public class Texture2D : Object
    {
        public readonly int W, H; public readonly Color[] Px;
        public Texture2D(int w, int h) { W = w; H = h; Px = new Color[w * h]; }
        public void SetPixel(int x, int y, Color c) => Px[(H - 1 - y) * W + x] = c;       // kept top row first
        public void Apply() { }
    }
    public class GUIStyleState { public Color textColor; }
    public class RectOffset { public int left; public RectOffset(int l, int r, int t, int b) { left = l; } }
    public class GUIStyle
    {
        public GUIStyle() { }
        public GUIStyle(GUIStyle o) { }
        public int fontSize; public FontStyle fontStyle; public bool wordWrap, richText; public TextAnchor alignment;
        public GUIStyleState normal = new GUIStyleState(); public RectOffset padding = new RectOffset(0, 0, 0, 0);
        public Vector2 CalcSize(GUIContent c) => new Vector2(Arial.Width(c.text, fontSize, fontStyle == FontStyle.Bold), fontSize * 1.15f);
    }
    // how wide the letters of the box's font are, 2048 to the em, from the space to ~
    public static class Arial
    {
        static readonly int[] Plain = {
            569,569,727,1139,1139,1821,1366,391,682,682,797,1196,569,682,569,569,1139,1139,1139,1139,1139,1139,1139,1139,1139,1139,569,569,1196,1196,1196,1139,
            2079,1366,1366,1479,1479,1366,1251,1593,1479,569,1024,1366,1139,1706,1479,1593,1366,1593,1479,1366,1251,1479,1366,1933,1366,1366,1251,569,569,569,961,1139,
            682,1139,1139,1024,1139,1139,569,1139,1139,455,455,1024,455,1706,1139,1139,1139,1139,682,1024,569,1139,1024,1479,1024,1024,1024,684,532,684,1196 };
        static readonly int[] Bold = {
            569,682,971,1139,1139,1821,1479,487,682,682,797,1196,569,682,569,569,1139,1139,1139,1139,1139,1139,1139,1139,1139,1139,682,682,1196,1196,1196,1251,
            1997,1479,1479,1479,1479,1366,1251,1593,1479,569,1139,1479,1251,1706,1479,1593,1366,1593,1479,1366,1251,1479,1366,1933,1366,1366,1251,682,569,682,1196,1139,
            682,1139,1251,1139,1251,1139,682,1251,1251,569,569,1139,569,1821,1251,1251,1251,1251,797,1139,682,1251,1139,1593,1139,1139,1024,797,573,797,1196 };
        // each letter rounded up to a whole pixel, as a hinted font may draw it: never narrower than the game's
        public static float Width(string s, int size, bool bold)
        {
            double w = 0;
            foreach (char c in s ?? "") w += Math.Ceiling((c >= 32 && c < 127 ? (bold ? Bold : Plain)[c - 32] : c == '·' ? 682 : 2048) * size / 2048.0);
            return (float)w;
        }
    }
    public class GUISkin { public GUIStyle label = new GUIStyle(), box = new GUIStyle(); }
    public class GUIContent { public string text; public GUIContent(string t) { text = t; } }
    public sealed class Drawn { public string Kind, Text; public Rect R; public GUIStyle Style; public Texture2D Tex; }
    public static class GUI
    {
        public static GUISkin skin = new GUISkin();
        public static readonly List<Drawn> Log = new List<Drawn>();
        public static void Label(Rect r, string t, GUIStyle s) => Log.Add(new Drawn { Kind = "label", R = r, Text = t, Style = s });
        public static void Box(Rect r, GUIContent c, GUIStyle s) => Log.Add(new Drawn { Kind = "box", R = r, Text = c.text, Style = s });
        public static void DrawTexture(Rect r, Texture2D t, ScaleMode m, bool alpha, float aspect) => Log.Add(new Drawn { Kind = "tex", R = r, Tex = t });
    }
    public class Event
    {
        public static Event current;
        public EventType type; public KeyCode keyCode; public char character; public bool control, alt, command, shift;
        public int button; public Vector2 mousePosition, delta;
        public void Use() { type = EventType.Used; }
    }
    public class Transform { public Vector3 position; }
    public class MonoBehaviour : Object { public MonoBehaviour() { } public MonoBehaviour(IntPtr p) { } public Transform transform = new Transform(); }
}

namespace UnityEngine.InputSystem
{
    public enum Key { F7, F10 }
    public class KeyControl { public bool wasPressedThisFrame; }
    public class InputDevice { public bool On = true; }
    public class Keyboard : InputDevice
    {
        public static Keyboard current = new Keyboard();
        public readonly Dictionary<Key, KeyControl> Keys = new Dictionary<Key, KeyControl> { [Key.F7] = new KeyControl(), [Key.F10] = new KeyControl() };
        public KeyControl this[Key k] => Keys[k];
    }
    public class Mouse : InputDevice { public static Mouse current = new Mouse(); }
    public static class InputSystem
    {
        public static void EnableDevice(InputDevice d) => d.On = true;
        public static void DisableDevice(InputDevice d) => d.On = false;
    }
}

// the game's states (read offline, build 27226147), and the bag with a chest's pane beside it
public enum GameState
{
    None = 0, InGame = 1, Inventory = 2, CraftingMenu = 3, BuildingMenu = 4, SkillTree = 5, Pause = 6, HotbarSkills = 8, CharacterStats = 9, Settings = 10,
    PlayerBaseInfo = 11, DeathScreen = 12, Map = 13, RadialMenu = 14, CompleteDemo = 15, Codex = 16, CompleteEarlyAccess = 17,
}
public enum CharacterWindowPage { Inventory = 0, HotbarSkills = 1, Stats = 2, SkillTree = 3 }
public class BaseWindow { public T TryCast<T>() where T : class => this as T; }
public class CharacterWindow : BaseWindow
{
    public GameManager Game; public readonly _Project.Scripts.UI.InventoryWindow Bag = new _Project.Scripts.UI.InventoryWindow();
    public BaseWindow TrGetOpenedPage(CharacterWindowPage page) => page == CharacterWindowPage.Inventory && Game.GameState == GameState.Inventory ? Bag : null;
}
public class GameManager { public GameState GameState = GameState.InGame; public CharacterWindow CharacterWindow; public GameManager() { CharacterWindow = new CharacterWindow { Game = this }; } }
namespace _Project.Scripts.UI { public class InventoryWindow : BaseWindow { public bool Chest; public bool IsAnyChestOpen() => Chest; } }

namespace _Project.Scripts.Player
{
    public class Walking { public bool EnabledMove = true; }
    public class Player : UnityEngine.MonoBehaviour { public bool Dead; public GameManager GameManager = new GameManager(); public Walking Movement = new Walking(); }
}

namespace Megame
{
    // the two members World.cs reads; the game's DateTime has the same ToUniversalTime and Ticks
    public class GameSaveMetaModel { public string Name; public DateTime CreatedDate; }
    public class GameSaveHandler : UnityEngine.MonoBehaviour { public int SelectedSlot; public GameSaveMetaModel _gameSaveMetaModel; }
}

namespace BepInEx { public static class Paths { public static string ConfigPath; } }

namespace GamesOMG.LordOfUndeadTeleport
{
    using UnityEngine;
    using GamePlayer = _Project.Scripts.Player.Player;

    internal sealed class Log
    {
        public readonly List<string> Lines = new List<string>();
        public void LogInfo(string s) => Lines.Add(s);
        public void LogWarning(string s) => Lines.Add("WARN " + s);
    }
    internal sealed class Setting<T> { public T Value; public Setting(T v) { Value = v; } }
    internal sealed class Plugin
    {
        public Log Log = new Log();
        public List<Place> PlaceList;
        public Setting<bool> BringSquad = new Setting<bool>(true), BlockGameInput = new Setting<bool>(true);
        public Setting<float> SquadRadius = new Setting<float>(40f);
        public Setting<string> TeleportKey = new Setting<string>("F7"), BackKey = new Setting<string>("F10");
        public KeyCode TeleportKeyCode = KeyCode.F7, BackKeyCode = KeyCode.F10;
        public UnityEngine.InputSystem.Key TeleportInputKey = UnityEngine.InputSystem.Key.F7, BackInputKey = UnityEngine.InputSystem.Key.F10;
    }
    // where the real Teleporter would move the character: written down
    internal sealed class Teleporter
    {
        public static GamePlayer Player;
        public static readonly List<string> Trips = new List<string>();
        public static string Refuse;
        public bool BringSquad; public float SquadRadius; public string BackKey;
        public static int Left;                             // how often a Return spot was dropped because another world came in
        public void OtherWorld() { Left++; }
        public Teleporter(Log log) { }
        public static GamePlayer FindPlayer() => Player;
        public static bool Dead(GamePlayer p) => p != null && p.Dead;
        public static string Blocked(GamePlayer p) => Refusal.Why(p);
        public static bool CanGoBack = true;
        public bool HasBack => CanGoBack;
        public bool Resolve(GamePlayer p, TpTarget t, out Vector3 land, out string why, bool floorOk = false)
        { land = new Vector3(t.X, t.Y ?? 0f, t.Z); why = Refuse; return Refuse == null; }
        public string Go(GamePlayer p, Vector3 land, string label) { Trips.Add(label); p.transform.position = land; return label + ". " + BackKey + " takes you back."; }
        public string Back(GamePlayer p) { if (Blocked(p) != null) return Blocked(p); Trips.Add("back"); return "Back where you were. " + BackKey + " again swaps back."; }
        public string Watch(GamePlayer p) => null;
    }
    internal static class EscGuard
    {
        internal static bool BoxOpen; internal static float Held;
        internal static void Hold(float s) { Held = s; }
        internal static void Tick() { }
    }
}
