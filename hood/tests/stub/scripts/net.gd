# Stand-in for HOOD's Net.play_solo: the survey calls it at the main menu.
extends Node
signal session_started           # HOOD: emitted right after SaveGame.on_host_started() read the slot
var solo_session := false
var host := true                 # HOOD: mode == Mode.HOST; false = you joined somebody's game
func is_server() -> bool: return host
var last_error := ""
func play_solo(_name: String = "") -> bool:
	solo_session = true
	var menu = UIManager.find_window(&"main_menu")
	if menu != null: menu.close_immediate()
	UIManager.gameplay_active = true
	return true
