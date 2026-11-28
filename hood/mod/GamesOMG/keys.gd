# keys.gd: the key listener. teleport.gd keeps it the root's last child, so it sees a key before the game does.
extends Node

var owner_node: Node


func _input(event: InputEvent) -> void:
	if owner_node != null and is_instance_valid(owner_node):
		owner_node.key_event(event)
