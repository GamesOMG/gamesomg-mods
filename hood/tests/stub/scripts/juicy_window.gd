# Stand-in for HOOD's JuicyWindow (scripts/ui/juicy_window.gd): exports, open/close, registration, same calls to UIManager.
class_name JuicyWindow extends Control
signal opened
signal closed
signal open_state_changed(open: bool)
@export var window_id: StringName = &""
@export var pauses_game := false
@export var closable := true
@export var exclusive := true
@export var blocks_gameplay := true
@export var allows_movement := false
@export var panel_path: NodePath = ^"Panel"
@export var dither_background := true
var is_open := false
func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	if window_id == &"": window_id = StringName(name.to_snake_case())
	UIManager.register_window(self)
func open() -> void:
	if is_open: return
	is_open = true
	open_state_changed.emit(true)
	visible = true
	opened.emit()
	UIManager.notify_window_opened(self)
func close() -> void:
	if not is_open: return
	is_open = false
	open_state_changed.emit(false)
	_finish_close()
func close_immediate() -> void:
	if not is_open:
		visible = false
		UIManager.notify_window_closed(self)
		return
	is_open = false
	open_state_changed.emit(false)
	_finish_close()
func _finish_close() -> void:
	visible = false
	closed.emit()
	UIManager.notify_window_closed(self)
