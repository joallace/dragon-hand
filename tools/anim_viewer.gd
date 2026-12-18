extends Node
## Interactive animation viewer (needs a window): pick a character and play
## any of its animations through the same springs as a match
## (FighterVisual.drive_pose), on that character's own body and frame data.
##   godot res://tools/anim_viewer.tscn --resolution 1280x720 -- [char=sprite anim=taunt]
## `anim`: "taunt" / "victory" / "defeat" (the character's own track if it
## has one), a state track ("charge"), "move:<id without the
## character prefix>" ("move:jab1"), "pose:<name>" or "walk:<name>"
## ("walk:side right"). `view=front|side|back|above|3/4` picks the camera
## preset. `frame=<n>` starts paused on that frame (a walk, turn or dash is
## played up to it at 60 fps); `shot=<file.png>` saves
## a screenshot and quits.
## Lists, per character: its taunt, its results-screen victory and defeat,
## the other state tracks (StateTracks, lengths from its tuning), its walk
## (WALKS: each way at its walk speed, FighterVisual.drive_walk with the
## floor running under it; switching between walks plays the change of
## direction; "start / stop" walks and settles; the "turn" entries spin
## the body in place, the gait's pivot steps, then stop; "dash" runs and
## skids on the dash's frame data), its moves that have a
## MoveTracks track (its own
## startup/active/recovery; the hitbox shows as a sphere, solid while live),
## and every static / key pose. A dodge track's flight (the backflip's turn
## and hop, DodgeFlight) plays in place, its travel not drawn
## (tools/dodge_sheet draws a real fighter's); other state overlays that
## are code, not keys (the get-up spin, charge shake), are not shown.
## Keys: Space play/pause, Left/Right step a frame (pauses; a walk only
## steps forward), Up/Down animation, Q/E character, R restart, L loop,
## K springs, H hitbox, C camera preset, -/= speed. Drag to orbit, wheel to
## zoom.

## Idle frames played after an animation ends (the return to stance), then
## it loops.
const TAIL_FRAMES := 30
const TICK_HZ := 60.0
## Rendered frames before shot= saves (springs settle on a paused frame).
const SHOT_SETTLE_FRAMES := 60
const SPEEDS: Array[float] = [0.1, 0.25, 0.5, 1.0, 1.5, 2.0]
## Camera presets: [yaw, pitch] in degrees; yaw 0 looks at the fighter's face
## (it faces -Z).
const VIEWS: Array[Vector2] = [Vector2(-35, -12), Vector2(0, -8), Vector2(90, -8), Vector2(180, -8),
	Vector2(-35, -45)]
const VIEW_NAMES: Array[String] = ["3/4", "front", "side", "back", "above"]
const ORBIT_DEG_PER_PX := 0.4
const ZOOM_STEP := 1.1
const DIST_RANGE := Vector2(1.5, 12.0)
const START_DIST := 6.0
const LOOK_HEIGHT := 0.95
## Height (m) airborne tracks (MoveTracks.AIRBORNE) play at, so the floor
## check (FighterVisual.ground_feet) doesn't fold legs a jump leaves free.
const AIR_LIFT := 1.0
const PITCH_RANGE := Vector2(-85.0, 30.0)
const BACKGROUND := Color(0.62, 0.68, 0.74)
const FLOOR_COLOR := Color(0.42, 0.47, 0.42)
const FLOOR_SIZE := 14.0
const HITBOX_COLOR := Color(1.0, 0.2, 0.15, 0.25)
const HITBOX_LIVE_COLOR := Color(1.0, 0.15, 0.1, 0.6)
const HEADER_COLOR := Color(0.95, 0.8, 0.4)
const PANEL_WIDTH := 320.0
const FONT_SIZE := 14
## Walk entries: [label, travel (fighter space: x = right, y = forward) in
## the character's walk speeds]. WALK_START_STOP walks forward
## WALK_GO_FRAMES, then stands WALK_STOP_FRAMES; the others loop their
## timeline over WALK_LOOP_FRAMES.
const WALKS: Array[Array] = [
	["forward", Vector2(0, 1)], ["back", Vector2(0, -1)], ["side right", Vector2(1, 0)],
	["side left", Vector2(-1, 0)], ["forward right", Vector2(0.7071, 0.7071)],
	["back left", Vector2(-0.7071, -0.7071)], ["forward slow", Vector2(0, 0.35)],
]
## Turn entries: [label, yaw rate (deg/s, + = left), creep (share of the
## walk speed, forward)]. The body turns (the gait's pivot steps) for
## WALK_GO_FRAMES, then stands WALK_STOP_FRAMES (the feet settle).
const TURNS: Array[Array] = [
	["turn left", 160.0, 0.0], ["turn right", -160.0, 0.0], ["turn left slow", 60.0, 0.0],
	["turn left creeping", 160.0, 0.1],
]
const WALK_START_STOP := "start / stop"
## The dash from standing (run, skid) on the character's dash frame data,
## then WALK_STOP_FRAMES standing (the feet settle).
const WALK_DASH := "dash"
const WALK_GO_FRAMES := 60
const WALK_STOP_FRAMES := 60
const WALK_LOOP_FRAMES := 120

enum Kind { HEADER, STATE, MOVE, POSE, WALK }

var _chars: Array[StringName] = []
var _char_i := 0
var _def: CharacterDef
var _tuning: FighterTuning
## {kind, label, key, move, match}: `match` keeps the pick across characters.
var _entries: Array[Dictionary] = []
var _entry_i := -1
var _frame := 0.0
var _playing := true
var _loop := true
var _springs := true
var _show_hitbox := true
var _speed_i := 3
var _view_i := 0
var _yaw := 0.0
var _pitch := 0.0
var _dist := START_DIST
var _dragging := false

var _stage: Node3D
var _visual: FighterVisual
var _cam: Camera3D
var _hitbox: MeshInstance3D
var _hitbox_mat: StandardMaterial3D
var _char_pick: OptionButton
var _list: ItemList
var _timeline: HSlider
var _info: Label


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	_chars = CharacterRegistry.all_ids()  # the story's generals too
	_char_i = maxi(_chars.find(StringName(args.get("char", ""))), 0)
	_build_world()
	_build_ui()
	_set_view(maxi(VIEW_NAMES.find(String(args.get("view", ""))), 0))
	_load_character(_chars[_char_i], String(args.get("anim", "taunt")))
	if args.has("frame"):
		_playing = false
		_frame = float(args["frame"])
		if _entry_i >= 0 and _entries[_entry_i]["kind"] == Kind.WALK:
			# A walk only plays forward: play it up to that frame.
			var e := _entries[_entry_i]
			_frame = 0.0
			for i in int(args["frame"]):
				_walk_frame(e, 1.0 / TICK_HZ)
	if args.has("shot"):
		_screenshot(String(args["shot"]))


## Settle the springs on the current frame, save the window, quit.
func _screenshot(path: String) -> void:
	for i in SHOT_SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("ANIM_VIEWER ", ProjectSettings.globalize_path(path))
	get_tree().quit()


func _process(delta: float) -> void:
	if _visual == null or _entry_i < 0:
		return
	var e := _entries[_entry_i]
	if e["kind"] == Kind.WALK:
		if _playing:
			_walk_frame(e, delta * SPEEDS[_speed_i])
		_hitbox.visible = false
		_timeline.set_value_no_signal(_frame)
		_update_info(e)
		_update_camera()
		return
	var total := _length(e) + TAIL_FRAMES
	if _playing and e["kind"] != Kind.POSE:
		_frame += delta * TICK_HZ * SPEEDS[_speed_i]
		if _frame >= total:
			if _loop:
				_frame = fmod(_frame, total)
				_visual.snap_to_pose(_target(e, 0.0))
			else:
				_frame = total
				_playing = false
	var in_anim: bool = _frame < _length(e) or e["kind"] == Kind.POSE
	var pose := _target(e, _frame) if in_anim else FighterVisual.POSES[&"idle"]
	# A dodge track's turn and hop (the backflip's), played in place.
	var flight := StateTracks.flight(e["key"], _frame, _tuning) \
			if in_anim and e["kind"] == Kind.STATE else Vector3.ZERO
	if not is_equal_approx(_stage.position.y, _lift(e)):
		_stage.position.y = _lift(e)  # the visual (a SmoothedVisual) follows its parent
		_visual.snap()
	if _springs:
		_visual.drive_pose(pose, delta * SPEEDS[_speed_i], in_anim and e["kind"] != Kind.POSE, flight)
	else:
		_visual.snap_to_pose(pose, flight)
	_update_hitbox(e)
	_timeline.set_value_no_signal(_frame)
	_update_info(e)
	_update_camera()


# --- animations ---------------------------------------------------------------

func _load_character(id: StringName, keep: String) -> void:
	_def = CharacterRegistry.load_def(id)
	_tuning = _def.build_tuning(Tuning.fighter)
	_char_pick.select(_chars.find(id))
	if _visual != null:
		_visual.queue_free()
	_visual = FighterVisual.new()  # no Fighter parent: driven by drive_pose
	_visual.preview_def = _def
	_stage.add_child(_visual)
	_build_entries()
	var pick := -1
	for i in _entries.size():
		if _entries[i]["kind"] == Kind.HEADER:
			continue
		if pick < 0 or _entries[i]["match"] == keep:
			pick = i
		if _entries[i]["match"] == keep:
			break
	_select(pick)


func _build_entries() -> void:
	_entries.clear()
	_header("Taunt, results + states")
	var own: Array[StringName] = []  # every per-character track (one entry each state)
	for state: StringName in StateTracks.PER_CHARACTER:
		var key := StateTracks.key_for(state, state, Fighter.DodgeKind.DODGE, _def.id)
		_add(Kind.STATE, "%s  (%s)" % [state, key], key, null, String(state))
		own.append_array(StateTracks.tracks_of(state))
	for key: StringName in StateTracks.TRACKS:
		if key not in own:
			_add(Kind.STATE, String(key), key, null, String(key))
	_header("Walk (%.1f m/s)" % _tuning.walk_speed)
	for w: Array in WALKS:
		_add_walk(w[0], w[1])
	_add_walk(WALK_START_STOP, Vector2(0, 1))
	for t: Array in TURNS:
		_add_walk(t[0], Vector2(0, t[2]), deg_to_rad(t[1]))
	_add_walk(WALK_DASH, Vector2.ZERO)
	_header("Moves (%s frame data)" % _def.display_name)
	var prefix := String(_def.id) + "_"
	for m in _def.moves:
		if m.pose == &"" or not MoveTracks.has_track(m.pose):
			continue
		var short := String(m.id).trim_prefix(prefix)
		_add(Kind.MOVE, "%s  [%s] %d/%d/%d" % [short, m.pose, m.startup, m.active, m.recovery],
			m.pose, m, "move:" + short)
		var air := MoveTracks.track_for(m.pose, true)
		if air != m.pose:
			_add(Kind.MOVE, "%s (air)  [%s] %d/%d/%d" % [short, air, m.startup, m.active, m.recovery],
				air, m, "move:" + short + "_air")
	_header("Static poses")
	for key: StringName in FighterVisual.POSES:
		_add(Kind.POSE, String(key), key, null, "pose:" + String(key))
	_header("Attack key poses")
	for key: StringName in MoveTracks.KEY_POSES:
		_add(Kind.POSE, String(key), key, null, "pose:" + String(key))
	_list.clear()
	for e in _entries:
		var i := _list.add_item(e["label"])
		if e["kind"] == Kind.HEADER:
			_list.set_item_selectable(i, false)
			_list.set_item_custom_fg_color(i, HEADER_COLOR)


func _header(label: String) -> void:
	_entries.append({"kind": Kind.HEADER, "label": "— %s —" % label, "key": &"", "move": null, "match": ""})


func _add(kind: Kind, label: String, key: StringName, m: MoveData, match_id: String) -> void:
	_entries.append({"kind": kind, "label": "  " + label, "key": key, "move": m, "match": match_id})


## A walk entry going `travel` (WALKS), turning `turn` rad/s (TURNS).
func _add_walk(label: String, travel: Vector2, turn := 0.0) -> void:
	_entries.append({"kind": Kind.WALK, "label": "  " + label, "key": &"", "move": null,
		"match": "walk:" + label, "travel": travel, "turn": turn})


func _select(i: int) -> void:
	if i < 0 or i >= _entries.size() or _entries[i]["kind"] == Kind.HEADER:
		return
	var from_walk: bool = _entry_i >= 0 and _entry_i < _entries.size() and _entries[_entry_i]["kind"] == Kind.WALK
	_entry_i = i
	_list.select(i)
	_list.ensure_current_is_visible.call_deferred()
	_frame = 0.0
	_playing = true
	_timeline.max_value = _length(_entries[i]) + TAIL_FRAMES
	if from_walk and _entries[i]["kind"] == Kind.WALK:
		return  # walk to walk: the walk turns to the new way
	_stage.rotation.y = 0.0
	_visual.snap()
	_visual.gait().reset()
	_visual.snap_to_pose(FighterVisual.POSES[&"idle"])


## Walk entry `e` on for `dt` seconds (slowed by the speed setting).
func _walk_frame(e: Dictionary, dt: float) -> void:
	_frame = fmod(_frame + dt * TICK_HZ, float(_length(e)))
	if e["match"] == "walk:" + WALK_DASH:
		# The dash on its own frame data (Fighter.dash_speed_for), then standing.
		var f := int(_frame) + 1
		if f <= _dash_frames():
			_visual.drive_walk(Vector2(0, Fighter.dash_speed_for(_tuning, f)), dt, 0.0,
				Fighter.dash_phase_for(_tuning, f))
		else:
			_visual.drive_walk(Vector2.ZERO, dt)
		return
	var travel: Vector2 = e["travel"]
	var turn: float = e["turn"]
	if _go_stop(e) and _frame >= WALK_GO_FRAMES:
		travel = Vector2.ZERO
		turn = 0.0
	# A turn spins the body in place (the floor stays: the feet pivot on it);
	# the visual (a SmoothedVisual) snaps to its parent so it turns this frame.
	_stage.rotation.y += turn * dt
	_visual.snap()
	_visual.drive_walk(travel * _tuning.walk_speed, dt, turn)


## The dash's frames (startup, travel, end lag) on this character.
func _dash_frames() -> int:
	return _tuning.dash_startup_frames + _tuning.dash_frames + _tuning.dash_end_lag_frames


## Walk entries that go, then stop (start / stop and the turns).
func _go_stop(e: Dictionary) -> bool:
	return e["match"] == "walk:" + WALK_START_STOP or e["turn"] != 0.0


## Next / previous selectable entry.
func _step_entry(dir: int) -> void:
	var i := _entry_i
	for n in _entries.size():
		i = posmod(i + dir, _entries.size())
		if _entries[i]["kind"] != Kind.HEADER:
			_select(i)
			return


func _length(e: Dictionary) -> int:
	match e["kind"]:
		Kind.STATE:
			return StateTracks.frames_of(e["key"], _tuning)
		Kind.MOVE:
			var m: MoveData = e["move"]
			return m.startup + m.active + m.recovery
		Kind.WALK:
			if e["match"] == "walk:" + WALK_DASH:
				return _dash_frames() + WALK_STOP_FRAMES
			if _go_stop(e):
				return WALK_GO_FRAMES + WALK_STOP_FRAMES
			return WALK_LOOP_FRAMES
	return 1


func _target(e: Dictionary, frame: float) -> Dictionary:
	var idle: Dictionary = FighterVisual.POSES[&"idle"]
	match e["kind"]:
		Kind.STATE:
			return StateTracks.sample(e["key"], frame, _tuning, idle)
		Kind.MOVE:
			return MoveTracks.sample(e["key"], MoveTracks.timeline_u(e["move"], frame), idle)
	return MoveTracks.pose_of(e["key"])


func _phase(e: Dictionary) -> String:
	if e["kind"] != Kind.MOVE:
		return "" if _frame < _length(e) or e["kind"] == Kind.POSE else "  (back to idle)"
	var m: MoveData = e["move"]
	if _frame < m.startup:
		return "  startup"
	if _frame < m.startup + m.active:
		return "  ACTIVE"
	return "  recovery" if _frame < _length(e) else "  (back to idle)"


## Height entry `e` plays at: AIR_LIFT for an airborne move track.
func _lift(e: Dictionary) -> float:
	return AIR_LIFT if e["kind"] == Kind.MOVE and e["key"] in MoveTracks.AIRBORNE else 0.0


func _update_hitbox(e: Dictionary) -> void:
	var m: MoveData = e["move"] if e["kind"] == Kind.MOVE else null
	_hitbox.visible = _show_hitbox and m != null
	if m == null:
		return
	# Fighter space -> the visual's (forward is -Z); hitboxes ignore body_scale.
	_hitbox.position = Vector3(m.hitbox_offset.x, m.hitbox_offset.y + _lift(e), -m.hitbox_offset.z)
	_hitbox.scale = Vector3.ONE * m.hitbox_radius
	var live := _frame >= m.startup and _frame < m.startup + m.active
	_hitbox_mat.albedo_color = HITBOX_LIVE_COLOR if live else HITBOX_COLOR


func _update_info(e: Dictionary) -> void:
	var at := "static pose" if e["kind"] == Kind.POSE else "frame %d / %d%s" % [int(_frame), _length(e), _phase(e)]
	if e["kind"] == Kind.WALK:
		var g := _visual.gait()
		var cycle := g.cycle_length()
		at = "step %.2f m, %.1f steps/s, duty %.2f, phase L %.2f R %.2f%s" % [cycle * 0.5,
			2.0 * g.speed / maxf(cycle, 1e-3), g.current_duty(), g.local_phase(WalkGait.LEFT),
			g.local_phase(WalkGait.RIGHT), {WalkGait.Mode.WALK: "", WalkGait.Mode.TURN: "  (pivot steps)"}.get(
				g.mode(), "  (stopping)")]
	_info.text = "%s — %s\n%s\nspeed x%s   %s   springs %s   loop %s   hitbox %s   view %s" % [
		_def.display_name, String(e["label"]).strip_edges(), at,
		SPEEDS[_speed_i], "playing" if _playing else "paused", _on(_springs), _on(_loop),
		_on(_show_hitbox), VIEW_NAMES[_view_i]]


static func _on(b: bool) -> String:
	return "on" if b else "off"


# --- input --------------------------------------------------------------------

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = clampf(_dist / ZOOM_STEP, DIST_RANGE.x, DIST_RANGE.y)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = clampf(_dist * ZOOM_STEP, DIST_RANGE.x, DIST_RANGE.y)
	elif ev is InputEventMouseMotion and _dragging:
		var mm := ev as InputEventMouseMotion
		_yaw -= mm.relative.x * ORBIT_DEG_PER_PX
		_pitch = clampf(_pitch - mm.relative.y * ORBIT_DEG_PER_PX, PITCH_RANGE.x, PITCH_RANGE.y)
	elif ev is InputEventKey and ev.pressed:
		_key((ev as InputEventKey).keycode)


func _key(k: Key) -> void:
	match k:
		KEY_SPACE:
			_playing = not _playing
		KEY_LEFT, KEY_RIGHT:
			_playing = false
			if _entries[_entry_i]["kind"] == Kind.WALK:
				if k == KEY_RIGHT:  # a walk can't run backward
					_walk_frame(_entries[_entry_i], 1.0 / TICK_HZ)
			else:
				_frame = clampf(floorf(_frame) + (1.0 if k == KEY_RIGHT else -1.0), 0.0, _timeline.max_value)
		KEY_UP:
			_step_entry(-1)
		KEY_DOWN:
			_step_entry(1)
		KEY_Q, KEY_E:
			_char_i = posmod(_char_i + (1 if k == KEY_E else -1), _chars.size())
			_load_character(_chars[_char_i], _entries[_entry_i]["match"])
		KEY_R:
			_frame = 0.0
			_playing = true
		KEY_L:
			_loop = not _loop
		KEY_K:
			_springs = not _springs
		KEY_H:
			_show_hitbox = not _show_hitbox
		KEY_C:
			_set_view(_view_i + 1)
		KEY_MINUS:
			_speed_i = maxi(_speed_i - 1, 0)
		KEY_EQUAL, KEY_PLUS:
			_speed_i = mini(_speed_i + 1, SPEEDS.size() - 1)


func _set_view(i: int) -> void:
	_view_i = posmod(i, VIEWS.size())
	_yaw = VIEWS[_view_i].x
	_pitch = VIEWS[_view_i].y


func _update_camera() -> void:
	var lift := _lift(_entries[_entry_i]) if _entry_i >= 0 else 0.0
	var target := Vector3(0, LOOK_HEIGHT * _def.body_scale.y + lift, 0)
	var dir := Basis.from_euler(Vector3(deg_to_rad(-_pitch), deg_to_rad(_yaw), 0)) * Vector3(0, 0, -1)
	_cam.position = target + dir * _dist
	_cam.look_at(target)


# --- construction -------------------------------------------------------------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = BACKGROUND
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(FLOOR_SIZE, FLOOR_SIZE)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = FLOOR_COLOR
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.material_override = floor_mat
	add_child(floor_node)
	_stage = Node3D.new()
	add_child(_stage)
	_hitbox = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	_hitbox.mesh = sphere
	_hitbox_mat = StandardMaterial3D.new()
	_hitbox_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hitbox_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hitbox_mat.no_depth_test = true
	_hitbox.material_override = _hitbox_mat
	add_child(_hitbox)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	add_child(_cam)
	_cam.make_current()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var theme := Theme.new()
	theme.default_font_size = FONT_SIZE
	var panel := PanelContainer.new()
	panel.theme = theme
	panel.anchor_bottom = 1.0
	panel.offset_right = PANEL_WIDTH
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_char_pick = OptionButton.new()
	_char_pick.focus_mode = Control.FOCUS_NONE
	for id in _chars:
		_char_pick.add_item(CharacterRegistry.display_name(id))
	_char_pick.item_selected.connect(func(i: int) -> void:
		_char_i = i
		_load_character(_chars[i], _entries[_entry_i]["match"] if _entry_i >= 0 else "taunt"))
	box.add_child(_char_pick)
	_list = ItemList.new()
	_list.focus_mode = Control.FOCUS_NONE
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_select)
	box.add_child(_list)
	var help := Label.new()
	help.text = "Space play/pause · ←/→ frame · ↑/↓ animation · Q/E character · R restart · L loop · K springs · H hitbox · C camera · -/= speed · drag: orbit · wheel: zoom"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(help)
	var bottom := VBoxContainer.new()
	bottom.anchor_left = 0.0
	bottom.anchor_right = 1.0
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = PANEL_WIDTH + 16.0
	bottom.offset_right = -16.0
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.theme = theme
	layer.add_child(bottom)
	_info = Label.new()
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 4)
	bottom.add_child(_info)
	_timeline = HSlider.new()
	_timeline.focus_mode = Control.FOCUS_NONE
	_timeline.step = 0.0
	_timeline.value_changed.connect(func(v: float) -> void:
		_playing = false
		_frame = v)
	bottom.add_child(_timeline)
