extends Node
## Renders the lobby's character portraits (CharacterRegistry.portrait_path:
## one square WebP per character, transparent background) from a
## FighterVisual in preview mode, framed on the head and shoulders. Needs a
## real window (no --headless); run it after adding or restyling a
## character, then `godot --headless --import`:
##   godot res://tools/character_portraits.tscn -- [only=<id>,<id> out=<dir>]
## `out=` writes elsewhere (to look at them first); default = the project's
## PORTRAIT_DIR.

const SETTLE_FRAMES := 30
## Saved size (square) and WebP quality.
const SIZE := 192
const QUALITY := 0.85
## Framing, in head-to-chest lengths (the rig's chest and head joints, so
## every body_scale frames alike): view height, and the view centre's
## height above the chest joint.
const VIEW_SPANS := 3.1
const CENTRE_SPANS := 0.95
## The fighter turns this far from facing the camera (3/4 view), and the
## orthographic camera stands this far away.
const TURN_DEG := 25.0
const CAMERA_DISTANCE := 10.0


func _ready() -> void:
	var only: PackedStringArray = []
	var out := CharacterRegistry.PORTRAIT_DIR
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"only": only = kv[1].split(",", false)
			"out": out = kv[1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	# Same light as the lobby lineup.
	var u := UiTheme.tuning()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = u.lineup_ambient
	env.ambient_light_energy = u.lineup_ambient_energy
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(u.lineup_light_angles.x, u.lineup_light_angles.y, 0)
	sun.light_energy = u.lineup_light_energy
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	vp.add_child(cam)
	cam.current = true
	var failed := 0
	for id in CharacterRegistry.all_ids():
		if not only.is_empty() and not String(id) in only:
			continue
		var anchor := Node3D.new()
		anchor.rotation_degrees = Vector3(0, 180.0 + TURN_DEG, 0)
		vp.add_child(anchor)
		var v := FighterVisual.new()
		v.preview_def = CharacterRegistry.load_def(id)
		v.preview_live = true
		anchor.add_child(v)
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
		var joints: Dictionary = v.get("_joints")
		var head := (joints[&"head"] as Node3D).global_position
		var chest := (joints[&"chest"] as Node3D).global_position
		var span := head.distance_to(chest)
		var centre := chest + Vector3.UP * span * CENTRE_SPANS
		cam.size = span * VIEW_SPANS
		cam.position = Vector3(centre.x, centre.y, centre.z + CAMERA_DISTANCE)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		var path := "%s/%s.webp" % [out, id]
		var err := img.save_webp(path, true, QUALITY)
		print("PORTRAIT ", ProjectSettings.globalize_path(path), " ", error_string(err))
		failed += int(err != OK)
		vp.remove_child(anchor)
		anchor.free()
	get_tree().quit(1 if failed > 0 else 0)
