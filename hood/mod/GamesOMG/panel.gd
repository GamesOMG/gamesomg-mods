# panel.gd: F7's box. Built from plain Godot controls on its own canvas layer. When the game's own window class
# (JuicyWindow) is there, the box IS one of its windows: the game then frees the mouse, stops your character reading the
# movement keys (UIManager.movement_has_focus: a blocking window is open) and pops it in like its own windows. Without
# it (a HOOD update renamed it), the box doesn't open, and F7 with a /tp line and F10 still work.
# With nothing typed it lists every place under the map's headings, folded. Typing searches. Every place has a tick box: a
# ticked one leaves the list and sits in the Found drawer at the bottom, under the same heading; unticked, it goes back.
extends RefCounted

const Places = preload("places.gd")
const TpLine = preload("tp_line.gd")
const WINDOW_ID := &"gamesomg_teleport"
const ROWS := 13                      # the map's headings and Found, with no scrolling
const ICON := 16                      # a tick box or a fold arrow, and how far each step in is
const HEADING := Color("ff9e33")      # the colour our other mods give a heading

var owner: Node                       # the GamesOMGTeleport autoload
var layer: CanvasLayer
var win                               # a JuicyWindow when the game has one (untyped: its members are the game's)
var line: LineEdit
var list: ItemList
var status: Label
var back_button: Button
var copy_button: Button
var footer: Label
var rows: Array = []                  # what the list shows, top to bottom: {key, in, place} or {key, in, label, count, open}
var shown: Array = []                 # the places among them, in order
var is_juicy := false
var last_place := ""                  # the place you went to last: picked again when you come back to tick it
var _query := ""
var _open := {}                       # layer id -> true: the headings you opened
var _drawer := false                  # the Found drawer, open or not; closed again each time the box opens
var _shut := {}                       # headings folded inside the drawer
var _search_shut := false             # the drawer folded in this search
var _icons := {}
var _clicked := 0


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
	hint.text = "Type a place, open a heading, or paste a /tp line from gamesomg.com/hood-map."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	line = LineEdit.new()
	line.placeholder_text = "taxi · pizzeria · hardware · Kastel HQ · /tp -30.0 0.1 -5.5"
	line.clear_button_enabled = true
	line.text_changed.connect(func(_t): refresh())
	box.add_child(line)
	list = ItemList.new()
	list.custom_minimum_size = Vector2(0, ROWS * 24)
	list.add_theme_constant_override("icon_margin", 8)
	list.select_mode = ItemList.SELECT_SINGLE
	list.focus_mode = Control.FOCUS_NONE                 # the line keeps the keyboard
	list.item_clicked.connect(_on_item_clicked, CONNECT_DEFERRED)      # it redraws the list: not while the list is handling the click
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
	status.custom_minimum_size.y = 2 * status.get_line_height() + 4        # one line or two: the list never moves under the mouse
	if win.has_signal("closed"):
		win.connect("closed", _on_closed)
	return true


func open(prefill: String = "") -> bool:
	if not build():
		return false
	back_button.text = "Back (" + owner.key_name(owner.key_back) + ")"
	footer.text = "Enter go · ↑ ↓ pick · Tab tick · Esc or %s close · %s back · gamesomg.com" % [owner.key_name(owner.key_tp), owner.key_name(owner.key_back)]
	line.text = prefill
	_drawer = false
	_shut = {}
	_search_shut = false
	refresh(last_place)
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


## Draw the list for what's in the line. keep = the row to pick (its key); without one, a search picks its best match.
func refresh(keep: String = "") -> void:
	var text := line.text
	if text != _query:
		_query = text
		_search_shut = false
		list.get_v_scroll_bar().value = 0
	var tp := TpLine.parse(text)
	var at := -1
	rows = []
	if tp.is_empty():
		if _searching():
			at = _rows_for(text)
		else:
			_rows_by_heading()
	_draw()
	var kept := row_of(keep)
	if kept >= 0:
		at = kept
	if at >= 0:
		_pick(at)
	elif not tp.is_empty():
		status.text = "Enter: teleport to " + TpLine.format(tp["x"], tp["y"], tp["z"]) + ("" if tp["y"] != null else " (the ground there)")
	elif TpLine.looks_like_tp(text):
		status.text = "That /tp line has no x and z in it. Copy one from the map again."
	elif _searching():
		status.text = "No place matches \"" + text.strip_edges() + "\"."
	else:
		status.text = "Try: taxi · pizzeria · hardware · gang · apartment. Every pin on the map is in here. Tick a place and it moves to Found, at the bottom."


func _searching() -> bool:
	return not line.text.strip_edges().is_empty()


# Nothing typed: the headings, the places under the open ones, then the Found drawer. A heading with nothing left is gone.
func _rows_by_heading() -> void:
	var drawer: Array = []
	var total := 0
	for h in owner.headings:
		var all: Array = owner.places.filter(func(p): return p["layer"] == h[0])
		var got: Array = all.filter(func(p): return owner.found.has(p["id"]))
		if got.size() < all.size():
			_heading("layer:" + h[0], 0, h[1], "%d / %d found" % [got.size(), all.size()], _open.has(h[0]))
			if _open.has(h[0]):
				for p in all:
					if not owner.found.has(p["id"]):
						_place(p, 1)
		total += got.size()
		if not got.is_empty():
			drawer.append([h, got])
	if total == 0:
		return
	_heading("found", 0, "Found", str(total), _drawer)
	if not _drawer:
		return
	for d in drawer:
		_heading("found:" + d[0][0], 1, d[0][1], str(d[1].size()), not _shut.has(d[0][0]))
		if not _shut.has(d[0][0]):
			for p in d[1]:
				_place(p, 2)


# A search: the matches, best first, then the ones you've ticked, in the drawer. Returns the row Enter goes to: the best
# match, and between two equally good ones the one you haven't ticked.
func _rows_for(text: String) -> int:
	var hits := Places.scored(owner.places, text)
	var left := hits.filter(func(s): return not owner.found.has(s[2]["id"]))
	var got := hits.filter(func(s): return owner.found.has(s[2]["id"]))
	for s in left:
		_place(s[2], 0)
	if not got.is_empty():
		_heading("found", 0, "Found", "%d matching" % got.size(), not _search_shut)
		if not _search_shut:
			for s in got:
				_place(s[2], 1)
			if left.is_empty() or got[0][0] > left[0][0]:
				return left.size() + 1
	return 0 if not rows.is_empty() else -1


func _heading(key: String, step: int, label: String, count: String, unfolded: bool) -> void:
	rows.append({"key": key, "in": step, "label": label, "count": count, "open": unfolded})


func _place(p: Dictionary, step: int) -> void:
	rows.append({"key": p["id"], "in": step, "place": p})


func _draw() -> void:
	list.clear()
	shown = []
	var you = owner.mover.player()
	var here: Vector3 = you.global_position if you != null else Vector3.ZERO
	for r in rows:
		if r.has("place"):
			shown.append(r["place"])
			list.add_item((Places.found_title(r["place"]) if _searching() else Places.title(r["place"])) + "   ·   " + Places.away(here, r["place"]["land"]),
				_icon("checked" if owner.found.has(r["key"]) else "unchecked", "CheckBox", r["in"]))
		else:
			var i := list.add_item(r["label"] + "   ·   " + r["count"], _icon("arrow" if r["open"] else "arrow_collapsed", "Tree", r["in"]))
			list.set_item_custom_fg_color(i, HEADING)
	for i in list.item_count:
		list.set_item_tooltip_enabled(i, false)            # it only repeats the row, on top of the next one
	list.force_update_list_size()


# The game's own tick box, or the engine's fold arrow, so many steps in.
func _icon(icon: String, type: String, step: int) -> Texture2D:
	var key := "%s %d" % [icon, step]
	if not _icons.has(key):
		var tex := list.get_theme_icon(icon, type)
		var img := tex.get_image() if tex != null else null
		if img == null or img.is_empty():
			return tex
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		if img.get_width() > ICON or img.get_height() > ICON:
			img.resize(ICON, ICON)
		var cell := Image.create_empty(ICON * (step + 1), ICON, false, Image.FORMAT_RGBA8)
		@warning_ignore("integer_division")
		cell.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(ICON * step + (ICON - img.get_width()) / 2, (ICON - img.get_height()) / 2))
		_icons[key] = ImageTexture.create_from_image(cell)
	return _icons[key]


func row_of(key: String) -> int:
	if not key.is_empty():
		for i in rows.size():
			if rows[i]["key"] == key:
				return i
	return -1


## The picked row, -1 = none.
func picked() -> int:
	var sel := list.get_selected_items()
	return sel[0] if sel.size() > 0 and sel[0] < rows.size() else -1


func _pick(i: int) -> void:
	list.select(i)
	list.ensure_current_is_visible()
	var r: Dictionary = rows[i]
	if r.has("place"):
		status.text = "Enter: teleport to %s. Tab: %s." % [Places.title(r["place"]), "put it back in the list" if owner.found.has(r["key"]) else "tick it off"]
	else:
		status.text = "Enter: %s %s" % ["close" if r["open"] else "open", r["label"]]


func move(step: int) -> void:
	if rows.is_empty():
		return
	var i := picked()
	_pick(clampi(i + step, 0, rows.size() - 1) if i >= 0 else (0 if step > 0 else rows.size() - 1))


func enter() -> void:
	var tp := TpLine.parse(line.text)
	if not tp.is_empty():
		owner.go_line(tp, win)
	elif picked() >= 0:
		_act(picked())
	else:
		refresh()


# A click on a place's tick box ticks it, anywhere else on its row goes there. The second half of a double click counts as
# the same click: the row under it is another one by then.
func _on_item_clicked(i: int, at: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_LEFT or i >= rows.size() or Time.get_ticks_msec() - _clicked < 250:
		return
	_clicked = Time.get_ticks_msec()
	if rows[i].has("place") and at.x < tick_edge(i):
		tick(i)
	else:
		_act(i)
	if is_open():
		line.grab_focus()
		if line.has_method("edit") and not line.is_editing():
			line.edit()


## Where a row's tick box ends, in the list's own pixels.
func tick_edge(i: int) -> float:
	return list.get_item_rect(i).position.x + ICON * (rows[i]["in"] + 1) + 6.0


# Go to a place, or fold a heading open or shut.
func _act(i: int) -> void:
	var r: Dictionary = rows[i]
	if r.has("place"):
		owner.go_place(r["place"], win)
		return
	var key: String = r["key"]
	if key == "found" and _searching():
		_search_shut = not _search_shut
	elif key == "found":
		_drawer = not _drawer
	else:
		var folds := _shut if key.begins_with("found:") else _open
		var id := key.get_slice(":", 1)
		if not folds.erase(id):
			folds[id] = true
	refresh(key)
	# opened at the bottom edge: bring its places up, as many as fit
	var last := i
	while not r["open"] and last + 1 < rows.size() and rows[last + 1]["in"] > r["in"]:
		last += 1
	var bar := list.get_v_scroll_bar()
	bar.value = minf(list.get_item_rect(i).position.y - list.get_item_rect(0).position.y, maxf(bar.value, list.get_item_rect(last).end.y - list.get_item_rect(0).position.y - bar.page))


## Tab on the picked place, or a click on its tick box: it moves to Found, or back to its old spot in the list. The place
## that was next to it is picked after, at the same height, so the next tick is one more press.
func tick(i: int = -1) -> void:
	if i < 0:
		i = picked()
	if i < 0 or not rows[i].has("place"):
		status.text = "Pick a place first (↑ ↓, or type it). Tab ticks it off."
		return
	var p: Dictionary = rows[i]["place"]
	var on: bool = not owner.found.has(p["id"])
	var next := ""
	for j in [i + 1, i - 1]:
		if next.is_empty() and j >= 0 and j < rows.size() and rows[j].has("place"):
			next = rows[j]["key"]
	var bar := list.get_v_scroll_bar()
	var y := list.get_item_rect(i).position.y - bar.value
	var kept: bool = owner.found.put(p["id"], on)
	refresh(next)
	if picked() < 0 and not rows.is_empty():
		_pick(clampi(i - 1, 0, rows.size() - 1))
	if picked() >= 0:
		bar.value = list.get_item_rect(picked()).position.y - y
	status.text = ("Found: %s. It's in the drawer at the bottom." if on else "Back in the list: %s.") % Places.title(p)
	if not kept:
		status.text += " The file with your ticks can't be written right now, so this one may not last."
