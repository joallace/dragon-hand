extends Node
## Renders MoveTracks tracks as pose strips (PNG, one cell per timeline
## sample) so a track can be checked by eye while tuning it. The track's
## raw target poses, without the springs. Needs a real window (no --headless):
##   godot res://tools/pose_sheet.tscn --resolution 320x240 -- out=<dir> [only=jab] [view=side|front34]
## `poses=guard,duck,...` instead draws those static poses in one strip;
## `char=bulk` draws that character's body (model, colour, body_scale).
## `dist=1.4` pulls the camera back that much (the tall story generals' heads
## are cut off at 1).
## `track=<StateTracks key>` (a taunt, "victory_titan", "defeat") draws that
## state track, STATE_CELLS samples over its length.
## `walk=right|left|forward|back|back_right|...` draws one walk cycle instead (the walk at
## the character's walk speed, FighterVisual.drive_walk, WALK_CELLS samples
## over one cycle from the left foot's landing; view=front shows a side walk's
## crossover best); `speed=0.5` at that share of it, `turn=240` turning left
## that fast (deg/s) as it walks (free roam's stick held diagonally).
## Cells: u = 0 (load) .. 1 (contact, first active frame) .. 2 (recovery) .. 3.

const US: Array[float] = [0.0, 0.5, 0.8, 1.0, 1.35, 2.0, 2.35, 2.7, 3.0]
const CELL := Vector2i(200, 260)
const VIEWS := {
	"side": Vector3(3.6, 1.1, -0.35),
	"front34": Vector3(2.2, 1.6, -3.0),
	"front": Vector3(0.0, 1.2, -3.8),
}
const WALK_DIRS := {
	"right": Vector2(1, 0), "left": Vector2(-1, 0), "forward": Vector2(0, 1), "back": Vector2(0, -1),
	"forward_right": Vector2(0.7071, 0.7071), "forward_left": Vector2(-0.7071, 0.7071),
	"back_right": Vector2(0.7071, -0.7071), "back_left": Vector2(-0.7071, -0.7071),
}
const WALK_CELLS := 8
## Seconds walked before the strip (the start-up steps done), the walk's
## frame step (s), and at most this many seconds waiting for the left foot
## to land.
const WALK_WARMUP := 1.0
const WALK_DT := 1.0 / 60.0
const WALK_SYNC_MAX := 2.0
## Cells of a `track=` strip (first and last frame included).
const STATE_CELLS := 11
const LOOK_AT := Vector3(0, 0.95, -0.35)
const BACKGROUND := Color(0.75, 0.8, 0.85)
const FLOOR_COLOR := Color(0.45, 0.5, 0.45)
const FLOOR_SIZE := 6.0
const CAMERA_FOV := 40.0

var _vp: SubViewport
var _cam: Camera3D
var _visual: FighterVisual
var _dist := 1.0


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var out: String = args.get("out", "user://pose_sheet")
	DirAccess.make_dir_recursive_absolute(out)
	var char_id := StringName(args.get("char", ""))
	if char_id != &"" and not CharacterRegistry.is_known(char_id):  # the story's bosses too
		printerr("pose_sheet: unknown char=%s (have %s)" % [char_id, CharacterRegistry.all_ids() + CharacterRegistry.BOSS_IDS])
		get_tree().quit(1)
		return
	_build_stage(char_id)
	_dist = float(args.get("dist", "1.0"))
	await get_tree().process_frame
	for view: String in VIEWS:
		if args.has("view") and args["view"] != view:
			continue
		if args.has("walk"):
			await _walk_strip(args["walk"], view, out, float(args.get("speed", "1")),
				deg_to_rad(float(args.get("turn", "0"))))
			continue
		if args.has("poses"):
			await _static_strip(args["poses"].split(","), view, out)
			continue
		if args.has("track"):
			await _state_strip(StringName(args["track"]), view, out)
			continue
		for pose: StringName in MoveTracks.TRACKS:
			if args.has("only") and StringName(args["only"]) != pose:
				continue
			_aim_camera(view)
			var strip := Image.create(CELL.x * US.size(), CELL.y, false, Image.FORMAT_RGBA8)
			for i in US.size():
				_apply(MoveTracks.sample(pose, US[i], _visual.stance_pose()))
				strip.blit_rect(await _shot(), Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * i, 0))
			var path := "%s/%s_%s.png" % [out, pose, view]
			strip.save_png(path)
			print("POSE_SHEET ", ProjectSettings.globalize_path(path))
	get_tree().quit()


## One strip of named static poses (FighterVisual.POSES / MoveTracks.KEY_POSES).
func _static_strip(names: PackedStringArray, view: String, out: String) -> void:
	_aim_camera(view)
	var strip := Image.create(CELL.x * names.size(), CELL.y, false, Image.FORMAT_RGBA8)
	for i in names.size():
		_apply(MoveTracks.pose_of(StringName(names[i])))
		strip.blit_rect(await _shot(), Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * i, 0))
	var path := "%s/poses_%s.png" % [out, view]
	strip.save_png(path)
	print("POSE_SHEET ", ProjectSettings.globalize_path(path))


## One StateTracks track (a taunt, "victory_titan", "defeat"...), STATE_CELLS
## samples evenly over its length (the character's tuning), boots grounded
## as the game draws them (FighterVisual.ground_feet: a sinking knee bends
## out of the floor; don't fix what's left of a sink with root offsets).
func _state_strip(key: StringName, view: String, out: String) -> void:
	if not StateTracks.TRACKS.has(key):
		printerr("pose_sheet: unknown track=%s (have %s)" % [key, StateTracks.TRACKS.keys()])
		return
	_aim_camera(view)
	var d := _visual.preview_def
	var tuning := d.build_tuning(Tuning.fighter) if d != null else Tuning.fighter
	var frames := StateTracks.frames_of(key, tuning)
	var strip := Image.create(CELL.x * STATE_CELLS, CELL.y, false, Image.FORMAT_RGBA8)
	for i in STATE_CELLS:
		var frame := float(i) / (STATE_CELLS - 1) * frames
		# A dodge track's turn and hop (DodgeFlight) on top, in place.
		_visual.snap_to_pose(StateTracks.sample(key, frame, tuning, FighterVisual.POSES[&"idle"]),
			StateTracks.flight(key, frame, tuning))
		_visual.ground_feet(false)
		if _visual._skeleton != null:
			FighterModel.sync_pose(_visual._skeleton, _visual._rig)
		strip.blit_rect(await _shot(), Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * i, 0))
	var path := "%s/%s_%s.png" % [out, key, view]
	strip.save_png(path)
	print("POSE_SHEET ", ProjectSettings.globalize_path(path))


## One walk cycle going `dir_name` (WALK_DIRS) at the character's walk
## speed, WALK_CELLS samples spread over the cycle from the left foot's
## landing.
func _walk_strip(dir_name: String, view: String, out: String, share := 1.0, turn_rate := 0.0) -> void:
	if not WALK_DIRS.has(dir_name):
		printerr("pose_sheet: unknown walk=%s (have %s)" % [dir_name, WALK_DIRS.keys()])
		return
	_aim_camera(view)
	var d := _visual.preview_def
	var speed := d.build_tuning(Tuning.fighter).walk_speed if d != null else Tuning.fighter.walk_speed
	speed *= share
	var vel: Vector2 = WALK_DIRS[dir_name] * speed
	var g := _visual.gait()
	g.reset()
	var t := 0.0
	while t < WALK_WARMUP:
		_visual.drive_walk(vel, WALK_DT, turn_rate)
		t += WALK_DT
	var was := g.planted(WalkGait.LEFT)
	t = 0.0
	while t < WALK_SYNC_MAX and not (g.planted(WalkGait.LEFT) and not was):
		was = g.planted(WalkGait.LEFT)
		_visual.drive_walk(vel, WALK_DT, turn_rate)
		t += WALK_DT
	var per_cell := g.cycle_length() / speed / WALK_CELLS
	var strip := Image.create(CELL.x * WALK_CELLS, CELL.y, false, Image.FORMAT_RGBA8)
	for i in WALK_CELLS:
		strip.blit_rect(await _shot(), Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * i, 0))
		var left := per_cell
		while left > 0.0:
			_visual.drive_walk(vel, minf(WALK_DT, left), turn_rate)
			left -= WALK_DT
	var path := "%s/walk_%s_%s.png" % [out, dir_name, view]
	strip.save_png(path)
	print("POSE_SHEET ", ProjectSettings.globalize_path(path))


func _build_stage(char_id: StringName) -> void:
	_vp = SubViewport.new()
	_vp.size = CELL
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = BACKGROUND
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	_vp.add_child(sun)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(FLOOR_SIZE, FLOOR_SIZE)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = FLOOR_COLOR
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.material_override = floor_mat
	_vp.add_child(floor_node)
	_cam = Camera3D.new()
	_cam.fov = CAMERA_FOV
	_vp.add_child(_cam)
	_visual = FighterVisual.new()  # no Fighter parent: posed by hand below
	if char_id != &"":
		_visual.preview_def = CharacterRegistry.load_def(char_id)
	_vp.add_child(_visual)


## The view's camera, `dist=` times as far (the aim rises with it, so the
## feet stay near the bottom of the cell).
func _aim_camera(view: String) -> void:
	var at := Vector3(LOOK_AT.x, LOOK_AT.y * _dist, LOOK_AT.z)
	_cam.position = at + (VIEWS[view] - LOOK_AT) * _dist
	_cam.look_at(at)


func _apply(pose: Dictionary) -> void:
	_visual.snap_to_pose(pose)


func _shot() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var im := _vp.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	return im
