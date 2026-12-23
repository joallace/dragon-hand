extends SceneTree
## Sets the import settings of the menus' baked pictures (stage thumbnails,
## character portraits) to lossy WebP. Godot imports a new picture lossless,
## which stores these already lossy WebPs at several times their size in the
## web download. Run it after adding a picture, then import again:
##   godot --headless --import
##   godot --headless --script res://tools/generate_picture_imports.gd
##   godot --headless --import
## tests/load_hitches_test fails on a picture this wasn't run for.

## (Paths spelled out: a --script run compiles before the autoloads exist,
## so ArenaCatalog / CharacterRegistry can't be named here.)
const DIRS: Array[String] = ["res://assets/ui/stages", "res://assets/ui/portraits"]
## ResourceImporterTexture `compress/mode`: 1 = lossy.
const LOSSY := 1
const QUALITY := 0.85


func _init() -> void:
	var failed := false
	for dir in DIRS:
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".webp.import"):
				continue
			var path := dir.path_join(file)
			var cf := ConfigFile.new()
			var err := cf.load(path)
			if err == OK:
				cf.set_value("params", "compress/mode", LOSSY)
				cf.set_value("params", "compress/lossy_quality", QUALITY)
				err = cf.save(path)
			if err != OK:
				failed = true
				printerr("%s: %s" % [path, error_string(err)])
			else:
				print("lossy: ", path)
	quit(1 if failed else 0)
