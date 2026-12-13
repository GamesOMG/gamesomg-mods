# The offline test driver: an autoload of the stand-in game. Waits for the mod (loaded the real way, override.cfg beside
# the exe), drives it with key events through Godot's own input path, checks where the player ends up, writes
# results.txt beside the exe and quits with the number of failures.
extends Node

var results: PackedStringArray = []
var fails := 0
var mod
var player
var ui


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_cmdline_user_args().has("--survey"):
		return                               # the survey drives itself and quits
	for a in [["move_forward", KEY_W], ["move_back", KEY_S], ["move_left", KEY_A], ["move_right", KEY_D], ["ui_pause", KEY_ESCAPE]]:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0])
		var ev := InputEventKey.new()
		ev.physical_keycode = a[1]
		InputMap.action_add_event(a[0], ev)
	var budget := 600
	while budget > 0 and (find_mod() == null or get_tree().current_scene == null):
		budget -= 1
		await get_tree().process_frame
	await frames(10)
	mod = find_mod()
	ui = get_node(^"/root/UIManager")
	player = get_tree().get_first_node_in_group(&"local_player")
	await run()
	results.append("%s: %d failed" % ["DONE", fails])
	var f := FileAccess.open(OS.get_executable_path().get_base_dir().path_join("results.txt"), FileAccess.WRITE)
	f.store_string("\n".join(results) + "\n")
	f.close()
	get_tree().quit(fails)


## Beside the exe (an autoload) or from the mods folder (the loader's Entry_ node).
func find_mod() -> Node:
	var m := get_node_or_null(^"/root/GamesOMGTeleport")
	return m if m != null else get_node_or_null(^"/root/HoodModLoader/Entry_gamesomg_teleport")


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		results.append("PASS " + name)
	else:
		fails += 1
		results.append("FAIL " + name + (": " + detail if not detail.is_empty() else ""))


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		await get_tree().process_frame


func seconds(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout


func key(code: int, pressed: bool = true, unicode: int = 0) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	ev.unicode = unicode
	Input.parse_input_event(ev)


func tap(code: int, unicode: int = 0) -> void:
	key(code, true, unicode)
	await frames(2)
	key(code, false, unicode)
	await frames(2)


func type_text(s: String) -> void:
	for ch in s:
		var u := ch.unicode_at(0)
		var code := OS.find_keycode_from_string(ch.to_upper())
		await tap(code if code != KEY_NONE else KEY_SPACE, u)


func last_toast() -> String:
	return "" if ui.toasts.is_empty() else String(ui.toasts.back()[1])


func near(a: Vector3, b: Vector3, tol: float) -> bool:
	return a.distance_to(b) <= tol


func put(at: Vector3) -> void:
	player.teleport(at)
	await frames(6)


func run() -> void:
	# --- loading
	check("mod loaded", mod != null)
	if mod == null:
		return
	check("places.tsv read", mod.places.size() == 4, str(mod.places.size()))
	var root := get_tree().root
	check("key listener is the root's last child (after the game's main scene)",
		root.get_child(root.get_child_count() - 1).name == "GamesOMGTeleportKeys", root.get_child(root.get_child_count() - 1).name)
	check("game classes found by name", mod.mover.cls("JuicyWindow") != null and mod.mover.cls("BuildingInterior") != null and mod.mover.cls("Vehicle") != null)

	# --- pure parts
	var dir: String = (mod.get_script() as Script).resource_path.get_base_dir()
	results.append("loaded from " + dir)
	var T = load(dir + "/tp_line.gd")
	var P = load(dir + "/places.gd")
	var a: Dictionary = T.parse("/tp -30.0 0.1 -5.5")
	check("tp line: 3 numbers", not a.is_empty() and is_equal_approx(a["x"], -30.0) and is_equal_approx(a["y"], 0.1) and is_equal_approx(a["z"], -5.5), str(a))
	a = T.parse("go here: TP 12, ~, 40 thanks")
	check("tp line: ~ height, commas, inside a sentence", not a.is_empty() and a["y"] == null and is_equal_approx(a["z"], 40.0), str(a))
	a = T.parse("/tp 12 40")
	check("tp line: x z only", not a.is_empty() and a["y"] == null and is_equal_approx(a["x"], 12.0) and is_equal_approx(a["z"], 40.0), str(a))
	check("tp line: refuses a huge number", T.parse("/tp 99999999 0 0").is_empty())
	check("tp line: refuses words", T.parse("/tp here please").is_empty() and T.looks_like_tp("/tp here please"))
	check("tp line: format one decimal, no -0.0", T.format(-30.0, 0.1, -0.04) == "/tp -30.0 0.1 0.0", T.format(-30.0, 0.1, -0.04))
	var hits: Array = P.search(mod.places, "piz")
	check("search: piz -> Midtown Pizzeria first", not hits.is_empty() and hits[0]["id"] == "t-pizzeria")
	hits = P.search(mod.places, "downtown")
	check("search: a district word finds its places", hits.size() == 3, str(hits.size()))
	hits = P.search(mod.places, "square flat")
	check("search: words in any order, near counts", not hits.is_empty() and hits[0]["id"] == "p-flat")
	check("search: nothing typed = nothing listed", P.search(mod.places, "  ").is_empty())
	# the game's own names in your language (names.tsv), and the compass (north = the in-game map's top = -Z)
	TranslationServer.set_locale("de")
	mod.apply_locale()
	hits = P.search(mod.places, "eisenwaren")
	check("names: a German name is found", not hits.is_empty() and hits[0]["id"] == "t-hardware")
	check("names: the box shows the German", not hits.is_empty() and P.title(hits[0]) == "Eisenwarenladen", P.title(hits[0]) if not hits.is_empty() else "")
	check("names: the English still finds it", not P.search(mod.places, "hardware").is_empty())
	TranslationServer.set_locale("zh_HK")
	mod.apply_locale()
	hits = P.search(mod.places, "中城")
	check("names: zh_HK falls back to zh_TW, and Chinese is searchable", not hits.is_empty() and P.title(hits[0]) == "中城披薩店", str(hits.size()))
	TranslationServer.set_locale("en")
	mod.apply_locale()
	check("names: back in English", P.title(P.search(mod.places, "piz")[0]) == "Midtown Pizzeria")
	check("compass: 100 m along -Z is north", P.away(Vector3.ZERO, Vector3(0, 0, -100)) == "100 m north", P.away(Vector3.ZERO, Vector3(0, 0, -100)))
	check("compass: +X is east, +X+Z south-east", P.away(Vector3.ZERO, Vector3(300, 0, 0)) == "300 m east" and P.away(Vector3.ZERO, Vector3(50, 0, 50)) == "70 m south-east")
	check("compass: under 15 m is here", P.away(Vector3.ZERO, Vector3(5, 0, 5)) == "here")
	real_list(P)

	# --- F7 with nothing on the clipboard: the box, and the game's focus rules see it
	var start := Vector3(0, 0.05, 0)
	await put(start)
	mod.clip_set("")
	await tap(KEY_F7)
	check("F7, empty clipboard: the box opens", mod.panel.is_open())
	check("the box is a game window on UIManager's stack", ui.open_stack.has(mod.panel.win))
	check("the game stops reading movement while the box is open", not ui.movement_has_focus())
	check("the mouse is freed", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)

	# typing W into the box must not walk you
	var before: Vector3 = player.global_position
	key(KEY_W, true, "w".unicode_at(0))
	await seconds(0.6)
	key(KEY_W, false, "w".unicode_at(0))
	await frames(3)
	check("holding W in the box: you don't move", near(player.global_position, before, 0.05), str(player.global_position))
	check("holding W in the box: the box has the w", mod.panel.line.text.begins_with("w"), mod.panel.line.text)

	# Esc closes only the box (the game's pause handler never sees it)
	ui.pause_opened = 0
	await tap(KEY_ESCAPE)
	check("Esc closes the box", not mod.panel.is_open())
	check("Esc that closed the box did NOT open the pause menu", ui.pause_opened == 0, str(ui.pause_opened))
	check("movement is the game's again", ui.movement_has_focus())
	await tap(KEY_ESCAPE)
	check("(control) Esc with the box shut does reach the game's pause", ui.pause_opened == 1, str(ui.pause_opened))
	ui.pause_opened = 0

	# type a place, Enter
	await tap(KEY_F7)
	await type_text("piz")
	check("typing filters the list", mod.panel.shown.size() == 1 and mod.panel.shown[0]["id"] == "t-pizzeria", str(mod.panel.shown.size()))
	await tap(KEY_ENTER)
	await frames(10)
	check("Enter: at Midtown Pizzeria", near(player.global_position, Vector3(150, 0.0, 18), 0.4), str(player.global_position))
	check("Enter closed the box", not mod.panel.is_open())
	check("Enter: the toast says so", last_toast().begins_with("Midtown Pizzeria") and last_toast().contains("F10"), last_toast())
	check("Enter never reached the game (no pause, box shut)", ui.pause_opened == 0)

	# F10 back and swap
	await tap(KEY_F10)
	await frames(6)
	check("F10: back where you stood", near(player.global_position, start, 0.4), str(player.global_position))
	await tap(KEY_F10)
	await frames(6)
	check("F10 again: swaps back to the pizzeria", near(player.global_position, Vector3(150, 0.0, 18), 0.4), str(player.global_position))

	# a /tp line on the clipboard goes straight there
	await put(start)
	mod.clip_set("/tp 10.0 0.0 10.0")
	await tap(KEY_F7)
	await frames(8)
	check("F7, /tp line on the clipboard: there, no box", near(player.global_position, Vector3(10, 0, 10), 0.4) and not mod.panel.is_open(), str(player.global_position))
	await tap(KEY_F7)
	check("F7 standing on the copied spot: the box opens instead", mod.panel.is_open())
	await tap(KEY_F7)
	check("F7 with the box open closes it", not mod.panel.is_open())

	# the box takes a pasted line too, and a click on a row
	await put(start)
	mod.clip_set("")
	await tap(KEY_F7)
	mod.panel.line.text = "/tp -20 ~ 30"
	mod.panel.refresh()
	await tap(KEY_KP_ENTER)
	await frames(8)
	check("a pasted line with ~ height: found the ground", near(player.global_position, Vector3(-20, 0, 30), 0.4), str(player.global_position))
	await tap(KEY_F7)
	mod.panel.line.text = "hardware"
	mod.panel.refresh()
	mod.panel.list.item_clicked.emit(0, Vector2.ZERO, MOUSE_BUTTON_LEFT)
	await frames(8)
	check("a click on a row goes there", near(player.global_position, Vector3(-30, 0, -5.5), 0.4), str(player.global_position))

	# refusals move nothing
	await put(start)
	for case in [["/tp 300 0 300", "No ground"], ["/tp 0 -100 0", "No ground"], ["/tp 50.0 0.0 50.0", "No room to stand"]]:
		mod.clip_set(case[0])
		await tap(KEY_F7)
		await frames(6)
		check("refused " + case[0], near(player.global_position, start, 0.3) and last_toast().begins_with(case[1]) and not mod.panel.is_open(), last_toast() + " @ " + str(player.global_position))
	mod.clip_set("")
	await tap(KEY_F7)
	mod.panel.line.text = "bank"
	mod.panel.refresh()
	await tap(KEY_ENTER)
	await frames(6)
	check("a place with no room: refused, the box stays", near(player.global_position, start, 0.3) and last_toast().begins_with("Brokhattan Savings Bank") and mod.panel.is_open(), last_toast())
	await tap(KEY_ESCAPE)

	# blockers
	mod.clip_set("/tp 10 0 10")
	for b in [["_dead", "You're down"], ["_vehicle", "Get out of the car"], ["_seat", "Stand up first"]]:
		player.set(b[0], true if b[0] == "_dead" else Node.new())
		await tap(KEY_F7)
		await frames(4)
		check("blocked: " + b[0], near(player.global_position, start, 0.3) and last_toast().begins_with(b[1]), last_toast())
		var v = player.get(b[0])
		if v is Node:
			v.free()
		player.set(b[0], false if b[0] == "_dead" else null)
	get_node(^"/root/Heists").running = true
	await tap(KEY_F7)
	await frames(4)
	check("blocked: a heist is running", near(player.global_position, start, 0.3) and last_toast().begins_with("Not during a job"), last_toast())
	get_node(^"/root/Heists").running = false
	var menu = load("res://scripts/juicy_window.gd").new()
	menu.window_id = &"inventory"
	add_child(menu)
	menu.open()
	await tap(KEY_F7)
	await frames(4)
	check("blocked: one of the game's menus is open", near(player.global_position, start, 0.3) and last_toast().begins_with("Close the game's menu"), last_toast())
	menu.close_immediate()
	ui.chat_composing = true
	var n_toasts: int = ui.toasts.size()
	await tap(KEY_F7)
	await frames(4)
	check("F7 while typing in chat: ignored", near(player.global_position, start, 0.3) and ui.toasts.size() == n_toasts and not mod.panel.is_open())
	ui.chat_composing = false

	# Copy where I stand
	await put(Vector3(12.34, 0.05, -7.66))
	await frames(10)
	await tap(KEY_F7)
	mod.panel.copy_button.pressed.emit()
	var here: Vector3 = player.global_position
	check("Copy where I stand: the clipboard holds your spot", mod.clip_get() == T.format_v(here), mod.clip_get() + " vs " + T.format_v(here))
	await tap(KEY_ESCAPE)

	# an interior: its floor has no collision until you're there
	await put(start)
	var inside = get_tree().current_scene.get_node(^"GameView/Viewport/World/Flat/Inside")
	check("(setup) the flat's floor is asleep while you're away", inside.process_mode == Node.PROCESS_MODE_DISABLED)
	mod.clip_set("/tp -60.0 3.0 -60.0")
	await tap(KEY_F7)
	await seconds(1.0)
	check("an upstairs interior: you stand on its floor (woken on arrival)", near(player.global_position, Vector3(-60, 3.0, -60), 0.3), str(player.global_position))

	# a landing that drops you: put back
	await put(start)
	mod.clip_set("/tp 0.0 40.0 100.0")
	await tap(KEY_F7)
	await frames(4)
	check("(setup) on the ledge", near(player.global_position, Vector3(0, 40, 100), 0.4), str(player.global_position))
	get_tree().current_scene.get_node(^"GameView/Viewport/World/Ledge").queue_free()
	await seconds(3.5)
	check("a landing that drops you: back where you stood", near(player.global_position, start, 0.5) and ui.toasts.any(func(t): return String(t[1]).begins_with("That landing dropped you")), str(player.global_position) + " " + last_toast())
	await tap(KEY_F10)
	check("after a failed landing F10 has nowhere to go", last_toast().begins_with("Nowhere to go back"), last_toast())

	await settings_card()
	if mod.get_parent().name == "HoodModLoader":
		await mods_window()


## The list players get (run.ps1 copies mod/GamesOMG's places.tsv and names.tsv to real/ beside the exe): every row reads, and
## in every language the game ships each place is found by the game's own name for it, shown in it, and still found in English.
func real_list(P) -> void:
	var dir := OS.get_executable_path().get_base_dir().path_join("real")
	var all: Array = P.load_file(dir.path_join("places.tsv"))
	var lines := 0
	for l in FileAccess.get_file_as_string(dir.path_join("places.tsv")).split("\n"):
		if not l.strip_edges().is_empty() and not l.begins_with("#"):
			lines += 1
	var ids := {}
	for p in all:
		ids[p["id"]] = true
	check("the real list: every row reads, no id twice", lines > 0 and all.size() == lines and ids.size() == lines, "%d lines, %d places, %d ids" % [lines, all.size(), ids.size()])
	var names := dir.path_join("names.tsv")
	var Lang = load("res://scripts/loc.gd")
	for loc in Lang.LOCALES:
		if loc == "en":
			continue
		var rows: Dictionary = P.load_names(names, loc)
		P.apply_names(all, rows)
		var local := 0
		var wrong: PackedStringArray = []
		for p in all:
			if String(p["local"]).is_empty() or p["local"] == p["name"]:
				continue
			local += 1
			for typed in [p["local"], p["name"]]:
				if not P.search(all, typed).any(func(q): return q["id"] == p["id"]):
					wrong.append("%s by '%s'" % [p["id"], typed])
			if not P.title(p).begins_with(p["local"]) or String(p["local"]).contains("\uFFFD") or String(p["local"]).contains("?"):
				wrong.append("%s shows '%s'" % [p["id"], P.title(p)])
		check("the real list in %s: the game's own names, each one found" % loc, local >= 20 and wrong.is_empty(), "%d names; %s" % [local, ", ".join(wrong.slice(0, 4))])
	for pair in [["ko_KR", "ko"], ["pl_PL", "pl"]]:
		var want: Dictionary = P.load_names(names, pair[1])
		check("the real list: %s reads the %s names" % pair, not want.is_empty() and P.load_names(names, pair[0]) == want)
	P.apply_names(all, {})
	# the words the box itself suggests must find something
	mod.panel.build()
	mod.panel.line.text = ""
	mod.panel.refresh()
	for word in (mod.panel.line.placeholder_text + " · " + mod.panel.status.text.trim_prefix("Try: ").get_slice(".", 0)).split(" · "):
		if not word.begins_with("/tp"):
			check("the real list: the box's own example '%s' finds a place" % word, not P.search(all, word).is_empty())


## The Mods window's SETTINGS card: two pickers, a change works at once and is kept in user://.
func settings_card() -> void:
	await put(Vector3(0, 0.05, 0))
	mod.clip_set("")
	var box := VBoxContainer.new()
	add_child(box)
	mod._mod_settings(box, null)
	var tp := box.find_child("Key_teleport", true, false) as OptionButton
	var bk := box.find_child("Key_back", true, false) as OptionButton
	check("settings: two key pickers showing F7 and F10", tp != null and bk != null and tp.text == "F7" and bk.text == "F10")
	var pick := func(b: OptionButton, name_of: String) -> void:
		for i in b.item_count:
			if b.get_item_text(i) == name_of:
				b.select(i)
				b.item_selected.emit(i)
				return
	pick.call(tp, "F9")
	await tap(KEY_F7)
	check("settings: after picking F9, F7 does nothing", not mod.panel.is_open())
	await tap(KEY_F9)
	check("settings: F9 opens the box", mod.panel.is_open())
	await tap(KEY_F9)
	pick.call(tp, "F10")
	check("settings: picking the other key's key swaps them", mod.key_tp == KEY_F10 and mod.key_back == KEY_F9 and bk.text == "F9", bk.text)
	mod.key_tp = KEY_F7
	mod.key_back = KEY_F8
	mod._load_config(mod.USER_KEYS)
	check("settings: kept in user:// and read back", mod.key_tp == KEY_F10 and mod.key_back == KEY_F9)
	mod.set_key("back", "F8")
	mod.set_key("teleport", "F7")
	mod.set_key("back", "F10")
	box.queue_free()


## Turned off and on while the game runs; and beside the other copy it stays quiet.
func mods_window() -> void:
	var loader: Node = mod.get_parent()
	loader.turn_off()
	await frames(6)
	await tap(KEY_F7)
	var left := get_tree().root.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("GamesOMG"))
	check("turned off: nothing of ours left on the root, no window open", left.is_empty() and ui.open_stack.is_empty(), str(left))
	loader.turn_on()
	await frames(80)
	mod = find_mod()
	mod.clip_set("")
	await tap(KEY_F7)
	check("turned on again: F7 opens the box", mod.panel.is_open())
	await tap(KEY_ESCAPE)
	var other := Node.new()
	other.name = "GamesOMGTeleport"
	get_tree().root.add_child(other)
	await frames(80)
	await tap(KEY_F7)
	check("the copy beside the exe is there too: this one stays quiet", not mod.panel.is_open())
	var box := VBoxContainer.new()
	add_child(box)
	mod._mod_settings(box, null)
	check("and its settings card says why", box.get_child_count() == 1 and (box.get_child(0) as Label).text.contains("beside HOOD.exe"))
	box.queue_free()
	other.free()
