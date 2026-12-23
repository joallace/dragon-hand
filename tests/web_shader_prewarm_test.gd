extends Node
## Headless test for the web build's shader prewarm (docs/web_performance.md,
## addons/web_shader_prewarm): the recorded program list is whole, and the
## web presets ship and load the script. A list older than the shaders is no
## failure (it only helps less, and the export warns): it is printed.
##   godot --headless res://tests/web_shader_prewarm_test.tscn

const PrewarmList := preload("res://addons/web_shader_prewarm/prewarm_list.gd")
const PLUGIN := "res://addons/web_shader_prewarm/plugin.cfg"
const PRESETS: Array[String] = ["Web", "Web Probe"]
const BREAK := "\n\n"  # shader_prewarm.js joins a source's blocks with it

var _ok := true


func _ready() -> void:
	_test_list()
	_test_wiring()
	var why := PrewarmList.stale_reason()
	if why != "":
		print("note: %s (tools/web_shader_prewarm.py record)" % why)
	print("PASS web_shader_prewarm_test" if _ok else "FAIL web_shader_prewarm_test")
	get_tree().quit(0 if _ok else 1)


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


func _test_list() -> void:
	var list := PrewarmList.read()
	var blocks: Array = list.get("blocks", [])
	var programs: Array = list.get("programs", [])
	_check(not blocks.is_empty() and not programs.is_empty(), "the list has blocks and programs")
	_check(list.get("context") is Dictionary, "the list has the engine's context settings")
	var bad := 0
	var stage := false
	for p: Dictionary in programs:
		var vertex := _source(blocks, p.get("v", []))
		var fragment := _source(blocks, p.get("f", []))
		for source in [vertex, fragment]:
			bad += int(not source.contains("void main("))
		stage = stage or fragment.contains("stage_kind")
	_check(bad == 0, "every program has a whole vertex and fragment source (%d don't)" % bad)
	_check(stage, "the stages' shared shader, the slowest compile, is listed")


## "" when a block is missing.
func _source(blocks: Array, indices: Array) -> String:
	var parts: PackedStringArray = []
	for i: float in indices:
		if int(i) < 0 or int(i) >= blocks.size():
			return ""
		parts.append(blocks[int(i)])
	return BREAK.join(parts)


func _test_wiring() -> void:
	for file in PrewarmList.FILES:
		_check(FileAccess.file_exists(PrewarmList.DIR + file), "%s exists" % file)
	var enabled: PackedStringArray = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	_check(PLUGIN in enabled, "the export plugin is enabled")
	var presets := ConfigFile.new()
	_check(presets.load("res://export_presets.cfg") == OK, "the export presets read")
	var found := 0
	for section in presets.get_sections():
		if not presets.has_section_key(section, "name"):
			continue
		# The list is a resource to Godot: it ships beside the page, not also
		# in the pck, nor do the copies in earlier builds.
		var excluded: String = presets.get_value(section, "exclude_filter", "")
		for pattern: String in ["addons/web_shader_prewarm/*", "builds/*"]:
			_check(excluded.contains(pattern), "%s leaves %s out of the pck" % [presets.get_value(section, "name"), pattern])
		if not String(presets.get_value(section, "name", "")) in PRESETS:
			continue
		found += 1
		var head: String = presets.get_value(section + ".options", "html/head_include", "")
		_check(head.contains(PrewarmList.FILES[0]), "%s loads the script" % presets.get_value(section, "name"))
	_check(found == PRESETS.size(), "both web presets exist")
