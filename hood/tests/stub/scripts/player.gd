# Stand-in for HOOD's Player (scripts/player/player.gd): teleport(), _standable() and the blockers, copied in shape.
class_name Player extends CharacterBody3D
const KILL_Y := -30.0
const EXIT_MASK := 1
var health := 100.0
var max_health := 100.0
var peer_id := 1
var is_local := true
var dev_immortal := false
var carry = null
var net_position := Vector3.ZERO
var _dead := false
var _downed := false
var _ragdolling := false
var _vehicle = null
var _seat = null
@onready var collider: CollisionShape3D = $Collider
func _ready() -> void:
	add_to_group(&"player")
	add_to_group(&"local_player")
func is_dead() -> bool: return _dead or _downed
func is_ragdolling() -> bool: return _ragdolling
func is_in_vehicle() -> bool: return _vehicle != null
func is_sitting() -> bool: return _seat != null
func teleport(to: Vector3) -> void:
	global_position = to
	net_position = to
	velocity = Vector3.ZERO
	reset_physics_interpolation()
func _standable(feet: Vector3) -> bool:
	if not is_inside_tree(): return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.4, feet + Vector3.DOWN * 0.4, 1 | 16)
	if space.intersect_ray(q).is_empty(): return false
	if collider == null or collider.shape == null: return true
	var fit := PhysicsShapeQueryParameters3D.new()
	fit.shape = collider.shape
	fit.collision_mask = EXIT_MASK
	fit.exclude = [get_rid()]
	fit.transform = Transform3D(Basis.IDENTITY, feet + collider.position + Vector3.UP * 0.2)
	return space.intersect_shape(fit, 1).is_empty()
func _physics_process(delta: float) -> void:
	var dir := Vector2.ZERO
	if UIManager.movement_has_focus():
		dir = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	velocity.x = dir.x * 5.0
	velocity.z = dir.y * 5.0
	if not is_on_floor(): velocity.y -= 9.8 * delta
	move_and_slide()
	net_position = global_position
