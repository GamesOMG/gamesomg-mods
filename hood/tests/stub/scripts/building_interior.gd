# Stand-in for HOOD's BuildingInterior: a box of space whose floor (child "Inside") is switched off until someone is near.
class_name BuildingInterior extends Node3D
const GROUP := &"building_interior"
@export var interior_min := Vector3(-5, 0, -5)
@export var interior_max := Vector3(5, 6, 5)
@export var activation_distance := 8.0
var _active := false
func _ready() -> void:
	add_to_group(GROUP)
	_set_awake(false)
func holds_point(world: Vector3, margin: float = 0.0) -> bool:
	var local := to_local(world)
	var grow := Vector3.ONE * margin
	return local == local.clamp(interior_min - grow, interior_max + grow)
static func around(world: Vector3, tree: SceneTree) -> BuildingInterior:
	if tree == null: return null
	for node in tree.get_nodes_in_group(GROUP):
		var b := node as BuildingInterior
		if b != null and b.holds_point(world): return b
	return null
func refresh_activation() -> void:
	var p := get_tree().get_first_node_in_group(&"local_player") as Node3D
	var gap := INF
	if p != null:
		var eye := to_local(p.global_position)
		gap = eye.distance_to(eye.clamp(interior_min, interior_max))
	var on := gap <= activation_distance
	if on != _active: _set_awake(on)
func _set_awake(on: bool) -> void:
	_active = on
	var inside := get_node_or_null(^"Inside")
	if inside != null: inside.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
func _physics_process(_d: float) -> void: refresh_activation()
# HOOD's street_door_frame(): {xf: a local Transform3D whose origin is just outside the ground-floor street door and whose
# z axis points out}. The stand-in's door is on its +X side.
func street_door_frame() -> Dictionary:
	var out := Vector3(1, 0, 0)
	return {"xf": Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), Vector3(interior_max.x + 0.7, interior_min.y, 0)), "away": 0.0, "source": "opening"}
