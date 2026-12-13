# GamesOMG Teleport for HOOD. Loaded by the override.cfg beside HOOD.exe as an autoload:
#   [autoload]
#   GamesOMGTeleport="*res://GamesOMG/teleport.gd"
# Godot reads override.cfg beside the exe after the game's own settings, and a res:// path that isn't in HOOD.pck is read
# from the folder the exe is in (this export template sets the working folder to the exe's folder at start). So this
# folder sits beside HOOD.exe and nothing of the game's is changed. Delete override.cfg and this folder to uninstall.
# The Steam Workshop version is this same code: HOOD's own mod loader starts this script as the entry of mod.json
# (workshop/mod.json), from res://mods/gamesomg_teleport/. Only there does the game call _mod_settings (the SETTINGS card).
#
# F7: a /tp line on the clipboard (the map's Copy Teleport Command) = straight there. None, or you're already standing
# there = the box: paste a line, type a place or open a heading, Enter goes. F10: back to where you stood before; again
# swaps back. A place you tick in the box moves to its Found drawer (found.gd keeps the ticks, per save slot).
extends Node

const VERSION := "0.2.0"
const Places = preload("places.gd")
const TpLine = preload("tp_line.gd")
const Mover = preload("mover.gd")
const BoxPanel = preload("panel.gd")
const Found = preload("found.gd")
const Keys = preload("keys.gd")
const USER_KEYS := "user://gamesomg_teleport.cfg"      # keys picked in the Mods window: a Workshop update never touches it
const KEY_CHOICES := ["F5", "F6", "F7", "F8", "F9", "F10", "F11", "Home", "End", "Insert"]   # none of these is bound by HOOD

var key_tp := KEY_F7
var key_back := KEY_F10
var places: Array = []
var headings: Array = []              # [[layer id, heading], ...] as the box shows them
var mover
var panel
var found                             # the ticks of the save you're playing
var _new_slot := ""                   # a slot whose save isn't on disk yet, since when, and whether its old ticks are gone
var _new_since := 0
var _new_done := false
var keys: Node                        # the listener at the end of the root: sees a key before the game does
var _last_key_frame := -1
var _clip := ""                      # headless runs (the tests) have no clipboard: this stands in
var _dir := ""
var _names_locale := "?"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dir = (get_script() as Script).resource_path.get_base_dir()
	_load_config(_dir.path_join("teleport.cfg"))
	_load_config(USER_KEYS)
	places = Places.load_file(_dir.path_join("places.tsv"))
	apply_locale()
	found = Found.new()
	mover = Mover.new(self)
	panel = BoxPanel.new(self)
	keys = Keys.new()
	keys.name = "GamesOMGTeleportKeys"
	keys.process_mode = Node.PROCESS_MODE_ALWAYS
	keys.owner_node = self
	get_tree().root.add_child.call_deferred(keys)
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.process_mode = Node.PROCESS_MODE_ALWAYS
	t.timeout.connect(_keep_keys_last)
	t.timeout.connect(_watch_new_game)
	add_child(t)
	_hear_sessions.call_deferred()       # HOOD's mod loader starts us before the game's Net is there
	mover.log_line("%s loaded: %d places · %s teleport · %s back" % [VERSION, places.size(), key_name(key_tp), key_name(key_back)])
	if other_copy():
		mover.log_line("the copy beside HOOD.exe is running too: it has the keys, this one stays quiet")


# Turned off in the Mods window while the game runs: the listener sits on the root, so it goes with us.
func _exit_tree() -> void:
	if panel != null and panel.layer != null and is_instance_valid(panel.layer):
		if panel.layer.is_inside_tree():
			panel.close()
		panel.layer.queue_free()
	if keys != null and is_instance_valid(keys):
		keys.owner_node = null
		keys.queue_free()


## The copy installed beside HOOD.exe is running too (it is always /root/GamesOMGTeleport): it keeps the keys, this one
## stays quiet, or one press would do everything twice.
func other_copy() -> bool:
	var other := get_node_or_null(^"/root/GamesOMGTeleport")
	return other != null and other != self


## HOOD's Mods window, SETTINGS: the two keys. They change at once.
func _mod_settings(box: VBoxContainer, _hood = null) -> void:
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	if other_copy():
		note.text = "GamesOMG Teleport is also installed beside HOOD.exe, and that copy has the keys. Keep one: turn this off, or delete the other copy's files."
		return
	note.text = "In the city, press the Teleport key and type a place, or copy a pin on gamesomg.com/hood-map and press it."
	for row in [["Teleport", "teleport"], ["Back to where you were", "back"]]:
		var line := HBoxContainer.new()
		var label := Label.new()
		label.text = row[0]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		var pick := OptionButton.new()
		pick.name = "Key_" + String(row[1])
		pick.custom_minimum_size = Vector2(140, 36)
		_fill_keys(pick, row[1])
		pick.item_selected.connect(func(i: int) -> void:
			set_key(row[1], pick.get_item_text(i))
			for which in ["teleport", "back"]:
				var other := box.find_child("Key_" + which, true, false) as OptionButton
				if other != null:
					_fill_keys(other, which))
		line.add_child(pick)
		box.add_child(line)


func _fill_keys(pick: OptionButton, which: String) -> void:
	var now := key_name(key_tp if which == "teleport" else key_back)
	var names := KEY_CHOICES.duplicate()
	if not names.has(now):
		names.append(now)
	pick.clear()
	for n in names:
		pick.add_item(n)
	pick.select(names.find(now))


## A key from the SETTINGS card. Picking the other one's key swaps the two.
func set_key(which: String, name_of_key: String) -> void:
	var code := OS.find_keycode_from_string(name_of_key)
	if code == KEY_NONE:
		return
	if which == "teleport":
		if code == key_back:
			key_back = key_tp
		key_tp = code
	else:
		if code == key_tp:
			key_tp = key_back
		key_back = code
	var cf := ConfigFile.new()
	cf.set_value("keys", "teleport", key_name(key_tp))
	cf.set_value("keys", "back", key_name(key_back))
	cf.save(USER_KEYS)


# Godot hands a key to the root's children last-first, and HOOD's world sits in a SubViewport inside its main scene (the
# root's last child). The listener stays the last child, so F7, F10 and the box's Esc / Enter / arrows are ours first.
func _keep_keys_last() -> void:
	if keys != null and is_instance_valid(keys) and keys.is_inside_tree():
		var root := get_tree().root
		if keys.get_index() != root.get_child_count() - 1:
			root.move_child(keys, root.get_child_count() - 1)


func _load_config(path: String) -> void:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	var tp := OS.find_keycode_from_string(String(cf.get_value("keys", "teleport", "F7")))
	var bk := OS.find_keycode_from_string(String(cf.get_value("keys", "back", "F10")))
	if tp != KEY_NONE:
		key_tp = tp
	if bk != KEY_NONE:
		key_back = bk
	if key_tp == key_back:
		key_back = KEY_F10 if key_tp != KEY_F10 else KEY_F9
		push_warning("[GamesOMG Teleport] teleport and back were the same key; back is " + key_name(key_back))


## The places in the game's own words for the language it's set to (names.tsv); again whenever that changes.
func apply_locale() -> void:
	var loc := TranslationServer.get_locale()
	if loc == _names_locale:
		return
	_names_locale = loc
	var file := _dir.path_join("names.tsv")
	var names := Places.load_names(file, loc)
	headings = Places.load_headings(file, names, places)
	Places.apply_names(places, names, headings)


## Which list of ticks the running game uses: the save slot it plays (the game's own SaveGame.slot_index), or "other" when
## it isn't one of your saves: a friend's game you joined, saving off, or a HOOD version that doesn't say.
func tick_list() -> String:
	var save := get_node_or_null(^"/root/SaveGame")
	var net := get_node_or_null(^"/root/Net")
	if save == null or save.get("enabled") != true or (net != null and net.has_method("is_server") and net.call("is_server") != true):
		return Found.OTHER
	var slot = save.get("slot_index")
	return "slot_%d" % slot if slot is int and slot > 0 else Found.OTHER


# A new game in a slot starts with nothing ticked, even when a deleted save had ticks there. New = the game has picked the
# slot, loaded nothing from it, and its file isn't on disk, twice with a second or more between (while the game saves, the
# file is gone for an instant). Once per new game: what you tick before its first save stays. Looks only, writes no save.
func _watch_new_game() -> void:
	var slot := tick_list()
	if slot == Found.OTHER or other_copy():
		return
	if not _unsaved():
		_new_slot = ""
		return
	if slot != _new_slot:
		_new_slot = slot
		_new_since = Time.get_ticks_msec()
		_new_done = false
	elif not _new_done and Time.get_ticks_msec() - _new_since >= 900:
		_new_done = true
		found.forget(slot)


# The running slot has no save: nothing was loaded and its file isn't there.
func _unsaved() -> bool:
	var save := get_node(^"/root/SaveGame")
	return save.has_method("slot_path") and save.get("_loaded_from_disk") != true and not FileAccess.file_exists(String(save.call("slot_path", save.get("slot_index"))))


func _hear_sessions() -> void:
	var net := get_node_or_null(^"/root/Net")
	if net != null and net.has_signal("session_started"):
		net.connect("session_started", _on_session)


# HOOD says this the moment a game starts, right after it read the slot's file. A new game's first save can follow within two
# seconds (seen 2026-12-13), too soon for the look once a second above.
func _on_session() -> void:
	_new_slot = ""
	var slot := tick_list()
	if slot == Found.OTHER or other_copy() or not _unsaved():
		return
	_new_slot = slot
	_new_done = true
	found.forget(slot)


func key_name(k: int) -> String:
	return OS.get_keycode_string(k)


func key_event(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or other_copy():
		return
	var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
	var open: bool = panel.is_open()
	var handled := true
	if code == key_tp and _once():
		if open:
			panel.close()
		else:
			f7()
	elif code == key_back and _once():
		do_back()
	elif open:
		match code:
			KEY_ESCAPE:
				panel.close()
			KEY_UP:
				panel.move(-1)
			KEY_DOWN:
				panel.move(1)
			KEY_PAGEUP:
				panel.move(-8)
			KEY_PAGEDOWN:
				panel.move(8)
			KEY_ENTER, KEY_KP_ENTER:
				panel.enter()
			KEY_TAB:
				if not k.alt_pressed and not k.ctrl_pressed and not k.shift_pressed:
					panel.tick()
			_:
				handled = false            # a letter: the box's line takes it
	else:
		handled = false
	if handled:
		keys.get_viewport().set_input_as_handled()


func _once() -> bool:
	var f := Engine.get_process_frames()
	if f == _last_key_frame:
		return false
	_last_key_frame = f
	return true


func say(msg: String, bad: bool = false) -> void:
	mover.log_line(msg)
	var u = mover.ui()
	if u != null and u.has_method("toast"):
		u.call("toast", msg, 2 if bad else 0, 3.2 if bad else 2.4)   # UIManager.ToastKind: INFO 0, WARN 2


func _chatting() -> bool:
	var u = mover.ui()
	return u != null and u.has_method("is_chat_composing") and bool(u.call("is_chat_composing"))


## F7 with the box shut.
func f7() -> void:
	if _chatting():
		return
	var p = mover.player()
	var why: String = mover.blocked(p)
	if not why.is_empty():
		say(why, true)
		return
	var clip := clip_get()
	var tp := TpLine.parse(clip)
	if not tp.is_empty():
		var at := Vector3(tp["x"], tp["y"] if tp["y"] != null else p.global_position.y, tp["z"])
		var flat := Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length()
		if flat > 2.0 or (tp["y"] != null and absf(at.y - p.global_position.y) > 2.0):
			go_line(tp, null)
			return
	apply_locale()
	var was: String = found.list
	found.use(tick_list())
	if found.list != was:
		mover.log_line("ticks: list %s, %d in it" % [found.list, found.ids.size()])
	if not panel.open(""):
		say("The box doesn't work in this HOOD version. Copy a /tp line from the map and press " + key_name(key_tp) + ".", true)


func go_line(tp: Dictionary, ignore) -> void:
	var p = mover.player()
	var why: String = mover.blocked(p, ignore)
	if not why.is_empty():
		say(why, true)
		return
	var r: Dictionary = mover.resolve(p, tp["x"], tp["y"], tp["z"])
	if not r["ok"]:
		say(r["why"], true)
		return
	panel.close()
	say(mover.go(r["land"], TpLine.format(tp["x"], tp["y"], tp["z"])))


func go_place(pl: Dictionary, ignore) -> void:
	var p = mover.player()
	var why: String = mover.blocked(p, ignore)
	if not why.is_empty():
		say(why, true)
		return
	var land: Vector3 = pl["land"]
	var r: Dictionary = mover.resolve(p, land.x, land.y, land.z)
	if not r["ok"]:
		say(Places.title(pl) + ": " + String(r["why"]), true)
		return
	panel.close()
	panel.last_place = pl["id"]
	say(mover.go(r["land"], Places.title(pl)))


func do_back() -> void:
	if _chatting():
		return
	var msg: String = mover.back(panel.win if panel.is_open() else null, key_name(key_back))
	var ok := msg.begins_with("Back")
	if ok:
		panel.close()
	say(msg, not ok)


func copy_here() -> void:
	var p = mover.player()
	if p == null:
		say("Load into the city first.", true)
		return
	var line := TpLine.format_v(p.global_position)
	clip_set(line)
	say("Copied " + line + ". Paste it to a friend or into " + key_name(key_tp) + " later.")


func clip_get() -> String:
	if DisplayServer.get_name() == "headless":
		return _clip
	return DisplayServer.clipboard_get()


func clip_set(s: String) -> void:
	if DisplayServer.get_name() == "headless":
		_clip = s
		return
	DisplayServer.clipboard_set(s)


func _physics_process(_delta: float) -> void:
	if mover == null:
		return
	var m: String = mover.tick()
	if not m.is_empty():
		say(m, true)
