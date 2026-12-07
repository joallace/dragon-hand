extends Node
## Headless test for the walk cycle (WalkGait) on every character: planted
## feet stay put on the ground while the body walks over them (forward,
## backpedal, side skips, diagonals, reversals, speed changes, stops) and no
## foot jumps from one frame to the next; the cadence follows each
## character's step length and walk speed; forward steps land heel first,
## backpedal steps toes first; a side skip leads with the foot on the travel
## side and keeps the boots apart; stopping settles the feet into the stance
## before the walk fades; and on the drawn body (FighterVisual.drive_walk)
## the leg IK puts the ankles on the footfalls with no boot in the floor.
##   godot --headless res://tests/walk_gait_test.tscn

const DT := 1.0 / 60.0
## A planted foot may drift this much (m) per frame on the ground.
const PLANTED_DRIFT := 1e-4
## A jump: a frame where a foot travels more than POP_RATIO times as far as
## in any of the POP_WINDOW frames on either side, plus POP_FLOOR (m). Eased
## swings speed up and slow down over several frames, and the feet follow the
## body's travel, which the sim changes from one frame to the next (a walk
## stopping or slowing at once).
const POP_RATIO := 2.0
const POP_FLOOR := 0.03
const POP_WINDOW := 2
## The idle stance's feet (rig units, body x / z): where the walk starts from
## in the tests that build no body.
const STANCE_L := Vector2(-0.194, -0.082)
const STANCE_R := Vector2(0.195, 0.286)
## Seconds walked before steady-state checks (the start-up steps done).
const WARMUP := 1.0
## Boot pitch at landing (deg) at least: toes up forward, heel up backward.
const LAND_PITCH_DEG := 5.0
## Max distance (rig units) between where the IK put an ankle and its footfall.
const IK_TOLERANCE := 0.02
## Max depth (m, world) a boot may reach below the floor while walking.
const SINK_TOLERANCE := 0.003
## A forward swing lifts the boot at least this high (m).
const STEP_LIFT := 0.03
## The hitch test walks this share of the walk speed (long stances), its
## planted foot this share of a cycle short of lifting off.
const HITCH_SPEED_RATIO := 0.1
const HITCH_SHORT_OF_LIFT := 0.02

var _ok := true


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


func _ready() -> void:
	for id in CharacterRegistry.ids():
		var def := CharacterRegistry.load_def(id)
		var unknown := def.unknown_gait_keys()
		_check(unknown.is_empty(), "%s: gait keys are GaitStyle properties (unknown %s)" % [id, unknown])
		_test_planted_and_smooth(id, def)
		_test_hitch(id, def)
		_test_cadence(id, def)
		_test_heel_toe(id, def)
		_test_side_skip(id, def)
		_test_settle(id, def)
		_test_body(id, def)
	print("WALK GAIT TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _new_gait(def: CharacterDef) -> WalkGait:
	var g := WalkGait.new()
	var s := def.body_scale
	g.setup(def.build_gait(Tuning.anim.gait), _walk_speed(def), s, FighterVisual.HIP_HEIGHT * s.y)
	return g


func _walk_speed(def: CharacterDef) -> float:
	return def.build_tuning(Tuning.fighter).walk_speed


## The stance's feet (ground space) for `def`'s body.
func _rest(def: CharacterDef, i: int) -> Vector3:
	var p := STANCE_L if i == WalkGait.LEFT else STANCE_R
	return Vector3(p.x * def.body_scale.x, 0.0, p.y * def.body_scale.z)


## Walks `g` through `plan` ([seconds, velocity (fighter space, m/s)] legs;
## zero velocity = stopped in IDLE, settling) and checks every frame that
## planted feet stay put on the ground and no foot jumps. Returns the run:
## "landings" ([time, foot] each), and per frame "frames" ([time, left
## spot, right spot] ground space).
func _walk(def: CharacterDef, g: WalkGait, plan: Array, what: String) -> Dictionary:
	var body := Vector3.ZERO
	var t := 0.0
	var landings := []
	var frames := []
	# Per foot, per frame while the walk shows: travel (m, -1 = not shown).
	var steps: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	var prev: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var was_planted: Array[bool] = [true, true]
	var was_on := false
	var drift := 0.0
	for leg: Array in plan:
		var vel: Vector2 = leg[1]
		for f in roundi(float(leg[0]) / DT):
			var moved := vel * DT
			g.advance(moved, 0.0, DT, vel != Vector2.ZERO, true, 0.0, _rest(def, 0), _rest(def, 1))
			body += Vector3(moved.x, 0.0, -moved.y)
			t += DT
			var on := g.mode() != WalkGait.Mode.OFF
			frames.append([t, g.ground_spot(0), g.ground_spot(1)])
			for i in 2:
				var w := body + g.ground_spot(i)
				var planted := g.planted(i)
				var step := -1.0
				if on and was_on:
					step = w.distance_to(prev[i])
					if planted and was_planted[i]:
						drift = maxf(drift, step)
					if planted and not was_planted[i]:
						landings.append([t, i])
				steps[i].append(step)
				prev[i] = w
				was_planted[i] = planted
			was_on = on
	var pops := 0
	var worst_pop := ""
	for i in 2:
		var s := steps[i]
		for k in range(POP_WINDOW, s.size() - POP_WINDOW):
			var near := 0.0
			var shown := true
			for j in range(k - POP_WINDOW, k + POP_WINDOW + 1):
				shown = shown and s[j] >= 0.0
				if j != k:
					near = maxf(near, s[j])
			if shown and s[k] > POP_RATIO * near + POP_FLOOR:
				pops += 1
				worst_pop = "foot %d at %.2fs: %.3f m, %.3f at most around it" % [i, (k + 1) * DT, s[k], near]
	_check(drift <= PLANTED_DRIFT, "%s: planted feet stay put (drift %.5f m/frame)" % [what, drift])
	_check(pops == 0, "%s: no foot jumps (%d, e.g. %s)" % [what, pops, worst_pop])
	return {"landings": landings, "frames": frames}


## Every direction, a reversal, a speed change and a stop: feet planted,
## no jumps, and the feet do step.
func _test_planted_and_smooth(id: StringName, def: CharacterDef) -> void:
	var v := _walk_speed(def)
	var diag := Vector2(1, 1).normalized() * v
	var plan := [
		[2.0, Vector2(0, v)], [2.0, Vector2(0, -v)], [2.0, Vector2(v, 0)], [2.0, Vector2(-v, 0)],
		[1.5, diag], [1.5, Vector2(0, v * 0.25)], [1.0, Vector2(0, v)], [0.5, Vector2(v * 0.3, -v * 0.9)],
		[1.5, Vector2.ZERO],
	]
	var run := _walk(def, _new_gait(def), plan, "%s walk" % id)
	var steps: Array = run["landings"]
	_check(steps.size() > 40, "%s walk: the feet step (%d landings)" % [id, steps.size()])


## A long frame that carries a planted foot's phase from just short of its
## lift-off past its next landing (a slow walk's long stance and a hitch
## while the rhythm catches up: MAX_FRAME_PHASE times the catch-up rate):
## the foot lands where that step lands, ahead of its spot under the hips,
## instead of staying behind for a cycle. The left foot's phase advances by
## exactly the step given.
func _test_hitch(id: StringName, def: CharacterDef) -> void:
	var g := _new_gait(def)
	_walk(def, g, [[WARMUP, Vector2(0, _walk_speed(def) * HITCH_SPEED_RATIO)]], "%s slow walk" % id)
	var i := WalkGait.LEFT
	g._swinging[i] = false
	g.phase = g.current_duty() - HITCH_SHORT_OF_LIFT
	var before := g.ground_spot(i).z
	g._step(1.0 - g.current_duty() + 2.0 * HITCH_SHORT_OF_LIFT)
	var at := g.ground_spot(i).z
	var neutral := g.style.stance_back * def.body_scale.z
	_check(g.planted(i) and g.local_phase(i) < g.current_duty() and at < neutral,
		"%s hitch past a whole swing: the foot steps ahead (z %.3f -> %.3f, under the hips %.3f)" % [
			id, before, at, neutral])


## Cycles per second at full speed = walk speed / (2 x the step length):
## forward, backpedal, sideways.
func _test_cadence(id: StringName, def: CharacterDef) -> void:
	var st := def.build_gait(Tuning.anim.gait)
	var v := _walk_speed(def)
	var leg := FighterVisual.HIP_HEIGHT * def.body_scale.y
	var line := "%s cadence (Hz):" % id
	for dir in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0)]:
		var step := st.step_legs * leg
		if dir.y < 0.0:
			step *= st.back_step_scale
		elif dir.x != 0.0:
			step = st.side_step_legs * leg
		var want := v / (2.0 * step)
		var secs := 4.0
		var run := _walk(def, _new_gait(def), [[WARMUP + secs, dir * v]], "%s cadence %s" % [id, dir])
		var count := 0
		for l: Array in run["landings"]:
			if float(l[0]) > WARMUP and int(l[1]) == WalkGait.LEFT:
				count += 1
		var got := count / secs
		line += " %s %.2f (want %.2f)" % [dir, got, want]
		_check(absf(got - want) <= 1.0 / secs + 0.05,
			"%s %s: %.2f cycles/s, want %.2f" % [id, dir, got, want])
	print(line)


## Forward steps land heel first (toes up), backpedal steps toes first.
func _test_heel_toe(id: StringName, def: CharacterDef) -> void:
	var v := _walk_speed(def)
	for back in [false, true]:
		var g := _new_gait(def)
		var vel := Vector2(0, -v if back else v)
		var was: Array[bool] = [true, true]
		var worst := INF
		var t := 0.0
		while t < WARMUP + 2.0:
			g.advance(vel * DT, 0.0, DT, true, true, 0.0, _rest(def, 0), _rest(def, 1))
			t += DT
			for i in 2:
				if t > WARMUP and g.planted(i) and not was[i]:
					var toes := g.foot(i, Transform3D.IDENTITY).basis * Vector3.FORWARD
					var pitch := rad_to_deg(asin(clampf(toes.y, -1.0, 1.0)))
					worst = minf(worst, -pitch if back else pitch)
				was[i] = g.planted(i)
		_check(worst >= LAND_PITCH_DEG, "%s %s: lands %s first (pitch %.1f deg)" % [
			id, "backpedal" if back else "forward", "toes" if back else "heel", worst])


## Skipping sideways at full speed: the foot on the travel side lands first
## and the trailing one closes in just after it; the boots stay apart.
func _test_side_skip(id: StringName, def: CharacterDef) -> void:
	var v := _walk_speed(def)
	var g0 := _new_gait(def)
	var min_gap := (2.0 * g0.foot_half_width + Tuning.anim.side_step_gap) * def.body_scale.x
	for side in [1.0, -1.0]:
		var g := _new_gait(def)
		var what := "%s skip %s" % [id, "right" if side > 0.0 else "left"]
		var run := _walk(def, g, [[WARMUP + 2.0, Vector2(side * v, 0)]], what)
		var lead := WalkGait.RIGHT if side > 0.0 else WalkGait.LEFT
		var cycle_time := g.cycle_length() / v
		var lead_first := 0
		var trail_first := 0
		var last := [-1.0, -1]
		for l: Array in run["landings"]:
			if float(l[0]) > WARMUP and int(last[1]) >= 0 and int(l[1]) != int(last[1]):
				var gap := (float(l[0]) - float(last[0])) / cycle_time
				if gap < 0.5:
					if int(last[1]) == lead:
						lead_first += 1
					else:
						trail_first += 1
			last = l
		_check(lead_first > 3 and trail_first == 0,
			"%s: lead foot lands first (%d skips led, %d trailed)" % [what, lead_first, trail_first])
		var closest := INF
		for fr: Array in run["frames"]:
			if float(fr[0]) > WARMUP:
				closest = minf(closest, (fr[2] as Vector3).x - (fr[1] as Vector3).x)
		_check(closest >= min_gap - 0.005, "%s: boots apart (closest %.3f, want %.3f)" % [what, closest, min_gap])


## Stopping: the feet settle into the stance (each within
## walk_settle_distance of its spot, a step at most each), then it fades.
func _test_settle(id: StringName, def: CharacterDef) -> void:
	var v := _walk_speed(def)
	for vel in [Vector2(0, v), Vector2(0, -v), Vector2(v, 0)]:
		var g := _new_gait(def)
		var what := "%s stop after %s" % [id, vel]
		_walk(def, g, [[1.3, vel]], what)
		var t := 0.0
		var settled_at := -1.0
		var off_at := -1.0
		while t < 1.5:
			g.advance(Vector2.ZERO, 0.0, DT, false, true, 0.0, _rest(def, 0), _rest(def, 1))
			t += DT
			if settled_at < 0.0 and g.mode() == WalkGait.Mode.SETTLE and g.settled():
				settled_at = t
				for i in 2:
					var d := g.ground_spot(i).distance_to(_rest(def, i))
					_check(d <= Tuning.anim.walk_settle_distance + 1e-3,
						"%s: foot %d back in the stance (%.3f m off)" % [what, i, d])
			if off_at < 0.0 and g.mode() == WalkGait.Mode.OFF:
				off_at = t
		_check(settled_at > 0.0 and settled_at < 0.8, "%s: settles (%.2f s)" % [what, settled_at])
		_check(off_at > 0.0 and g.weight == 0.0, "%s: walk faded out (%.2f s)" % [what, off_at])


## On the drawn body: the IK puts each ankle on its footfall, no boot sinks,
## the swing lifts the boot; stopping fades the walk out.
func _test_body(id: StringName, def: CharacterDef) -> void:
	var v := _walk_speed(def)
	var vis := FighterVisual.new()
	vis.preview_def = def
	add_child(vis)
	for vel in [Vector2(0, v), Vector2(0, -v), Vector2(v, 0), Vector2(-v, 0), Vector2(v, v).normalized() * v]:
		var what := "%s body %s" % [id, vel]
		var ik := 0.0
		var worst := ""
		var lowest := INF
		var lifted := 0.0
		var t := 0.0
		while t < WARMUP + 1.0:
			vis.drive_walk(vel, DT)
			t += DT
			if t <= WARMUP:
				continue
			var g := vis.gait()
			var pelvis := vis._pelvis()
			var body_from_ground := vis._body.global_transform.affine_inverse() * vis._ground_frame()
			for i in 2:
				var want := g.foot(i, body_from_ground).origin
				var off := vis._ankle(i, pelvis).origin.distance_to(want)
				if off > ik:
					ik = off
					var hip: Node3D = vis._joints[FighterVisual.LEG_JOINTS[i][0]]
					worst = "foot %d %s phase %.2f, %.3f from the hip" % [i, "planted" if g.planted(i) else "swinging",
						g.local_phase(i), (pelvis * hip.transform).origin.distance_to(want)]
			var feet := _feet(vis)
			lowest = minf(lowest, minf(feet[0], feet[1]))
			lifted = maxf(lifted, maxf(feet[0], feet[1]))
		_check(ik <= IK_TOLERANCE, "%s: ankles on their footfalls (off by %.3f: %s)" % [what, ik, worst])
		_check(lowest >= -SINK_TOLERANCE, "%s: no boot in the floor (lowest %.3f)" % [what, lowest])
		if vel.x == 0.0 and vel.y > 0.0:
			_check(lifted >= STEP_LIFT, "%s: steps lift the boot (%.3f)" % [what, lifted])
		print("%s: ik %.4f lowest %.4f lifted %.3f" % [what, ik, lowest, lifted])
		var t2 := 0.0
		while t2 < 1.5:
			vis.drive_walk(Vector2.ZERO, DT)
			t2 += DT
		_check(vis.gait().weight == 0.0, "%s: stopped, the walk fades out" % what)
	vis.queue_free()


## Lowest world y of each boot (left, right).
func _feet(v: FighterVisual) -> Array[float]:
	var out: Array[float] = []
	for sfx in ["_l", "_r"]:
		var low := INF
		for p in FighterModel.posed_points(v._skeleton, PackedInt32Array([v._skeleton.find_bone("an" + sfx)])):
			low = minf(low, p.y)
		out.append(low)
	return out
