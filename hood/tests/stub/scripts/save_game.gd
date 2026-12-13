# Stand-in for HOOD's SaveGame: which slot runs and where its file is (scripts/autoload/save_game.gd, build 27245245).
extends Node
var enabled := true
var slot_index := 2
var _loaded_from_disk := true
func slot_path(index: int) -> String: return "user://saves/slot_%d.json" % index
