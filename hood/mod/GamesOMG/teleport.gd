# GamesOMG Teleport for HOOD. Loaded by the override.cfg beside HOOD.exe as an autoload:
#   [autoload]
#   GamesOMGTeleport="*res://GamesOMG/teleport.gd"
# Godot reads override.cfg beside the exe after the game's own settings, and a res:// path that isn't in HOOD.pck is read
# from the folder the exe is in (this export template sets the working folder to the exe's folder at start). So this
# folder sits beside HOOD.exe and nothing of the game's is changed. Delete override.cfg and this folder to uninstall.
#
# F7: a /tp line on the clipboard (the map's Copy Teleport Command) = straight there. None, or you're already standing
# there = the box: paste a line or type a place, Enter goes. F10: back to where you stood before; again swaps back.
extends Node

const VERSION := "0.1.0"
const Places = preload("places.gd")
const TpLine = preload("tp_line.gd")
const Mover = preload("mover.gd")
const BoxPanel = preload("panel.gd")
const Keys = preload("keys.gd")

var key_tp := KEY_F7
var key_back := KEY_F10
var places: Array = []
var mover
var panel
var keys: Node                        # the listener at the end of the root: sees a key before the game does
var _last_key_frame := -1
var _clip := ""                      # headless runs (the tests) have no clipboard: this stands in
var _dir := ""
var _names_locale := "?"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dir = (get_script() as Script).resource_path.get_base_dir()
	_load_config(_dir.path_join("teleport.cfg"))
	places = Places.load_file(_dir.path_join("places.tsv"))
	apply_locale()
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
	add_child(t)
	mover.log_line("%s loaded: %d places · %s teleport · %s back" % [VERSION, places.size(), key_name(key_tp), key_name(key_back)])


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
	Places.apply_names(places, Places.load_names(_dir.path_join("names.tsv"), loc))


func key_name(k: int) -> String:
	return OS.get_keycode_string(k)


func key_event(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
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
