# Stand-in for HOOD's UIManager (scripts/autoload/ui_manager.gd): the parts the mod touches, same logic.
extends Node
var windows := {}
var open_stack: Array = []
var gameplay_active := true
var cinematic := false
var chat_composing := false
var toasts: Array = []
var pause_opened := 0
var inventory_opened := 0
func _ready() -> void:
	if OS.get_cmdline_user_args().has("--survey"):    # the survey's dry run: start at the main menu like HOOD does
		gameplay_active = false
		_open_menu.call_deferred()
func _open_menu() -> void:
	var m = load("res://scripts/juicy_window.gd").new()
	m.window_id = &"main_menu"
	m.blocks_gameplay = true
	add_child(m)
	m.open()
func register_window(w) -> void: windows[w.window_id] = w
func find_window(id): return windows.get(id, null)
func has_window(id) -> bool: return windows.has(id)
func has_blocking_window() -> bool:
	for w in open_stack:
		if w.blocks_gameplay: return true
	return false
func notify_window_opened(w) -> void:
	if not open_stack.has(w): open_stack.append(w)
	_refresh()
func notify_window_closed(w) -> void:
	open_stack.erase(w)
	_refresh()
func _refresh() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if gameplay_has_focus() else Input.MOUSE_MODE_VISIBLE
func is_chat_composing() -> bool: return chat_composing
func gameplay_has_focus() -> bool: return gameplay_active and not has_blocking_window() and not cinematic and not is_chat_composing()
func movement_has_focus() -> bool:
	if not gameplay_active or cinematic or is_chat_composing(): return false
	for w in open_stack:
		if w.blocks_gameplay and not w.allows_movement: return false
	return true
func toast(message: String, kind: int = 0, _seconds: float = 3.0) -> void: toasts.append([kind, message])
func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo(): return
	if event.is_action_pressed(&"toggle_inventory"): inventory_opened += 1      # HOOD: Tab
	if event.is_action_pressed(&"ui_pause"):
		if not open_stack.is_empty():
			var top = open_stack.back()
			if top.closable:
				top.close()
				get_viewport().set_input_as_handled()
		elif gameplay_active:
			pause_opened += 1            # HOOD: open(&'pause')
			get_viewport().set_input_as_handled()
