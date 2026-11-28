class_name QuestSocket extends Node3D
const GROUP := &"quest_sockets"
@export var socket_id: StringName = &""
@export var label := ""
func _ready() -> void: add_to_group(GROUP)
