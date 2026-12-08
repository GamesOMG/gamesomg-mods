# A stand-in for HOOD's own mod loader (0.14.36, build 27238748), only what our mod meets: the mod's files mounted at
# res://mods/<id>/ from a zip, its entry started as a child of this node named Entry_<id> once every autoload is up,
# _mod_init called if it has one, and freed again when it is turned off.
extends Node

const ID := "gamesomg_teleport"


func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	var zip := OS.get_executable_path().get_base_dir().path_join(ID + ".zip")
	if not FileAccess.file_exists(zip) or not ProjectSettings.load_resource_pack(zip, false):
		return
	turn_on()


func turn_on() -> void:
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mods/%s/mod.json" % ID))
	var node: Node = load("res://mods/%s/%s" % [ID, man["entry"]]).new()
	node.name = "Entry_" + ID
	add_child(node)
	if node.has_method(&"_mod_init"):
		node.call(&"_mod_init", self, man)


func turn_off() -> void:
	get_node("Entry_" + ID).queue_free()
