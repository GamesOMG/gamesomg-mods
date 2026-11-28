# extras.gd: a second in-game sitting for the HOOD map (2026-11-28). TEST BUILD ONLY: never in a release zip.
# Loaded by survey/override-extras.cfg as the only autoload. It reads what the map couldn't read from the files:
#   1. ONE real save: picks an EMPTY slot (never touches a slot that exists), starts the game's own solo mode with saving
#      ON, saves once the city is up (save-first.json = a genuine first save) and copies it to the out folder;
#   2. the Mission Planner as a new player sees it (hub, REAL ESTATE locked or not), then with every unlock on:
#      REAL ESTATE > GARAGES with Industrial Park Workshop picked, its BUY dialog, and SHOPS with a business picked and its
#      BUY dialog: a frame of each and every visible text in the window (<name>.png + <name>.txt);
#   3. what a business's income means: buys one (family bank topped up), reads the shop's status line again, then times
#      the shop's pot against the game clock;
#   4. saves again (save-after-buy.json: an owned business and unlocks, for the Load-your-save reader), then DELETES the
#      test slot, checks the file is gone and turns saving off before quitting (the game saves on a close request).
# Everything lands in survey.cfg's out folder (extras-log.txt is called survey-log.txt so sitting.sh's hang watch works).
extends Node

const TEST_SLOT_NAME := "GamesOMG test"
const WORKSHOP := &"garage_quay_large"
const SHOP_PICKS := [&"grocery_terrace", &"bodega", &"clothing_terrace", &"hardware_downtown", &"furniture_downtown"]

var out := ""
var ui
var log_f: FileAccess
var t0 := 0
var passes := 0
var fails := 0
var slot := 0
var save_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	t0 = Time.get_ticks_msec()
	var dir := (get_script() as Script).resource_path.get_base_dir()
	var cf := ConfigFile.new()
	cf.load(dir.path_join("survey.cfg"))
	out = String(cf.get_value("survey", "out", "")).replace("\\", "/")
	if out.is_empty():
		push_error("[GamesOMG Extras] no out folder in survey.cfg")
		return
	DirAccess.make_dir_recursive_absolute(out.path_join("shots"))
	log_f = FileAccess.open(out.path_join("survey-log.txt"), FileAccess.WRITE)
	AudioServer.set_bus_mute(0, true)
	note("extras start, HOOD %s, Godot %s" % [ProjectSettings.get_setting("application/config/version", "?"), Engine.get_version_info().string])
	_run.call_deferred()


func stamp() -> String:
	var t := Time.get_time_dict_from_system()
	return "%02d:%02d:%02d" % [t.hour, t.minute, t.second]


func note(s: String) -> void:
	var line := stamp() + " " + s
	print("[GamesOMG Extras] " + line)
	if log_f != null:
		log_f.store_line(line)
		log_f.flush()


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
	note(("PASS " if ok else "FAIL ") + name + ("" if detail.is_empty() else ": " + detail))


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout


func player():
	return get_tree().get_first_node_in_group(&"local_player")


func vitals(p) -> String:
	if p == null or not is_instance_valid(p):
		return "hp=? dead=? downed=? ragdoll=?"
	return "hp=%.0f/%.0f dead=%s downed=%s ragdoll=%s" % [float(p.get("health")), float(p.get("max_health")),
		str(p.get("_dead")), str(p.get("_downed")), str(p.call("is_ragdolling") if p.has_method("is_ragdolling") else "?")]


func _find_script(n: Node, cls: String):
	if _script_named(n, cls):
		return n
	for c in n.get_children():
		var hit = _find_script(c, cls)
		if hit != null:
			return hit
	return null


func _script_named(n: Node, cls: String) -> bool:
	var s = n.get_script()
	return s != null and s is Script and (s as Script).get_global_name() == cls


## One frame of the whole window (the UI included) and every visible text of `root` into <name>.png / <name>.txt.
func capture(name: String, root: Node) -> void:
	await wait(1.2)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out.path_join("shots").path_join(name + ".png"))
	var acc := PackedStringArray()
	if root != null:
		_texts(root, acc)
	var f := FileAccess.open(out.path_join("shots").path_join(name + ".txt"), FileAccess.WRITE)
	f.store_string("\n".join(acc) + "\n")
	f.close()
	note("captured %s: %d texts" % [name, acc.size()])


func _texts(n: Node, acc: PackedStringArray) -> void:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return
	var t := ""
	if n is RichTextLabel:
		t = (n as RichTextLabel).get_parsed_text()
	elif n is Label or n is Button or n is LineEdit:
		t = String(n.get("text"))
	t = t.strip_edges()
	if not t.is_empty():
		acc.append(t.replace("\n", " / "))
	for c in n.get_children():
		_texts(c, acc)


func _run() -> void:
	ui = get_node_or_null(^"/root/UIManager")
	var save = get_node_or_null(^"/root/SaveGame")
	if ui == null or save == null:
		check("the game's UIManager and SaveGame are there", false)
		await finish()
		return
	if not await into_city(save):
		await finish()
		return
	await first_save(save)
	await planner_reads()
	await second_save(save)
	await delete_test_save(save)
	await finish()


## Boot intro → main menu → an EMPTY slot → the game's solo mode with saving ON → the city.
func into_city(save) -> bool:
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
		var tut = ui.find_window(&"tutorial")
		if tut != null and tut.is_open:
			tut.call("close")
			note("closed the tutorial card")
		# a brand-new slot opens the game's character creator: keep a frame of it, then press its own CONFIRM (the
		# default look; the window's _on_confirm is what the button calls, and it retries while the player is waking up)
		var cc = ui.find_window(&"character_creator")
		if started and cc != null and cc.is_open:
			if not seen.has("cc-shot"):
				seen["cc-shot"] = true
				await wait(2.0)
				await capture("00-character-creator", cc)
			cc.call("_on_confirm")
			await wait(1.0)
			if not cc.is_open:
				note("character creator: CONFIRM pressed (the default look), window closed")
		var menu = ui.find_window(&"main_menu")
		if not started and menu != null and menu.is_open:
			# never write into a slot that exists: take the highest empty one
			var slots: Array = save.call("list_slots")
			for i in range(slots.size(), 0, -1):
				if not FileAccess.file_exists(String(save.call("slot_path", i))):
					slot = i
					break
			note("slots before: " + JSON.stringify(slots))
			if slot == 0:
				check("an empty save slot to test in", false, "all taken: no save made")
				return false
			var ok_slot: bool = save.call("select_slot", slot, TEST_SLOT_NAME, false)
			save_path = String(save.path)
			save.enabled = true
			check("slot %d picked (empty), saving ON, the menu's remembered slot untouched" % slot, ok_slot, save_path)
			var net = get_node(^"/root/Net")
			var ok: bool = net.play_solo(TEST_SLOT_NAME)
			started = true
			note("main menu up %.0f s after launch: Net.play_solo -> %s" % [(Time.get_ticks_msec() - t0) / 1000.0, str(ok)])
			if not ok:
				check("solo game started", false, String(net.last_error))
				return false
		var p = player()
		if started and p != null and ui.gameplay_active and ui.gameplay_has_focus() and p.is_on_floor():
			await wait(3.0)
			p = player()
			note("in the city %.0f s after launch, %s" % [(Time.get_ticks_msec() - t0) / 1000.0, vitals(p)])
			await capture("01-city", null)
			return true
		await wait(0.25)
	check("got into the city within 5 min", false, "windows seen: " + ", ".join(seen.keys()))
	await capture("01-stuck", null)
	return false


func _wait_written(save) -> void:
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until:
		if not bool(save.call("_write_busy")) and FileAccess.file_exists(save_path):
			return
		await wait(0.25)


func _copy_save(as_name: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(save_path)
	var f := FileAccess.open(out.path_join(as_name), FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var data = JSON.parse_string(text)
	var keys := PackedStringArray()
	if data is Dictionary:
		for k in data:
			var v = data[k]
			if v is Dictionary:
				keys.append("%s: {%s}" % [k, ", ".join(PackedStringArray((v as Dictionary).keys().map(func(x): return str(x))))])
			elif v is Array:
				keys.append("%s: [%d]" % [k, (v as Array).size()])
			else:
				keys.append("%s: %s" % [k, str(v).left(80)])
	var kf := FileAccess.open(out.path_join(as_name.get_basename() + "-keys.txt"), FileAccess.WRITE)
	kf.store_string("\n".join(keys) + "\n")
	kf.close()
	note("%s: %d bytes, top level: %s" % [as_name, text.length(), ", ".join(PackedStringArray((data as Dictionary).keys().map(func(x): return str(x)))) if data is Dictionary else "NOT JSON"])
	return data if data is Dictionary else {}


func first_save(save) -> void:
	var ok: bool = save.call("save_now")
	await _wait_written(save)
	check("the game's own save_now() wrote %s" % save_path, ok and FileAccess.file_exists(save_path))
	if FileAccess.file_exists(save_path):
		var d := _copy_save("save-first.json")
		check("the first save is plain JSON", not d.is_empty())
		note("save: local player %s, name '%s'" % [String(save.call("account_id_for", 1)), String(save.call("player_display_name", "local"))])


func planner_reads() -> void:
	var w = ui.find_window(&"mission_planner")
	var how := "UIManager.find_window"
	if w == null:
		w = _find_script(get_tree().root, "MissionPlannerWindow")
		how = "the scene tree"
	if w == null:
		var pause = ui.find_window(&"pause")
		var ps = load("res://scenes/ui/mission_planner_window.tscn")
		if pause != null and ps is PackedScene:
			w = (ps as PackedScene).instantiate()
			pause.get_parent().add_child(w)
			await wait(0.5)
			how = "made from the game's own scene beside the pause window"
	check("the Mission Planner window (%s)" % how, w != null)
	if w == null:
		return
	w.call("open")
	await wait(1.5)
	await capture("02-planner-hub", w)
	var unlocks = get_node_or_null(^"/root/Unlocks")
	var locked := String(w.call("_tile_lock_reason", &"realestate"))
	note("REAL ESTATE on a new save: " + ("locked: " + locked if not locked.is_empty() else "open"))
	if not locked.is_empty():
		w.call("_tile_pressed", &"realestate")
		await capture("03-realestate-locked", w)
	# every unlock on and the family bank topped up: a throwaway test save, deleted before the game quits
	unlocks.call("dev_unlock_all")
	get_node(^"/root/GameState").call("bank_add", 40000, false)
	await wait(0.5)
	w.call("refresh_tile_locks", false)
	note("every unlock on, family bank %s: REAL ESTATE now %s" % [str(get_node(^"/root/GameState").call("bank_balance")),
		"open" if String(w.call("_tile_lock_reason", &"realestate")).is_empty() else "still locked"])
	w.call("_tile_pressed", &"realestate")
	await wait(1.0)
	w.call("_set_estate_tab", &"garages")
	w.call("_select_estate", WORKSHOP)
	await capture("04-realestate-garages-workshop", w)
	w.call("_ask_buy", WORKSHOP, &"garage")
	await capture("05-buy-workshop-dialog", w)
	w.call("_close_confirm")
	await wait(0.5)
	# the shops: a business the player can buy, its status line, its BUY dialog
	var turf = get_node(^"/root/Turf")
	var gs = get_node(^"/root/GameState")
	var tc = load("res://scripts/turf/turf_catalog.gd")   # class_name TurfCatalog: static, not an autoload
	var shop := &""
	for id in SHOP_PICKS:
		if bool(turf.call("on_map", id)) and String(turf.call("shop_owner", id)) != "kastel" and String(turf.call("buy_blocker", id)).is_empty():
			shop = id
			break
	if shop == &"":
		for id in SHOP_PICKS:
			if bool(turf.call("on_map", id)):
				note("%s: owner %s, buy blocker '%s'" % [id, String(turf.call("shop_owner", id)), String(turf.call("buy_blocker", id))])
	w.call("_set_estate_tab", &"shops")
	if shop != &"":
		w.call("_select_estate", shop)
	await capture("06-realestate-shops", w)
	if shop == &"":
		check("a business to buy", false)
		return
	var row: Dictionary = tc.business(shop) if tc != null else {}
	w.call("_ask_buy", shop, &"shop")
	await capture("07-buy-shop-dialog", w)
	w.call("_close_confirm")
	await wait(0.5)
	var why := String(turf.call("try_buy_business", shop))
	check("bought %s (family bank topped up for the test)" % shop, why.is_empty(), why)
	w.call("_refresh_estate")
	w.call("_select_estate", shop)
	await capture("08-realestate-shops-owned", w)
	note("%s: catalog income %s, shop_rate now %s, owner %s, bought %s" % [shop, str(row.get("income", "?")), str(turf.call("shop_rate", shop)), String(turf.call("shop_owner", shop)), str(turf.call("shop_bought", shop))])
	# the pot against the game clock
	var shops: Dictionary = turf.get("_shops")
	var c0: float = gs.call("clock")
	var p0 := float((shops[String(shop)] as Dictionary).get("pot", 0.0))
	var r0 := Time.get_ticks_msec()
	await wait(75.0)
	shops = turf.get("_shops")
	var c1: float = gs.call("clock")
	var p1 := float((shops[String(shop)] as Dictionary).get("pot", 0.0))
	var hours := (c1 - c0) * 24.0
	var rate := (p1 - p0) / hours if hours > 0.0 else -1.0
	note("pot timing: %.1f real s = %.2f game hours (game clock %.4f -> %.4f days); pot %.2f -> %.2f = %.2f per game hour" % [(Time.get_ticks_msec() - r0) / 1000.0, hours, c0, c1, p0, p1, rate])
	check("the pot fills at the status line's rate per GAME hour", absf(rate - float(turf.call("shop_rate", shop))) < 0.6, "%.2f vs %s" % [rate, str(turf.call("shop_rate", shop))])
	w.call("_refresh_estate")
	w.call("_select_estate", shop)
	await capture("09-realestate-shops-after-75s", w)
	w.call("close")
	await wait(0.8)


func second_save(save) -> void:
	var ok: bool = save.call("save_now")
	await _wait_written(save)
	check("second save written", ok and FileAccess.file_exists(save_path))
	if FileAccess.file_exists(save_path):
		_copy_save("save-after-buy.json")


func delete_test_save(save) -> void:
	save.call("delete_slot", slot)
	for extra in [save_path + ".tmp", save_path + ".bak"]:
		if FileAccess.file_exists(extra):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(extra))
			note("removed " + extra)
	save.enabled = false
	check("test slot %d deleted, saving OFF before quitting" % slot, not FileAccess.file_exists(save_path) and not bool(save.enabled))
	var left := PackedStringArray()
	var d := DirAccess.open("user://saves")
	if d != null:
		for f in d.get_files():
			left.append(f)
	note("user://saves now holds: " + (", ".join(left) if not left.is_empty() else "nothing"))
	note("slots after: " + JSON.stringify(save.call("list_slots")))


func finish() -> void:
	note("DONE: %d pass, %d fail" % [passes, fails])
	var f := FileAccess.open(out.path_join("DONE"), FileAccess.WRITE)
	f.store_line(stamp() + " %d pass, %d fail" % [passes, fails])
	f.close()
	if log_f != null:
		log_f.close()
	await wait(1.0)
	get_tree().quit()
