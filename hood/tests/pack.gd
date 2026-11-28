# pack.gd: packs tests/stub into a .pck for the official export template (run by run.ps1 with the editor, headless).
#   Godot_v4.7.2-stable_win64_console.exe --headless --script pack.gd -- <stub dir> <out.pck>
extends SceneTree

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src: String = args[0].replace("\\", "/").trim_suffix("/") + "/"
	var out: String = args[1]
	var p := PCKPacker.new()
	var err := p.pck_start(out)
	var n := 0
	for rel in _walk(src, ""):
		if rel.begins_with(".godot/") and rel != ".godot/global_script_class_cache.cfg":
			continue
		if rel.ends_with(".uid") or rel.ends_with(".import"):
			continue
		err = max(err, p.add_file("res://" + rel, src + rel))
		n += 1
	err = max(err, p.flush())
	print("packed %d files into %s: %s" % [n, out, "OK" if err == OK else "error %d" % err])
	quit(0 if err == OK else 1)


func _walk(base: String, rel: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(base + rel)
	if d == null:
		return out
	d.include_hidden = true
	for f in d.get_files():
		out.append(rel + f)
	for sub in d.get_directories():
		out.append_array(_walk(base, rel + sub + "/"))
	return out
