class_name Vehicle extends Node3D
static func on_playable_map(at: Vector3) -> bool:
	if at.y < Player.KILL_Y: return false
	return absf(at.x) < 400.0 and absf(at.z) < 400.0
