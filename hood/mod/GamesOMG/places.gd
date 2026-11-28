# places.gd: every pin of the GamesOMG HOOD map that has a landing (places.tsv beside this file, written by
# tools/build-places.mjs from the map's data). No game types: tests/ reads the same file.
# Search = what F7's box finds while you type. Every word you type must start a word of the place's name, its layer, the
# place it is near or its district, in any order; the best matches first. Lower-case, accents kept.
extends RefCounted

const COLUMNS := 12


## Rows of places.tsv as dictionaries: id, layer, layer_name, name, near, region, land (Vector3), pin (Vector3), order.
static func parse(text: String) -> Array:
	var out: Array = []
	var n := 0
	for raw in text.split("\n"):
		var line := raw.strip_edges(false, true)
		if line.is_empty() or line.begins_with("#"):
			continue
		var c := line.split("\t")
		if c.size() < 9:
			push_warning("[GamesOMG Teleport] places line %d: %d columns, want %d" % [n + 1, c.size(), COLUMNS])
			continue
		var land := Vector3(c[6].to_float(), c[7].to_float(), c[8].to_float())
		var pin := land
		if c.size() >= 12:
			pin = Vector3(c[9].to_float(), c[10].to_float(), c[11].to_float())
		var p := {
			"id": c[0], "layer": c[1], "layer_name": c[2], "name": c[3],
			"near": c[4] if not c[4].is_empty() else "", "region": c[5] if not c[5].is_empty() else "",
			"land": land, "pin": pin, "order": n,
		}
		p["name_words"] = words(p["name"])
		p["other_words"] = words(p["layer_name"] + " " + p["near"] + " " + p["region"])
		out.append(p)
		n += 1
	return out


static func load_file(path: String) -> Array:
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return []
	return parse(fa.get_as_text())


static func title(p: Dictionary) -> String:
	var near: String = p.get("near", "")
	if not near.is_empty() and near.to_lower() != String(p["name"]).to_lower():
		return p["name"] + " · near " + near
	return p["name"]


static func words(s: String) -> PackedStringArray:
	var w := PackedStringArray()
	var cur := ""
	for ch in s.to_lower():
		if _is_word_char(ch):
			cur += ch
		elif not cur.is_empty():
			w.append(cur)
			cur = ""
	if not cur.is_empty():
		w.append(cur)
	return w


static func _is_word_char(ch: String) -> bool:
	var c := ch.unicode_at(0)
	if c >= 48 and c <= 57:
		return true
	return ch.to_upper() != ch.to_lower() or c > 0x2E80   # a letter in any script (CJK has no case)


## The places matching what was typed, best first; an empty query = none (the panel shows its hint).
static func search(all: Array, query: String, max_n: int = 200) -> Array:
	var q := words(query)
	if q.is_empty():
		return []
	var joined := " ".join(q)
	var scored: Array = []
	for p in all:
		var score := 0
		var ok := true
		for t in q:
			var s := _best(p["name_words"], t, 3)
			if s == 0:
				s = _best(p["other_words"], t, 1)
			if s == 0:
				ok = false
				break
			score += s
		if not ok:
			continue
		var name := " ".join(p["name_words"])
		if name == joined:
			score += 20
		elif name.begins_with(joined):
			score += 10
		scored.append([score, p["order"], p])
	scored.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = []
	for i in mini(max_n, scored.size()):
		out.append(scored[i][2])
	return out


# a word that IS the typed word scores 2x weight, one it starts scores 1x weight; 0 = no match
static func _best(ws: PackedStringArray, t: String, weight: int) -> int:
	var best := 0
	for w in ws:
		if w == t:
			return 2 * weight
		if w.begins_with(t):
			best = weight
	return best


## "1.2 km" / "340 m" / "here": how far a place is from where you stand (distance only until the map's north is read).
static func away(from: Vector3, to: Vector3) -> String:
	var d := Vector2(to.x - from.x, to.z - from.z).length()
	if d < 15.0:
		return "here"
	if d >= 1000.0:
		return "%.1f km" % (d / 1000.0)
	return "%d m" % (int(roundf(d / 10.0)) * 10)
