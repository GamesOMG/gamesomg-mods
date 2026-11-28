# mover.gd: finds the landing, moves you, watches the landing, takes you back. Everything the game offers is looked up by
# name at run time (its classes, autoloads and the local player's group), never compiled in: a HOOD update that renames
# something makes one feature say so, it never stops the mod (or the game) loading.
#
# How HOOD moves a player itself (read from build 26998953): Player.teleport(to) sets global_position and net_position,
# zeroes velocity and resets physics interpolation. Its taxi (Taxi._arrive_later), its dressing view, its floor guard and
# its void guard all use it. The taxi finds the ground with one ray from 2.5 m above the stop to 4 m below on layer 1;
# Player._standable(feet) is the game's own "is there room to stand here" (a short ray down on layers 1|16, then the
# player's collider fitted against Vehicle.EXIT_MASK). Building interiors switch their collision off when nobody is near
# (BuildingInterior._set_awake: process_mode DISABLED), so an interior spot is trusted at the line's own height and the
# interior is woken (refresh_activation) the moment you arrive, the same thing the game's floor guard does.
extends RefCounted

const TpLine = preload("tp_line.gd")

const GROUND_MASK := 1 | 16          # Player._standable's ray mask
const DROP_LIMIT := 6.0              # metres below the landing in the first seconds = the landing failed
const WATCH_SECONDS := 3.0
const STRAY_LIMIT := 15.0            # metres off the landing after WATCH_SECONDS = the game moved you again
const RING := [0.8, 1.6, 2.4, 3.2]   # how far around a crowded landing to look for room to stand

var host: Node
var back_pos = null                  # Vector3 or null
var back_label := ""
var last_label := ""
var _classes := {}
var _watch := false
var _watch_from := Vector3.ZERO
var _watch_land := Vector3.ZERO
var _watch_start := 0.0
var _watch_until := 0.0


func _init(h: Node) -> void:
	host = h


func log_line(s: String) -> void:
	print("[GamesOMG Teleport] " + s)


## A game class by its class_name (Player, JuicyWindow, BuildingInterior, Vehicle, UITheme), or null.
func cls(name: String):
	if _classes.has(name):
		return _classes[name]
	var found = null
	for row in ProjectSettings.get_global_class_list():
		if String(row.get("class", "")) == name:
			found = load(String(row.get("path", "")))
			break
	_classes[name] = found
	return found


func ui():
	return host.get_node_or_null(^"/root/UIManager")


func player():
	if not host.is_inside_tree():
		return null
	var p = host.get_tree().get_first_node_in_group(&"local_player")
	if p == null or not is_instance_valid(p) or not (p is Node3D):
		return null
	return p


func _has(o, m: String) -> bool:
	return o != null and is_instance_valid(o) and o.has_method(m)


func _yes(o, m: String) -> bool:
	return _has(o, m) and bool(o.call(m))


## Why you can't be moved right now, or "". ignore = our own box's window (it is open while you pick).
func blocked(p, ignore = null) -> String:
	var u = ui()
	if p == null or (u != null and "gameplay_active" in u and not u.gameplay_active):
		return "Load into the city first."
	if u != null and "cinematic" in u and u.cinematic:
		return "Wait for the cutscene to end. Nothing moved."
	if _yes(p, "is_dead"):
		return "You're down. Nothing moved."
	if _yes(p, "is_ragdolling"):
		return "Get back on your feet first. Nothing moved."
	if _yes(p, "is_in_vehicle"):
		return "Get out of the car first. Nothing moved."
	if _yes(p, "is_sitting"):
		return "Stand up first. Nothing moved."
	var carry = p.get("carry")
	if _yes(carry, "is_carrying"):
		return "Put down what you're carrying first. Nothing moved."
	var heists = host.get_node_or_null(^"/root/Heists")
	if _yes(heists, "is_running"):
		return "Not during a job: finish the heist first. Nothing moved."
	if u != null and "open_stack" in u:
		for w in u.open_stack:
			if w == ignore or not is_instance_valid(w):
				continue
			if "blocks_gameplay" in w and w.blocks_gameplay:
				return "Close the game's menu first. Nothing moved."
	return ""


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, GROUND_MASK)
	q.exclude = exclude
	return space.intersect_ray(q)


func interior_at(at: Vector3):
	var bi = cls("BuildingInterior")
	if bi == null or not host.is_inside_tree():
		return null
	var b = bi.around(at + Vector3.UP * 0.5, host.get_tree())
	return b if b != null and is_instance_valid(b) else null


func on_map(at: Vector3) -> bool:
	var v = cls("Vehicle")
	if v == null:
		return at.y > -30.0
	return bool(v.on_playable_map(at))


func standable(p, feet: Vector3) -> bool:
	if _has(p, "_standable"):
		return bool(p.call("_standable", feet))
	return true


## Where a line lands you, or why it can't. Moves nothing. y = null: find the ground from above.
## {ok, land, why, interior}
func resolve(p, x: float, y, z: float) -> Dictionary:
	var line := TpLine.format(x, y, z)
	if p == null:
		return {"ok": false, "why": "Load into the city first."}
	if y != null:
		var inside = interior_at(Vector3(x, float(y), z))
		if inside != null:
			# its floor has no collision until someone is near: trust the line's height, wake it on arrival
			return {"ok": true, "land": Vector3(x, float(y) + 0.05, z), "interior": inside, "why": ""}
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var ex := [p.get_rid()]
	var hit := {}
	if y != null:
		var yy := float(y)
		hit = _ray(space, Vector3(x, yy + 2.5, z), Vector3(x, yy - 7.5, z), ex)
		if hit.is_empty():
			hit = _ray(space, Vector3(x, yy + 60.0, z), Vector3(x, yy - 140.0, z), ex)
	else:
		hit = _ray(space, Vector3(x, 600.0, z), Vector3(x, -40.0, z), ex)
	if hit.is_empty():
		return {"ok": false, "why": "No ground under " + line + ". That spot is off the map. Nothing moved."}
	var feet: Vector3 = hit["position"]
	if not on_map(feet):
		return {"ok": false, "why": line + " is outside the city. Nothing moved."}
	if (hit["normal"] as Vector3).y < 0.7 or not standable(p, feet):
		var room = _room_near(p, space, feet, ex)
		if room == null:
			return {"ok": false, "why": "No room to stand at " + line + " (a wall, a car or a crowd is there). Nothing moved."}
		feet = room
	return {"ok": true, "land": feet + Vector3.UP * 0.05, "interior": interior_at(feet), "why": ""}


func _room_near(p, space: PhysicsDirectSpaceState3D, feet: Vector3, ex: Array):
	for r in RING:
		for i in 8:
			var a := TAU * i / 8.0
			var c := feet + Vector3(cos(a) * r, 0.0, sin(a) * r)
			var h := _ray(space, c + Vector3.UP * 1.5, c + Vector3.DOWN * 1.5, ex)
			if h.is_empty() or (h["normal"] as Vector3).y < 0.7:
				continue
			var spot: Vector3 = h["position"]
			if absf(spot.y - feet.y) > 0.6 or not on_map(spot):
				continue
			if standable(p, spot):
				return spot
	return null


func _move(p, to: Vector3) -> void:
	if _has(p, "teleport"):
		p.call("teleport", to)
	else:
		p.global_position = to
		if "velocity" in p:
			p.velocity = Vector3.ZERO
		if p.has_method("reset_physics_interpolation"):
			p.reset_physics_interpolation()
	var inside = interior_at(to)
	if _has(inside, "refresh_activation"):
		inside.call("refresh_activation")


## Moves you to land (from resolve). Returns what to tell you.
func go(land: Vector3, label: String, ignore = null) -> String:
	var p = player()
	var b := blocked(p, ignore)
	if not b.is_empty():
		return b
	var from: Vector3 = p.global_position
	_move(p, land)
	back_pos = from
	back_label = ""
	last_label = label
	_start_watch(from, land)
	log_line("teleported %s -> %s%s" % [TpLine.format_v(from), TpLine.format_v(land), (" (" + label + ")") if not label.is_empty() else ""])
	return (label if not label.is_empty() else "There") + ". F10 takes you back."


## F10: back to where you stood before the last teleport; again swaps back.
func back(ignore = null, key_name := "F10") -> String:
	if back_pos == null:
		return "Nowhere to go back to yet: teleport somewhere first."
	var p = player()
	var b := blocked(p, ignore)
	if not b.is_empty():
		return b
	var from: Vector3 = p.global_position
	var to: Vector3 = back_pos
	_move(p, to)
	var name := back_label
	back_pos = from
	back_label = last_label
	last_label = name
	_start_watch(from, to)
	log_line("back %s -> %s" % [TpLine.format_v(from), TpLine.format_v(to)])
	return "Back" + ((" at " + name) if not name.is_empty() else " where you were") + ". " + key_name + " again swaps back."


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _start_watch(from: Vector3, land: Vector3) -> void:
	_watch = true
	_watch_from = from
	_watch_land = land
	_watch_start = _now() + 0.3
	_watch_until = _now() + WATCH_SECONDS


func watching() -> bool:
	return _watch


## Every physics frame. Returns a message when it had to step in, else "".
func tick() -> String:
	if not _watch:
		return ""
	var p = player()
	if p == null:
		_watch = false
		return ""
	var now := _now()
	if now < _watch_start:
		return ""
	var pos: Vector3 = p.global_position
	if pos.y < _watch_land.y - DROP_LIMIT:
		_watch = false
		_move(p, _watch_from)
		back_pos = null
		log_line("landing %s dropped to y %.1f; put back at %s" % [TpLine.format_v(_watch_land), pos.y, TpLine.format_v(_watch_from)])
		return "That landing dropped you, so you're back where you stood. Tell us which spot it was."
	if now >= _watch_until:
		_watch = false
		var d := Vector2(pos.x - _watch_land.x, pos.z - _watch_land.z).length()
		if d > STRAY_LIMIT:
			log_line("after %.0f s the player is %.0f m from the landing %s" % [WATCH_SECONDS, d, TpLine.format_v(_watch_land)])
			return "The game didn't keep you there. Try again once you're out of a fight or a menu."
	return ""
