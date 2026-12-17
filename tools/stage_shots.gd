extends Node3D
## Screenshots of every stage from fixed views, to compare a stage's look
## before and after a rendering change (the shared stage shader). Each
## stage is built off a fixed radius, lit, and shot from its picker
## thumbnail view, from above the ring (the ground) and from the ring
## looking out (the scenery, the city). TIME-driven shaders (water) only
## match between runs with `--fixed-fps 60` (web_tools.sh passes it).
## Web (no files): STAGE_SHOT <stage>_<view> <base64 PNG> lines, which
## `tools/web_tools.sh tool=stages` saves to builds/web-tools/shots/;
## desktop (needs a window): PNGs in `out=`.
##   tools/web_tools.sh tool=stages [only=cristo_redentor,giza]
##   godot res://tools/stage_shots.tscn --resolution 1280x720 -- out=<dir>
## Prints STAGE_SHOTS DONE last.

## Frames drawn before each shot (shaders compile, the stage settles).
const SETTLE_FRAMES := 20
## Shots are scaled down to this width (smaller console lines; both runs
## of a comparison scale the same).
const SHOT_WIDTH := 640

var _only: PackedStringArray = []
var _out := "user://stage_shots"


func _ready() -> void:
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"only": _only = kv[1].split(",", false)
			"out": _out = kv[1]
	if not OS.has_feature("web"):
		DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("STAGE_SHOTS DONE")
	get_tree().quit(0)


func _run() -> void:
	var radius := Tuning.match_rules.arena_radius
	for id: StringName in ArenaCatalog.IDS:
		if not _only.is_empty() and not String(id) in _only:
			continue
		var arena := Arena.create(id)
		arena.radius = radius
		add_child(arena)
		var cam := Camera3D.new()
		cam.far = Tuning.camera.far
		add_child(cam)
		cam.current = true
		var thumb := arena.preview_shot()
		var views := {
			"thumb": [thumb[0], thumb[1]],
			"ground": [Vector3(0.0, radius * 0.9, radius * 0.55), Vector3.ZERO],
			"out": [Vector3(0.0, 2.0, radius * 0.5), Vector3(0.0, 6.0, -radius * 4.0)],
		}
		for view: String in views:
			cam.look_at_from_position(views[view][0], views[view][1])
			await _shot("%s_%s" % [id, view])
		remove_child(cam)
		cam.free()
		remove_child(arena)
		arena.free()


func _shot(name: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(SHOT_WIDTH, int(SHOT_WIDTH * img.get_height() / float(img.get_width())), Image.INTERPOLATE_BILINEAR)
	if OS.has_feature("web"):
		print("STAGE_SHOT %s %s" % [name, Marshalls.raw_to_base64(img.save_png_to_buffer())])
		return
	var path := "%s/%s.png" % [_out, name]
	print("STAGE_SHOTS %s %s" % [path, error_string(img.save_png(path))])
