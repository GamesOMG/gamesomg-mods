# The offline test driver: an autoload of the stand-in game. Waits for the mod (loaded the real way, override.cfg beside
# the exe), drives it with key events through Godot's own input path, checks where the player ends up, writes
# results.txt beside the exe and quits with the number of failures. Started again with --stage=<name> it only looks whether
# what the first start ticked is still there (results-<name>.txt): run.ps1 starts the game again as it is, after an update
# that replaced the mod's files, and with the mod installed the other way.
extends Node

var results: PackedStringArray = []
var fails := 0
var mod
var player
var ui
var stage := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_cmdline_user_args().has("--survey"):
		return                               # the survey drives itself and quits
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stage="):
			stage = a.get_slice("=", 1)
	for a in [["move_forward", KEY_W], ["move_back", KEY_S], ["move_left", KEY_A], ["move_right", KEY_D], ["ui_pause", KEY_ESCAPE], ["toggle_inventory", KEY_TAB]]:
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
	if stage.is_empty():
		await run()
	else:
		await ticks_after()
	results.append("%s: %d failed" % ["DONE", fails])
	var f := FileAccess.open(OS.get_executable_path().get_base_dir().path_join("results%s.txt" % ("" if stage.is_empty() else "-" + stage)), FileAccess.WRITE)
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
	check("places.tsv read", mod.places.size() == 6, str(mod.places.size()))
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
	await click(0, 200.0)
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

	await ticks()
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
	# a shop and the taxi stop in front of it have one name: a search says which is which, in every language
	for loc in Lang.LOCALES:
		var rows: Dictionary = P.load_names(names, loc)
		var heads: Array = P.load_headings(names, rows, all)
		P.apply_names(all, rows, heads)
		var seen := {}
		var same: PackedStringArray = []
		for p in all:
			var t: String = P.found_title(p)
			if seen.has(t) and seen[t] != p["layer"]:
				same.append(t)
			seen[t] = p["layer"]
		var twins: Array = all.filter(func(p): return p["id"] in ["taxi-hardware", "biz-hardware_downtown"]).map(func(p): return P.found_title(p))
		check("the real list in %s: no two headings have a row that reads the same in a search" % loc, same.is_empty() and twins.size() == 2 and twins[0].ends_with(" · Taxi stops") and twins[1].ends_with(" · Businesses"), "%s %s" % [same, twins])
	P.apply_names(all, {})


# --- the list, the ticks and the Found drawer

## A real mouse click on row i of the list, x pixels from its left edge.
func click(i: int, x: float, wait := 0.3) -> void:
	await seconds(wait)                    # the box takes two clicks within a quarter second for one
	var l: ItemList = mod.panel.list
	var at := Vector2(x, l.get_item_rect(i).get_center().y - l.get_v_scroll_bar().value)
	at = l.get_viewport().get_final_transform() * (l.get_global_transform_with_canvas() * at)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)
		await frames(2)


func keys() -> Array:
	return mod.panel.rows.map(func(r): return r["key"])


func text_of(row_key: String) -> String:
	var i: int = mod.panel.row_of(row_key)
	return mod.panel.list.get_item_text(i) if i >= 0 else "(no such row)"


func ticked(row_key: String) -> bool:
	var i: int = mod.panel.row_of(row_key)
	return i >= 0 and mod.panel.list.get_item_icon(i) == mod.panel._icon("checked", "CheckBox", mod.panel.rows[i]["in"])


func file_text() -> String:
	return FileAccess.get_file_as_string("user://gamesomg_teleport_found.txt")


func write_file(bytes: PackedByteArray) -> void:
	var f := FileAccess.open("user://gamesomg_teleport_found.txt", FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func box(text := "") -> void:
	if mod.panel.is_open():
		await tap(KEY_ESCAPE)
	mod.clip_set("")
	await tap(KEY_F7)
	if not text.is_empty():
		mod.panel.line.text = text
		mod.panel.refresh()


func ticks() -> void:
	var save := get_node(^"/root/SaveGame")
	var net := get_node(^"/root/Net")
	var start := Vector3(0, 0.05, 0)
	await put(start)
	get_tree().root.size = Vector2i(2560, 1440)      # HOOD draws its 1280 x 720 of windows on any screen, so the clicks go through a scale
	await frames(4)
	check("(setup) a 2560 x 1440 screen: the windows are drawn at twice their size", get_tree().root.get_final_transform().get_scale().is_equal_approx(Vector2(2, 2)), str(get_tree().root.get_final_transform()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://saves"))
	for n in [2, 3]:
		var s := FileAccess.open(save.slot_path(n), FileAccess.WRITE)
		s.store_string("{\"slot\": %d}" % n)
		s.close()
	var top := ["layer:property", "layer:taxi", "layer:shop"]

	# no file yet: the whole list, folded
	check("list: no file with ticks yet", not FileAccess.file_exists("user://gamesomg_teleport_found.txt"))
	await box()
	check("list: nothing typed = the map's headings in the map's order, folded, no Found drawer", keys() == top and mod.panel.shown.is_empty(), str(keys()))
	check("list: each heading has its found / all count", text_of("layer:taxi") == "Taxi stops   ·   0 / 4 found" and text_of("layer:property") == "Properties   ·   0 / 1 found", text_of("layer:taxi"))
	check("list: nothing is picked until you pick", mod.panel.picked() == -1)
	await tap(KEY_ENTER)
	check("list: Enter with nothing picked does nothing", mod.panel.is_open() and keys() == top)
	await tap(KEY_DOWN)
	await tap(KEY_DOWN)
	check("keys: down twice = the second heading", mod.panel.picked() == 1 and mod.panel.status.text == "Enter: open Taxi stops", mod.panel.status.text)
	await tap(KEY_ENTER)
	check("keys: Enter opens it, its places in the list's order, and goes nowhere", keys() == ["layer:property", "layer:taxi", "t-hardware", "t-pizzeria", "t-quay", "t-trash", "layer:shop"]
		and mod.panel.is_open() and near(player.global_position, start, 0.3), str(keys()))
	check("list: every place has an empty tick box", ["t-hardware", "t-pizzeria", "t-quay", "t-trash"].all(func(k): return not ticked(k) and mod.panel.list.get_item_icon(mod.panel.row_of(k)) != null))

	var arrow := func(k: String) -> Texture2D: return mod.panel.list.get_item_icon(mod.panel.row_of(k))
	check("list: the fold arrows are there, open and closed differ", arrow.call("layer:taxi") != null and arrow.call("layer:shop") != null and arrow.call("layer:taxi") != arrow.call("layer:shop")
		and not arrow.call("layer:shop").get_image().is_invisible())

	# a tick by key
	await tap(KEY_DOWN)
	await tap(KEY_DOWN)
	await tap(KEY_TAB)
	check("Tab ticks the picked place: it leaves the list at once", keys() == ["layer:property", "layer:taxi", "t-hardware", "t-quay", "t-trash", "layer:shop", "found"], str(keys()))
	check("the counts follow: 1 / 4 found, and 1 in the drawer", text_of("layer:taxi") == "Taxi stops   ·   1 / 4 found" and text_of("found") == "Found   ·   1", text_of("layer:taxi") + " | " + text_of("found"))
	check("the box says what it did", mod.panel.status.text.begins_with("Found: Midtown Pizzeria."), mod.panel.status.text)
	check("the next place is picked", mod.panel.rows[mod.panel.picked()]["key"] == "t-quay")
	check("Tab never reaches the game (its inventory key)", ui.inventory_opened == 0)
	check("the tick is in the file, under this save's slot", file_text().contains("\nslot_2\tt-pizzeria\n") , file_text())

	# a tick by mouse
	await click(mod.panel.row_of("t-hardware"), 20.0)
	check("a click on the tick box ticks and goes nowhere", keys() == ["layer:property", "layer:taxi", "t-quay", "t-trash", "layer:shop", "found"] and mod.panel.is_open()
		and near(player.global_position, start, 0.3), str(keys()))
	await click(mod.panel.row_of("t-quay"), 20.0, 0.0)
	check("the second half of a double click does not tick the next place", mod.panel.row_of("t-quay") >= 0 and not mod.found.has("t-quay"))
	await type_text("q")
	check("after a click the line still has the keyboard", mod.panel.line.text == "q", mod.panel.line.text)
	mod.panel.line.text = ""
	mod.panel.refresh()

	# the drawer
	await click(mod.panel.row_of("found"), 100.0)
	check("a click opens the drawer: the same heading, only that one, the places in the list's order", keys() == ["layer:property", "layer:taxi", "t-quay", "t-trash", "layer:shop",
		"found", "found:taxi", "t-hardware", "t-pizzeria"], str(keys()))
	check("in the drawer their boxes are ticked", ticked("t-hardware") and ticked("t-pizzeria") and text_of("found:taxi") == "Taxi stops   ·   2", text_of("found:taxi"))
	check("the tick box is under the mouse there too (two steps in)", mod.panel.tick_edge(mod.panel.row_of("t-hardware")) > mod.panel.tick_edge(mod.panel.row_of("t-quay")) + 10.0)
	await click(mod.panel.row_of("t-hardware"), mod.panel.tick_edge(mod.panel.row_of("t-hardware")) - 8.0)
	check("unticked: back in its old spot, first of its heading", keys() == ["layer:property", "layer:taxi", "t-hardware", "t-quay", "t-trash", "layer:shop", "found", "found:taxi", "t-pizzeria"], str(keys()))
	check("unticked: the counts and the file follow", text_of("layer:taxi") == "Taxi stops   ·   1 / 4 found" and text_of("found") == "Found   ·   1" and not file_text().contains("t-hardware"), text_of("layer:taxi"))

	# a heading with nothing left; search and the drawer
	await box("bank")
	await tap(KEY_TAB)
	check("a tick in a search: the place moves to Found there, still picked", keys() == ["found", "s-bank"] and mod.panel.rows[mod.panel.picked()]["key"] == "s-bank", str(keys()))
	await box()
	check("every place of a heading ticked: the heading is gone", mod.panel.row_of("layer:shop") == -1 and keys().has("layer:property"), str(keys()))
	check("the drawer is shut again each time the box opens", keys().back() == "found" and text_of("found") == "Found   ·   2", str(keys()))
	await tap(KEY_PAGEDOWN)
	await tap(KEY_ENTER)
	check("keys: Page Down = the last row, Enter opens the drawer: only the headings it holds", keys().slice(keys().find("found")) == ["found", "found:taxi", "t-pizzeria", "found:shop", "s-bank"], str(keys()))
	await box("taxi")
	check("a search finds both: the ones left first, then the drawer with the ticked one", keys() == ["t-hardware", "t-quay", "t-trash", "found", "t-pizzeria"] and mod.panel.picked() == 0, str(keys()))
	await box("taxi midtown")
	check("a search that only matches a ticked place picks it", keys() == ["found", "t-pizzeria"] and mod.panel.picked() == 1 and mod.panel.shown.size() == 1, str(keys()))
	await tap(KEY_ENTER)
	await frames(10)
	check("Enter goes to a place in the drawer", near(player.global_position, Vector3(150, 0.0, 18), 0.4) and not mod.panel.is_open(), str(player.global_position))
	await tap(KEY_F10)
	await box("quay")
	await tap(KEY_ENTER)
	await frames(6)
	await box()
	check("back in the box the place you just went to is picked, ready for Tab", mod.panel.picked() >= 0 and mod.panel.rows[mod.panel.picked()]["key"] == "t-quay", str(mod.panel.picked()))
	await put(start)

	# headings in your language where there is a word
	TranslationServer.set_locale("de")
	await box()
	check("headings: German where the data has the word, English where it hasn't", text_of("layer:taxi").begins_with("Taxistände   ·") and text_of("layer:property").begins_with("Properties   ·"), text_of("layer:taxi"))
	mod.panel.line.text = "taxist"
	mod.panel.refresh()
	check("headings: the German word finds its places", mod.panel.shown.size() == 4, str(mod.panel.shown.size()))
	TranslationServer.set_locale("en")
	await box()
	check("headings: English again, still open where you left them", text_of("layer:taxi").begins_with("Taxi stops") and mod.panel.row_of("t-quay") > 0)

	# one list per save slot
	save.slot_index = 3
	await box()
	check("another save slot: nothing ticked there", mod.found.list == "slot_3" and text_of("layer:taxi") == "Taxi stops   ·   0 / 4 found" and mod.panel.row_of("found") == -1, mod.found.list)
	await box("trash")
	await tap(KEY_TAB)
	net.host = false
	await box()
	check("a friend's game: its own list", mod.found.list == "other" and mod.found.ids.is_empty(), mod.found.list)
	await box("trash")
	await tap(KEY_TAB)
	net.host = true
	save.enabled = false
	check("saving off: not one of your saves", mod.tick_list() == "other")
	save.enabled = true
	save.slot_index = 2
	await box()
	check("back in the first slot: its own ticks", mod.found.ids.keys() == ["s-bank", "t-pizzeria"], str(mod.found.ids.keys()))
	var lists := "\nother\tt-trash\nslot_2\ts-bank\nslot_2\tt-pizzeria\nslot_3\tt-trash\n"
	check("the file has all three lists", file_text().ends_with(lists), file_text())
	await tap(KEY_ESCAPE)

	# a new game in a slot that had ticks
	save.slot_index = 3
	save._loaded_from_disk = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.slot_path(3)))
	await seconds(0.3)
	var quick := FileAccess.open(save.slot_path(3), FileAccess.WRITE)
	quick.store_string("{}")
	quick.close()
	await seconds(2.2)
	check("a save file gone for an instant (the game writing it): the ticks stay", file_text().contains("slot_3\tt-trash"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.slot_path(3)))
	await seconds(3.2)
	check("a new game in the slot: its ticks start empty, the other lists stay", not file_text().contains("slot_3") and file_text().contains("slot_2\tt-pizzeria") and file_text().contains("other\tt-trash"), file_text())
	await box("quay")
	await tap(KEY_TAB)
	await tap(KEY_ESCAPE)
	await seconds(3.2)
	check("what you tick before its first save stays", file_text().contains("slot_3\tt-quay"))
	# the next one in that slot writes its first save at once, as HOOD did on 2026-12-13
	var hood_net = get_node(^"/root/Net")
	save._loaded_from_disk = true
	hood_net.session_started.emit()
	check("loading a save: its ticks stay", file_text().contains("slot_3\tt-quay"))
	save._loaded_from_disk = false
	hood_net.session_started.emit()
	var first_save := FileAccess.open(save.slot_path(3), FileAccess.WRITE)
	first_save.store_string("{}")
	first_save.close()
	await seconds(2.2)
	check("a new game that saves at once starts empty too", not file_text().contains("slot_3") and file_text().contains("slot_2\tt-pizzeria"), file_text())
	await box("quay")
	await tap(KEY_TAB)                     # the later starts look for this one
	await tap(KEY_ESCAPE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.slot_path(3)))
	save._loaded_from_disk = true
	save.slot_index = 2

	# a place that isn't in the list any more, and damage
	write_file((file_text() + "slot_2\tgang-KastelHqFront\n").to_utf8_buffer())
	await box()
	check("a tick for a place that's gone: not shown, not counted", text_of("found") == "Found   ·   2" and text_of("layer:taxi") == "Taxi stops   ·   1 / 4 found", text_of("found"))
	await box("flat")
	await tap(KEY_TAB)
	await tap(KEY_TAB)
	check("and it stays in the file", file_text().contains("slot_2\tgang-KastelHqFront\n") and not file_text().contains("p-flat"), file_text())
	var good := file_text()
	var junk := PackedByteArray([0, 255, 254, 10, 9, 9, 10, 200, 13, 10])
	junk.append_array("slot_2\nslot_2\t\n\tt-quay\nslot_x\tt-quay\nslot_2\tt quay\nslot_2\tt-quay\textra\nslot_2\tt-trash\r\nslot_2\tt-har".to_utf8_buffer())
	for case in [["empty", PackedByteArray()], ["damaged", junk], ["cut off in the middle", good.to_utf8_buffer().slice(0, good.length() - 12)]]:
		write_file(case[1])
		await box()
		var want: Array = {"empty": [], "damaged": ["t-har", "t-trash"], "cut off in the middle": ["gang-KastelHqFront", "s-bank", "t-pizzeria"]}[case[0]]
		var got: Array = mod.found.ids.keys()
		got.sort()
		check("%s file: the box opens, the sound lines count and the others don't" % case[0], mod.panel.is_open() and got == want, str(got))
		await box("quay")
		await tap(KEY_TAB)
		check("%s file: ticking works and leaves a sound file" % case[0], file_text().begins_with("# GamesOMG Teleport") and file_text().contains("slot_2\tt-quay\n") and not file_text().contains("?"), file_text())
	await tap(KEY_ESCAPE)

	# a file something else holds open (run.ps1 does): nothing is written over it
	var F = load((mod.get_script() as Script).resource_path.get_base_dir() + "/found.gd")
	if FileAccess.file_exists("user://locked.txt"):
		var locked = F.new()
		locked.path = "user://locked.txt"
		check("a file that can't be opened: the tick says it wasn't written, and counts for now", locked.read() == null and not locked.put("t-quay", true) and locked.has("t-quay"))
		var was = mod.found
		mod.found = locked
		locked.use("slot_2")
		await tap(KEY_F7)
		mod.found.path = "user://locked.txt"
		mod.panel.line.text = "trash"
		mod.panel.refresh()
		await tap(KEY_TAB)
		check("and the box says so", mod.panel.status.text.contains("can't be written"), mod.panel.status.text)
		await tap(KEY_ESCAPE)
		mod.found = was
	await real_drawer()
	write_file(good.to_utf8_buffer())           # what the next starts look for
	check("the game's saves were never touched", FileAccess.get_file_as_string(save.slot_path(2)) == "{\"slot\": 2}" and DirAccess.get_files_at("user://saves") == PackedStringArray(["slot_2.json"]), str(DirAccess.get_files_at("user://saves")))
	await put(start)


## The list players get, in the box: every heading fits, every place ticked one by one with Tab ends in the drawer and the
## list above is empty, unticked one by one it is the list it was.
func real_drawer() -> void:
	var was := [mod.places, mod.headings]
	var P = load((mod.get_script() as Script).resource_path.get_base_dir() + "/places.gd")
	var dir := OS.get_executable_path().get_base_dir().path_join("real")
	var all: Array = P.load_file(dir.path_join("places.tsv"))
	mod.headings = P.load_headings(dir.path_join("names.tsv"), {}, all)
	P.apply_names(all, {}, mod.headings)
	mod.places = all
	get_node(^"/root/SaveGame").slot_index = 4
	mod.panel._open = {}
	await box()
	var folded := keys()
	var l: ItemList = mod.panel.list
	check("the real list: its headings are the map's, %d of them, and their counts add up" % folded.size(), folded.size() == mod.headings.size()
		and all.size() == mod.panel.rows.map(func(r): return int(String(r["count"]).get_slice("/ ", 1))).reduce(func(a, b): return a + b, 0), str(folded))
	results.append("the box is %s; %d rows of %.0f px in a list of %.0f px" % [mod.panel.win.get_node(^"Panel").size, l.item_count, l.get_item_rect(1).position.y - l.get_item_rect(0).position.y, l.size.y])
	check("the real list: the box fits the game's 1280 x 720 screen", mod.panel.win.get_node(^"Panel").size.y < 700.0, str(mod.panel.win.get_node(^"Panel").size))
	var order: Array = []
	for h in mod.headings:
		mod.panel._open[h[0]] = true
	mod.panel.refresh()
	order = keys()
	var places_only := order.filter(func(k): return not k.contains(":"))
	check("the real list: every place is there once, under its heading", places_only.size() == all.size() and mod.panel.shown.size() == all.size())
	mod.panel._pick(1)
	var t0 := Time.get_ticks_msec()
	var bad := ""
	for i in all.size():
		var r: Dictionary = mod.panel.rows[mod.panel.picked()]
		if not r.has("place"):
			bad = "tick %d is on %s" % [i, r["key"]]
			mod.panel.move(1)
		mod.panel.tick()
	check("the real list: Tab after Tab ticks it all, the next place always picked", mod.found.ids.size() == all.size(), bad + " %d ticked" % mod.found.ids.size())
	results.append("%d ticks written in %d ms" % [all.size(), Time.get_ticks_msec() - t0])
	check("the real list: all found = only the drawer is left", keys() == ["found"] and text_of("found") == "Found   ·   %d" % all.size(), str(keys().slice(0, 5)))
	mod.panel._pick(0)
	await tap(KEY_ENTER)
	check("the real list: the drawer holds the same headings and places in the same order", keys().slice(1).map(func(k): return k.replace("found:", "layer:")) == order)
	await frames(4)
	var bar := l.get_v_scroll_bar()
	check("the real list: opened, the drawer starts at the top of the view", bar.value < 1.0 and bar.max_value > bar.page, "%s of %s, page %s" % [bar.value, bar.max_value, bar.page])
	mod.panel._pick(l.item_count - 1)
	await frames(4)
	check("the real list: the picked row is scrolled into view", absf(bar.value + bar.page - bar.max_value) < 12.0, "%s of %s, page %s" % [bar.value, bar.max_value, bar.page])
	for id in places_only:
		mod.panel.tick(mod.panel.row_of(id))
	check("the real list: all unticked = the list as it was", keys() == order and mod.found.ids.is_empty())
	await tap(KEY_ESCAPE)
	mod.panel._open = {}
	mod.places = was[0]
	mod.headings = was[1]
	get_node(^"/root/SaveGame").slot_index = 2


## A later start of the game (run.ps1 -> --stage=...): the first one's ticks.
func ticks_after() -> void:
	check("%s: the mod loaded" % stage, mod != null)
	if mod == null:
		return
	results.append("loaded from " + (mod.get_script() as Script).resource_path.get_base_dir())
	await box()
	check("%s: the ticks are still there" % stage, keys() == ["layer:property", "layer:taxi", "found"] and text_of("layer:taxi") == "Taxi stops   ·   1 / 4 found" and text_of("found") == "Found   ·   2", str(keys()) + file_text())
	await tap(KEY_UP)
	await tap(KEY_ENTER)
	check("%s: and in the drawer" % stage, keys().slice(2) == ["found", "found:taxi", "t-pizzeria", "found:shop", "s-bank"], str(keys()))
	get_node(^"/root/SaveGame").slot_index = 3
	await box("quay")
	check("%s: the other slot's too" % stage, keys() == ["found", "t-quay"], str(keys()))
	if FileAccess.file_exists("user://locked.txt"):
		check("%s: the file that was held open is as it was" % stage, FileAccess.get_file_as_string("user://locked.txt") == "slot_2\ts-bank\n")
	await tap(KEY_ESCAPE)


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
