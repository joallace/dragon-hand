extends Node
## Headless test: every tuning .tres holds each Object-typed exported
## property explicitly. Exporting converts the .tres to binary in the editor,
## where a script default that isn't a constant (`= GaitStyle.new()`) can't
## be evaluated: a property the .tres leaves out ships as null. That made
## Tuning.anim.gait null in exported builds only, the walk falling back to
## WalkGait.MIN_CYCLE steps (feet shuffling in place).
##   godot --headless res://tests/tuning_export_test.tscn

var _failed := false


func _ready() -> void:
	var checked := 0
	for key: String in Tuning.REGISTRY:
		var path: String = Tuning.DIR + key + ".tres"
		if not FileAccess.file_exists(path):
			continue
		var text := FileAccess.get_file_as_string(path)
		var script: Script = Tuning.REGISTRY[key]
		for p in script.get_script_property_list():
			if p["type"] != TYPE_OBJECT or not (p["usage"] & PROPERTY_USAGE_STORAGE):
				continue
			checked += 1
			var name := String(p["name"])
			_check(text.contains("\n%s = " % name),
					"%s.tres stores %s (an object default ships as null in exports)" % [key, name])
		# The loaded value is there too (not the script default rebuilt).
		var r := load(path)
		for p in script.get_script_property_list():
			if p["type"] == TYPE_OBJECT and p["usage"] & PROPERTY_USAGE_STORAGE:
				_check(r.get(p["name"]) != null, "%s.%s loads non-null" % [key, p["name"]])
	_check(checked > 0, "found Object-typed tuning properties to check")
	print("TUNING EXPORT TEST ", "FAIL" if _failed else "PASS")
	get_tree().quit(1 if _failed else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		print("FAIL: ", what)
