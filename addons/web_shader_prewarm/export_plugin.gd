@tool
extends EditorExportPlugin
## Web export: copies shader_prewarm.js and its program list next to the
## page (the preset's html/head_include loads the script). Warns when the
## list was recorded with other shaders or another engine than this export's:
## harmless (what changed compiles late, as without it), but worth a rerun of
## tools/web_shader_prewarm.py.

const PrewarmList := preload("res://addons/web_shader_prewarm/prewarm_list.gd")


func _get_name() -> String:
	return "web_shader_prewarm"


func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
	if not features.has("web"):
		return
	var dir := path.get_base_dir()
	if dir.is_relative_path():
		dir = ProjectSettings.globalize_path("res://").path_join(dir)
	for file in PrewarmList.FILES:
		var err := DirAccess.copy_absolute(ProjectSettings.globalize_path(PrewarmList.DIR + file), dir.path_join(file))
		if err != OK:
			push_error("web_shader_prewarm: %s not copied to %s (%s)" % [file, dir, error_string(err)])
	var why := PrewarmList.stale_reason()
	if why != "":
		push_warning("web_shader_prewarm: %s; rerun tools/web_shader_prewarm.py record" % why)
