// ChatGPT C56: one local hotkey and the native teleport path; no patches, RPCs or game DLL redistribution.
// 0.2.0 (2026-11-19): a places panel on its own key; F7 with nothing to go to opens it.
// 0.2.6: places kept per save; Back on F10; the version is the csproj's <Version>, one source (PluginVersion.Value).
// 0.3.0 (2026-11-19, the look, controls and settings pass): the panel rebuilt (Panel.cs), a
// settings screen over this same .cfg (Prefs), a controller button for Places (View/Share: the one button the game leaves
// free in play, read from its own PlayerActions), "Back" renamed "Return to previous spot" and naming where it goes, a
// replayable first-run tip using the real binding, refusals that reopen the panel on the same place, optional sounds
// (always with text), Copy diagnostics, and every line from Strings.cs.
// 0.3.2 (player feedback 2026-11-21 08:19, "we can do it now" 08:33): compact rows and one-click teleport are the defaults again, and
// a .cfg that still holds 0.3.0/0.3.1's untouched defaults moves onto them once (State.ConfigVersion); a refused landing logs
// what the ground ray met.
// 0.3.4 (Magnetaris, DLC 2026-12-08): pockets, the sectors that hide terrain and other sectors while you stand in them
// (Pockets.cs). One loads only when the landing stands in its box in 3D; the player is held (the game's own text-box hold,
// InputHold) from the first such load until the move; the landing check sees the world as the landing will have it, and a
// landing that stands in other pockets than the first answer is checked once more with those. After the move the pockets
// are put where the player stands (DestinationSectors.Reconcile). One DLL for 26411416 and the Magnetaris build.
// 0.3.6: the mod notices when you die (DeathWatch) and keeps the spot for this save. Back on your feet, a line says which key
// takes you there, and the same thing is the top button in Places. Return's key goes there first while a death is waiting;
// the Return button keeps its own spot all along. The landing is looked for round the spot (DeathSearch), in the same frame
// and by the same checks as any other.
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using BepInEx;
using BepInEx.Configuration;
using SpaceCraft;
using UnityEngine;
using UnityEngine.InputSystem;

namespace GamesOMG.PlanetCrafterTeleport
{
    [BepInPlugin("gamesomg.planetcrafter.teleport", "GamesOMG Teleport", PluginVersion.Value)]
    public sealed class Plugin : BaseUnityPlugin, IPanelHost
    {
        private HotKey teleportKey, panelKey, backKey, padPanelKey, padBackKey;
        private Panel panel;
        private bool busy;
        private string message;
        private bool messageBad, messageTip;
        private float messageUntil;
        private string boundSave;   // 0.2.6: the save the places store was last bound to (null: none yet)
        private uint boundSeed;     // 0.3.0 (Codex C61 F5): and its world seed; a new world under the same name binds again
        private readonly Diagnostics diag = new Diagnostics();
        private Look look;
        private Prefs prefs;
        private readonly Dictionary<string, ConfigEntry<string>> keys = new Dictionary<string, ConfigEntry<string>>(StringComparer.Ordinal);
        private ConfigEntry<int> textSize, opacity;
        private ConfigEntry<string> side, rows, rowClick;
        private ConfigEntry<bool> reducedMotion, closeAfter, sounds, firstRunShown;
        private ConfigEntry<int> configVersion;
        private AudioSource audio;
        private AudioClip okClip, noClip;
        private bool reopenAfter;   // the teleport came from the panel and "Close after teleport" is off
        private InputHold tpHold;   // 0.3.4: holds the player while a pocket (Pockets.cs) loads for a teleport
        private DeathWatch deaths;  // 0.3.6
        private readonly WalkBack walk = new WalkBack();
        private string deathLine;   // what to say about a death as soon as the player can move again

        private void Awake()
        {
            prefs = new Prefs();
            // F7, not F6: Cheat Menu 2 saves your position on F6 and akarnokd's translation library reloads on it.
            keys[Panel.ActTeleport] = Key(Prefs.Controls, "TeleportKey", "<Keyboard>/f7",
                "Teleport from the clipboard: reads one /tp x y z line you copied (from the GamesOMG map's Copy teleport). Nothing valid copied: it opens a box to paste into. F7 is unbound in build 26411416's PlayerActions and unused by the Planet Crafter mods we checked.");
            // F3, not F8: the game's own F8 opens its feedback form (ShowFeedback, Steam). F3 is unbound in build 26411416.
            keys[Panel.ActPlaces] = Key(Prefs.Controls, "PanelKey", "<Keyboard>/f3",
                "Opens and closes Places: Save here, your places, the map's places for this planet, Return, and Settings.");
            // F10 (0.2.6): unbound in the game's 57 keyboard bindings, and not F3/F7 (ours), F5, F6, F11 (other mods) or F12 (Steam)
            keys[Panel.ActReturn] = Key(Prefs.Controls, "BackKey", "<Keyboard>/f10",
                "Return to previous spot: back to where you stood before your last teleport on this planet, through the same landing checks. Press it again to swap back (two spots, not a history). After a death it takes you back to where you died first.");
            // 0.3.0: the controller. View (Xbox) / Share (PlayStation) is the one button build 26411416 binds to nothing in play
            // (tests/bindings-all.json); not a chord, not a hold. Change it here or in the panel's Settings > Controls.
            keys[Panel.ActPadPlaces] = Key(Prefs.Controls, "PadPanelButton", "<Gamepad>/select",
                "Controller button that opens and closes Places. Default: View (Xbox) / Share (PlayStation), the one button the game leaves free while you play. Empty = none.");
            keys[Panel.ActPadReturn] = Key(Prefs.Controls, "PadReturnButton", "",
                "Controller button for Return to previous spot. Empty by default: every other button already does something in the game.");
            textSize = Bind(Prefs.Appearance, "TextSize", 100, "Text and panel size, in percent (70-160).", new AcceptableValueRange<int>(70, 160));
            side = Bind(Prefs.Appearance, "Side", "Right", "Which side of the screen the panel opens on.", new AcceptableValueList<string>("Right", "Left"));
            rows = Bind(Prefs.Appearance, "Rows", "Compact", "Row height: Compact (32 px at 1080p, the default) or Comfortable (44 px, two lines per place).", new AcceptableValueList<string>("Comfortable", "Compact"));
            opacity = Bind(Prefs.Appearance, "BackgroundOpacity", 96, "How solid the panel's background is, in percent (85-100). Text and focus always stay solid.", new AcceptableValueRange<int>(Theme.MinOpacity, 100));
            reducedMotion = Bind(Prefs.Appearance, "ReducedMotion", false, "No slide-in: the panel appears in place.", null);
            rowClick = Bind(Prefs.Behaviour, "RowClick", "Teleport", "Clicking a place: Teleport (at once, the default; right-click selects it) or Select (then Teleport, or click it again). Enter / A always teleports.", new AcceptableValueList<string>("Select", "Teleport"));
            closeAfter = Bind(Prefs.Behaviour, "CloseAfterTeleport", true, "Close Places after a teleport. Off: it opens again where you land.", null);
            sounds = Bind(Prefs.Behaviour, "Sounds", false, "Short sounds for done and refused, always with the text line.", null);
            firstRunShown = Bind(Prefs.State, "FirstRunShown", false, "The first-run tip has been shown. Settings > Behaviour shows it again.", null);
            // 0.3.2: BepInEx wrote 0.3.0/0.3.1's defaults into the .cfg on their first run, so a new default never reaches
            // anyone who ran them. Once per .cfg: a setting still on the OLD default moves to the new one; anything else stays.
            configVersion = Config.Bind(Prefs.State, "ConfigVersion", 0, "Which version's defaults this file has been moved onto (0.3.2 = 2). Leave it alone.");
            foreach (var line in Prefs.Migrate(configVersion.Value, id => prefs.Find(id)?.Get(), (id, v) => prefs.Find(id)?.Set(v)))
                Logger.LogInfo("Settings: " + line);
            if (configVersion.Value < Prefs.ConfigVersion) configVersion.Value = Prefs.ConfigVersion;
            look = new Look
            {
                TextSize = () => textSize.Value, Opacity = () => opacity.Value,
                Left = () => side.Value == "Left", Compact = () => rows.Value == "Compact", ReducedMotion = () => reducedMotion.Value,
                QuickTeleport = () => rowClick.Value == "Teleport", CloseAfter = () => closeAfter.Value, Sounds = () => sounds.Value,
                Set = (id, value) => { var p = prefs.Find(id); if (p != null) p.Set(value); },
            };
            teleportKey = new HotKey("Teleport", keys[Panel.ActTeleport], Logger);
            panelKey = new HotKey("Panel", keys[Panel.ActPlaces], Logger);
            backKey = new HotKey("Return", keys[Panel.ActReturn], Logger);
            padPanelKey = new HotKey("Panel (controller)", keys[Panel.ActPadPlaces], Logger);
            padBackKey = new HotKey("Return (controller)", keys[Panel.ActPadReturn], Logger);
            var library = new Library(Path.Combine(Paths.ConfigPath, "gamesomg.planetcrafter.teleport.places.json"),
                Path.Combine(Paths.ConfigPath, "gamesomg-teleport"), prefs, line => Logger.LogWarning(line));
            panel = new Panel(Logger, library, this, Path.Combine(Paths.CachePath, "gamesomg-teleport"));
            tpHold = new InputHold(Logger);
            deaths = new DeathWatch(Logger);
        }

        private ConfigEntry<string> Key(string section, string key, string def, string about)
        {
            var e = Config.Bind(section, key, def, about);
            prefs.Add(section, key, def, () => e.Value ?? "", v => e.Value = v ?? "");
            return e;
        }

        private ConfigEntry<T> Bind<T>(string section, string key, T def, string about, AcceptableValueBase range)
        {
            var e = Config.Bind(section, key, def, new ConfigDescription(about, range));
            prefs.Add(section, key, TomlTypeConverter.ConvertToString(def, typeof(T)), e.GetSerializedValue, e.SetSerializedValue);
            return e;
        }

        private void Update()
        {
            teleportKey.Tick(); panelKey.Tick(); backKey.Tick(); padPanelKey.Tick(); padBackKey.Tick();
            bool tp = teleportKey.Pressed(out var via), pk = panelKey.Pressed(out var viaPanel) | padPanelKey.Pressed(out _);
            bool bk = backKey.Pressed(out var viaBack) | padBackKey.Pressed(out _);
            deaths.Tick();
            KeepDeath();
            if (panel.Open)
            {
                if (bk) { Logger.LogInfo("Return pressed in the panel (" + viaBack + ")."); GoBack(true, true); return; }
                panel.Update(tp || pk);
                return;
            }
            // 0.1.1 (2026-11-19: F7 seemed to do nothing): a silent mod looks like a missing one. 0.3.0: the first time, the
            // first-run tip with the real keys; after that a short line on each save you load (when the places move to it).
            if (Time.frameCount % 30 == 0 && TryContext(out _, out var here, out _))
            {
                string said = BindSave(out bool changed);
                if (changed)
                {
                    Logger.LogInfo("Player is in a world: ready notice shown.");
                    if (!firstRunShown.Value) FirstRunTip(said);
                    // 0.3.6: a death still waiting from last time: Return's key goes there, so that is what there is to say
                    else if (said == null && deathLine == null && panel.Store.Death(here.id) != null) deathLine = DeathLine();
                    else Notice((said != null ? said + "\n" : "") + L.T("ready.short", KeyLabel(Panel.ActPlaces), KeyLabel(Panel.ActTeleport)), said != null ? 10f : 4f);
                }
                AfterDeath();
            }
            if (bk)
            {
                if (!Application.isFocused) return;
                Logger.LogInfo("Return pressed (" + viaBack + ").");
                GoBack(false, true);
                return;
            }
            if (pk)
            {
                if (!Application.isFocused) return;
                Logger.LogInfo("Panel key pressed (" + viaPanel + ").");
                OpenPanel(null, null, false);
                return;
            }
            if (!tp) return;
            if (!Application.isFocused) { Logger.LogInfo("Key seen (" + via + ") while the game is not focused: ignored."); return; }
            if (busy) { Notice(L.T("tp.preparing")); return; }
            // The clipboard is read only on this press. Its text is never logged or stored; only its shape.
            string clip = null;
            try { clip = GUIUtility.systemCopyBuffer; }
            catch (Exception error) { Logger.LogWarning("Clipboard unavailable: " + error.GetType().Name); }
            if (!TeleportRequest.TryParse(clip, out var request))
            {
                Logger.LogInfo("Key pressed (" + via + "): the clipboard is not one /tp command (" + Shape(clip) + ").");
                // 0.1.2 (2026-11-19: a box to paste into was expected): nothing to go to
                // opens the paste box with the reason. A copied /tp near-miss or map link goes in filled.
                bool link = SpotSet.LooksLikeLink(clip) || FoundSet.LooksLikeLink(clip);
                bool nearMiss = clip != null && clip.Length <= 60000 && clip.Trim().IndexOf('\n') < 0
                    && (link || clip.TrimStart().StartsWith("/tp", StringComparison.Ordinal));
                string why = string.IsNullOrWhiteSpace(clip) ? L.T("paste.empty") : nearMiss && !link ? TeleportRequest.Explain(clip.Trim()) : nearMiss ? null : L.T("paste.notOne");
                OpenPanel(nearMiss ? clip.Trim() : "", why, true);
                return;
            }
            if (!TryContext(out var player, out var planet, out var blocked))
            {
                Logger.LogInfo("Key pressed (" + via + "), command read, but no teleport: " + (blocked ?? "no active player or planet"));
                Refuse(blocked ?? L.T("tp.notInWorld"));
                return;
            }
            BindSave(out _);
            Logger.LogInfo("Key pressed (" + via + "): teleport started.");
            reopenAfter = false;
            StartCoroutine(Teleport(player, planet, request, Label(request), false));
        }

        // ── 0.3.6 the last death: kept the moment it happens (nothing here waits for the respawn), its canister as it turns up ──
        private void KeepDeath()
        {
            try
            {
                var died = deaths.Take(out bool wreck);
                if (died != null)
                {
                    BindSave(out _);
                    // a portal's wreck: only the portal leads in. It is still your last death, so it takes the older one's place
                    panel.Store.Died(wreck ? null : died);
                    panel.Lib.Save();
                    deathLine = wreck ? L.T("death.wreck") : DeathLine();
                }
                if (deaths.ThingsFound(out var death, out var at) && panel.Store.ThingsAt(death, at.x, at.y, at.z))
                {
                    panel.Lib.Save();
                    Logger.LogInfo("Death: the canister with the things is kept with it.");
                }
            }
            catch (Exception error) { Logger.LogWarning("Death not kept: " + error.GetType().Name); }
        }

        // "Press F10 to go back to where you died", with the key as it is set; no Return key: the button in Places. A
        // controller has no Return button of its own till you pick one, and Places has the button on top.
        private string DeathLine()
        {
            string key = keys[Panel.ActReturn].Value, list = keys[Panel.ActPlaces].Value, pad = keys[Panel.ActPadPlaces].Value, padKey = keys[Panel.ActPadReturn].Value;
            string said = !KeyCheck.Empty(key) ? L.T("death.line", KeyCheck.Label(key, false)) : !KeyCheck.Empty(list) ? L.T("death.lineList", KeyCheck.Label(list, false)) : "";
            if (Gamepad.current != null)
            {
                string more = !KeyCheck.Empty(padKey) ? L.T("death.padLine", KeyCheck.Label(padKey, panel.PlayStation)) : !KeyCheck.Empty(pad) ? L.T("death.padList", KeyCheck.Label(pad, panel.PlayStation)) : "";
                if (more.Length > 0) said += (said.Length > 0 ? " " : "") + more;
            }
            return said;
        }

        // every half second or so while the player is free to move: say it once; and someone who walked back there has been back
        private void AfterDeath()
        {
            try
            {
                if (!TryContext(out var player, out var planet, out _)) return;
                var death = panel.Store.Death(planet.id);
                if (deathLine != null && !busy)
                {
                    if (deathLine.Length > 0) Notice(deathLine, 15f);
                    deathLine = null;
                }
                var feet = Panel.Feet(player);
                if (busy || !walk.Check(death, feet.x, feet.y, feet.z)) return;
                panel.Store.Died(null);
                panel.Lib.Save();
                Logger.LogInfo("Death: the player is back there, so it is done with.");
            }
            catch (Exception error) { Logger.LogWarning("Death not followed: " + error.GetType().Name); }
        }

        private string KeyLabel(string action) => KeyCheck.Label(keys[action].Value, panel != null && panel.PlayStation);

        private void FirstRunTip(string said)
        {
            firstRunShown.Value = true;
            string pad = KeyCheck.Empty(keys[Panel.ActPadPlaces].Value) ? "" : " " + L.T("tip.pad", KeyCheck.Label(keys[Panel.ActPadPlaces].Value, panel.PlayStation));
            Notice((said != null ? said + "\n" : "") + L.T("tip.first", KeyLabel(Panel.ActPlaces), KeyLabel(Panel.ActTeleport)) + pad, 14f);
            messageTip = true;
        }

        // ── 0.2.6: the save in play. The game's own name for it; a co-op guest's places sit under the host world's seed. ──
        private string BindSave(out bool changed)
        {
            changed = false;
            string key = null;
            uint seed = 0;
            try
            {
                key = Managers.GetManager<SavedDataHandler>()?.GetCurrentSaveFileName();
                var settings = Managers.GetManager<GameSettingsHandler>()?.GetCurrentGameSettings();
                if (settings != null) seed = settings.GetWorldSeed();
            }
            catch (Exception error) { Logger.LogWarning("Save name unavailable: " + error.GetType().Name); }
            if (string.IsNullOrEmpty(key)) key = "co-op " + seed;
            if (key == boundSave && (seed == boundSeed || seed == 0)) return null;   // a seed not read this time is no new world
            changed = true;
            boundSave = key;
            boundSeed = seed;
            string said = null;
            try
            {
                string loaded = panel.TakeLoadNote();
                said = panel.Lib.Bind(key, seed, SaveExists, out var saveFailed);
                Logger.LogInfo("Places: now this save's list" + (said != null ? " (" + said + ")" : "") + ".");
                if (saveFailed != null) said = (said != null ? said + " " : "") + saveFailed;
                if (loaded != null) said = said != null ? loaded + " " + said : loaded;
            }
            catch (Exception error) { Logger.LogWarning("Places not bound to the save: " + error.GetType().Name); }
            return said;
        }

        // does a save of this name still exist? On PC the game keeps <name>.json in persistentDataPath; unsure counts as yes
        private static bool SaveExists(string name)
        {
            try { return File.Exists(Path.Combine(Application.persistentDataPath, name + ".json")); }
            catch (Exception) { return true; }
        }

        // ── IPanelHost ──
        public bool Busy => busy;
        Look IPanelHost.Look => look;
        public string Version => PluginVersion.Value;
        public string Binding(string action) => keys.TryGetValue(action, out var e) ? e.Value ?? "" : "";

        public string SetBinding(string action, string path)
        {
            if (!keys.TryGetValue(action, out var entry)) return null;
            var ours = new List<KeyValuePair<string, string>>();
            foreach (var kv in keys) ours.Add(new KeyValuePair<string, string>(kv.Key, kv.Value.Value));
            // 0.3.3: the game's own play bindings too (F8 is its Show feedback), as the changelog and README promise
            var c = KeyCheck.Refuse(action, path, ours, ((IPanelHost)this).GameBindings());
            if (c != null)
            {
                Logger.LogInfo(action + " not set to " + path + ": " + (c.Game ? "the game's " + c.With : "our " + c.With) + " has it.");
                return c.Game ? L.T("bind.takenGame", KeyCheck.Words(c.With)) : L.T("bind.taken", L.T("act." + c.With));
            }
            entry.Value = path ?? "";
            Logger.LogInfo(action + " is now " + (KeyCheck.Empty(path) ? "not set" : path) + ".");
            return null;
        }

        // the game's own bindings as the player has them now (its rebinds included), from its input asset
        List<GameBinding> IPanelHost.GameBindings()
        {
            var list = new List<GameBinding>();
            try
            {
                var assets = new List<InputActionAsset>();
                var player = Managers.GetManager<PlayersManager>()?.GetActivePlayerController();
                var dispatcher = player != null ? player.GetComponent<PlayerInputDispatcher>() : null;
                if (dispatcher != null && dispatcher.inputMap != null) assets.Add(dispatcher.inputMap);
                var gamepad = InputHold.SafeManager<WindowsGamepadHandler>();
                if (gamepad != null && gamepad.InputMap != null && !assets.Contains(gamepad.InputMap)) assets.Add(gamepad.InputMap);
                foreach (var asset in assets)
                    foreach (var map in asset.actionMaps)
                        foreach (var action in map.actions)
                            foreach (var b in action.bindings)
                                if (!b.isComposite) list.Add(new GameBinding { Map = map.name, Action = action.name, Path = b.effectivePath ?? "" });
            }
            catch (Exception error) { Logger.LogWarning("Game bindings unreadable: " + error.GetType().Name); }
            return list;
        }

        public List<string> GameSaves()
        {
            var names = new List<string>();
            try
            {
                foreach (var f in Directory.GetFiles(Application.persistentDataPath, "*.json"))
                {
                    string n = Path.GetFileNameWithoutExtension(f);
                    if (!string.Equals(n, "Backup", StringComparison.OrdinalIgnoreCase)) names.Add(n);   // the game's hidden autosave
                }
                names.Sort(StringComparer.OrdinalIgnoreCase);
            }
            catch (Exception error) { Logger.LogWarning("Save list unreadable: " + error.GetType().Name); }
            return names;
        }

        public string Diagnostics()
        {
            var facts = new List<KeyValuePair<string, string>>
            {
                new("Mod", "GamesOMG Teleport " + PluginVersion.Value),
                new("Game", Application.version + " (" + Builds.Line + ")"),
                new("Unity", Application.unityVersion),
                new("BepInEx", typeof(BaseUnityPlugin).Assembly.GetName().Version.ToString()),
                new("OS", SystemInfo.operatingSystem),
                new("Screen", Screen.width + "x" + Screen.height),
                new("Input hold available", InputHold.Available.ToString()),
                new("Destination far switches readable", FarSwitches.Available.ToString()),
                new("Rock shapes readable", RockShapes.Available.ToString()),
                new("Pocket sectors readable", PocketScan.Readable.ToString()),
                new("Pocket lists", PocketScan.RuleName),
                new("Panel font", "the game's own (as 0.2.6)"),
                new("Controller in use", panel.UsingPad ? (panel.PlayStation ? "PlayStation layout" : "yes") : "no"),
            };
            facts.Add(new KeyValuePair<string, string>("Settings version", configVersion.Value.ToString()));
            foreach (var kv in keys) facts.Add(new KeyValuePair<string, string>("Key " + kv.Key, string.IsNullOrEmpty(kv.Value.Value) ? "none" : kv.Value.Value));
            foreach (var p in prefs.All) if (p.Section == Prefs.Appearance || p.Section == Prefs.Behaviour) facts.Add(new KeyValuePair<string, string>(p.Id, p.Get()));
            int saves = 0, places = 0, found = 0, notes = 0;
            foreach (var name in panel.Store.SaveNames)
            {
                var d = panel.Store.SaveOf(name);
                if (d == null || d.Empty) continue;
                saves++;
                foreach (var w in d.Planets.Values) { places += w.Saved.Count; found += w.Visited.Count; notes += w.NoteCount; }
            }
            facts.Add(new KeyValuePair<string, string>("Data", saves + " saves, " + places + " places, " + found + " found marks, " + notes + " notes (counts only)"));
            facts.Add(new KeyValuePair<string, string>("Backups kept", panel.Lib.ListBackups().Count.ToString()));
            return diag.Text(facts);
        }

        public void ReplayFirstRun() { firstRunShown.Value = false; FirstRunTip(null); }

        public void Opened(string line) => Logger.LogInfo(line);

        // ── sounds: two short tones made in code (no files), only when the setting is on, never without the text line ──
        public void Sound(bool ok)
        {
            if (!sounds.Value) return;
            try
            {
                if (audio == null) { audio = gameObject.AddComponent<AudioSource>(); audio.playOnAwake = false; audio.spatialBlend = 0; audio.ignoreListenerPause = true; }
                if (okClip == null) { okClip = Tone("gomg-ok", 660, 990); noClip = Tone("gomg-no", 440, 300); }
                audio.PlayOneShot(ok ? okClip : noClip, .35f);
            }
            catch (Exception error) { Logger.LogWarning("Sound unavailable: " + error.GetType().Name); }
        }

        private static AudioClip Tone(string name, float from, float to)
        {
            const int rate = 44100;
            int n = rate * 12 / 100;
            var data = new float[n];
            double phase = 0;
            for (int i = 0; i < n; i++)
            {
                float t = i / (float)n;
                phase += 2 * Math.PI * Mathf.Lerp(from, to, t) / rate;
                float env = Mathf.Min(1, t * 20) * (1 - t) * (1 - t);
                data[i] = (float)Math.Sin(phase) * env * .5f;
            }
            var clip = AudioClip.Create(name, n, 1, rate, false);
            clip.SetData(data, 0);
            return clip;
        }

        // ── Return to previous spot: from the key or the panel. Resolved once the player can move, then the same checked path. ──
        public void GoBack() => GoBack(true, false);
        public void GoToDeath() => GoBack(true, true);

        // deathFirst (0.3.6): Return's key, or the button for it: to where you last died while that is waiting. The Return
        // button never is: its own spot is there all along
        private void GoBack(bool fromPanel, bool deathFirst)
        {
            if (fromPanel) panel.Hide("return chosen");
            if (busy) { Notice(L.T("tp.preparing")); return; }
            reopenAfter = fromPanel && !closeAfter.Value;
            StartCoroutine(BackWhenFree(fromPanel, deathFirst));
        }

        private IEnumerator BackWhenFree(bool fromPanel, bool deathFirst)
        {
            float deadline = Time.realtimeSinceStartup + 1f;
            string blocked = null;
            while (Time.realtimeSinceStartup < deadline)
            {
                yield return null;
                if (busy) { Notice(L.T("tp.preparing")); yield break; }
                if (!TryContext(out var player, out var planet, out blocked)) continue;
                BindSave(out _);
                var death = deathFirst ? panel.Store.Death(planet.id) : null;
                if (death != null)
                {
                    Logger.LogInfo("Return: back to where you died (" + (death.HasThings ? "things at " : "spot ") + Label(new TeleportRequest(death.HasThings ? death.TX : death.X, death.HasThings ? death.TY : death.Y, death.HasThings ? death.TZ : death.Z, false)) + ").");
                    var to = death.HasThings ? new TeleportRequest(death.TX, death.TY + .1f, death.TZ, false) : new TeleportRequest(death.X, death.Y, death.Z, false);
                    StartCoroutine(Teleport(player, planet, to, null, true, fromPanel, death));
                    yield break;
                }
                var spot = panel.Store.Back(planet.id);
                if (spot == null)
                {
                    Logger.LogInfo("Return: nothing recorded on this planet.");
                    Refuse(L.T("return.nothing"), fromPanel);
                    yield break;
                }
                Logger.LogInfo("Return: teleport started.");
                StartCoroutine(Teleport(player, planet, spot.Request, spot.Name, true, fromPanel));
                yield break;
            }
            Logger.LogInfo("Return: no teleport: " + (blocked ?? "no active player or planet"));
            Refuse(blocked ?? L.T("tp.notInWorld"), fromPanel);
        }

        private static string Label(TeleportRequest r) =>
            Mathf.RoundToInt(r.X) + ", " + (r.AutomaticHeight ? "~" : Mathf.RoundToInt(r.Y).ToString()) + ", " + Mathf.RoundToInt(r.Z);

        private void OpenPanel(string prefill, string note, bool noteBad)
        {
            if (busy) { Notice(L.T("tp.preparing")); return; }
            if (!TryContext(out var player, out var planet, out var blocked))
            {
                Refuse(blocked ?? L.T("panel.notInWorld", KeyLabel(Panel.ActPlaces)));
                return;
            }
            message = null;
            string said = BindSave(out _);
            if (note == null && said != null) { note = said; noteBad = false; }
            if (!panel.Show(player, planet, prefill, note, noteBad))
                Refuse(L.T("panel.cantOpen", KeyLabel(Panel.ActTeleport)));
        }

        // the panel's Teleport: close it, then teleport once the game lets the player move again
        void IPanelHost.Go(TeleportRequest request, string label)
        {
            if (busy) { panel.Refused(L.T("tp.preparing")); return; }
            panel.Hide("teleport chosen");
            reopenAfter = !closeAfter.Value;
            StartCoroutine(TeleportWhenFree(request, label));
        }

        private IEnumerator TeleportWhenFree(TeleportRequest request, string label)
        {
            float deadline = Time.realtimeSinceStartup + 1f;
            string blocked = null;
            while (Time.realtimeSinceStartup < deadline)
            {
                yield return null;
                if (busy) { Notice(L.T("tp.preparing")); yield break; }
                if (TryContext(out var player, out var planet, out blocked))
                {
                    BindSave(out _);
                    Logger.LogInfo("Panel: teleport started.");
                    StartCoroutine(Teleport(player, planet, request, label, false, true));
                    yield break;
                }
            }
            Logger.LogInfo("Panel: no teleport: " + (blocked ?? "no active player or planet"));
            Refuse(blocked ?? L.T("tp.notInWorld"), true);
        }

        // What the clipboard looked like, never what it said: its length, token count and the first token's kind.
        private static string Shape(string text)
        {
            if (text == null) return "empty";
            var parts = text.Trim().Split((char[])null, StringSplitOptions.RemoveEmptyEntries);
            string first = parts.Length == 0 ? "none" : parts[0] == "/tp" ? "/tp" : "other";
            return text.Length + " chars, " + parts.Length + " tokens, first " + first + (text.IndexOf('\n') >= 0 ? ", has a line break" : "");
        }

        private static bool TryContext(out PlayerMainController player, out PlanetData planet, out string blocked)
        {
            player = null;
            planet = null;
            blocked = null;
            try
            {
                var players = Managers.GetManager<PlayersManager>();
                var planets = Managers.GetManager<PlanetLoader>();
                var windows = Managers.GetManager<WindowsHandler>();
                if (players == null || planets == null) return false;
                if (windows != null && windows.GetHasUiOpen())
                {
                    blocked = L.T("tp.menuOpen");
                    return false;
                }
                player = players.GetActivePlayerController();
                planet = planets.GetCurrentPlanetData();
                if (player == null || planet == null || !player.IsOwner || !player.IsSpawned) return false;
                var canAct = player.GetPlayerCanAct();
                if (canAct == null) return false;
                if (canAct.GetCanMoveAfterStart() && canAct.GetCanMove()) return true;
                blocked = L.T("tp.cantMove");
                return false;
            }
            // Manager teardown during scene transitions is not a teleportable context.
            catch (MissingReferenceException) { return false; }
            catch (NullReferenceException) { return false; }
        }

        private static bool SameContext(PlayerMainController player, PlanetData planet) =>
            TryContext(out var current, out var currentPlanet, out _) && current == player && currentPlanet == planet;

        // the same player on the same planet; while our teleport hold is on, the game reports a window open and no movement
        // (that is the hold), so then only the hold's own check and the player/planet are read
        private bool Alive(PlayerMainController player, PlanetData planet)
        {
            if (tpHold == null || !tpHold.Active) return SameContext(player, planet);
            if (tpHold.Check() != null) return false;
            try
            {
                var players = Managers.GetManager<PlayersManager>();
                var planets = Managers.GetManager<PlanetLoader>();
                return players != null && planets != null && players.GetActivePlayerController() == player
                    && planets.GetCurrentPlanetData() == planet && player != null && player.IsOwner && player.IsSpawned;
            }
            catch (MissingReferenceException) { return false; }
            catch (NullReferenceException) { return false; }
        }

        // 0.3.6: why a trip ended before the move. A menu of the game's that opened meanwhile (never our own hold's marker) is said
        // as that; else the player or the world isn't the one it started with
        private static string Stopped()
        {
            try
            {
                var windows = InputHold.SafeManager<WindowsHandler>();
                var open = windows != null ? windows.GetOpenedUi() : DataConfig.UiType.Null;
                if (open != DataConfig.UiType.Null && open != DataConfig.UiType.TextInput) return L.T("tp.menuOpen");
            }
            catch (Exception) { }
            return L.T("tp.cancelled");
        }

        // from the first pocket this teleport loads until the move: the game's own hold (single player: no movement update
        // at all, so no fall; co-op: no input). The load keeps what it hides on until the check, so the ground stays too.
        private void HoldFor(DestinationSectors sectors, PlayerMainController player)
        {
            if (sectors == null || sectors.PocketsLoaded.Count == 0 || tpHold == null || tpHold.Active) return;
            try
            {
                if (tpHold.Begin(player)) Logger.LogInfo("Player held while " + sectors.PocketsLoaded.Count + " pocket sector(s) load.");
                else Logger.LogWarning("Player not held while a pocket loads (input hold unavailable); the ground under them stays on.");
            }
            catch (Exception error) { Logger.LogWarning("Player hold failed: " + error.GetType().Name); }
        }

        private void EndHold(string why)
        {
            try { if (tpHold != null && tpHold.Active) tpHold.End(why); }
            catch (Exception error) { Logger.LogWarning("Player hold release failed: " + error.GetType().Name); }
        }

        private bool TryStartSectors(PlayerMainController player, TeleportRequest request, float reach, out DestinationSectors sectors, out string why)
        {
            sectors = null;
            why = null;
            try
            {
                bool okay = DestinationSectors.TryStart(player, request, out sectors, out var reason, null, reach);
                if (!okay) why = reason;
                return okay;
            }
            catch (Exception error)
            {
                Logger.LogWarning("Destination streaming check failed: " + error.GetType().Name);
                why = L.T("tp.cantLoad");
                return false;
            }
        }

        private bool TryRetarget(DestinationSectors sectors, TeleportRequest request, ICollection<Sector> at, out string why)
        {
            why = null;
            try
            {
                if (sectors.Retarget(request, at, out var reason)) return true;
                why = reason;
                return false;
            }
            catch (Exception error)
            {
                Logger.LogWarning("Destination streaming check failed: " + error.GetType().Name);
                why = L.T("tp.cantLoad");
                return false;
            }
        }

        // the landing check's frame: the pockets as the landing will have them (Pockets.cs)
        private bool TrySwitchPockets(PocketSwitch pockets, DestinationSectors sectors, out string why)
        {
            why = null;
            if (!sectors.HasPockets) return true;
            try
            {
                var fresh = PocketScan.Take();
                int n = pockets.Apply(fresh.Pockets, fresh.Of(sectors.Landing));
                if (n > 0) Logger.LogInfo("Destination: " + n + " objects switched for the landing check (pockets at the landing: " + PocketPlan.Names(fresh.Of(sectors.Landing)) + ").");
                return true;
            }
            catch (Exception error)
            {
                Logger.LogWarning("Pocket sectors not prepared: " + error.GetType().Name);
                pockets.Undo(Logger.LogWarning);
                why = L.T("tp.cantLoad");
                return false;
            }
        }

        private bool TryRescan(DestinationSectors sectors, TeleportRequest request, out bool more, out string why)
        {
            more = false;
            why = null;
            try
            {
                more = sectors.Rescan(request, out var reason);
                if (reason != null) { why = reason; return false; }
                return true;
            }
            catch (Exception error)
            {
                Logger.LogWarning("Destination streaming check failed: " + error.GetType().Name);
                why = L.T("tp.cantLoad");
                return false;
            }
        }

        // 0.3.6: nothing to stand on close by where you died. Look further round it, with the sectors that far round loaded
        private bool TryWiden(DestinationSectors sectors, TeleportRequest request, float more)
        {
            try
            {
                if (sectors.Widen(request, more, out var reason)) return true;
                Logger.LogWarning("Death: not looked further round it (" + L.IdOf(reason) + ").");
            }
            catch (Exception error) { Logger.LogWarning("Destination streaming check failed: " + error.GetType().Name); }
            return false;
        }

        private bool TryLandByDeath(PlayerMainController player, DeathSpot death, DestinationSectors sectors, DestinationWake wake, bool far,
            out Vector3 landing, out Quaternion facing, out string line)
        {
            landing = default;
            facing = player.transform.rotation;
            line = null;
            try
            {
                Physics.SyncTransforms();
                var things = deaths.Things(death);
                var found = DeathSearch.Find(new DeathGround(player, sectors, wake, things), death, far);
                if (found == null) { Logger.LogInfo("Death: no safe ground within " + (far ? DeathSearch.FarReach : DeathSearch.NearReach) + " m of it."); return false; }
                landing = new Vector3(found.At.X, found.At.Y, found.At.Z);
                Vector3 to = new Vector3(found.Goal.X - found.At.X, 0, found.Goal.Z - found.At.Z);
                if (to.sqrMagnitude > .01f) facing = Quaternion.LookRotation(to, Vector3.up);   // what you came for is in front of you
                line = !found.Beside ? L.T("death.doneNear", Mathf.Max(1, Mathf.RoundToInt(found.Away))) : L.T(things != null ? "death.doneThings" : "death.done");
                return true;
            }
            catch (Exception error)
            {
                Logger.LogWarning("Landing check failed: " + error.GetType().Name);
                return false;
            }
        }

        // 0.3.6 (the in-game side by side with 0.3.5, 2026-12-14): nothing but the shape a rock takes once you are close is in the way,
        // or too steep.
        // 0.3.5 looked at the rocks as they are from afar and set you down between them, and you stand there fine. So the same
        // question once more, the rocks left as they are: no landing that worked is lost to the closer look. Never for a spot
        // that is inside a rock: that is the other refusal, and it stays.
        private bool TryLandAsFromAfar(PlayerMainController player, TeleportRequest request, DestinationSectors sectors, DestinationWake wake, Collider inTheWay,
            out Vector3 landing, ref string refused)
        {
            landing = default;
            try
            {
                if (refused != L.T("land.noRoom") && refused != L.T("land.steep") || inTheWay == null || !RockShapes.IsDrawn(inTheWay)) return false;
                wake.Undo(Logger.LogWarning);
                wake.Wake(FarSwitches.Now(false), request);
                if (!TryLand(player, request, sectors.LeavingScenes(), out landing, out _, out _)) return false;
                Logger.LogInfo("Landing at " + Label(request) + ": only the near shape of '" + inTheWay.name + "' was in the way; taken with the rocks as they are from afar.");
                refused = null;
                return true;
            }
            catch (Exception error) { Logger.LogWarning("Second look at the landing failed: " + error.GetType().Name); return false; }
        }

        private void WakeDestination(DestinationWake wake, TeleportRequest request)
        {
            try
            {
                int n = wake.Wake(FarSwitches.Now(), request);
                if (n > 0) Logger.LogInfo("Destination: " + n + " far-switched objects on for the landing check.");
            }
            catch (Exception error) { Logger.LogWarning("Destination far switches not prepared: " + error.GetType().Name); }
        }

        private bool TryLand(PlayerMainController player, TeleportRequest request, ICollection<int> leaving, out Vector3 landing, out string why, out Collider blocker)
        {
            landing = default;
            why = null;
            blocker = null;
            try
            {
                Physics.SyncTransforms();
                bool okay = TeleportSafety.TryResolve(player, request, out landing, out var reason, out var probe, leaving);
                if (!okay)
                {
                    why = reason;
                    blocker = probe.Inside ? null : probe.Blocker ?? probe.Ground;   // in the way, or too steep to stand on
                    // 0.3.2 (11-20 20:48-20:57: every teleport, Return too, said "No safe ground was found"; cause never
                    // found): what the ray met, so the next refusal names its cause. Places and coordinates only, no clipboard.
                    Logger.LogWarning("Landing refused (" + L.IdOf(reason) + ") at " + Label(request) + ": " + probe.Trace);
                }
                return okay;
            }
            catch (Exception error)
            {
                Logger.LogWarning("Landing check failed: " + error.GetType().Name);
                why = L.T("tp.cantCheck");
                return false;
            }
        }

        // a refusal: the reason on screen (and in the panel, reopened on the same place, when the teleport came from it)
        private void Refuse(string why, bool fromPanel = false)
        {
            diag.Note(L.IdOf(why), Time.realtimeSinceStartup);
            Sound(false);
            if (fromPanel && TryContext(out var player, out var planet, out _) && panel.Show(player, planet, null, why, true)) return;
            Notice(why, 6f, true);
        }

        private IEnumerator Teleport(PlayerMainController player, PlanetData planet, TeleportRequest request, string label, bool back, bool fromPanel = false, DeathSpot death = null)
        {
            busy = true;
            bool far = false;   // 0.3.6: the second, wider look round where you died
            DestinationSectors sectors = null;
            DestinationWake wake = null;
            var pockets = new PocketSwitch();
            bool moveAttempted = false, moved = false;
            string refused = null;
            try
            {
                // "Preparing destination…": a slow load never looks like an ignored press, and a second press waits
                Notice(L.T("tp.preparing"), 15f);
                if (!TryStartSectors(player, request, death != null ? DeathSearch.NearReach : 0, out sectors, out refused)) yield break;
                HoldFor(sectors, player);
                float deadline = Time.realtimeSinceStartup + 15f;
                // 0.3.4: pass 1 checks with the pockets the target's own height stands in; a landing that stands in others is
                // checked once more with those (pass 2), and refused if it moves again
                for (int pass = 0; ; pass++)
                {
                    for (int round = 0; ; round++)
                    {
                        while (!sectors.Ready && Alive(player, planet) && Time.realtimeSinceStartup < deadline)
                            yield return null;
                        if (!Alive(player, planet)) { refused = Stopped(); yield break; }
                        if (!sectors.Ready)
                        {
                            EndHold("destination still loading");
                            Refuse(L.T("tp.stillLoading"), fromPanel);
                            // Keep one transaction alive while pending scenes settle; no competing cleanup/unload.
                            float cleanupDeadline = Time.realtimeSinceStartup + 30f;
                            while (!sectors.Ready && SameContext(player, planet) && Time.realtimeSinceStartup < cleanupDeadline)
                                yield return null;
                            yield break;
                        }
                        // 0.2.5: a sector inside a loaded sector (a procedural wreck) has its entry box only now: load it too
                        if (round >= 4) break;   // nesting in build 26411416 is two deep
                        if (!TryRescan(sectors, request, out bool more, out refused)) yield break;
                        HoldFor(sectors, player);
                        if (!more) break;
                    }
                    // Allow newly loaded components their first update before checking current collisions.
                    yield return null;
                    if (!Alive(player, planet)) { refused = Stopped(); yield break; }
                    // one frame from here to the move: the pockets as the landing has them, then 0.3.0's far-switched floors
                    // (Codex C61 F7), on as they will be on arrival; the game's own switches can't run in between
                    if (!TrySwitchPockets(pockets, sectors, out refused)) yield break;
                    wake = new DestinationWake();
                    WakeDestination(wake, request);
                    Vector3 landing;
                    var facing = player.transform.rotation;
                    string line = null;
                    if (death != null)
                    {
                        if (!TryLandByDeath(player, death, sectors, wake, far, out landing, out facing, out line))
                        {
                            wake.Undo(Logger.LogWarning);
                            pockets.Undo(Logger.LogWarning);
                            if (far || !TryWiden(sectors, request, DeathSearch.FarReach - DeathSearch.NearReach)) { refused = L.T("death.noSpot"); yield break; }
                            far = true;
                            HoldFor(sectors, player);
                            deadline = Time.realtimeSinceStartup + 15f;
                            pass = -1;   // the same question again, with more of the world loaded
                            continue;
                        }
                    }
                    else if (!TryLand(player, request, sectors.LeavingScenes(), out landing, out refused, out var inTheWay)
                        && !TryLandAsFromAfar(player, request, sectors, wake, inTheWay, out landing, ref refused))
                    {
                        // 0.3.6: no ground, or the place's own arrival still in the way: it isn't there yet
                        if (request.Later && (refused == L.T("land.noGround") || refused == L.T("land.noRoom") || refused == L.T("land.steep"))) refused = L.T("land.later");
                        yield break;
                    }
                    if (sectors.HasPockets)
                    {
                        var at = sectors.PocketsAt(landing, out bool edge);
                        if (at == null || edge)
                        {
                            Logger.LogWarning("Landing refused (land.pocketEdge) at " + Label(request) + ": the standing spot "
                                + (at == null ? "has no single answer for its pockets" : "is within " + PocketPlan.Tolerance + " m of a pocket's box") + ".");
                            refused = L.T("land.pocketEdge");
                            yield break;
                        }
                        if (!at.SetEquals(sectors.Landing))
                        {
                            wake.Undo(Logger.LogWarning);
                            pockets.Undo(Logger.LogWarning);
                            string now = Names(at), was = Names(sectors.Landing);
                            if (pass >= 1)
                            {
                                Logger.LogWarning("Landing refused (land.pocketEdge) at " + Label(request) + ": it stands in pockets " + now + " after checking with " + was + ".");
                                refused = L.T("land.pocketEdge");
                                yield break;
                            }
                            Logger.LogInfo("Landing stands in pockets " + now + ", not " + was + ": checking again with those.");
                            if (!TryRetarget(sectors, request, at, out refused)) yield break;
                            HoldFor(sectors, player);
                            deadline = Time.realtimeSinceStartup + 15f;
                            continue;
                        }
                    }
                    // Return: where you stand now (and what stands there), recorded once the move succeeds
                    Vector3 from = Panel.Feet(player);
                    string fromName = panel.NameForSpot(PlaceStore.WorldOf(planet.id), from.x, from.z);
                    // The game's UiWindowTeleporter uses teleport=true, including the owner-authoritative co-op path.
                    moveAttempted = true;
                    if (MovePlayer(player, landing, facing, label, request.Away, back, line))
                    {
                        moved = true;
                        Remember(planet, label, landing, from, fromName, back, death != null);
                    }
                    break;
                }
            }
            finally
            {
                try
                {
                    // no move: off again what the wake switched on and the pockets back (before any unload); a move: the game's
                    // own switches and triggers take over
                    if (wake != null) { if (moveAttempted) wake.Keep(); else wake.Undo(Logger.LogWarning); }
                    if (moveAttempted) pockets.Keep(); else pockets.Undo(Logger.LogWarning);
                }
                catch (Exception error) { Logger.LogWarning("Destination cleanup was deferred: " + error.GetType().Name); }
                EndHold(moved ? "teleported" : "no teleport");
                try
                {
                    // Never unload after a partially completed native move.
                    if (!moveAttempted && sectors != null && SameContext(player, planet))
                    {
                        sectors.ReleaseUnused();
                        string said = DestinationSectors.Reconcile(player, sectors.PocketsLoaded, false);
                        if (said != null) Logger.LogInfo(said);
                    }
                }
                catch (Exception error) { Logger.LogWarning("Destination cleanup was deferred: " + error.GetType().Name); }
                finally
                {
                    busy = false;
                    // 0.3.4: after a move, the pockets where the player now stands; a pocket still loading, once it has
                    try
                    {
                        if (sectors != null && sectors.HasPockets && (moveAttempted || sectors.PendingPockets().Count > 0))
                            StartCoroutine(Settle(player, sectors, moveAttempted));
                    }
                    catch (Exception error) { Logger.LogWarning("Pocket sectors not settled: " + error.GetType().Name); }
                    // here, not after the try: a yield break inside it ends the coroutine and skips anything below
                    // the landing lines speak of a destination you picked; this one you didn't
                    if (refused != null && death != null && L.IdOf(refused) is string id && id.StartsWith("land.", StringComparison.Ordinal)) refused = L.T("death.noSpot");
                    if (refused != null) Refuse(refused, fromPanel);
                    else if (moved && fromPanel && reopenAfter) StartCoroutine(ReopenSoon());
                }
            }
        }

        private static string Names(ICollection<Sector> set)
        {
            var names = new List<string>();
            foreach (var s in set) if (s != null) names.Add(s.gameObject.name);
            names.Sort(StringComparer.Ordinal);
            return names.Count == 0 ? "none" : string.Join(", ", names.ToArray());
        }

        // 0.3.4: the game's triggers run on the new spot first (a few physics steps), then the pockets are put where the player
        // stands (a pocket the player left whose exit box the landing's pocket hid never gets its trigger); a pocket this
        // teleport loaded that is still loading is settled once it has loaded (the game's UnloadSector does nothing before)
        private IEnumerator Settle(PlayerMainController player, DestinationSectors sectors, bool moved)
        {
            float fixedFrom = Time.fixedTime, until = Time.realtimeSinceStartup + 1.5f;
            while (Time.fixedTime < fixedFrom + 3 * Time.fixedDeltaTime && Time.realtimeSinceStartup < until) yield return null;
            if (moved) Reconciled(player, sectors, true);
            float stop = Time.realtimeSinceStartup + 90f;
            bool waited = false;
            while (Time.realtimeSinceStartup < stop)
            {
                int pending;
                try { pending = sectors.PendingPockets().Count; }
                catch (Exception) { yield break; }
                if (pending == 0) break;
                waited = true;
                yield return null;
            }
            if (waited) Reconciled(player, sectors, false);
        }

        private void Reconciled(PlayerMainController player, DestinationSectors sectors, bool strays)
        {
            try
            {
                if (player == null || !player) return;
                string said = DestinationSectors.Reconcile(player, sectors.PocketsLoaded, strays);
                if (said != null) Logger.LogInfo(said);
            }
            catch (Exception error) { Logger.LogWarning("Pocket sectors not settled: " + error.GetType().Name); }
        }

        // "Close after teleport" off: Places opens again where you landed
        private IEnumerator ReopenSoon()
        {
            yield return new WaitForSecondsRealtime(.6f);
            if (!panel.Open) OpenPanel(null, null, false);
        }

        private bool MovePlayer(PlayerMainController player, Vector3 landing, Quaternion facing, string label, string away, bool back, string line)
        {
            try
            {
                player.SetPlayerPlacement(landing, facing, true);
                Managers.GetManager<MeshOccluderHandler>()?.SpeedUpProcess(5);
                // 0.2.4: no under-water line (11-19). 0.2.5: a far-ring landing says how far from the place.
                string hurts = null;
                try { if (TeleportSafety.Hurts(player, landing, out float bite, out float every) && bite > 0) hurts = " " + Danger.Here(bite, every); }
                catch (Exception error) { Logger.LogWarning("Damage zones not read: " + error.GetType().Name); }
                Notice((line ?? (back ? (string.IsNullOrEmpty(label) ? L.T("return.done") : L.T("return.doneTo", label))
                    : L.T("tp.done", (string.IsNullOrEmpty(label) ? L.T("tp.copiedSpot") : label) + (away ?? "")))) + hurts, hurts != null ? 9f : 5f, hurts != null);
                Sound(true);
                return true;
            }
            catch (Exception error)
            {
                Logger.LogWarning("Native teleport did not complete: " + error.GetType().Name);
                Notice(L.T("tp.incomplete"), 6f, true);
                diag.Note("tp.incomplete", Time.realtimeSinceStartup);
                return false;
            }
        }

        // 0.2.0: each completed teleport is a Recently travelled row, at the checked landing (a real height, even for ~).
        // 0.2.6: and where you stood before it is this save's Return (Return's own move too: the next one swaps back).
        // Arriving NEVER marks anything found (ChatGPT R4, held): Mark found is by hand.
        // 0.3.6: back at where you died: that is done with, and Return keeps the spot it had (PlaceStore.WentBack).
        private void Remember(PlanetData planet, string label, Vector3 landing, Vector3 from, string fromName, bool back, bool toDeath)
        {
            try
            {
                var store = panel.Store;
                if (toDeath) store.WentBack(planet.id, from.x, from.y, from.z, fromName);
                else store.Teleported(planet.id, from.x, from.y, from.z, fromName);
                store.Arrived(planet.id, label, landing.x, landing.z);   // the next teleport's Return is named for it
                if (!back) store.AddRecent(planet.id, string.IsNullOrEmpty(label) ? L.T("recent.teleport") : label, landing.x, landing.y, landing.z);
                string failed = panel.Lib.Save();
                if (failed != null) Notice(failed, 8f, true);
            }
            catch (Exception error) { Logger.LogWarning("Recent not saved: " + error.GetType().Name); }
        }

        private void Notice(string text) => Notice(text, 5f, false);
        private void Notice(string text, float seconds) => Notice(text, seconds, false);

        private void Notice(string text, float seconds, bool bad)
        {
            message = text;
            messageBad = bad;
            messageTip = false;
            messageUntil = Time.realtimeSinceStartup + seconds;
        }

        // the notice card: top centre, dark, the G Emblem mark, solid text at any panel opacity; a refusal has a red edge
        private void OnGUI()
        {
            panel.OnGUI();
            if (string.IsNullOrEmpty(message) || Time.realtimeSinceStartup > messageUntil) return;
            var theme = panel.Theme;
            theme.Build(look.TextSize(), look.Compact(), look.Opacity());
            float s = theme.S;
            float width = Mathf.Min(Mathf.Round(520 * s), Screen.width - 32);
            var text = theme.Wrap;
            text.font = theme.FontFor(message, false);
            float textW = width - theme.Px(70);
            float h = Mathf.Max(theme.Px(64), text.CalcHeight(new GUIContent(message), textW) + theme.Px(40));
            var card = new Rect((Screen.width - width) / 2, Mathf.Round(56 * Mathf.Clamp(Screen.height / 1080f, .7f, 3f)), width, h);
            theme.Plate(card, Theme.A(Theme.Panel, .97f), theme.Px(12));
            theme.Fill(new Rect(card.x + theme.Px(12), card.y, card.width - theme.Px(24), Mathf.Max(2, theme.Px(2.5f))), messageBad ? Theme.Bad : Theme.Orange);
            if (theme.Mark != null && Event.current.type == EventType.Repaint)
                GUI.DrawTexture(new Rect(card.x + theme.Px(16), card.y + theme.Px(16), theme.Px(32), theme.Px(32)), theme.Mark, ScaleMode.ScaleToFit, true);
            var head = theme.Head;
            head.font = theme.FontFor("GAMESOMG TELEPORT", true);
            GUI.Label(new Rect(card.x + theme.Px(60), card.y + theme.Px(12), textW, theme.Px(16)), messageTip ? L.T("tip.head") : "GAMESOMG TELEPORT", head);
            GUI.Label(new Rect(card.x + theme.Px(60), card.y + theme.Px(30), textW, h - theme.Px(36)), message, text);
        }

        private void OnDestroy()
        {
            panel?.Hide("the mod was unloaded");
            deaths?.Drop();
            EndHold("the mod was unloaded");
            teleportKey?.Dispose();
            panelKey?.Dispose();
            backKey?.Dispose();
            padPanelKey?.Dispose();
            padBackKey?.Dispose();
        }
    }
}
