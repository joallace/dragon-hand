extends Node
## Headless test for the drawn fighter's feet and turning in place
## (FighterVisual.ground_feet, turn_overlay): on every character's own body,
## no boot sinks into the floor in any standing pose, through the walk
## (drive_walk, every way, and stopping) and the turn steps; standing still
## both boots plant; airborne feet are left
## alone; and a real fighter turning in free roam (stick mostly sideways,
## so it creeps forward) plays the gait's pivot steps (WalkGait TURN), not
## the walk stride, with its feet out of the floor every frame.
##   godot --headless res://tests/fighter_feet_test.tscn

## Max depth (m, world) a boot may reach below the floor after grounding.
const SINK_TOLERANCE := 0.003
## Max height (m, world) of a planted boot above the floor (idle, guard).
const PLANT_TOLERANCE := 0.004
## Standing poses (feet down) checked after grounding: visual_pose_test's.
const STANDING: Array[StringName] = [
	&"idle", &"idle_hurt", &"guard", &"guard_high", &"guard_low", &"counter_guard", &"recoil",
	&"throw_hold", &"throw_toss", &"dash_start", &"dash_stop", &"charge_end",
	&"sway_l_dip", &"sway_r_dip", &"backflip_load", &"backflip_land", &"charge_gather",
	&"hitstun", &"hitstun_body", &"hitstun_low",
]
const PLANTED: Array[StringName] = [&"idle", &"idle_hurt", &"guard"]
## Free roam run: ticks turning, the stick (mostly turn, a little forward).
const TURN_TICKS := 90
const TURN_STICK := Vector2(1.0, 0.12)
## Dash run: the DASH press (index after the start), ticks played (the dash,
## its end lag and the settle after).
const DASH_AT := 2
const DASH_TICKS := 90
## A turn step lifts a boot at least this high (m) at some point.
const STEP_LIFT := 0.02
## Frames walked each way on every body (then it stops and settles, within
## STOP_FRAMES_MAX).
const WALK_FRAMES := 60
const STOP_FRAMES_MAX := 300
## Slow drawn frames (a weak web device, ~7 fps): sim ticks per frame, and
## frames drawn walking straight that way.
const SLOW_FRAME_TICKS := 9
const SLOW_FRAMES := 8

var _ok := true


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


func _ready() -> void:
	_test_overlay_math()
	# Roster only: the story generals' dragon body has a rigid tail that dips
	# into the floor with the pelvis (SPEC_story §17 step 5: a model pass).
	for id in CharacterRegistry.ids():
		var v := FighterVisual.new()
		v.preview_def = CharacterRegistry.load_def(id)
		add_child(v)
		_test_static(id, v)
		v.queue_free()
	_test_free_roam_turn()
	_test_dash()
	print("FIGHTER FEET TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _test_overlay_math() -> void:
	var left := FighterVisual.turn_overlay(0.25, 1.0)
	var right := FighterVisual.turn_overlay(0.25, -1.0)
	_check(_d(left, &"hip_l").x > 0.0 and is_zero_approx(_d(left, &"hip_r").x), "turning left: left foot steps first")
	_check(_d(right, &"hip_r").x > 0.0 and is_zero_approx(_d(right, &"hip_l").x), "turning right: right foot steps first")
	var second := FighterVisual.turn_overlay(0.75, 1.0)
	_check(_d(second, &"hip_r").x > 0.0 and is_zero_approx(_d(second, &"hip_l").x), "turning left: right foot follows")
	_check(_d(left, &"torso").y > 0.0 and _d(right, &"torso").y < 0.0, "the torso leads into the turn")
	_check(_d(left, &"hip_l").y > 0.0, "the stepping foot opens toward the turn")
	_check(FighterVisual.turn_overlay(0.3, 0.0).is_empty(), "no turn adds nothing")
	# Mid-reversal (blended direction near 0): lead and steps fade, no pop.
	var mid := FighterVisual.turn_overlay(0.25, 0.1)
	_check(absf(_d(mid, &"torso").y) < 0.2 * absf(_d(left, &"torso").y)
		and _d(mid, &"hip_l").x < 0.2 * _d(left, &"hip_l").x, "a reversing turn fades out instead of popping")
	var lean := FighterVisual.turn_overlay(0.25, 1.0, 0.0, 1.0)
	_check(not lean.has(&"hip_l") and lean.has(&"torso"), "walking turn: lean only, no steps")
	# The phase follows the angle turned, capped, and finishes a step under way.
	var a := Tuning.anim
	var dt := 1.0 / 60.0
	var c := FighterVisual.turn_phase_step(0.0, deg_to_rad(a.turn_step_cycle_deg) * 0.1, 1.0)
	_check(is_equal_approx(c, 0.1), "phase advances with the angle (%.3f)" % c)
	c = FighterVisual.turn_phase_step(0.0, PI, dt)
	_check(c <= a.turn_step_max_hz * dt + 1e-6, "phase capped at turn_step_max_hz (%.3f)" % c)
	c = 0.2
	for i in 120:
		c = FighterVisual.turn_phase_step(c, 0.0, dt)
	_check(is_equal_approx(c, 0.5), "stopped mid-step: the step finishes (%.3f)" % c)
	var walk := Tuning.fighter.walk_speed
	_check(WalkGait.stride_amount(walk, walk) == 1.0, "full speed walk: full stride")
	_check(WalkGait.stride_amount(walk * 0.1, walk) < 0.3, "creeping: small stride")


func _test_static(id: StringName, v: FighterVisual) -> void:
	for pose in STANDING + StateTracks.taunt_poses(true) + StateTracks.result_poses(true):
		v.snap_to_pose(FighterVisual.POSES[pose])
		_ground(v, pose in PLANTED)
		var feet := _feet(v)
		var low := minf(feet[0], feet[1])
		_check(low >= -SINK_TOLERANCE, "%s %s: boots out of the floor (lowest %.3f)" % [id, pose, low])
		if pose in PLANTED:
			_check(maxf(feet[0], feet[1]) <= PLANT_TOLERANCE,
				"%s %s: both boots planted (%.3f, %.3f)" % [id, pose, feet[0], feet[1]])
	var worst := INF
	var dt := 1.0 / 60.0
	var speed := v.preview_def.build_tuning(Tuning.fighter).walk_speed
	for dir: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 1).normalized()]:
		for i in WALK_FRAMES:
			v.drive_walk(dir * speed, dt)
			worst = minf(worst, _lowest(v))
		var stop := 0
		while v.gait().weight > 0.0 and stop < STOP_FRAMES_MAX:
			v.drive_walk(Vector2.ZERO, dt)
			worst = minf(worst, _lowest(v))
			stop += 1
		_check(v.gait().weight == 0.0, "%s walk %s: stopped, the walk fades out" % [id, dir])
	for i in 24:
		for dir in [1.0, -1.0]:
			_snap_over(v, FighterVisual.turn_overlay(i / 24.0, dir))
			_ground(v, false)
			worst = minf(worst, _lowest(v))
	_check(worst >= -SINK_TOLERANCE, "%s walk and turn steps: no boot in the floor (lowest %.3f)" % [id, worst])
	# In the air (jump height), grounding leaves the legs alone.
	v.position = Vector3(0, 1.0, 0)
	v.snap_to_pose(FighterVisual.POSES[&"dash_stop"])
	var before := _feet(v)
	_ground(v, true)
	var after := _feet(v)
	_check(before == after, "%s airborne: feet untouched (%s -> %s)" % [id, before, after])
	v.position = Vector3.ZERO


## A real fighter in free roam turning with the stick (a little forward, as
## an analog stick rarely reads exactly sideways): the visual plays the turn
## (steps, a lean) and only a sliver of the walk stride, the feet stay out
## of the floor every frame and do step. Then walking straight at full
## stick: the stride comes back and the steps fade.
func _test_free_roam_turn() -> void:
	var cfg := MatchConfig.from_defaults()
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var f: Fighter = d.fighters[0]
	var v := f.get_node("Visual") as FighterVisual
	var src := d.sources[0] as ScriptedInput
	src.start_tick = d.tick + 1
	src.stick(0, TURN_TICKS, TURN_STICK).stick(TURN_TICKS, TURN_TICKS * 3, Vector2(0, 1))
	f._free_roam = true
	var lowest := INF
	var lifted := 0.0
	var striding := 0
	var max_turn := 0.0
	for t in TURN_TICKS:
		_tick(d, f, v)
		if t > 20:  # past the fade-in
			var feet := _feet(v)
			lowest = minf(lowest, minf(feet[0], feet[1]))
			lifted = maxf(lifted, maxf(feet[0], feet[1]))
			if v.gait().mode() != WalkGait.Mode.TURN:
				striding += 1
			max_turn = maxf(max_turn, v._turn_amount)
	print("free roam turn: state %s turn %.2f striding %d frames lowest %.3f lifted %.3f" % [
		f.current_state_name(), max_turn, striding, lowest, lifted])
	_check(max_turn > 0.8, "free roam stick turn plays the turn (amount %.2f)" % max_turn)
	_check(striding == 0, "free roam stick turn: pivot steps, no walk stride (%d frames striding)" % striding)
	_check(lifted >= STEP_LIFT, "free roam turn steps lift a foot (%.3f)" % lifted)
	_check(lowest >= -SINK_TOLERANCE, "free roam turn: feet out of the floor (lowest %.3f)" % lowest)
	lowest = INF
	for t in TURN_TICKS:
		_tick(d, f, v)
		if t > 40:
			var feet := _feet(v)
			lowest = minf(lowest, minf(feet[0], feet[1]))
	_check(v.gait().weight > 0.9 and v._turn_amount < 0.05,
		"walking straight: stride back, steps gone (walk %.2f turn %.2f)" % [v.gait().weight, v._turn_amount])
	_check(lowest >= -SINK_TOLERANCE, "walking: feet out of the floor (lowest %.3f)" % lowest)
	# Slow frames: a frame spanning several ticks of walking is no snap (round
	# reset, teleport), the walk carries on.
	var weight := INF
	for frame in SLOW_FRAMES:
		for t in SLOW_FRAME_TICKS:
			d.step()
			v.record()
		v._process(SLOW_FRAME_TICKS / float(Tuning.match_rules.tick_rate))
		weight = minf(weight, v.gait().weight)
	_check(weight > 0.9, "slow frames (%d ticks each): the walk carries on (weight %.2f)" % [SLOW_FRAME_TICKS, weight])
	d.queue_free()


## A real fighter dashing: the gait runs through the startup and travel
## (WALK, fully shown by the end of the startup), skids through the end lag
## (SKID), and once it stands again it settles and fades out; the feet out
## of the floor every frame.
func _test_dash() -> void:
	var cfg := MatchConfig.from_defaults()
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var f: Fighter = d.fighters[0]
	var v := f.get_node("Visual") as FighterVisual
	var src := d.sources[0] as ScriptedInput
	src.start_tick = d.tick + 1
	src.press(DASH_AT, InputFrame.Btn.DASH)
	var lowest := INF
	var run_weight := INF
	var run_mode_ok := true
	var skid_seen := false
	var skid_mode_ok := true
	var dashed := false
	var off_after := -1
	for t in DASH_TICKS:
		_tick(d, f, v)
		var feet := _feet(v)
		lowest = minf(lowest, minf(feet[0], feet[1]))
		var phase := f.dash_phase()
		dashed = dashed or phase >= 0
		if phase == 1:
			run_weight = minf(run_weight, v.gait().weight)
			run_mode_ok = run_mode_ok and v.gait().mode() == WalkGait.Mode.WALK
		elif phase == 2:
			skid_seen = true
			skid_mode_ok = skid_mode_ok and v.gait().mode() == WalkGait.Mode.SKID
		elif phase < 0 and skid_seen and off_after < 0 and v.gait().mode() == WalkGait.Mode.OFF:
			off_after = t
	print("dash: run weight %.2f lowest %.3f off at tick %d" % [run_weight, lowest, off_after])
	_check(dashed, "dash: the fighter dashed")
	_check(run_mode_ok and run_weight > 0.9, "dash travel: the gait runs (weight %.2f)" % run_weight)
	_check(skid_seen and skid_mode_ok, "dash end lag: the gait skids")
	_check(off_after > 0, "dash over: the feet settle and the gait fades out")
	_check(lowest >= -SINK_TOLERANCE, "dash: feet out of the floor (lowest %.3f)" % lowest)
	d.queue_free()


## One sim tick, then one drawn frame of the fighter's visual.
func _tick(d: MatchDirector, f: Fighter, v: FighterVisual) -> void:
	d.step()
	v.record()
	v._process(1.0 / Tuning.match_rules.tick_rate)


func _ground(v: FighterVisual, plant: bool) -> void:
	v.ground_feet(plant)
	FighterModel.sync_pose(v._skeleton, v._rig)


## Idle stance with `over` on top, snapped.
func _snap_over(v: FighterVisual, over: Dictionary) -> void:
	var pose := FighterVisual.rest_pose()
	for j: StringName in over:
		pose[j] = (pose[j] as Vector3) + (over[j] as Vector3)
	v.snap_to_pose(pose)


## Lowest world y of each boot (left, right).
func _feet(v: FighterVisual) -> Array[float]:
	var out: Array[float] = []
	for sfx in ["_l", "_r"]:
		var low := INF
		for p in FighterModel.posed_points(v._skeleton, PackedInt32Array([v._skeleton.find_bone("an" + sfx)])):
			low = minf(low, p.y)
		out.append(low)
	return out


func _lowest(v: FighterVisual) -> float:
	var low := INF
	for p in FighterModel.posed_points(v._skeleton):
		low = minf(low, p.y)
	return low


func _d(over: Dictionary, j: StringName) -> Vector3:
	return over.get(j, Vector3.ZERO)
