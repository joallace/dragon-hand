@tool
extends RefCounted
## The recorded program list (shader_prewarm.json) and whether it still
## matches the project: it stores the engine version and a hash of every
## shader source it was recorded with.

const DIR := "res://addons/web_shader_prewarm/"
const LIST := "shader_prewarm.json"
const FILES: Array[String] = ["shader_prewarm.js", LIST]
## Where shaders live: .gdshader / .gdshaderinc files, and scripts holding
## shader code.
const SOURCE_DIRS: Array[String] = ["res://core", "res://gameplay", "res://presentation", "res://scenes", "res://ui"]
const INLINE_MARK := "shader_type "


static func read() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + LIST))
	return parsed if parsed is Dictionary else {}


## "" while the list matches, else what differs.
static func stale_reason() -> String:
	var list := read()
	if list.is_empty():
		return "no program list"
	if list.get("engine", "") != engine():
		return "the list is from engine %s, this is %s" % [list.get("engine", "?"), engine()]
	if list.get("shaders", "") != shaders_hash():
		return "shader sources changed since the list was recorded"
	return ""


static func engine() -> String:
	return Engine.get_version_info()["string"]


## Hash of every shader file and of every script with shader code in it.
static func shaders_hash() -> String:
	var files: PackedStringArray = []
	for dir in SOURCE_DIRS:
		_collect(dir, files)
	files.sort()
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		if path.get_extension() == "gd" and not text.contains(INLINE_MARK):
			continue
		h.update((path + "\n" + text + "\n").to_utf8_buffer())
	return h.finish().hex_encode()


static func _collect(dir: String, into: PackedStringArray) -> void:
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() in ["gd", "gdshader", "gdshaderinc"]:
			into.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub), into)
