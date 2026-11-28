# tp_line.gd: reads and writes a teleport line. No game types, so tests/ runs it without the game.
# The map's Copy Teleport Command button copies "/tp x y z" (Godot metres, y = where your feet go, the game's own frame:
# Player.global_position). Also read: "/tp x z" and "/tp x ~ z" (no height: the mod finds the ground from above), with or
# without the slash, commas or spaces between, a decimal point, anywhere in a pasted line.
extends RefCounted

const N := "-?\\d{1,6}(?:\\.\\d+)?"
# far past anything the game ships (Brokhattan is well under 2 km across): a number this size is not a position
const LIMIT := 50000.0

static var _three: RegEx
static var _two: RegEx
static var _looks: RegEx


static func _compile() -> void:
	if _three != null:
		return
	_three = RegEx.create_from_string("(?i)(?:^|[^a-z0-9])/?tp\\s+(" + N + ")[\\s,;]+(" + N + "|~)[\\s,;]+(" + N + ")(?![\\d.])")
	_two = RegEx.create_from_string("(?i)(?:^|[^a-z0-9])/?tp\\s+(" + N + ")[\\s,;]+(" + N + ")(?![\\d.]|[\\s,;]+(?:" + N + "|~))")
	_looks = RegEx.create_from_string("(?i)(?:^|\\s)/?tp(?:\\s|$)")


## {} when the text holds no line; else {x, z, y (null = find the ground)}.
static func parse(text: String) -> Dictionary:
	_compile()
	if text.is_empty() or text.length() > 2000:
		return {}
	var m := _three.search(text)
	if m != null:
		var x = _num(m.get_string(1))
		var z = _num(m.get_string(3))
		if x == null or z == null:
			return {}
		var y = null
		if m.get_string(2) != "~":
			y = _num(m.get_string(2))
			if y == null:
				return {}
		return {"x": x, "y": y, "z": z}
	m = _two.search(text)
	if m != null:
		var x2 = _num(m.get_string(1))
		var z2 = _num(m.get_string(2))
		if x2 != null and z2 != null:
			return {"x": x2, "y": null, "z": z2}
	return {}


## Does the text look like someone MEANT a /tp line (so a refusal says why, instead of opening the search)?
static func looks_like_tp(text: String) -> bool:
	_compile()
	return not text.is_empty() and _looks.search(text) != null


static func format(x: float, y, z: float) -> String:
	return "/tp " + f(x) + " " + ("~" if y == null else f(float(y))) + " " + f(z)


static func format_v(v: Vector3) -> String:
	return format(v.x, v.y, v.z)


## One decimal: the city is tight (doorways, alleys), so whole metres can put you in a wall.
static func f(v: float) -> String:
	var s := "%.1f" % v
	return "0.0" if s == "-0.0" else s


static func _num(s: String):
	if not s.is_valid_float():
		return null
	var v := s.to_float()
	if is_nan(v) or is_inf(v) or absf(v) > LIMIT:
		return null
	return v
