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


## names.tsv rows for one game locale ("de", "pt_BR", "zh_TW"...; "de_DE" falls back to "de"): id -> [name, near, region].
static func load_names(path: String, locale: String) -> Dictionary:
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null or locale.is_empty() or locale.begins_with("en"):
		return {}
	var rows := {}
	for raw in fa.get_as_text().split("\n"):
		var line := raw.strip_edges(false, true)
		if line.is_empty() or line.begins_with("#"):
			continue
		var c := line.split("\t")
		if c.size() < 3:
			continue
		while c.size() < 5:                      # no near, no region: the empty ends of the line are stripped above
			c.append("")
		if not rows.has(c[1]):
			rows[c[1]] = {}
		rows[c[1]][c[0]] = [c[2], c[3], c[4]]
	if rows.has(locale):
		return rows[locale]
	var lang := locale.get_slice("_", 0)
	if rows.has(lang):
		return rows[lang]
	for k in rows.keys():                    # zh_HK -> zh_TW, pt_PT -> pt_BR: the same language, another country
		if String(k).get_slice("_", 0) == lang:
			return rows[k]
	return {}


## The box's headings: [[layer id, heading], ...] in the map's order, from names.tsv's "layer:<id> en" rows; in the game's
## language where `names` (load_names) has that row too, else English. A layer with no row at all comes last, under its
## own layer word.
static func load_headings(path: String, names: Dictionary, all: Array) -> Array:
	var out: Array = []
	var seen := {}
	var fa := FileAccess.open(path, FileAccess.READ)
	for raw in (fa.get_as_text() if fa != null else "").split("\n"):
		var c := raw.strip_edges(false, true).split("\t")
		if c.size() >= 3 and c[0].begins_with("layer:") and c[1] == "en":
			seen[c[0].substr(6)] = true
			out.append([c[0].substr(6), names.get(c[0], [c[2]])[0]])
	for p in all:
		if not seen.has(p["layer"]):
			seen[p["layer"]] = true
			out.append([p["layer"], p["layer_name"]])
	return out


## The game's own names in your language on top of the English (the English still finds them in a search), and the words of
## the heading a place is under. A shop and its taxi stop share a name: "twin" holds the heading that tells them apart.
static func apply_names(all: Array, names: Dictionary, headings: Array = []) -> void:
	var over := {}
	for h in headings:
		over[h[0]] = h[1]
	var titles := {}                      # title -> the headings it's under
	for p in all:
		var n = names.get(p["id"])
		p["local"] = n[0] if n != null else ""
		p["local_near"] = n[1] if n != null else ""
		var local_region: String = n[2] if n != null else ""
		p["name_words"] = words(p["name"] + " " + p["local"])
		p["other_words"] = words(p["layer_name"] + " " + p["near"] + " " + p["region"] + " " + p["local_near"] + " " + local_region + " " + String(over.get(p["layer"], "")))
		var t := title(p)
		if not titles.has(t):
			titles[t] = {}
		titles[t][p["layer"]] = true
	for p in all:
		p["twin"] = String(over.get(p["layer"], p["layer_name"])) if titles[title(p)].size() > 1 else ""


## A place's row in a search: its title, or its name and heading when a place under another heading has the same title.
static func found_title(p: Dictionary) -> String:
	var twin := String(p.get("twin", ""))
	if twin.is_empty():
		return title(p)
	return (String(p["name"]) if String(p.get("local", "")).is_empty() else String(p["local"])) + " · " + twin


static func title(p: Dictionary) -> String:
	var name: String = p["name"] if String(p.get("local", "")).is_empty() else p["local"]
	var near: String = p.get("near", "") if String(p.get("local_near", "")).is_empty() else p["local_near"]
	if not near.is_empty() and near.to_lower() != name.to_lower():
		return name + " · near " + near
	return name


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


## The places matching what was typed, best first; an empty query = none (the panel shows its headings).
static func search(all: Array, query: String) -> Array:
	return scored(all, query).map(func(s): return s[2])


## The same with their points: [[points, order, place], ...].
static func scored(all: Array, query: String) -> Array:
	var q := words(query)
	if q.is_empty():
		return []
	var joined := " ".join(q)
	var out: Array = []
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
		out.append([score, p["order"], p])
	out.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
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


const DIRS := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]


## "340 m north-east" / "here": how far and which way a place is from where you stand. North = the top of the game's own
## map (its camera looks straight down with screen-up = world -Z, right = +X: world_map_rig.gd).
static func away(from: Vector3, to: Vector3) -> String:
	var dx := to.x - from.x
	var dz := to.z - from.z
	var d := Vector2(dx, dz).length()
	if d < 15.0:
		return "here"
	var dist := ("%.1f km" % (d / 1000.0)) if d >= 1000.0 else ("%d m" % (int(roundf(d / 10.0)) * 10))
	var deg := fposmod(rad_to_deg(atan2(dx, -dz)), 360.0)
	return dist + " " + DIRS[int(roundf(deg / 45.0)) % 8]
