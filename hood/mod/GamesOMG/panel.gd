# panel.gd: F7's box. Built from plain Godot controls on its own canvas layer. When the game's own window class
# (JuicyWindow) is there, the box IS one of its windows: the game then frees the mouse, stops your character reading the
# movement keys (UIManager.movement_has_focus: a blocking window is open) and pops it in like its own windows. Without
# it (a HOOD update renamed it), the box doesn't open, and F7 with a /tp line and F10 still work.
extends RefCounted

const Places = preload("places.gd")
const TpLine = preload("tp_line.gd")
const WINDOW_ID := &"gamesomg_teleport"
const ROWS := 9

var owner: Node                       # the GamesOMGTeleport autoload
var layer: CanvasLayer
var win                               # a JuicyWindow when the game has one (untyped: its members are the game's)
var line: LineEdit
var list: ItemList
var status: Label
var back_button: Button
var copy_button: Button
var footer: Label
var shown: Array = []                 # the places in the list, in order
var is_juicy := false


func _init(o: Node) -> void:
	owner = o


func is_open() -> bool:
	if win == null or not is_instance_valid(win):
		return false
	if is_juicy:
		return bool(win.get("is_open"))
	return win.visible


## Builds the box the first time (needs UIManager and the game's window class ready). false = can't.
func build() -> bool:
	if win != null and is_instance_valid(win):
		return true
	var jw = owner.mover.cls("JuicyWindow")
	if jw == null or owner.mover.ui() == null:
		owner.mover.log_line("no JuicyWindow / UIManager in this HOOD build: the box is off, F7 lines and F10 still work")
		return false
	layer = CanvasLayer.new()
	layer.name = "GamesOMGTeleportLayer"
	layer.layer = 115
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	# On the root, not under us: HOOD's mod loader is the first autoload, so a child of ours would leave the tree after
	# UIManager when the game quits, and the game's own window clean-up would throw an error into the log.
	owner.get_tree().root.add_child(layer)
	owner._keep_keys_last()
	win = jw.new()
	is_juicy = true
	win.name = "GamesOMGTeleport"
	win.set("window_id", WINDOW_ID)
	win.set("pauses_game", false)
	win.set("closable", true)
	win.set("exclusive", false)
	win.set("blocks_gameplay", true)
	win.set("allows_movement", false)
	win.set("dither_background", false)
	win.set("panel_path", ^"Panel")
	win.set_anchors_preset(Control.PRESET_FULL_RECT)
	win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme_cls = owner.mover.cls("UITheme")
	if theme_cls != null:
		var t = theme_cls.get_theme()
		if t is Theme:
			win.theme = t

	var shade := ColorRect.new()
	shade.name = "Backdrop"
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP     # clicks beside the box never reach the game
	win.add_child(shade)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(620, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	win.add_child(panel)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	pad.add_child(box)

	var title := Label.new()
	title.text = "GamesOMG Teleport"
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)
	var hint := Label.new()
	hint.text = "Paste a /tp line from gamesomg.com/hood-map (Ctrl+V), or type a place. Enter goes."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	line = LineEdit.new()
	line.placeholder_text = "taxi · pizzeria · hardware · gang HQ · /tp -30.0 0.1 -5.5"
	line.clear_button_enabled = true
	line.text_changed.connect(func(_t): refresh())
	box.add_child(line)
	list = ItemList.new()
	list.custom_minimum_size = Vector2(0, ROWS * 26)
	list.select_mode = ItemList.SELECT_SINGLE
	list.focus_mode = Control.FOCUS_NONE                 # the line keeps the keyboard
	list.item_clicked.connect(_on_item_clicked)
	box.add_child(list)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	back_button = Button.new()
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.pressed.connect(func(): owner.do_back())
	row.add_child(back_button)
	copy_button = Button.new()
	copy_button.text = "Copy where I stand"
	copy_button.focus_mode = Control.FOCUS_NONE
	copy_button.pressed.connect(func(): owner.copy_here())
	row.add_child(copy_button)
	box.add_child(row)
	footer = Label.new()
	footer.add_theme_font_size_override("font_size", 12)
	footer.modulate = Color(1, 1, 1, 0.7)
	box.add_child(footer)

	layer.add_child(win)                                 # JuicyWindow._ready registers it with UIManager
	if win.has_signal("closed"):
		win.connect("closed", _on_closed)
	return true


func open(prefill: String = "") -> bool:
	if not build():
		return false
	back_button.text = "Back (" + owner.key_name(owner.key_back) + ")"
	footer.text = "Enter go · ↑ ↓ pick · Esc or %s close · %s back · free from gamesomg.com" % [owner.key_name(owner.key_tp), owner.key_name(owner.key_back)]
	line.text = prefill
	refresh()
	win.call("open")
	line.grab_focus()
	if line.has_method("edit"):
		line.edit()
	line.caret_column = line.text.length()
	return true


func close() -> void:
	if not is_open():
		return
	win.call("close_immediate")
	_on_closed()


func _on_closed() -> void:
	if line != null and line.has_focus():
		line.release_focus()


func refresh() -> void:
	var text := line.text
	list.clear()
	shown = []
	var p = owner.mover.player()
	var here: Vector3 = p.global_position if p != null else Vector3.ZERO
	var tp := TpLine.parse(text)
	if not tp.is_empty():
		status.text = "Enter: teleport to " + TpLine.format(tp["x"], tp["y"], tp["z"]) + ("" if tp["y"] != null else " (the ground there)")
		return
	shown = Places.search(owner.places, text)
	for pl in shown:
		list.add_item(Places.title(pl) + "   ·   " + Places.away(here, pl["land"]))
	if not shown.is_empty():
		list.select(0)
		status.text = "Enter: teleport to " + Places.title(shown[0])
	elif TpLine.looks_like_tp(text):
		status.text = "That /tp line has no x and z in it. Copy one from the map again."
	elif text.strip_edges().is_empty():
		status.text = "Try: taxi · pizzeria · hardware · gang · apartment. Every pin on the map is in here. You land on the pavement beside it."
	else:
		status.text = "No place matches \"" + text.strip_edges() + "\"."


func move(step: int) -> void:
	if shown.is_empty():
		return
	var sel := list.get_selected_items()
	var i := (sel[0] if sel.size() > 0 else 0) + step
	i = clampi(i, 0, shown.size() - 1)
	list.select(i)
	list.ensure_current_is_visible()
	status.text = "Enter: teleport to " + Places.title(shown[i])


func enter() -> void:
	var tp := TpLine.parse(line.text)
	if not tp.is_empty():
		owner.go_line(tp, win)
		return
	var sel := list.get_selected_items()
	if shown.is_empty() or sel.is_empty():
		refresh()
		return
	_go_row(sel[0])


func _on_item_clicked(i: int, _at: Vector2, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		_go_row(i)


func _go_row(i: int) -> void:
	if i < 0 or i >= shown.size():
		return
	owner.go_place(shown[i], win)
