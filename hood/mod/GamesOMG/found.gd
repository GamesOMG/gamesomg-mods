# found.gd: the places you've ticked off, in one small text file in HOOD's own user folder (beside its settings, never in a
# save). Not in the mod's folder: every update, the zip's and the Workshop's, replaces that one.
# A line = which list, a tab, the place's id. The list is the save slot you're playing (slot_1 ... slot_4); "other" is
# every game that isn't one of your saves: a friend's you joined, one with saving off, or a HOOD that doesn't say.
# A tick for a place this version doesn't list stays in the file and shows nowhere. No game types: tests/ reads the file too.
extends RefCounted

const FILE := "user://gamesomg_teleport_found.txt"
const OTHER := "other"
const MAX_BYTES := 262144
const HEAD := "# GamesOMG Teleport: the places you ticked. One line each: the save slot, a tab, the place. Delete this file to start over.\n"

var path := FILE
var list := OTHER
var ids := {}                         # place id -> true: the running list
var _todo := {}                       # place id -> ticked or not: what the file doesn't have yet (it couldn't be written)


## Switch to a save's list, read fresh from the file. Called each time the box opens.
func use(which: String) -> void:
	if which != list:
		list = which
		ids = {}
		_todo = {}
	var all = read()
	if all != null:
		_merge(all)


func has(id: String) -> bool:
	return ids.has(id)


## Tick or untick one place and write it down. false = it counts for now, but the file couldn't be written.
func put(id: String, on: bool) -> bool:
	_todo[id] = on
	var all = read()
	if all == null:
		_merge({list: ids})
		return false
	_merge(all)
	all[list] = ids
	if not write(all):
		return false
	_todo = {}
	return true


## Empty one list: a new game started in that slot.
func forget(which: String) -> void:
	if which == list:
		ids = {}
		_todo = {}
	var all = read()
	if all != null and all.has(which):
		all.erase(which)
		write(all)


func _merge(all: Dictionary) -> void:
	ids = all.get(list, {}).duplicate()
	for id in _todo:
		if _todo[id]:
			ids[id] = true
		else:
			ids.erase(id)


## Every list in the file: list -> {place id: true}. No file, an empty one or lines that make no sense are just no ticks.
## null = the file is there and can't be opened right now, so nobody may write over it.
func read():
	var at := path
	if not FileAccess.file_exists(at):
		at = path + ".tmp"                # stopped between write()'s two steps
		if not FileAccess.file_exists(at):
			return {}
	var fa := FileAccess.open(at, FileAccess.READ)
	if fa == null:
		return null
	var bytes := fa.get_buffer(mini(fa.get_length(), MAX_BYTES))
	fa.close()
	for i in bytes.size():                # ids are plain ASCII; anything else is damage and spoils only its own line
		var b := bytes[i]
		if b == 13:
			bytes[i] = 10
		elif b > 126 or (b < 32 and b != 9 and b != 10):
			bytes[i] = 63
	var out := {}
	for line in bytes.get_string_from_ascii().split("\n", false):
		var c := line.split("\t")
		if c.size() != 2 or not (c[0] == OTHER or (c[0].begins_with("slot_") and c[0].substr(5).is_valid_int())) or not _is_id(c[1]):
			continue
		if not out.has(c[0]):
			out[c[0]] = {}
		out[c[0]][c[1]] = true
	return out


static func _is_id(s: String) -> bool:
	if s.is_empty() or s.length() > 100:
		return false
	for ch in s:
		if not (ch == "-" or ch == "_" or ch == "." or (ch >= "0" and ch <= "9") or (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z")):
			return false
	return true


## Written beside the old file and then put in its place, so a crash half way leaves one of the two whole.
func write(all: Dictionary) -> bool:
	var text := HEAD
	var lists := all.keys()
	lists.sort()
	for l in lists:
		var places: Array = all[l].keys()
		places.sort()
		for id in places:
			text += "%s\t%s\n" % [l, id]
	var fa := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if fa == null:
		return false
	fa.store_string(text)
	var ok := fa.get_error() == OK
	fa.close()
	return ok and DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path)) == OK
