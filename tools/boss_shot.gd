extends Node
## Renders the final boss's model (SPEC_story §10.3) with the game's shaders,
## before he has a CharacterDef: turnaround, close-ups, with the greatsword,
## and next to the six generals at their own sizes. Prints every height.
## Needs a real window (no --headless):
##   godot res://tools/boss_shot.tscn -- out=<dir> [only=front,lineup]
## Colours and size live here until generate_moves.gd has his profile.

const MODEL := "res://assets/models/fighter_dragon_emperor.glb"
const SWORD := "res://assets/models/greatsword.glb"
const SCALE := 1.5  # build_fighter.py EMPEROR_SCALE; the tallest general's is 1.32
const COLOR := Color(0.95, 0.95, 0.97)
const PALETTE := {
	"primary_dark": Color(0.68, 0.71, 0.8), "skin": Color(0.93, 0.86, 0.72), "cloth": Color(0.62, 0.03, 0.09),
	"trim": Color(0.96, 0.92, 0.82), "hair": Color(0.1, 0.08, 0.11), "sole": Color(0.07, 0.25, 0.85),
}
const SWORD_POSE := {
	&"sh_r": Vector3(14, 0, 30), &"el_r": Vector3(84, 0, 0), &"wr_r": Vector3(0, -34, 0), &"sh_l": Vector3(-8, 0, -22), &"el_l": Vector3(38, 0, 0),
	&"hip_l": Vector3(8, 0, -8), &"hip_r": Vector3(-6, 0, 8), &"kn_l": Vector3(-10, 0, 0),
}
## A leg raised high, to see what the hip and knee armour does.
const KICK_POSE := {&"hip_l": Vector3(75, 0, -8), &"kn_l": Vector3(-60, 0, 0), &"hip_r": Vector3(-8, 0, 6)}
## The grip in the right hand's space, blade out past the thumb.
const GRIP_AT := Vector3(0, -0.13, -0.045)
## name: [size (px), view height (m), look-at height (m), yaw (deg, 0 = from
## the front), pitch (deg), pose]
const SHOTS := {
	"front": [Vector2i(900, 1200), 4.0, 1.75, 0.0, 4.0, "idle"],
	"three_quarter": [Vector2i(900, 1200), 4.0, 1.75, 35.0, 6.0, "idle"],
	"side": [Vector2i(1200, 1200), 4.0, 1.75, 90.0, 4.0, "idle"],
	"back": [Vector2i(900, 1200), 4.0, 1.75, 180.0, 6.0, "idle"],
	"back_three_quarter": [Vector2i(1200, 1200), 4.0, 1.75, 145.0, 10.0, "idle"],
	"face": [Vector2i(1200, 1200), 1.75, 2.75, 28.0, 2.0, "idle"],
	"chest": [Vector2i(1200, 1200), 1.7, 1.95, -18.0, 4.0, "idle"],
	"legs": [Vector2i(1000, 1000), 1.7, 0.75, 0.0, 4.0, "idle"],
	"legs_left": [Vector2i(1000, 1000), 1.7, 0.75, -50.0, 4.0, "idle"],
	"legs_right": [Vector2i(1000, 1000), 1.7, 0.75, 50.0, 4.0, "idle"],
	"legs_kick": [Vector2i(1000, 1000), 2.4, 1.0, -35.0, 4.0, "kick"],
	"sword": [Vector2i(1200, 1200), 5.4, 2.35, 12.0, 4.0, "sword"],
}
const LINEUP_SIZE := Vector2i(2200, 900)
const LINEUP_GAP := 1.95
const SETTLE_FRAMES := 20

var _out := "user://boss_shots"
var _only: PackedStringArray = []
var _vp: SubViewport
var _cam: Camera3D


func _ready() -> void:
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		match kv[0]:
			"out": _out = kv[1]
			"only": _only = kv[1].split(",", false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	_build_stage()
	for shot: String in SHOTS:
		if _wants(shot):
			await _shoot(shot, SHOTS[shot])
	if _wants("lineup"):
		await _lineup()
	get_tree().quit()


func _wants(shot: String) -> bool:
	return _only.is_empty() or shot in _only


func _build_stage() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var u := UiTheme.tuning()  # the lobby lineup's light
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.22, 0.28)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = u.lineup_ambient
	env.ambient_light_energy = u.lineup_ambient_energy
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(u.lineup_light_angles.x, u.lineup_light_angles.y, 0)
	sun.light_energy = u.lineup_light_energy
	_vp.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)
	_cam.current = true


static func boss_def() -> CharacterDef:
	var d := CharacterDef.new()
	d.id = &"dragon_emperor"
	d.color = COLOR
	d.palette = PALETTE
	d.body_scale = Vector3.ONE * SCALE
	d.model_path = MODEL
	d.metallic_gold = true
	return d


func _add(def: CharacterDef, x: float, yaw: float, pose: String) -> FighterVisual:
	var anchor := Node3D.new()
	anchor.position.x = x
	anchor.rotation_degrees.y = 180.0 + yaw
	_vp.add_child(anchor)
	var v := FighterVisual.new()
	v.preview_def = def
	v.preview_live = pose == "idle"
	anchor.add_child(v)
	if pose == "kick":
		v.snap_to_pose(KICK_POSE)
	if pose == "sword":
		v.snap_to_pose(SWORD_POSE)
		var sword := (load(SWORD) as PackedScene).instantiate() as Node3D
		sword.position = GRIP_AT
		sword.rotation_degrees.x = -90.0
		for node in sword.find_children("*", "MeshInstance3D", true, false):
			(node as MeshInstance3D).material_override = FighterModel.make_material(COLOR, PALETTE, true)
		(v.get("_joints")[&"wr_r"] as Node3D).add_child(sword)
	return v


func _shoot(shot: String, s: Array) -> void:
	var v := _add(boss_def(), 0.0, s[3], s[5])
	await _capture(shot, s[0], s[1], s[2], s[4])
	v.get_parent().free()


func _lineup() -> void:
	var defs: Array[CharacterDef] = []
	for id in CharacterRegistry.GENERAL_IDS:
		defs.append(CharacterRegistry.load_def(id))
	defs.insert(3, boss_def())
	var all: Array[FighterVisual] = []
	for i in defs.size():
		all.append(_add(defs[i], (i - 3) * LINEUP_GAP, 0.0, "idle"))
	await _capture("lineup", LINEUP_SIZE, 5.8, 1.9, 3.0)
	for i in defs.size():
		var v := all[i]
		var skel: Skeleton3D = v.get("_skeleton")
		var top := 0.0
		for p in FighterModel.posed_points(skel):
			top = maxf(top, p.y)
		print("HEIGHT %s: top %.2f m, head joint %.2f m, triangles %d" % [defs[i].id, top,
			(v.get("_joints")[&"head"] as Node3D).global_position.y,
			(skel.get_node(^"Body") as MeshInstance3D).mesh.surface_get_array_index_len(0) / 3])
		v.get_parent().free()


func _capture(shot: String, size: Vector2i, height: float, look_y: float, pitch: float) -> void:
	_vp.size = size
	_cam.size = height
	var dir := Vector3(0, sin(deg_to_rad(pitch)), cos(deg_to_rad(pitch)))
	_cam.position = Vector3(0, look_y, 0) + dir * 10.0
	_cam.look_at(Vector3(0, look_y, 0))
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := "%s/boss_%s.png" % [_out, shot]
	var err := _vp.get_texture().get_image().save_png(path)
	print("BOSS_SHOT ", ProjectSettings.globalize_path(path), " ", error_string(err))
