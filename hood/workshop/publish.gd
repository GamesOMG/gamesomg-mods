# publish.gd: uploads GamesOMG Teleport to the Steam Workshop through the game's own HoodWorkshop.publish (what the MODS
# window's PUBLISH button calls). Started by a temporary override.cfg beside HOOD.exe; never in a release.
# Uploads only when Steam is signed in as GamesOMG (Jason 2026-12-08: "swap me to gamesomg for this type of stuff").
# workshop/mod.json holds our item's workshop_id, so this updates that item; without it a second one would be made.
# The description is workshop/description.txt, the change note workshop/changenote.txt.
extends Node

const ID := "gamesomg_teleport"
const ACCOUNT := 76561198042260039

var f: FileAccess


func note(s: String) -> void:
	f.store_line(Time.get_time_string_from_system() + " " + s)
	f.flush()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioServer.set_bus_mute(0, true)
	var cf := ConfigFile.new()
	cf.load("res://GamesOMG/survey.cfg")
	f = FileAccess.open(String(cf.get_value("survey", "out")) + "/publish-log.txt", FileAccess.WRITE)
	_go.call_deferred()


func _go() -> void:
	await get_tree().create_timer(12.0).timeout
	var loader = get_node(^"/root/HoodModLoader")
	var steam = Engine.get_singleton("Steam")
	var me := int(steam.getSteamID())
	var shop = loader.workshop
	var row: Dictionary = loader.mod(ID)
	note("steam %d %s, available=%s, error='%s' type=%s workshop_id=%s" % [me, steam.getPersonaName(), shop.available(), row.get("error"), row.get("type"), row.get("workshop_id")])
	if me != ACCOUNT or row.is_empty() or String(row["error"]) != "" or int(row.get("workshop_id", 0)) <= 0 or not shop.available():
		note("STOP: nothing uploaded")
		await done()
		return
	shop.publish_progress.connect(func(s): note("stage: " + s))
	shop.publish_done.connect(func(ok, text, id, legal):
		note("RESULT ok=%s id=%d legal=%s text=%s" % [ok, id, legal, text])
		done())
	shop.publish(row, "GamesOMG Teleport", FileAccess.get_file_as_string("res://GamesOMG/description.txt"),
		String(row["path"]).path_join("preview.png"), "public", FileAccess.get_file_as_string("res://GamesOMG/changenote.txt").strip_edges(), ["UI", "World", "Quality of Life"])


func done() -> void:
	await get_tree().create_timer(2.0).timeout
	note("DONE")
	get_tree().quit()
