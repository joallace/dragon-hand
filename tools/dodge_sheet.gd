extends Node
## Dodge sheets (needs a window): a real Fighter in a match does one dodge
## and its visual (the match springs, the dodge's flight, the foot IK) is
## drawn every `every` frames from a fixed camera, as a grid of cells and an
## onion-skin trail on one image (the spacing between ghosts shows the
## timing: bunched = slow, spread = fast), plus one DODGE_SHEET line per
## frame for the numbers: the sim's and the drawn hips' travel (back /
## right, m), the hips' height, the turn over them (deg), the body's lowest
## point and each boot's (m; below 0 = through the floor, above it while
## standing = floating).
##   godot res://tools/dodge_sheet.tscn -- dodge=back|left|right|forward
##       [from=lying char=titan out=<dir> view=side|front every=2 frames=<n> smoothing=0|1]
## `from=lying` dodges out of a knockdown (the get-up roll).
## `frames` defaults to the dodge's length plus TAIL_FRAMES; `view` to side
## for the backflip and the duck, front for the sways. With `smoothing=1`
## the visual blends between ticks as in a match (motion smoothing on), at
## the engine's interpolation fraction, which holds still while the tool
## steps by hand; the default draws on the tick.

const DT := 1.0 / 60.0
## Idle ticks before the flick (the springs settle into the stance).
const WARMUP_TICKS := 40
## Ticks lying before the flick, past the least a knockdown lasts.
const LYING_TICKS := 4
## Frames drawn past the dodge's own length (the settle into idle).
const TAIL_FRAMES := 8
const CELL := Vector2i(480, 360)
const GRID_COLUMNS := 5
const CAMERA_FOV := 40.0
const CAMERA_DISTANCE := 6.0
const CAMERA_HEIGHT := 1.1
const LOOK_HEIGHT := 0.8
## Where the opponent stands (straight ahead, out of shot; hidden).
const OPPONENT_AT := Vector3(0, 0, -6)
const BACKGROUND := Color(0.78, 0.82, 0.86)
const FLOOR_LINE := Color(0.35, 0.4, 0.35)
## Onion skin: the oldest ghost's opacity (the newest is opaque).
const TRAIL_MIN_ALPHA := 0.25
const DODGES := {
	"back": InputFrame.Dodge.BACK, "left": InputFrame.Dodge.LEFT,
	"right": InputFrame.Dodge.RIGHT, "forward": InputFrame.Dodge.FORWARD,
}

var _vp: SubViewport
var _cam: Camera3D
var _director: MatchDirector


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var dodge_name: String = args.get("dodge", "back")
	if not DODGES.has(dodge_name):
		printerr("dodge_sheet: unknown dodge=%s (have %s)" % [dodge_name, DODGES.keys()])
		get_tree().quit(1)
		return
	var char_id := StringName(args.get("char", "brawler"))
	if char_id not in CharacterRegistry.ids():
		printerr("dodge_sheet: unknown char=%s (have %s)" % [char_id, CharacterRegistry.ids()])
		get_tree().quit(1)
		return
	var out: String = args.get("out", "user://dodge_sheet")
	DirAccess.make_dir_recursive_absolute(out)
	SmoothedVisual.enabled = args.get("smoothing", "0") == "1"
	var dir: InputFrame.Dodge = DODGES[dodge_name]
	var sway := dir == InputFrame.Dodge.LEFT or dir == InputFrame.Dodge.RIGHT
	var view: String = args.get("view", "front" if sway else "side")
	_build_stage()
	_new_match(char_id)
	var f := _director.fighters[0]
	var t := f.tuning
	var length: int = {
		InputFrame.Dodge.BACK: t.backflip_total_frames, InputFrame.Dodge.FORWARD: t.duck_total_frames,
	}.get(dir, t.sway_total_frames)
	var frames := int(args.get("frames", str(length + TAIL_FRAMES)))
	var every := maxi(int(args.get("every", "2")), 1)
	# Path centre: where the camera looks (fighter space: -Z = toward the opponent).
	var travel := Vector3.ZERO
	match dir:
		InputFrame.Dodge.BACK: travel = Vector3(0, 0, t.backflip_distance)
		InputFrame.Dodge.LEFT: travel = Vector3(-t.sway_distance, 0, 0)
		InputFrame.Dodge.RIGHT: travel = Vector3(t.sway_distance, 0, 0)
	var centre := f.global_position + travel * 0.5
	var side := Vector3.RIGHT if view == "side" else Vector3.FORWARD
	_cam.position = centre + side * CAMERA_DISTANCE + Vector3.UP * CAMERA_HEIGHT
	_cam.look_at(centre + Vector3.UP * LOOK_HEIGHT)
	var floor_y := int(_cam.unproject_position(centre).y)

	var src := _director.sources[0] as ScriptedInput
	var lying: bool = args.get("from", "") == "lying"
	if lying:
		f._enter(Fighter.State.KNOCKDOWN)
		_step(t.knockdown_min_frames + LYING_TICKS)
	else:
		_step(WARMUP_TICKS)
	src.flick(_director.tick + 1 - src.start_tick, dir)
	var start := f.global_position
	var back := f.global_transform.basis.z
	var right := f.global_transform.basis.x
	var v := _visual(f)
	var spin := v._joints[&"spin"] as Node3D
	var shots: Array[Image] = []
	var labels: Array[int] = []
	var bones := PackedInt32Array(range(v._rig.size()))
	var boots: Array[PackedInt32Array] = []
	for j: StringName in [&"an_l", &"an_r"]:
		boots.append(PackedInt32Array([v._rig.find(v._joints[j])]))
	print("DODGE_SHEET frame state state_frame sim_back sim_side hip_back hip_side hip_y spin_x low boot_l boot_r")
	for i in frames:
		_step(1)
		var hip := spin.global_position - start
		var low := [INF, INF, INF]
		if v._skeleton != null:
			for k in 3:
				for p in FighterModel.posed_points(v._skeleton, bones if k == 0 else boots[k - 1]):
					low[k] = minf(low[k], p.y)
		print("DODGE_SHEET %d %s %d %.3f %.3f %.3f %.3f %.3f %.1f %.3f %.3f %.3f" % [i, f.current_state_name(),
			f.state_frame(), (f.global_position - start).dot(back), (f.global_position - start).dot(right),
			hip.dot(back), hip.dot(right), hip.y, spin.rotation_degrees.x, low[0], low[1], low[2]])
		if i % every == 0:
			shots.append(await _shot())
			labels.append(i)
	var stem := "%s/%s_%s%s_%s" % [out, char_id, "lying_" if lying else "", dodge_name, view]
	_grid(shots, floor_y).save_png(stem + "_grid.png")
	_trail(shots, floor_y).save_png(stem + "_trail.png")
	print("DODGE_SHEET_OUT ", ProjectSettings.globalize_path(stem + "_grid.png"))
	print("DODGE_SHEET_OUT ", ProjectSettings.globalize_path(stem + "_trail.png"))
	print("DODGE_SHEET cells at frames ", labels)
	get_tree().quit()


## A match in FIGHT inside the viewport: the dodger (slot 0, `char_id`) at
## the origin facing -Z, the opponent OPPONENT_AT, hidden; both on
## ScriptedInput, no round timer, visuals driven by hand (_step).
func _new_match(char_id: StringName) -> void:
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.character_id = char_id if i == 0 else &"brawler"
		cfg.players.append(p)
	_director = MatchDirector.new()
	_director.auto_step = false
	_vp.add_child(_director)
	_director.setup(cfg)
	for i in 2:
		_director.sources[i] = ScriptedInput.new()
	while _director.phase != MatchDirector.Phase.FIGHT:
		_director.step()
	var at: Array[Vector3] = [Vector3.ZERO, OPPONENT_AT]
	for i in 2:
		var f := _director.fighters[i]
		var other := at[1 - i]
		f.reset_for_round(Transform3D(Basis.looking_at(other - at[i]), at[i]))
		(_director.sources[i] as ScriptedInput).start_tick = _director.tick + 1
		var v := _visual(f)
		v.set_process(false)
		v.set_physics_process(false)
		v.snap()
	_visual(_director.fighters[1]).visible = false


func _visual(f: Fighter) -> FighterVisual:
	return f.get_node(^"Visual") as FighterVisual


## `n` sim ticks, each drawn once at 60 Hz (the SmoothedVisual record, then
## the frame).
func _step(n: int) -> void:
	for i in n:
		_director.step()
		for f in _director.fighters:
			var v := _visual(f)
			v.record()
			v._process(DT)


func _build_stage() -> void:
	_vp = SubViewport.new()
	_vp.size = CELL
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	_vp.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = CAMERA_FOV
	_vp.add_child(_cam)


func _shot() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var im := _vp.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	return im


## A cell's backdrop: the background with the floor line under the path.
func _backdrop(floor_y: int) -> Image:
	var im := Image.create(CELL.x, CELL.y, false, Image.FORMAT_RGBA8)
	im.fill(BACKGROUND)
	if floor_y >= 0 and floor_y < CELL.y:
		im.fill_rect(Rect2i(0, floor_y, CELL.x, 2), FLOOR_LINE)
	return im


func _grid(shots: Array[Image], floor_y: int) -> Image:
	var rows := ceili(shots.size() / float(GRID_COLUMNS))
	var grid := Image.create(CELL.x * GRID_COLUMNS, CELL.y * rows, false, Image.FORMAT_RGBA8)
	grid.fill(BACKGROUND)
	var back := _backdrop(floor_y)
	for i in shots.size():
		var cell := back.duplicate() as Image
		cell.blend_rect(shots[i], Rect2i(Vector2i.ZERO, CELL), Vector2i.ZERO)
		grid.blit_rect(cell, Rect2i(Vector2i.ZERO, CELL),
			Vector2i(CELL.x * (i % GRID_COLUMNS), CELL.y * (i / GRID_COLUMNS)))
	return grid


## Every shot on one backdrop, oldest faintest, newest on top.
func _trail(shots: Array[Image], floor_y: int) -> Image:
	var im := _backdrop(floor_y)
	for i in shots.size():
		var k := 1.0 if shots.size() < 2 else lerpf(TRAIL_MIN_ALPHA, 1.0, i / float(shots.size() - 1))
		var ghost := shots[i].duplicate() as Image
		for y in CELL.y:
			for x in CELL.x:
				var c := ghost.get_pixel(x, y)
				if c.a > 0.0:
					c.a *= k
					ghost.set_pixel(x, y, c)
		im.blend_rect(ghost, Rect2i(Vector2i.ZERO, CELL), Vector2i.ZERO)
	return im
