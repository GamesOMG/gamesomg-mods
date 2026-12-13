# survey.gd: the overnight sitting's in-game half. TEST BUILD ONLY: never in a release zip (release.ps1 refuses it).
# Loaded by survey/override.cfg as a second autoload after the mod. It:
#   1. gets into the city with no clicks: skips the boot intro, starts the game's own solo mode from the main menu with
#      saving OFF (SaveGame.enabled = false, what HOOD's --no-save does), skips the opening cutscene;
#   2. runs the player flow with key events through Godot's input path (F7 box, typing, Enter, F10 swap, a /tp line, a
#      refused line, Esc not opening the pause menu, W in the box not walking, Copy where I stand), then each place
#      survey.cfg names (go="shop-pawn,shop-chop") typed by name and gone to with Enter, then the list in each language it
#      names (langs="ko,pl"), then the list, the tick boxes and the Found drawer (ticks="make" ticks two taxi stops and
#      leaves them; "check" = a later start, they must still be there; "last" = the same, then unticks them), then waits
#      for the shell to do one trip on the REAL keyboard (want-keys.txt);
#   3. stands on every landing in survey-list.tsv: before each move and at each measurement it logs the time, HP and the
#      dead / downed / ragdoll flags. A row measured on a character that isn't alive and standing is never a pass;
#   4. writes sockets.tsv (every QuestSocket the city holds: taxi stops, job and story spots) for the map to check against;
#   5. puts your clipboard back and quits the game.
# survey.cfg slot="new" plays in a real save slot instead: the highest EMPTY one, called "GamesOMG test"; slot="load" opens that one
# again (slot_n says which) and nothing else, by its name. slot_end="keep" saves it, "delete" deletes it before the game quits, so
# Steam's sync on exit never sees it. lines="/tp ..|/tp .." = each on the clipboard, F7, standing there. No drive ever presses Continue.
# Everything lands in survey.cfg's out folder, a line at a time (a crash keeps what was measured).
extends Node

const TpLine = preload("tp_line.gd")
const Places = preload("places.gd")
const SETTLE := 2.5                 # seconds on a landing before it is measured
const STAND_DY := 1.0               # metres: further off the landing's height = not stood on
const STAND_DXZ := 2.0              # metres: further off sideways = the game moved you

var out := ""
var list_file := ""
var real_keys := true
var ws := false                     # survey.cfg workshop=true: the mods-folder version, started by the game's own loader
var ws_was_running := false
var langs: PackedStringArray = []     # survey.cfg langs="ko,pl": the list in these game languages
var real_go := ""                      # survey.cfg real_go="shop-pawn": the place typed on the real keyboard
var fake_keys := false                 # survey.cfg fake_keys=true (the dry run): nobody is there to press them
var ticks := ""                        # survey.cfg ticks="make" / "check" / "last"
var slot_mode := ""                    # survey.cfg slot="new" / "load": a real save slot of our own; empty = saving off
var slot_end := ""                     # survey.cfg slot_end="keep" / "delete"
var slot := 0
var lines: PackedStringArray = []      # survey.cfg lines="/tp 1 2 3|/tp 4 5 6"
var look_off := false                  # survey.cfg ws_look=true: changed files and nobody touches MODS: the title screen, the city, F7
var off_after_update := false          # survey.cfg ws_off=true: the mod's files changed since it was turned on
var go_ids: PackedStringArray = []     # survey.cfg go="shop-pawn,shop-chop": these places typed by name, then Enter
var mod
var ui
var log_f: FileAccess
var tsv: FileAccess
var t0 := 0
var clip_before := ""
var passes := 0
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	t0 = Time.get_ticks_msec()
	var dir := (get_script() as Script).resource_path.get_base_dir()
	var cf := ConfigFile.new()
	cf.load(dir.path_join("survey.cfg"))
	out = String(cf.get_value("survey", "out", "")).replace("\\", "/")
	list_file = dir.path_join(String(cf.get_value("survey", "list", "survey-list.tsv")))
	real_keys = bool(cf.get_value("survey", "real_keys", true))
	ws = bool(cf.get_value("survey", "workshop", false))
	real_go = String(cf.get_value("survey", "real_go", ""))
	fake_keys = bool(cf.get_value("survey", "fake_keys", false))
	langs = String(cf.get_value("survey", "langs", "")).split(",", false)
	go_ids = String(cf.get_value("survey", "go", "")).split(",", false)
	ticks = String(cf.get_value("survey", "ticks", ""))
	slot_mode = String(cf.get_value("survey", "slot", ""))
	slot_end = String(cf.get_value("survey", "slot_end", "delete"))
	slot = int(cf.get_value("survey", "slot_n", 0))
	lines = String(cf.get_value("survey", "lines", "")).split("|", false)
	look_off = bool(cf.get_value("survey", "ws_look", false))
	off_after_update = bool(cf.get_value("survey", "ws_off", false))
	if out.is_empty():
		push_error("[GamesOMG Survey] no out folder in survey.cfg")
		return
	DirAccess.make_dir_recursive_absolute(out.path_join("shots"))
	log_f = FileAccess.open(out.path_join("survey-log.txt"), FileAccess.WRITE)
	AudioServer.set_bus_mute(0, true)          # a daytime sitting: the game stays silent (not saved: a bus mute, not the volume setting)
	note("survey start, HOOD %s, Godot %s" % [ProjectSettings.get_setting("application/config/version", "?"), Engine.get_version_info().string])
	var ach := get_node_or_null(^"/root/Achievements")
	if ach != null and "persist_path" in ach:
		ach.set("persist_path", "")            # what HOOD's own --smoke-test does: no achievements.cfg of a test in Steam Cloud
	_run.call_deferred()


func stamp() -> String:
	var t := Time.get_time_dict_from_system()
	return "%02d:%02d:%02d" % [t.hour, t.minute, t.second]


func note(s: String) -> void:
	var line := stamp() + " " + s
	print("[GamesOMG Survey] " + line)
	if log_f != null:
		log_f.store_line(line)
		log_f.flush()


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
	note(("PASS " if ok else "FAIL ") + name + ("" if detail.is_empty() else ": " + detail))


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out.path_join("shots").path_join(name + ".png"))


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func key(code: int, pressed: bool = true, unicode: int = 0) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	ev.unicode = unicode
	Input.parse_input_event(ev)


func tap(code: int, unicode: int = 0) -> void:
	key(code, true, unicode)
	await frames(3)
	key(code, false, unicode)
	await frames(3)


func type_text(s: String) -> void:
	for ch in s:
		var code := OS.find_keycode_from_string(ch.to_upper())
		await tap(code if code != KEY_NONE else KEY_SPACE, ch.unicode_at(0))


func player():
	return get_tree().get_first_node_in_group(&"local_player")


func vitals(p) -> String:
	if p == null or not is_instance_valid(p):
		return "hp=?\tdead=?\tdowned=?\tragdoll=?"
	return "hp=%.0f/%.0f\tdead=%s\tdowned=%s\tragdoll=%s" % [float(p.get("health")), float(p.get("max_health")),
		str(p.get("_dead")), str(p.get("_downed")), str(p.call("is_ragdolling") if p.has_method("is_ragdolling") else "?")]


func alive(p) -> bool:
	return p != null and is_instance_valid(p) and not bool(p.call("is_dead")) and not bool(p.get("_ragdolling"))


func _script_named(n: Node, cls: String) -> bool:
	var s = n.get_script()
	return s != null and s is Script and (s as Script).get_global_name() == cls


func _run() -> void:
	ui = get_node_or_null(^"/root/UIManager")
	mod = get_node_or_null(^"/root/GamesOMGTeleport")
	if look_off:
		await ws_left_off()
		await finish()
		return
	if ws:
		check("no copy beside HOOD.exe in this run", mod == null)
		await ws_start()
	check("the mod loaded (%s)" % ("HOOD's own mod loader" if ws else "override.cfg beside HOOD.exe, res://GamesOMG"), mod != null)
	if mod == null or ui == null:
		await finish()
		return
	clip_before = mod.clip_get()
	if mod.has_method("_on_session"):
		await frames(3)
		check("the mod hears HOOD start a game", get_node(^"/root/Net").is_connected("session_started", Callable(mod, "_on_session")))
	note("mod %s, %d places" % [str(mod.get_script().get_script_constant_map().get("VERSION", "?")), mod.places.size()])
	if not await into_city():
		await finish()
		return
	await flow()
	for l in lines:
		await go_by_line(l)
	for id in go_ids:
		await go_by_name(id)
	for loc in langs:
		await in_language(loc)
	if not langs.is_empty():
		await rows_fit()
	if ticks == "make":
		await ticks_make()
	elif ticks == "fresh":
		await open_box()
		check("a new game in a slot whose deleted save had ticks: none of them", mod.tick_list() == "slot_%d" % slot and mod.found.ids.is_empty() and mod.panel.row_of("found") == -1 and not FileAccess.get_file_as_string("user://gamesomg_teleport_found.txt").contains("slot_%d" % slot), mod.tick_list())
		await shot("ticks-8-new-game")
		await tap(KEY_ESCAPE)
	elif not ticks.is_empty():
		await ticks_check()
	if ws:
		await ws_switch()
	if real_keys:
		await real_key_check()
	await survey()
	dump_sockets()
	await finish()


const WS_ID := "gamesomg_teleport"


func ws_loader():
	return get_node_or_null(^"/root/HoodModLoader")


func ws_row() -> String:
	var row: Dictionary = ws_loader().mod(WS_ID)
	return "running=%s enabled=%s kind=%s type=%s source=%s runs_code=%s sticky=%s error='%s' note='%s' guard=%s findings=%s" % [row.get("running"), row.get("enabled"),
		row.get("kind"), row.get("type"), row.get("source"), row.get("runs_code"), row.get("sticky"), row.get("error"), row.get("note"),
		row.get("guard", {}).get("verdict"), row.get("guard", {}).get("findings")]


## The mods-folder version. First start: found but off, so say yes to it the way the Mods window does, with the game running.
## Second start (it was left on): the loader starts it by itself.
func ws_start() -> void:
	var loader = ws_loader()
	await wait(3.0)
	var row: Dictionary = loader.mod(WS_ID)
	note("loader: " + ws_row())
	check("the game's loader finds the mod and refuses nothing", not row.is_empty() and String(row.get("error")) == "")
	check("Mod Guard finds nothing in it", String(row.get("guard", {}).get("verdict")) == "ok")
	ws_was_running = bool(row.get("running", false))
	if off_after_update:
		check("its files changed: HOOD left it off this start", not ws_was_running and not bool(row.get("enabled")) and bool(loader.needs_consent(WS_ID)), ws_row())
		if not await ws_on_by_hand():
			return
	elif ws_was_running:
		check("left on last time: started by itself with the game", true)
	else:
		check("new: off until the player says yes", bool(loader.needs_consent(WS_ID)))
		loader.grant_consent(WS_ID)
		var r: Dictionary = loader.switch(WS_ID, true)
		check("turned on with the game running, no restart", bool(r["live"]), str(r))
		await wait(1.5)
	mod = loader.get_node_or_null("Entry_" + WS_ID)
	if mod == null:
		return
	var staged: Dictionary = load("res://scripts/core/mod_workshop.gd").stage(String(row["path"]), loader.get_script())
	check("the game's own Workshop packing takes it (nothing uploaded)", String(staged["error"]) == "" and String(staged["folder"]) != "",
		"error='%s' runs_code=%s patches=%s kind=%s" % [staged["error"], staged["runs_code"], staged["patches"], staged["manifest"].get("kind")])
	var box := VBoxContainer.new()
	add_child(box)
	check("SETTINGS fills with the two keys", bool(loader.open_settings(WS_ID, box)) and box.find_child("Key_teleport", true, false) != null
		and box.find_child("Key_back", true, false) != null)
	box.queue_free()
	await ws_window()


## Its files changed and you just start playing: what the title screen says, and what F7 does in the city.
func ws_left_off() -> void:
	await wait(3.0)
	check("its files changed: HOOD left it off this start", not bool(ws_loader().mod(WS_ID).get("running")) and bool(ws_loader().needs_consent(WS_ID)), ws_row())
	if await mods_window() == null:
		return
	await wait(8.0)
	await shot("00-left-off-title")
	note("the title screen reads: " + texts(ui.find_window(&"main_menu")))
	if not await into_city():
		return
	var stack: int = ui.open_stack.size()
	await tap(KEY_F7)
	await wait(1.0)
	check("F7 does nothing", ui.open_stack.size() == stack and get_tree().root.get_node_or_null(^"GamesOMGTeleportLayer") == null)
	await shot("00-left-off-city-f7")


## After an update, the way a player does it: the title screen, MODS, our row, a mouse click on its switch, the question, ENABLE.
func ws_on_by_hand() -> bool:
	var win = await mods_window()
	if win == null:
		return false
	await wait(2.0)
	await shot("00-update-1-title")
	win.open()
	await wait(1.5)
	win.select(WS_ID)
	await wait(0.5)
	await shot("00-update-2-mods")
	var row: Dictionary = win.get("_rows")[WS_ID]
	note("MODS, our row reads: " + texts(row["card"]))
	check("its switch is off", not bool(row["toggle"].button_pressed))
	await click_on(row["toggle"])
	await wait(0.8)
	await shot("00-update-3-asks")
	var ask: Dictionary = win.get("_ask")
	if not ask.is_empty() and (ask["dim"] as Control).is_visible_in_tree():
		note("a click on the switch asks: " + texts(ask["dim"]))
		await click_on(ask["ok"])
	else:
		note("a click on the switch asks nothing")
	await wait(1.0)
	await shot("00-update-4-on")
	row = win.get("_rows")[WS_ID]
	check("on again, the game still running", bool(ws_loader().mod(WS_ID).get("running")) and bool(row["toggle"].button_pressed), texts(row["card"]))
	win.close()
	await wait(1.0)
	return true


## Every text you can read in a window, in order.
func texts(n: Node) -> String:
	var acc := PackedStringArray()
	_texts(n, acc)
	return " | ".join(acc)


func _texts(n: Node, acc: PackedStringArray) -> void:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return
	if n is Label or n is Button or n is RichTextLabel:
		var t := String(n.get("text")).strip_edges().replace("\n", " / ")
		if not t.is_empty():
			acc.append(t)
	for c in n.get_children():
		_texts(c, acc)


## The title screen's MODS window and our SETTINGS card, as a player sees them.
func ws_window() -> void:
	var win = await mods_window()
	if win == null:
		return
	await wait(2.0)
	win.open()
	await wait(1.5)
	win.select(WS_ID)
	await wait(0.5)
	await shot("00-mods-window")
	win.call("_open_settings")
	await wait(0.8)
	check("its SETTINGS card is open with our pickers", win.settings_box() != null and win.settings_box().find_child("Key_teleport", true, false) != null)
	await shot("00-settings")
	win.call("_close_settings")
	win.close()
	await wait(1.0)


## The MODS window, once the title screen is up.
func mods_window():
	var win = null
	for i in 240:
		var boot := get_tree().current_scene
		if boot != null:
			for c in boot.get_children():
				if c.name == "BootIntro" and c.has_method("skip") and not bool(c.call("is_done")):
					c.call("skip", true)
		var menu = ui.find_window(&"main_menu")
		win = ui.find_window(&"menu_mods")
		if menu != null and menu.is_open and win != null:
			break
		await wait(0.25)
	check("the MODS window is there", win != null)
	return win


## In the city: off (F7 does nothing), on again (F7 works).
func ws_switch() -> void:
	var loader = ws_loader()
	var key_tp: int = mod.key_tp
	var r: Dictionary = loader.switch(WS_ID, false)
	await wait(1.0)
	var left := get_tree().root.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("GamesOMGTeleport"))
	check("turned off in the city, at once, nothing left behind", bool(r["live"]) and left.is_empty(), str(r) + str(left))
	var stack: int = ui.open_stack.size()
	await tap(key_tp)
	await wait(0.5)
	check("off: F7 does nothing", ui.open_stack.size() == stack)
	r = loader.switch(WS_ID, true)
	await wait(1.5)
	mod = loader.get_node_or_null("Entry_" + WS_ID)
	check("on again in the city", bool(r["live"]) and mod != null, str(r))
	mod.clip_set("")
	await tap(key_tp)
	check("on again: F7 opens the box", mod.panel.is_open())
	await tap(KEY_ESCAPE)


## Boot intro → main menu → the game's solo mode with saving off → the city, no clicks.
func into_city() -> bool:
	var started := false
	var seen := {}
	var until := Time.get_ticks_msec() + 300000
	while Time.get_ticks_msec() < until:
		var boot := get_tree().current_scene
		if boot != null:
			for c in boot.get_children():
				if c.name == "BootIntro" and c.has_method("skip") and not bool(c.call("is_done")):
					c.call("skip", true)
					note("skipped the boot intro")
				if _script_named(c, "OpeningCinematic") and not bool(c.get("_skip_all")):
					c.set("_skip_all", true)
					note("skipped the opening cutscene")
		for w in ui.open_stack:
			if is_instance_valid(w) and not seen.has(w.window_id):
				seen[w.window_id] = true
				note("window open: " + String(w.window_id))
		var lang = ui.find_window(&"menu_language")
		if lang != null and lang.is_open:
			lang.call("close")
			note("closed the language picker (English stays)")
		var tut = ui.find_window(&"tutorial")
		if tut != null and tut.is_open:
			tut.call("close")
			note("closed the tutorial card")
		var cc = ui.find_window(&"character_creator")      # a new slot opens it: its own CONFIRM, the default look
		if started and cc != null and cc.is_open:
			cc.call("_on_confirm")
			await wait(1.0)
			if not cc.is_open:
				note("character creator: CONFIRM (the default look)")
		var menu = ui.find_window(&"main_menu")
		if not started and menu != null and menu.is_open:
			var save = get_node(^"/root/SaveGame")
			save.enabled = false
			await shot("00-title")             # the title screen as the player finds it: a card, a notice, nothing
			if not slot_mode.is_empty() and not take_slot(save):
				return false
			var net = get_node(^"/root/Net")
			var name := "GamesOMG survey"
			var cfg = get_node_or_null(^"/root/GameConfig")
			if cfg != null and "player_name" in cfg and not String(cfg.player_name).is_empty():
				name = String(cfg.player_name)
			var ok: bool = net.play_solo(name)
			started = true
			note("main menu up %.0f s after launch: SaveGame.enabled = %s, Net.play_solo -> %s" % [(Time.get_ticks_msec() - t0) / 1000.0, save.enabled, str(ok)])
			if not ok:
				check("solo game started", false, String(net.last_error))
				return false
		var p = player()
		if started and p != null and ui.gameplay_active and ui.gameplay_has_focus() and p.is_on_floor():
			await wait(2.0)
			p = player()
			note("in the city %.0f s after launch at %s, %s" % [(Time.get_ticks_msec() - t0) / 1000.0, TpLine.format_v(p.global_position), vitals(p)])
			if slot_mode.is_empty():
				check("in the city with saving off", not bool(get_node(^"/root/SaveGame").enabled))
			else:
				check("in the city in our test slot, saving on", bool(get_node(^"/root/SaveGame").enabled) and int(get_node(^"/root/SaveGame").slot_index) == slot, "slot %s '%s', loaded from disk: %s" % [get_node(^"/root/SaveGame").slot_index, get_node(^"/root/SaveGame").slot_name, get_node(^"/root/SaveGame")._loaded_from_disk])
			await shot("01-city")
			await calm(8.0)
			return true
		await wait(0.25)
	check("got into the city within 5 min", false, "windows seen: " + ", ".join(seen.keys()))
	await shot("01-stuck")
	return false


const TEST_SLOT := "GamesOMG test"


## The slot this drive plays in. Never one that isn't ours: "new" takes an empty one, "load" only the one with our name on it.
func take_slot(save) -> bool:
	note("slots before: " + JSON.stringify(save.call("list_slots")))
	if slot_mode == "new":
		if slot > 0 and String(save.call("peek_slot", slot).get("name", "")) == TEST_SLOT:
			note("our test slot %d of an earlier drive: deleted, a new game goes in it" % slot)
			save.call("delete_slot", slot)
		slot = 0
		for i in range(4, 0, -1):
			if not FileAccess.file_exists(String(save.call("slot_path", i))):
				slot = i
				break
		check("an empty save slot to test in", slot > 0, "slot %d" % slot)
	elif String(save.call("peek_slot", slot).get("name", "")) != TEST_SLOT:
		check("slot %d is our test slot" % slot, false, str(save.call("peek_slot", slot)))
		return false
	if slot == 0 or not bool(save.call("select_slot", slot, TEST_SLOT, false)):       # false = the menu's remembered slot stays as it is
		return false
	save.enabled = true
	return true


## Save the test slot, or delete it, before the game quits.
func leave_slot() -> void:
	var save = get_node(^"/root/SaveGame")
	var at := String(save.call("slot_path", slot))
	if slot_end == "keep":
		save.call("save_now")
		for i in 80:
			if not bool(save.call("_write_busy")) and FileAccess.file_exists(at):
				break
			await wait(0.25)
		check("the test slot is saved", FileAccess.file_exists(at), "%s, %d bytes" % [at, FileAccess.get_file_as_bytes(at).size()])
		return
	save.call("delete_slot", slot)
	save.enabled = false
	for extra in [at + ".tmp", at + ".bak"]:
		if FileAccess.file_exists(extra):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(extra))
	check("the test slot is deleted in the game, saving off", not FileAccess.file_exists(at))
	var d := DirAccess.open("user://saves")
	note("user://saves now holds: " + (", ".join(d.get_files()) if d != null else "no folder"))


## Since 0.14.36 a new game opens with Tino's call: the phone fills the screen and stays until you pick up (and the mod rightly
## refuses while one of the game's windows is open). Pick up and close it the game's own way, until nothing has been open for `quiet` s.
func calm(quiet := 0.0) -> void:
	var left := quiet
	for i in 240:
		var phone = ui.find_window(&"phone") if ui.has_method("find_window") else null
		if phone != null and phone.is_open:
			if phone.has_method("is_ringing") and phone.is_ringing():
				note("a call is ringing: picked up")
				phone.call("_on_answer")
				await wait(1.0)
			phone.close()
			left = quiet
			await wait(0.8)
			continue
		var other = null
		for w in ui.open_stack:
			if is_instance_valid(w) and w != phone and (mod == null or w != mod.panel.win) and bool(w.blocks_gameplay):
				other = w
		if other != null:
			note("the game opened its window '%s': closed it" % String(other.window_id))
			other.close()
			left = quiet
			await wait(0.8)
			continue
		if left <= 0.0:
			return
		left -= 0.25
		await wait(0.25)


func flow() -> void:
	var p = player()
	var start: Vector3 = p.global_position
	note("flow: from %s, %s" % [TpLine.format_v(start), vitals(p)])
	mod.clip_set("")
	await tap(mod.key_tp)
	check("F7, empty clipboard: the box opens", mod.panel.is_open())
	check("the box is on the game's window stack", ui.open_stack.has(mod.panel.win))
	check("the game stops reading movement while it's open", not ui.movement_has_focus())
	await shot("02-box")
	var before: Vector3 = p.global_position
	key(KEY_W, true, "w".unicode_at(0))
	await wait(0.8)
	key(KEY_W, false, "w".unicode_at(0))
	await frames(4)
	check("holding W in the box: you don't walk", p.global_position.distance_to(before) < 0.2, str(p.global_position.distance_to(before)))
	mod.panel.line.text = ""
	mod.panel.refresh()
	var pause = ui.find_window(&"pause")
	await tap(KEY_ESCAPE)
	await frames(6)
	check("Esc closes the box", not mod.panel.is_open())
	check("that Esc did NOT open the pause menu", pause == null or not bool(pause.is_open), "pause window " + ("missing" if pause == null else "open=" + str(pause.is_open)))
	check("movement is the game's again", ui.movement_has_focus())

	await tap(mod.key_tp)
	await type_text("taxi")
	await frames(4)
	var first = mod.panel.shown[0] if not mod.panel.shown.is_empty() else null
	check("typing 'taxi' lists places", first != null, str(mod.panel.shown.size()))
	await shot("03-search")
	if first != null:
		await tap(KEY_ENTER)
		await wait(SETTLE)
		p = player()
		var d: float = p.global_position.distance_to(first["land"])
		check("Enter: standing at %s" % first["name"], d < 3.0 and p.is_on_floor() and alive(p), "%.1f m off, %s" % [d, vitals(p)])
		await shot("04-landed")
		await tap(mod.key_back)
		await wait(1.5)
		check("F10: back where you stood", player().global_position.distance_to(start) < 2.0, str(player().global_position.distance_to(start)))
		await tap(mod.key_back)
		await wait(1.5)
		check("F10 again: swapped back", player().global_position.distance_to(first["land"]) < 3.0)
	var to := start + Vector3(4, 0, 4)
	mod.clip_set(TpLine.format(to.x, start.y, to.z))
	await tap(mod.key_tp)
	await wait(SETTLE)
	p = player()
	check("a /tp line on the clipboard: F7 goes straight there", Vector2(p.global_position.x - to.x, p.global_position.z - to.z).length() < 2.0 and not mod.panel.is_open(),
		TpLine.format_v(p.global_position))
	var held: Vector3 = p.global_position
	mod.clip_set("/tp 0 -400 0")
	await tap(mod.key_tp)
	await wait(1.0)
	check("a groundless line is refused, nothing moved", player().global_position.distance_to(held) < 0.5 and not mod.panel.is_open())
	mod.clip_set("")                           # nothing copied: the box opens (with the refused line still there it stays shut, and the Esc below paused the game)
	await tap(mod.key_tp)
	mod.panel.copy_button.pressed.emit()
	await frames(2)
	var here: String = TpLine.format_v(player().global_position)
	check("Copy where I stand puts your spot on the clipboard", mod.clip_get() == here, mod.clip_get() + " vs " + here)
	await tap(KEY_ESCAPE)
	await shot("05-flow-done")


## A map line on the clipboard, F7: standing there, alive; F10 takes you back. Works on every version of the mod.
func go_by_line(l: String) -> void:
	await calm()
	var to: Dictionary = TpLine.parse(l)
	var was: Vector3 = player().global_position
	mod.clip_set(l)
	await tap(mod.key_tp)
	await wait(SETTLE)
	var p = player()
	var off: float = p.global_position.distance_to(Vector3(to["x"], to["y"], to["z"]))
	check("F7 with '%s': standing there" % l, off < 1.5 and p.is_on_floor() and alive(p) and not mod.panel.is_open(), "%.2f m off, %s" % [off, vitals(p)])
	await shot("line-" + l.replace("/", "").replace(" ", "_"))
	mod.clip_set("")
	await tap(mod.key_back)
	await wait(1.5)
	check("F10: back where you stood", player().global_position.distance_to(was) < 2.0)


## F7, the place's English name typed, Enter: standing at its landing, alive; F10 takes you back.
func go_by_name(id: String) -> void:
	var rows: Array = mod.places.filter(func(p: Dictionary) -> bool: return p["id"] == id)
	check("%s is in the list" % id, rows.size() == 1)
	if rows.is_empty():
		return
	await calm()
	var was: Vector3 = player().global_position
	mod.clip_set("")
	await tap(mod.key_tp)
	await type_text(rows[0]["name"])
	await frames(4)
	check("typing '%s' puts it first" % rows[0]["name"], not mod.panel.shown.is_empty() and mod.panel.shown[0]["id"] == id)
	await shot("go-%s-box" % id)
	await tap(KEY_ENTER)
	await wait(SETTLE)
	var p = player()
	check("Enter: standing at %s" % rows[0]["name"], p.global_position.distance_to(rows[0]["land"]) < 3.0 and p.is_on_floor() and alive(p),
		"%.1f m off, %s" % [p.global_position.distance_to(rows[0]["land"]), vitals(p)])
	await shot("go-%s" % id)
	await tap(mod.key_back)
	await wait(1.5)
	check("F10: back where you stood", player().global_position.distance_to(was) < 2.0)


## The list in another of the game's languages, switched the way its settings do (Loc.apply: the running language and its
## fonts; GameConfig keeps the setting, so nothing is saved). The name is typed as that language writes it.
func in_language(loc: String) -> void:
	var loc_cls = mod.mover.cls("Loc")
	var was := TranslationServer.get_locale()
	if loc_cls != null:
		loc_cls.apply(loc)
	else:
		TranslationServer.set_locale(loc)
	await frames(6)
	check("%s: the game runs in it" % loc, TranslationServer.get_locale() == loc, TranslationServer.get_locale())
	await calm()
	mod.clip_set("")
	await tap(mod.key_tp)
	var named: Array = mod.places.filter(func(p: Dictionary) -> bool: return not String(p.get("local", "")).is_empty() and p["local"] != p["name"])
	check("%s: the list has the game's own names" % loc, named.size() > 0, "%d places" % named.size())
	if not named.is_empty():
		var pick: Dictionary = named[0]
		for p in named:
			if p["id"] == "shop-pawn":
				pick = p
		mod.panel.line.text = ""
		await type_text(pick["local"])
		await frames(4)
		var first = mod.panel.shown[0] if not mod.panel.shown.is_empty() else null
		check("%s: typing '%s' finds %s" % [loc, pick["local"], pick["name"]], first != null and first["id"] == pick["id"], mod.panel.line.text)
		check("%s: the row reads in that language" % loc, first != null and Places.title(first).begins_with(pick["local"]), "" if first == null else Places.title(first))
		await shot("lang-%s-name" % loc)
		mod.panel.line.text = "taxi"
		mod.panel.refresh()
		await frames(4)
		check("%s: the English word still finds places" % loc, mod.panel.shown.size() > 0)
		await shot("lang-%s-taxi" % loc)            # read this one by eye: no empty boxes where letters should be
		mod.panel.line.text = pick["name"]
		mod.panel.refresh()
		await tap(KEY_ENTER)
		await wait(SETTLE)
		var p = player()
		check("%s: Enter goes there" % loc, p.global_position.distance_to(pick["land"]) < 3.0 and p.is_on_floor() and alive(p), vitals(p))
		await shot("lang-%s-there" % loc)
		await tap(mod.key_back)
		await wait(1.5)
	if mod.panel.is_open():
		await tap(KEY_ESCAPE)
	if loc_cls != null:
		loc_cls.apply(was)
	else:
		TranslationServer.set_locale(was)
	await frames(4)
	check("%s: back in %s" % [loc, was], TranslationServer.get_locale().get_slice("_", 0) == was.get_slice("_", 0), TranslationServer.get_locale())


## The longest row of every language beside the list's width, and that row on screen: nothing cut off, real letters.
func rows_fit() -> void:
	var loc_cls = mod.mover.cls("Loc")
	if loc_cls == null:
		return
	var was := TranslationServer.get_locale()
	await calm()
	var worst := PackedStringArray()
	for loc in ["en", "ru", "es", "zh_CN", "zh_TW", "pt_BR", "ja", "ko", "de", "fr", "it", "tr", "pl"]:
		loc_cls.apply(loc)
		await frames(4)
		mod.clip_set("")
		await tap(mod.key_tp)
		var l: ItemList = mod.panel.list
		var font: Font = l.get_theme_font("font")
		var size := l.get_theme_font_size("font_size")
		var room: float = l.size.x - l.get_v_scroll_bar().get_combined_minimum_size().x - 16 * 3 - 8 - 16       # a place in the drawer: two steps in
		var long = null
		var wide := 0.0
		for p in mod.places:
			var w := font.get_string_size(Places.title(p) + "   ·   1000 m south-west", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			if w > wide:
				wide = w
				long = p
		worst.append("%s %.0f" % [loc, wide])
		if DisplayServer.get_name() != "headless":       # the dry run's font isn't the game's
			check("%s: the longest row fits" % loc, wide <= room, "%.0f of %.0f px: %s" % [wide, room, Places.title(long)])
		mod.panel.line.text = long["name"]
		mod.panel.refresh()
		await wait(0.4)
		await shot("fit-" + loc)
		await tap(KEY_ESCAPE)
	loc_cls.apply(was)
	await frames(4)


## A mouse click on a row of the box's list, x pixels from the list's left edge, through Godot's input path.
func click(i: int, x: float) -> void:
	await wait(0.4)
	var l: ItemList = mod.panel.list
	await into_view(i)
	await press_at(l, Vector2(x, l.get_item_rect(i).get_center().y - l.get_v_scroll_bar().value))


## A row outside the list can't be clicked: scroll to it, like you would.
func into_view(i: int) -> void:
	if i < 0:
		return
	var l: ItemList = mod.panel.list
	var bar := l.get_v_scroll_bar()
	var r := l.get_item_rect(i)
	if r.position.y < bar.value or r.end.y > bar.value + l.size.y - 8.0:
		bar.value = r.position.y - l.size.y / 2.0
		await frames(3)


## The same click in the middle of one of the game's own buttons.
func click_on(c: Control) -> void:
	await press_at(c, c.size / 2.0)


## A list reports where the real cursor is, not where the event says, so the cursor goes there first.
func press_at(c: Control, at: Vector2) -> void:
	at = c.get_viewport().get_final_transform() * (c.get_global_transform_with_canvas() * at)
	if DisplayServer.get_name() != "headless":
		Input.warp_mouse(at)
		await wait(0.1)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)
		await frames(3)
	await wait(0.3)


func row_text(key_: String) -> String:
	var i: int = mod.panel.row_of(key_)
	return mod.panel.list.get_item_text(i) if i >= 0 else "(no such row)"


func open_box() -> void:
	await calm()
	mod.clip_set("")
	await tap(mod.key_tp)
	await wait(0.6)                        # the game's windows pop in


## The box with nothing typed, the boxes ticked by mouse and by Tab, the drawer. Leaves the first two taxi stops ticked.
func ticks_make() -> void:
	var taxi: Array = mod.places.filter(func(p: Dictionary) -> bool: return p["layer"] == "taxi")
	var ids: Array = taxi.map(func(p: Dictionary) -> String: return p["id"])
	# the game itself says which save runs. Saving is off here, so ask with it on for one line of code, in an empty slot's name
	var save = get_node(^"/root/SaveGame")
	var had := [save.enabled, save.slot_index]
	save.enabled = true
	save.slot_index = 4
	var asked: String = mod.tick_list()
	save.enabled = had[0]
	save.slot_index = had[1]
	check("ticks: HOOD says which save slot runs", asked == "slot_4", asked)
	var mine := "slot_%d" % slot if not slot_mode.is_empty() else "other"
	check("ticks: %s" % ("this slot's own list" if slot > 0 else "with saving off they go on their own list"), mod.tick_list() == mine, mod.tick_list())
	check("ticks: a new game, nothing ticked in this list", not FileAccess.get_file_as_string("user://gamesomg_teleport_found.txt").contains(mine + "\t"), "" if slot_mode.is_empty() else "the deleted save in this slot had some")
	await open_box()
	var heads: int = mod.headings.size()
	check("list: nothing typed = every heading, folded", mod.panel.rows.size() == heads and mod.panel.shown.is_empty() and row_text("layer:taxi").ends_with("0 / %d found" % taxi.size()), row_text("layer:taxi"))
	var l: ItemList = mod.panel.list
	note("the box: %s, the list %.0f px high, a row %.1f px, %s" % [mod.panel.win.get_node(^"Panel").size, l.size.y, l.get_item_rect(1).position.y - l.get_item_rect(0).position.y, "scrolls" if l.get_v_scroll_bar().visible else "no scrolling"])
	await shot("ticks-1-list")
	for i in mod.panel.row_of("layer:taxi") + 1:
		await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	await wait(0.3)
	check("list: the arrows and Enter open a heading, its places in order", mod.panel.is_open() and mod.panel.shown.map(func(p): return p["id"]) == ids, str(mod.panel.shown.size()))
	await shot("ticks-2-open")
	await click(mod.panel.row_of(ids[1]), mod.panel.tick_edge(mod.panel.row_of(ids[1])) - 10.0)
	check("a click on a tick box: the place leaves the list, the box stays open", mod.panel.is_open() and mod.found.has(ids[1]) and mod.panel.row_of(ids[1]) == -1 and row_text("found").ends_with("1"), row_text("layer:taxi"))
	check("the tick is written down", not mod.panel.status.text.contains("can't be written") and FileAccess.get_file_as_string("user://gamesomg_teleport_found.txt").contains(mine + "\t" + ids[1]), mod.panel.status.text)
	await shot("ticks-3-ticked")
	mod.panel._pick(mod.panel.row_of(ids[0]))
	await tap(KEY_TAB)
	check("Tab ticks the picked place", mod.found.has(ids[0]) and mod.panel.row_of(ids[0]) == -1 and row_text("layer:taxi").ends_with("2 / %d found" % taxi.size()), row_text("layer:taxi"))
	var inv = ui.find_window(&"inventory")
	check("and that Tab did NOT open the inventory", mod.panel.is_open() and (inv == null or not bool(inv.is_open)))
	await click(mod.panel.row_of("found"), 120.0)
	check("a click opens the Found drawer: one heading, both places in the list's order", mod.panel.rows.slice(mod.panel.row_of("found")).map(func(r): return r["key"]) == ["found", "found:taxi", ids[0], ids[1]],
		str(mod.panel.rows.slice(mod.panel.row_of("found")).map(func(r): return r["key"])))
	await shot("ticks-4-drawer")
	await click(mod.panel.row_of(ids[0]), mod.panel.tick_edge(mod.panel.row_of(ids[0])) - 10.0)
	check("unticked in the drawer: back at the top of its heading", mod.panel.rows[mod.panel.row_of("layer:taxi") + 1]["key"] == ids[0])
	mod.panel._pick(mod.panel.row_of(ids[0]))
	await tap(KEY_TAB)
	await tap(KEY_ESCAPE)
	check("two ticks left for the next start", mod.found.ids.size() == 2 and not mod.panel.is_open(), str(mod.found.ids.keys()))


## A later start: the same two are still ticked. "last" puts them back, so the drives leave nothing behind.
func ticks_check() -> void:
	var ids: Array = mod.places.filter(func(p: Dictionary) -> bool: return p["layer"] == "taxi").slice(0, 2).map(func(p: Dictionary) -> String: return p["id"])
	await open_box()
	check("after a new start the ticks are still there", mod.found.ids.size() == 2 and ids.all(func(id): return mod.found.has(id)) and row_text("found").ends_with("2"), "%s | %s" % [row_text("found"), mod.found.ids.keys()])
	await click(mod.panel.row_of("found"), 120.0)
	check("and in the drawer", mod.panel.row_of(ids[0]) > mod.panel.row_of("found") and mod.panel.row_of(ids[1]) > mod.panel.row_of(ids[0]))
	await shot("ticks-5-after-restart")
	if ticks == "again":
		await click(mod.panel.row_of(ids[0]), mod.panel.tick_edge(mod.panel.row_of(ids[0])) - 10.0)
		check("a click in the drawer unticks it: back in the list, one left", not mod.found.has(ids[0]) and row_text("found").ends_with("1") and row_text("layer:taxi").contains("1 / "), row_text("layer:taxi"))
		await click(mod.panel.row_of("layer:taxi"), 120.0)
		await shot("ticks-6-unticked")
		await click(mod.panel.row_of(ids[0]), mod.panel.tick_edge(mod.panel.row_of(ids[0])) - 10.0)
		check("ticked again by mouse: back in the drawer", mod.found.has(ids[0]) and mod.found.ids.size() == 2 and mod.panel.row_of(ids[0]) > mod.panel.row_of("found"))
		await shot("ticks-7-ticked-again")
	if ticks == "last":
		for id in ids:
			mod.panel.tick(mod.panel.row_of(id))
		check("unticked again: no drawer, the whole list", mod.panel.row_of("found") == -1 and mod.found.ids.is_empty())
		await shot("ticks-6-all-back")
	await tap(KEY_ESCAPE)


## The whole trip on the REAL keyboard (the shell's SendInput into the HOOD window): F7, the place's name typed, Tab (ticked),
## Tab (unticked), Enter, F10, F7, Esc. want-keys.txt asks for it; survey.cfg real_go names the place (empty = F7 and Esc only).
func real_key_check() -> void:
	await calm()
	mod.clip_set("")
	var row = null
	for p in mod.places:
		if p["id"] == real_go:
			row = p
	var from: Vector3 = player().global_position
	var flag := out.path_join("want-keys.txt")
	var f := FileAccess.open(flag, FileAccess.WRITE)
	f.store_line("F7" + (" | %s | Tab | Tab | Return | F10 | F7" % row["name"] if row != null else "") + " | Escape")
	f.close()
	note("real keys: asked the shell for " + FileAccess.get_file_as_string(flag).strip_edges())
	if fake_keys:
		_press_for_the_shell.call_deferred(row)
	check("a real F7 from the keyboard opens the box", await _until(90.0, func() -> bool: return mod.panel.is_open()))
	if row != null:
		check("typed on the keyboard: '%s' comes first" % row["name"], await _until(30.0, func() -> bool: return not mod.panel.shown.is_empty() and mod.panel.shown[0]["id"] == real_go and mod.panel.line.text == row["name"]), mod.panel.line.text)
		await shot("06-real-typed")
		check("a real Tab ticks it", await _until(30.0, func() -> bool: return mod.found.has(real_go)))
		check("a real Tab again unticks it", await _until(30.0, func() -> bool: return not mod.found.has(real_go)))
		check("a real Enter goes there", await _until(30.0, func() -> bool: return player().global_position.distance_to(row["land"]) < 3.0 and not mod.panel.is_open()), TpLine.format_v(player().global_position))
		await shot("06-real-there")
		check("a real F10 takes you back", await _until(30.0, func() -> bool: return player().global_position.distance_to(from) < 2.0), TpLine.format_v(player().global_position))
		check("a real F7 opens the box again", await _until(30.0, func() -> bool: return mod.panel.is_open()))
	if mod.panel.is_open():
		await shot("06-real-f7")
		var pause = ui.find_window(&"pause")
		check("a real Esc closes it", await _until(30.0, func() -> bool: return not mod.panel.is_open()))
		await wait(1.0)
		check("and the real Esc did NOT open the pause menu", pause == null or not bool(pause.is_open))
		await shot("07-real-esc")
	DirAccess.remove_absolute(flag)
	if row != null:
		await real_mouse_check()


## The same list with the REAL mouse: the shell clicks the screen point in want-click.txt. A heading, a tick box, the drawer,
## the tick box in there, then a place's name.
func real_mouse_check() -> void:
	var taxi: Array = mod.places.filter(func(p: Dictionary) -> bool: return p["layer"] == "taxi")
	var a: Dictionary = taxi[3]
	await open_box()
	mod.panel._open = {}
	mod.panel.refresh()
	await wait(0.3)
	check("the real mouse on a heading opens it", await real_click("layer:taxi", 120.0, func() -> bool: return mod.panel.row_of(a["id"]) >= 0))
	check("the real mouse on a tick box ticks it, the box stays open", await real_click(a["id"], -10.0, func() -> bool: return mod.found.has(a["id"])) and mod.panel.is_open() and mod.panel.row_of(a["id"]) == -1, row_text("layer:taxi"))
	await shot("08-real-mouse-ticked")
	check("the real mouse on Found opens the drawer", await real_click("found", 120.0, func() -> bool: return mod.panel.row_of(a["id"]) > mod.panel.row_of("found")))
	await shot("08-real-mouse-drawer")
	check("the real mouse on the tick box in there puts it back", await real_click(a["id"], -10.0, func() -> bool: return not mod.found.has(a["id"])) and mod.panel.is_open())
	check("the real mouse on its name goes there", await real_click(a["id"], 60.0, func() -> bool: return player().global_position.distance_to(a["land"]) < 3.0 and not mod.panel.is_open()), TpLine.format_v(player().global_position))
	await wait(1.0)
	await shot("08-real-mouse-there")
	if mod.panel.is_open():
		await tap(KEY_ESCAPE)


## Ask the shell for one click on a row. x = pixels from the list's left edge; below 0 = that far left of where the row's tick box ends.
func real_click(key_: String, x: float, done: Callable) -> bool:
	var l: ItemList = mod.panel.list
	var i: int = mod.panel.row_of(key_)
	if i < 0:
		return false
	if x < 0.0:
		x += mod.panel.tick_edge(i)
	await wait(0.4)
	await into_view(i)
	var at := Vector2(x, l.get_item_rect(i).get_center().y - l.get_v_scroll_bar().value)
	at = l.get_viewport().get_final_transform() * (l.get_global_transform_with_canvas() * at) + Vector2(DisplayServer.window_get_position())
	var f := FileAccess.open(out.path_join("want-click.txt"), FileAccess.WRITE)
	f.store_string("%d %d" % [roundi(at.x), roundi(at.y)])
	f.close()
	if fake_keys:
		DirAccess.remove_absolute(out.path_join("want-click.txt"))
		await click(i, x)
	var ok := await _until(45.0, done)
	DirAccess.remove_absolute(out.path_join("want-click.txt"))
	return ok


func _until(limit: float, done: Callable) -> bool:
	var until := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < until:
		if done.call():
			return true
		await wait(0.1)
	return false


## The dry run has no shell: the same keys, through Godot.
func _press_for_the_shell(row) -> void:
	await wait(0.5)
	await tap(mod.key_tp)
	if row != null:
		await wait(0.5)
		await type_text(row["name"])
		await wait(0.5)
		await tap(KEY_TAB)
		await wait(0.5)
		await tap(KEY_TAB)
		await wait(0.5)
		await tap(KEY_ENTER)
		await wait(2.0)
		await tap(mod.key_back)
		await wait(1.0)
		await tap(mod.key_tp)
	await wait(0.5)
	await tap(KEY_ESCAPE)


func survey() -> void:
	var p = player()
	p.set("dev_immortal", true)
	note("survey: dev_immortal on (hits, drowning and arrest skip you: the flag HOOD's own debug menu sets), %s" % vitals(p))
	var rows: Array = Places.load_file(list_file)
	note("survey: %d pins from %s; per pin: the pin; if that's indoors or failed, its building's street door; then the nearest pavement" % [rows.size(), list_file.get_file()])
	tsv = FileAccess.open(out.path_join("survey.tsv"), FileAccess.WRITE)
	tsv.store_line("\t".join(["time", "id", "name", "kind", "land_x", "land_y", "land_z", "state", "why", "at_x", "at_y", "at_z", "d_xz", "dy",
		"on_floor", "interior", "pre", "post"]))
	DirAccess.make_dir_recursive_absolute(out.path_join("cards"))
	var hud = ui.call("hud_node") if ui.has_method("hud_node") else null
	var hud_was: bool = hud.visible if hud != null else false
	if hud != null:
		hud.visible = false                    # clean card shots; put back after
	var i := 0
	for pl in rows:
		i += 1
		await calm()
		var pin: Vector3 = pl["land"]
		var r: Dictionary = await measure(pl, "pin", pin, i)
		if r.get("state") == "stood" and not r.get("interior", true):
			await card(pl, pin)                # out in the open: the pin is the landing
			continue
		p = player()
		if not alive(p):
			continue
		var door = door_near(p, pin)
		if door != null:
			r = await measure(pl, "door", door, i)
			if r.get("state") == "stood":
				await card(pl, pin)
				continue
		else:
			_row(pl, "door", "none", "no building holds the pin, or it has no street door", null, vitals(p), vitals(p), pin)
		p = player()
		if not alive(p):
			continue
		var street = street_near(p, pin)
		if street == null:
			_row(pl, "street", "none", "no standable outdoor spot within 20 m at the pin's level or up to 12 m below", null, vitals(p), vitals(p), pin)
			continue
		r = await measure(pl, "street", street, i)
		if r.get("state") == "stood":
			await card(pl, pin)
	if hud != null:
		hud.visible = hud_was
	note("survey: %d pins done" % rows.size())


## Face the place from where you stand and keep one frame: the map's card shot (our own capture).
func card(pl: Dictionary, pin: Vector3) -> void:
	var p = player()
	var d: Vector3 = pin - p.global_position
	if Vector2(d.x, d.z).length() > 0.5:
		p.rotation.y = atan2(-d.x, -d.z)
	await wait(0.6)
	await shot_to("cards", pl["id"])


func shot_to(sub: String, name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out.path_join(sub).path_join(name + ".png"))


## The pavement in front of the street door of the building that holds the pin (the game's own
## BuildingInterior.street_door_frame(): its origin is just outside the door, its z axis points out).
func door_near(p, pin: Vector3):
	var bi = mod.mover.cls("BuildingInterior")
	if bi == null:
		return null
	var group := StringName(bi.get_script_constant_map().get("GROUP", "building_interior"))
	var best = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group(group):
		if not n.has_method("holds_point") or not n.has_method("street_door_frame"):
			continue
		if bool(n.call("holds_point", pin, 0.0)):
			best = n
			break
		if bool(n.call("holds_point", pin, 3.0)):
			var dd: float = n.global_position.distance_to(pin)
			if dd < best_d:
				best = n
				best_d = dd
	if best == null:
		return null
	var fr: Dictionary = best.call("street_door_frame")
	if not fr.has("xf"):
		return null
	var xf: Transform3D = fr["xf"]
	var at: Vector3 = best.to_global(xf.origin)
	var outward: Vector3 = (best.global_basis * xf.basis.z).normalized()
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	for step in [0.6, 1.4, 2.2, 3.0]:
		var c: Vector3 = at + outward * step
		var hit: Dictionary = mod.mover._ray(space, c + Vector3.UP * 2.0, c + Vector3.DOWN * 4.0, [p.get_rid()])
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
			continue
		var spot: Vector3 = hit["position"]
		if mod.mover.interior_at(spot) == null and mod.mover.standable(p, spot):
			return spot
	return null


## One candidate: wait until alive, resolve it the way the mod does, move, settle, measure. Never a pass on a body.
func measure(pl: Dictionary, kind: String, spot: Vector3, i: int) -> Dictionary:
	var p = player()
	var tries := 0
	while not alive(p) and tries < 60:
		if tries == 0:
			note("not alive before %s %s (%s): waiting" % [pl["id"], kind, vitals(p)])
		tries += 1
		await wait(1.0)
		p = player()
	if not alive(p):
		_row(pl, kind, "void", "character not alive for 60 s", null, vitals(p), vitals(p), spot)
		return {"state": "no"}
	var pre := vitals(p)
	var r: Dictionary = mod.mover.resolve(p, spot.x, spot.y, spot.z)
	if not r["ok"]:
		_row(pl, kind, "refused", String(r["why"]), null, pre, pre, spot)
		return {"state": "no"}
	var msg: String = mod.mover.go(r["land"], pl["name"])
	if not msg.ends_with("F10 takes you back."):
		_row(pl, kind, "refused", msg, null, pre, pre, spot)
		return {"state": "no"}
	await wait(SETTLE)
	mod.mover._watch = false               # the mod's own landing watch is measured here instead
	p = player()
	var post := vitals(p)
	var at: Vector3 = p.global_position
	var want: Vector3 = r["land"]
	var dxz := Vector2(at.x - want.x, at.z - want.z).length()
	var dy := at.y - want.y
	var state := "stood"
	var why := ""
	if not alive(p):
		state = "void"
		why = "not alive at the measurement"
	elif not p.is_on_floor():
		state = "fail"
		why = "not on the floor after %.1f s" % SETTLE
	elif absf(dy) > STAND_DY:
		state = "fail"
		why = "%.1f m off the landing's height" % dy
	elif dxz > STAND_DXZ:
		state = "fail"
		why = "%.1f m off sideways (the game moved you)" % dxz
	_row(pl, kind, state, why, at, pre, post, want, r.get("interior") != null, dxz, dy, p.is_on_floor())
	if state != "stood":
		await shot("s-%03d-%s-%s" % [i, kind, pl["id"]])
	return {"state": state, "interior": r.get("interior") != null}


## The nearest outdoor spot the game says you fit on: rings around the pin, the ground found from 3 m above the pin's
## height down to 12 m below it (the street under an upstairs flat), never inside a building interior.
func street_near(p, pin: Vector3):
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var ex := [p.get_rid()]
	for r in [2.0, 3.5, 5.0, 7.0, 9.0, 12.0, 15.0, 20.0]:
		for k in 16:
			var a := TAU * k / 16.0
			var c := pin + Vector3(cos(a) * r, 0.0, sin(a) * r)
			var hit: Dictionary = mod.mover._ray(space, Vector3(c.x, pin.y + 3.0, c.z), Vector3(c.x, pin.y - 12.0, c.z), ex)
			if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
				continue
			var spot: Vector3 = hit["position"]
			if mod.mover.interior_at(spot) != null or not mod.mover.on_map(spot) or not mod.mover.standable(p, spot):
				continue
			return spot
	return null


func _row(pl: Dictionary, kind: String, state: String, why: String, at, pre: String, post: String, land: Vector3, interior: bool = false, dxz: float = -1, dy: float = 0, floor := false) -> void:
	var a: Vector3 = at if at != null else Vector3(NAN, NAN, NAN)
	if state == "stood":
		passes += 1
	tsv.store_line("\t".join([stamp(), pl["id"], pl["name"], kind, "%.2f" % land.x, "%.2f" % land.y, "%.2f" % land.z, state, why,
		"%.2f" % a.x, "%.2f" % a.y, "%.2f" % a.z, "%.2f" % dxz, "%.2f" % dy, str(floor), str(interior), pre.replace("\t", " "), post.replace("\t", " ")]))
	tsv.flush()


func dump_sockets() -> void:
	var f := FileAccess.open(out.path_join("sockets.tsv"), FileAccess.WRITE)
	f.store_line("socket_id\tlabel\tx\ty\tz\tyaw")
	var n := 0
	var group := &"quest_socket"
	var qs = mod.mover.cls("QuestSocket")
	if qs != null and qs.get_script_constant_map().has("GROUP"):
		group = StringName(qs.get_script_constant_map()["GROUP"])
	for s in get_tree().get_nodes_in_group(group):
		if s is Node3D:
			f.store_line("\t".join([str(s.get("socket_id")), str(s.get("label")).replace("\t", " "), "%.2f" % s.global_position.x,
				"%.2f" % s.global_position.y, "%.2f" % s.global_position.z, "%.3f" % s.global_rotation.y]))
			n += 1
	var taxi = get_node_or_null(^"/root/Taxi")
	if taxi != null and taxi.has_method("stops"):
		for row in taxi.call("stops"):
			var at: Vector3 = row.get("spot", Vector3.ZERO)
			f.store_line("\t".join(["taxi:" + str(row.get("id")), str(row.get("name")), "%.2f" % at.x, "%.2f" % at.y, "%.2f" % at.z, "%.3f" % float(row.get("yaw", 0.0))]))
	f.close()
	note("sockets.tsv: %d quest sockets + the taxi's stops" % n)


func finish() -> void:
	if not slot_mode.is_empty() and slot > 0 and player() != null:
		await leave_slot()
	note("DONE: %d pass, %d fail" % [passes, fails])
	if mod != null:
		mod.clip_set(clip_before)
	var f := FileAccess.open(out.path_join("DONE"), FileAccess.WRITE)
	f.store_line(stamp() + " %d pass, %d fail" % [passes, fails])
	f.close()
	if log_f != null:
		log_f.close()
	await wait(1.0)
	get_tree().quit()
