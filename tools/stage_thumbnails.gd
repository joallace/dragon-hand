extends Node3D
## Renders the stage picker's thumbnails (ArenaCatalog.preview_path: one
## WebP per stage) from each Arena's `preview_shot()`. Needs a real window
## (no --headless); run it after adding or restyling a stage, then
## `godot --headless --import`:
##   godot res://tools/stage_thumbnails.tscn --resolution 1280x720 -- [only=<id>,<id> out=<dir>]
## `out=` writes elsewhere (to look at them first); default = the project's
## PREVIEW_DIR.

const SETTLE_FRAMES := 20
## Saved size (the picker crops to cover, so keep 16:9) and WebP quality.
const SIZE := Vector2i(960, 540)
const QUALITY := 0.82


func _ready() -> void:
	var only: PackedStringArray = []
	var out := ArenaCatalog.PREVIEW_DIR
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"only": only = kv[1].split(",", false)
			"out": out = kv[1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var cam := Camera3D.new()
	cam.fov = Tuning.camera.fov_single
	cam.far = Tuning.camera.far
	add_child(cam)
	cam.make_current()
	var failed := 0
	for id: StringName in ArenaCatalog.IDS:
		if not only.is_empty() and not String(id) in only:
			continue
		var arena := Arena.create(id)
		arena.radius = Tuning.match_rules.arena_radius
		add_child(arena)
		var shot := arena.preview_shot()
		cam.global_position = shot[0]
		cam.look_at(shot[1])
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		var path := "%s/%s.webp" % [out, id]
		var err := img.save_webp(path, true, QUALITY)
		print("STAGE_THUMB ", path, " ", error_string(err))
		failed += int(err != OK)
		remove_child(arena)
		arena.free()
	get_tree().quit(1 if failed > 0 else 0)
