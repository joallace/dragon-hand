extends Node
## Headless test for the walk cycle (WalkGait) on every character: planted
## feet stay put on the ground while the body walks over them (forward,
## backpedal, side steps, diagonals, reversals, speed changes, stops) and no
## foot jumps from one frame to the next; the cadence follows each
## character's step length and walk speed; forward steps land heel first,
## backpedal steps toes first; walking sideways the feet alternate, the
## trailing one crossing over in front without touching; stopping settles the feet into the stance
## before the walk fades; and on the drawn body (FighterVisual.drive_walk)
## the leg IK puts the ankles on the footfalls with no boot in the floor, the
## legs never go through each other, a turning walk keeps its knees ahead and
## quick taps don't hover.
##   godot --headless res://tests/walk_gait_test.tscn

const DT := 1.0 / 60.0
## A screen drawing over twice per tick, and how far (share) the pace the
## steps are sized for may be from the walk's speed on it.
const FAST_SCREEN_HZ := 144
const PACE_TOLERANCE := 0.15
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
## Walking sideways: landings at least this share of a cycle apart (a hop
## lands both feet together), and the trailing foot crossing at least this
## many leg lengths past the leading one.
const MIN_SIDE_LANDING_GAP := 0.4
const CROSS_LEGS := 0.1
## A body overlay angle jumping (deg in one frame) beyond POP_RATIO times its
## neighbours plus this.
const BODY_POP_FLOOR_DEG := 1.0
## Walking with turns (diagonals swapping sides, W A S D in a circle): no
## foot further than this many leg lengths from under its hip (the legs
## splayed to 1.5-2.5 when the stride axis lagged the turn), and no wait
## between footfalls longer than TURN_GAP_RATIO times a straight walk's
## longest (the feet stopped stepping while the body glided on).
const TURN_REACH_LEGS := 1.25
const TURN_GAP_RATIO := 1.1
## Nor does a swinging boot sweep the floor: under SCUFF_HEIGHT (m) it covers
## at most SCUFF_RATIO times the ground a straight walk's does in one swing
## (circling quickly it swept 4-5 times as far, re-aiming at moving spots).
const SCUFF_HEIGHT := 0.02
const SCUFF_RATIO := 2.0
## Circling, the feet stay under the body: their midpoint sits on average at
## most this many leg lengths toward the outside of the curve (footfalls laid
## along a straight line put them on a wider circle, 0.34-0.73). The travel
## heading for "outside" is smoothed by HEADING_SMOOTHING per frame.
const CURVE_OUTWARD_LEGS := 0.2
const HEADING_SMOOTHING := 0.1
## Seconds per turn of the quick stick circle: as fast as W A S D at a key
## every 0.15 s with the diagonal between (a tighter circle than that, only a
## stick spun round can make).
const QUICK_CIRCLE := 0.8
## A straight walk never lifts a foot this share of a cycle before its duty
## (the catch step, Tuning.anim.walk_max_reach, is for turns only).
const EARLY_LIFT_SHARE := 0.02
## Turning in place: the yaw rate (deg/s; a quick stick turn, under
## turn_snap_deg a frame), the creep's share of the walk speed, the most a
## planted foot may fall behind (WalkGait.turn_lag: 1 = a step's worth, the
## step lifts it then, but it waits for the other foot's swing), and the
## fewest steps in a 1.5 s turn.
const TURN_RATE_DEG := 180.0
const TURN_CREEP_RATIO := 0.1
const TURN_LAG_MAX := 2.0
const TURN_MIN_STEPS := 4
## The dash: at least this many footfalls (run and skid; the Titan's one long
## run stride lands right as it skids), no
## foot further than this many leg lengths from under its hip (a run's
## longest stride reaches further than a walk's), and skidding feet slide
## within this of dash_skid_slide's share of the travel.
const DASH_MIN_STEPS := 2
const DASH_REACH_LEGS := 1.6
const DASH_SLIDE_TOLERANCE := 0.01
## The drawn legs, walking every 15 deg round and turning as they walk (free
## roam's stick held diagonally: LEG_TURN_DEG a second): the legs' bones stay
## this far apart (leg lengths; backing away at an angle they went through
## each other) and no knee points further than this off the facing (deg; it
## reached 65 walking at half speed).
const LEG_GAP := 0.05
const LEG_TURN_DEG := 240.0
const KNEE_MAX_DEG := 40.0
## A leg straighter than this (the knee off the hip-ankle line, leg lengths)
## has no knee direction.
const KNEE_BENT := 0.03
## Quick taps (this long, let go this long): both feet off the floor at most
## this long (s; up to 0.5 before. The slowest bodies' swings take 0.22).
const TAP_ON := 0.1
const TAP_OFF := 0.067
const TAP_AIR_MAX := 0.25

var _ok := true


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


func _ready() -> void:
	for id in CharacterRegistry.all_ids():  # the story's generals too
		var def := CharacterRegistry.load_def(id)
		var unknown := def.unknown_gait_keys()
		_check(unknown.is_empty(), "%s: gait keys are GaitStyle properties (unknown %s)" % [id, unknown])
		_test_planted_and_smooth(id, def)
		_test_hitch(id, def)
		_test_cadence(id, def)
		_test_heel_toe(id, def)
		_test_side_cross(id, def)
		_test_turns(id, def)
		_test_settle(id, def)
		_test_turn_in_place(id, def)
		_test_dash(id, def)
		_test_both_up(id, def)
		_test_pace_between_ticks(id, def)
		_test_body(id, def)
		_test_legs(id, def)
	print("WALK GAIT TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _new_gait(def: CharacterDef) -> WalkGait:
	var g := WalkGait.new()
	var s := def.body_scale
	g.setup(def.build_gait(Tuning.anim.gait), _walk_speed(def), s, FighterVisual.HIP_HEIGHT * s.y)
	return g


func _walk_speed(def: CharacterDef) -> float:
	return def.build_tuning(Tuning.fighter).walk_speed


## A walk with both feet up, the right one further along its swing.
func _both_up(def: CharacterDef) -> WalkGait:
	var g := _new_gait(def)
	var v := Vector2(0, _walk_speed(def))
	for f in roundi(WARMUP / DT):
		g.advance(v * DT, 0.0, DT, true, true, 0.0, _rest(def, 0), _rest(def, 1))
	for i in 2:
		g._swinging[i] = true
		g._progress[i] = 0.3 if i == WalkGait.LEFT else 0.8
		g._spot[i] = _rest(def, i) + Vector3(0, 0, g._full_cycle)
		g._aim[i] = _rest(def, i)
	return g


## Both feet in the air as a walk, dash or attack ends: a foot whose landing
## was held (a tap cut short) aims at the stance again; a skid's steps take
## as long as their way needs; out of an attack the foot further along its
## step comes down first.
func _test_both_up(id: StringName, def: CharacterDef) -> void:
	var fwd := Vector2(0, 1)
	var g := _both_up(def)
	g._start(fwd)
	_check(g._held[WalkGait.RIGHT], "%s both up: the foot further along is set down first" % id)
	g._begin_settle()
	_check(not g._held[0] and not g._held[1], "%s stop after a tap: the feet aim at the stance" % id)
	g = _both_up(def)
	g._start(fwd)
	g._begin_strike(Vector2.ZERO, 0.0, [_rest(def, 0), _rest(def, 1)] as Array[Vector3])
	_check(not g._held[0] and not g._held[1], "%s attack after a tap: no landing stays held" % id)
	g = _both_up(def)
	g._aim[WalkGait.RIGHT] = g._spot[WalkGait.RIGHT]  # still a stride from the braking stance
	g._begin_settle(WalkGait.Mode.SKID)
	for i in 2:
		_check(is_equal_approx(g._swing_rate[i], g._settle_rate(i)),
			"%s skid with both feet up: foot %d steps at its way's pace (%.1f, not %.1f a second)" % [
				id, i, g._settle_rate(i), g._swing_rate[i]])
	g = _both_up(def)
	g._begin_strike(Vector2.ZERO, 0.0, [_rest(def, 0), _rest(def, 1)] as Array[Vector3])
	for i in 2:
		g._swinging[i] = true
		g._progress[i] = 0.1 if i == WalkGait.LEFT else 0.9
	g._end_strike()
	_check(g._first_down() == WalkGait.RIGHT, "%s out of an attack: the foot nearly down lands first" % id)
	g._start(fwd)
	_check(g._held[WalkGait.RIGHT] and not g._held[WalkGait.LEFT],
		"%s attack into a walk: the foot nearly down lands first" % id)


## Motion smoothing off on a fast screen: the body moves only on the frames
## with a tick, and the steps are still sized for the speed it walks at.
func _test_pace_between_ticks(id: StringName, def: CharacterDef) -> void:
	var v := 0.5 * _walk_speed(def)
	var g := _new_gait(def)
	var frame := 1.0 / FAST_SCREEN_HZ
	var due := 0.0
	var sum := 0.0
	var n := 0
	for f in roundi(2.0 * WARMUP * FAST_SCREEN_HZ):
		due += frame
		var moved := Vector2.ZERO
		if due >= DT:
			due -= DT
			moved = Vector2(0, v * DT)
		g.advance(moved, 0.0, frame, true, true, 0.0, _rest(def, 0), _rest(def, 1))
		if f > WARMUP * FAST_SCREEN_HZ:
			sum += g.pace
			n += 1
	var off := sum / n / v
	_check(absf(off - 1.0) <= PACE_TOLERANCE, "%s at %d Hz, unsmoothed: steps sized for its speed (%.2f of it)" % [
		id, FAST_SCREEN_HZ, off])


## The stance's feet (ground space) for `def`'s body.
func _rest(def: CharacterDef, i: int) -> Vector3:
	var p := STANCE_L if i == WalkGait.LEFT else STANCE_R
	return Vector3(p.x * def.body_scale.x, 0.0, p.y * def.body_scale.z)


## Walks `g` through `plan` ([seconds, velocity (fighter space, m/s)] legs;
## zero velocity = stopped in IDLE, settling) and checks every frame that
## planted feet stay put on the ground and no foot jumps. Returns the run:
## "landings" ([time, foot] each), per frame "frames" ([time, left spot,
## right spot] ground space), "outward" (while the travel bends, how far
## the feet's midpoint sits outside the body on average, toward the outside
## of the curve, m), and after the warm-up "reach" (furthest a foot
## got from under its hip, m), "early" (lift-offs EARLY_LIFT_SHARE of a
## cycle or more before the duty) and "scuff" (the most ground one swing
## covered with the boot under SCUFF_HEIGHT, m: a foot sweeping the floor).
func _walk(def: CharacterDef, g: WalkGait, plan: Array, what: String) -> Dictionary:
	var hip_x := 0.5 * g.style.stance_width * def.body_scale.x
	var reach := 0.0
	var early := 0
	var scuff := 0.0
	var low_run: Array[float] = [0.0, 0.0]
	var heading := Vector2.ZERO
	var outward_sum := 0.0
	var outward_n := 0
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
			if vel != Vector2.ZERO:
				var was_heading := heading
				heading = vel.normalized() if heading == Vector2.ZERO \
					else heading.slerp(vel.normalized(), HEADING_SMOOTHING)  # det-ok: test, not sim
				var bend := signf(was_heading.cross(heading))
				if on and t > WARMUP and bend != 0.0:
					var pl := g.ground_spot(0)
					var pr := g.ground_spot(1)
					var mid := Vector2(pl.x + pr.x, -(pl.z + pr.z)) * 0.5
					outward_sum += mid.dot(Vector2(heading.y, -heading.x) * bend)
					outward_n += 1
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
					if t > WARMUP and was_planted[i] and not planted \
							and g.local_phase(i) < g.current_duty() - EARLY_LIFT_SHARE:
						early += 1
				if on and t > WARMUP:
					var p := g.ground_spot(i)
					reach = maxf(reach, Vector2(p.x - hip_x * (-1.0 if i == 0 else 1.0), p.z).length())
					if planted:
						low_run[i] = 0.0
					elif step >= 0.0 and g._swing_height(i) * def.body_scale.y < SCUFF_HEIGHT:
						low_run[i] += Vector2(w.x - prev[i].x, w.z - prev[i].z).length()
						scuff = maxf(scuff, low_run[i])
				steps[i].append(step)
				prev[i] = w
				was_planted[i] = planted
			was_on = on
	_check(drift <= PLANTED_DRIFT, "%s: planted feet stay put (drift %.5f m/frame)" % [what, drift])
	_check_pops(steps, what)
	return {"landings": landings, "frames": frames, "reach": reach, "early": early, "scuff": scuff,
		"outward": outward_sum / outward_n if outward_n > 0 else 0.0}


## No foot jumps: `steps` (per foot, its travel each frame, m; -1 = not
## shown) has no frame POP_RATIO times past its POP_WINDOW neighbours plus
## POP_FLOOR.
func _check_pops(steps: Array[PackedFloat32Array], what: String) -> void:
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
	_check(pops == 0, "%s: no foot jumps (%d, e.g. %s)" % [what, pops, worst_pop])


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


## Walking sideways at full speed is a crossover step, not a hop: the feet
## land one after the other (half a cycle apart, no two together), the
## trailing foot crosses past the leading one by at least
## CROSS_LEGS x the leg length, and the boots never overlap: side by side,
## the crossing one is a boot length + side_step_gap ahead.
func _test_side_cross(id: StringName, def: CharacterDef) -> void:
	var v := _walk_speed(def)
	var g0 := _new_gait(def)
	var leg := FighterVisual.HIP_HEIGHT * def.body_scale.y
	var boot_x := 2.0 * g0.foot_half_width * def.body_scale.x
	var boot_z := (g0.heel_z - g0.toe_z + Tuning.anim.side_step_gap) * def.body_scale.z
	for side in [1.0, -1.0]:
		var g := _new_gait(def)
		var what := "%s side walk %s" % [id, "right" if side > 0.0 else "left"]
		var run := _walk(def, g, [[WARMUP + 2.0, Vector2(side * v, 0)]], what)
		var cycle_time := g.cycle_length() / v
		var shortest := INF
		var same_foot := 0
		var last := [-1.0, -1]
		for l: Array in run["landings"]:
			if float(l[0]) > WARMUP and int(last[1]) >= 0:
				if int(l[1]) == int(last[1]):
					same_foot += 1
				shortest = minf(shortest, (float(l[0]) - float(last[0])) / cycle_time)
			last = l
		_check(same_foot == 0 and shortest >= MIN_SIDE_LANDING_GAP,
			"%s: feet alternate (closest landings %.2f of a cycle apart, %d same-foot repeats)" % [
				what, shortest, same_foot])
		var trail := WalkGait.LEFT if side > 0.0 else WalkGait.RIGHT
		var crossed := -INF
		var touching := ""
		for fr: Array in run["frames"]:
			if float(fr[0]) <= WARMUP:
				continue
			var pt: Vector3 = fr[1 + trail]
			var pl: Vector3 = fr[2 - trail]
			crossed = maxf(crossed, (pt.x - pl.x) * side)
			if absf(pt.x - pl.x) < boot_x and pl.z - pt.z < boot_z - 0.005:
				touching = "at %.2fs: %.3f apart sideways, crossing boot %.3f ahead (want %.3f)" % [
					float(fr[0]), absf(pt.x - pl.x), pl.z - pt.z, boot_z]
		_check(crossed >= CROSS_LEGS * leg,
			"%s: the legs cross (trailing foot %.3f m past the lead, want %.3f)" % [what, crossed, CROSS_LEGS * leg])
		_check(touching == "", "%s: boots pass without touching (%s)" % [what, touching])
	_test_side_reverse_body(id, def)


## Side walk right, then left: the body overlay (pelvis turn, chest twist,
## arm swing) changes smoothly through the reversal, no one-frame jump
## (the same POP_* rule as the feet, on each joint's angles in degrees).
func _test_side_reverse_body(id: StringName, def: CharacterDef) -> void:
	var v := _walk_speed(def)
	var g := _new_gait(def)
	var joints: Array[StringName] = [&"spin", &"chest", &"sh_l", &"sh_r"]
	var series := {}
	for j in joints:
		series[j] = PackedFloat32Array()
	for leg: Array in [[WARMUP, Vector2(v, 0)], [WARMUP, Vector2(-v, 0)]]:
		for f in roundi(float(leg[0]) / DT):
			g.advance(leg[1] * DT, 0.0, DT, true, true, 0.0, _rest(def, 0), _rest(def, 1))
			var over := g.body_overlay()
			for j in joints:
				series[j].append(0.0)
				var cur: Vector3 = over.get(j, Vector3.ZERO)
				series[j][series[j].size() - 1] = cur.x + cur.y + cur.z
	for j in joints:
		var s: PackedFloat32Array = series[j]
		var d := PackedFloat32Array()
		for k in range(1, s.size()):
			d.append(absf(s[k] - s[k - 1]))
		var worst := ""
		for k in range(POP_WINDOW, d.size() - POP_WINDOW):
			var near := 0.0
			for m in range(k - POP_WINDOW, k + POP_WINDOW + 1):
				if m != k:
					near = maxf(near, d[m])
			if d[k] > POP_RATIO * near + BODY_POP_FLOOR_DEG:
				worst = "frame %d: %.2f deg, %.2f at most around it" % [k + 1, d[k], near]
		_check(worst == "", "%s side walk reversal: %s turns smoothly (%s)" % [id, j, worst])


## Walking with turns at full speed: diagonals swapping sides (left-right,
## forward-back, both), W A S D round in a circle (with and without the
## diagonal of two keys held between) and a stick swept round. Feet stay
## planted with no jumps (_walk), within TURN_REACH_LEGS of their hips, keep
## stepping as often as walking straight, and don't sweep the floor (also
## circling quickly: a key every 0.15 s, the stick round in QUICK_CIRCLE s,
## the pace of those keys); a
## straight walk never takes a catch step.
func _test_turns(id: StringName, def: CharacterDef) -> void:
	var v := _walk_speed(def)
	var leg := FighterVisual.HIP_HEIGHT * def.body_scale.y
	var d := sqrt(0.5) * v
	var straight_gap := 0.0
	var straight_scuff := 0.0
	for dir in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0)]:
		var r := _turn_run(def, [[WARMUP + 3.0, dir * v]], "%s straight %s" % [id, dir])
		straight_gap = maxf(straight_gap, r[1])
		straight_scuff = maxf(straight_scuff, r[3])
		_check(r[2] == 0, "%s straight %s: no catch step (%d early lift-offs)" % [id, dir, r[2]])
	var keys := [Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0)]
	var plans := {"diagonal left-right": [], "diagonal forward-back": [], "diagonal mixed": [],
		"WASD": [], "WASD no overlap": [], "stick circle": [], "quick WASD": [], "quick stick circle": []}
	for k in 30:
		var a: Vector2 = keys[k % 4]
		plans["quick WASD"].append([0.15, a * v])
		plans["quick WASD"].append([0.05, (a + keys[(k + 1) % 4]).normalized() * v])
	var quick := Vector2(0, v)
	for k in roundi(4.0 / DT):
		plans["quick stick circle"].append([DT, quick])
		quick = quick.rotated(TAU * DT / QUICK_CIRCLE)  # det-ok: test input, not sim
	for k in 12:
		var hold := 0.25 + 0.05 * (k % 3)
		plans["diagonal left-right"].append([hold, Vector2(d if k % 2 == 0 else -d, d)])
		plans["diagonal forward-back"].append([hold, Vector2(d, d if k % 2 == 0 else -d)])
		plans["diagonal mixed"].append([0.2 + 0.07 * (k % 4),
			Vector2(-d if k % 2 else d, d) * (1.0 if k % 4 < 2 else -1.0)])
	for k in 16:
		var a: Vector2 = keys[k % 4]
		var b: Vector2 = keys[(k + 1) % 4]
		plans["WASD"].append([0.3, a * v])
		plans["WASD"].append([0.08, (a + b).normalized() * v])
		plans["WASD no overlap"].append([0.35, a * v])
	var turn := Vector2(0, v)
	for k in roundi(4.0 / DT):
		plans["stick circle"].append([DT, turn])
		turn = turn.rotated(TAU / 90.0)  # det-ok: test input, not sim
	for name: String in plans:
		var what := "%s %s" % [id, name]
		var r := _turn_run(def, plans[name], what)
		_check(r[0] <= TURN_REACH_LEGS * leg, "%s: feet within reach (%.2f legs from the hip, want <= %.2f)" % [
			what, r[0] / leg, TURN_REACH_LEGS])
		_check(r[1] <= TURN_GAP_RATIO * straight_gap, "%s: keeps stepping (%.2f s between footfalls, straight %.2f)" % [
			what, r[1], straight_gap])
		_check(r[3] <= SCUFF_RATIO * straight_scuff, "%s: no boot sweeping the floor (%.3f m low in one swing, straight %.3f)" % [
			what, r[3], straight_scuff])
		if not name.begins_with("diagonal"):
			_check(r[4] <= CURVE_OUTWARD_LEGS * leg, "%s: feet under the body, not on a wider circle (%.2f legs outside, want <= %.2f)" % [
				what, r[4] / leg, CURVE_OUTWARD_LEGS])


## Walks `plan` (_walk's checks) and returns [farthest a foot got from under
## its hip (m), longest wait between footfalls after the warm-up (s), lift-offs
## earlier than the duty, longest scuff (m), feet outside the curve (m)].
func _turn_run(def: CharacterDef, plan: Array, what: String) -> Array:
	var run := _walk(def, _new_gait(def), plan, what)
	var last := WARMUP
	var gap := 0.0
	var end := 0.0
	for l: Array in run["landings"]:
		var at := float(l[0])
		if at > WARMUP:
			gap = maxf(gap, at - last)
			last = at
	for leg: Array in plan:
		end += float(leg[0])
	gap = maxf(gap, end - last)
	return [run["reach"], gap, run["early"], run["scuff"], run["outward"]]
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


## Turning in place (WalkGait TURN), standing and creeping: the feet pivot
## instead of sliding round with the body (planted feet stay put on the
## world's floor while it turns), they keep up (no foot left more than
## TURN_LAG_MAX of a step behind), they alternate, the inside foot leads
## (left turning left, right turning right; a reversal keeps stepping in
## turn), no foot
## jumps; and the turn ending, the feet settle
## into the stance, square to it, and the gait fades out.
func _test_turn_in_place(id: StringName, def: CharacterDef) -> void:
	var rate := deg_to_rad(TURN_RATE_DEG)
	var creep := _walk_speed(def) * TURN_CREEP_RATIO
	# [seconds, yaw rate (rad/s), forward speed (m/s), walking].
	var legs := [[1.5, rate, 0.0, false], [1.5, -rate, 0.0, false], [1.5, rate, creep, true]]
	for leg: Array in legs:
		var g := _new_gait(def)
		var what := "%s turn %s%s" % [id, "left" if leg[1] > 0.0 else "right", " creeping" if leg[3] else ""]
		_check_turn(_turn(def, g, float(leg[0]), float(leg[1]), float(leg[2]), bool(leg[3]), what),
			leg[1] > 0.0, what)
		if leg[1] < 0.0:
			# Reversing (right, then back left): the feet keep stepping in turn
			# (the one the old turn left furthest behind may go first).
			_check_turn(_turn(def, g, float(leg[0]), -float(leg[1]), 0.0, false, what + " then left"),
				true, what + " then left", false)
		# The turn ends: settle into the stance, square, then fade out.
		var t := 0.0
		while t < 1.5 and g.mode() != WalkGait.Mode.OFF:
			g.advance(Vector2.ZERO, 0.0, DT, false, true, 0.0, _rest(def, 0), _rest(def, 1))
			t += DT
			if g.mode() == WalkGait.Mode.SETTLE and g.settled():
				for i in 2:
					var d := g.ground_spot(i).distance_to(_rest(def, i))
					var yaw := rad_to_deg(absf(wrapf(g._spot_yaw[i] - g._rest_yaw(i), -PI, PI)))
					_check(d <= Tuning.anim.walk_settle_distance + 1e-3 and yaw <= Tuning.anim.turn_settle_yaw_deg + 0.1,
						"%s, stopping: foot %d back in the stance (%.3f m, %.1f deg off)" % [what, i, d, yaw])
		_check(g.mode() == WalkGait.Mode.OFF and g.weight == 0.0, "%s: settles and fades out (%.2f s)" % [what, t])
	# A slight turn (under turn_gait_enter) leaves the feet to the pose.
	var g := _new_gait(def)
	for f in 30:
		g.advance(Vector2.ZERO, rate * DT, DT, false, true, Tuning.anim.turn_gait_enter * 0.5,
			_rest(def, 0), _rest(def, 1))
	_check(g.mode() == WalkGait.Mode.OFF, "%s: a slight turn plays no pivot steps" % id)


## The dash (the character's run, GaitStyle.as_dash, at its dash speed,
## one drawn frame per sim tick of Fighter.dash_speed_for): through the
## startup and travel planted feet stay put, the feet step, no foot jumps,
## and no foot gets further than DASH_REACH_LEGS from under its hip; in the
## end lag (SKID) the feet stay on the floor and planted ones slide on with
## Tuning.anim.dash_skid_slide of the body's travel; standing after it, the
## feet settle and the gait fades out.
func _test_dash(id: StringName, def: CharacterDef) -> void:
	var t := def.build_tuning(Tuning.fighter)
	var g := _new_gait(def)
	var walk_style := g.style
	g.style = walk_style.as_dash(Tuning.anim)
	g.walk_speed = t.dash_speed
	var what := "%s dash" % id
	var hip_x := 0.5 * g.style.stance_width * def.body_scale.x
	var order := []
	g.foot_down.connect(func(i: int) -> void: order.append(i))
	var body := Vector3.ZERO
	var prev: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var was_planted: Array[bool] = [true, true]
	var steps: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	var drift := 0.0
	var reach := 0.0
	var run_steps := 0
	var run_dist := 0.0
	var slide_worst := 0.0
	var skid_weight := 1.0
	var total := t.dash_startup_frames + t.dash_frames + t.dash_end_lag_frames
	for f in range(1, total + 1):
		var phase := Fighter.dash_phase_for(t, f)
		var moved := Vector2(0.0, Fighter.dash_speed_for(t, f) * DT)
		g.advance(moved, 0.0, DT, phase < 2, false, 0.0, _rest(def, 0), _rest(def, 1), phase == 2)
		var shift := Vector3(0.0, 0.0, -moved.y)
		body += shift
		for i in 2:
			var w := body + g.ground_spot(i)
			var planted := g.planted(i)
			var step := w.distance_to(prev[i]) if f > 1 else -1.0
			if f > 1 and planted and was_planted[i]:
				if phase < 2:
					drift = maxf(drift, step)
				elif shift.length() > 1e-6:
					# Skidding: the foot slides on with its share of the travel.
					var share := step / shift.length()
					slide_worst = maxf(slide_worst, absf(share - Tuning.anim.dash_skid_slide))
			if phase < 2:
				var p := g.ground_spot(i)
				reach = maxf(reach, Vector2(p.x - hip_x * (-1.0 if i == 0 else 1.0), p.z).length())
			steps[i].append(step)
			prev[i] = w
			was_planted[i] = planted
		if phase < 2:
			run_steps = order.size()
			run_dist = -body.z
		else:
			skid_weight = minf(skid_weight, g.weight)
	_check(drift <= PLANTED_DRIFT, "%s: planted feet stay put running (drift %.5f m/frame)" % [what, drift])
	_check(order.size() >= DASH_MIN_STEPS, "%s: the feet step (%d, %d of them over the %.2f m run, cycle %.2f m)" % [
		what, order.size(), run_steps, run_dist, g.cycle_length()])
	_check(reach <= DASH_REACH_LEGS * g.leg, "%s: no leg flung out (reach %.2f legs)" % [what, reach / g.leg])
	_check(slide_worst <= DASH_SLIDE_TOLERANCE,
		"%s: skidding feet slide with %.2f of the travel (off by %.3f)" % [what, Tuning.anim.dash_skid_slide, slide_worst])
	_check(skid_weight >= 0.99 and g.mode() == WalkGait.Mode.SKID,
		"%s: the skid keeps the feet (weight %.2f, mode %d)" % [what, skid_weight, g.mode()])
	_check_pops(steps, what)
	# Standing after the dash: the walk's style back, the feet settle.
	g.style = walk_style
	g.walk_speed = _walk_speed(def)
	var s := 0.0
	while s < 1.5 and g.mode() != WalkGait.Mode.OFF:
		g.advance(Vector2.ZERO, 0.0, DT, false, true, 0.0, _rest(def, 0), _rest(def, 1))
		s += DT
	_check(g.mode() == WalkGait.Mode.OFF, "%s: stopped, the feet settle and the gait fades (%.2f s)" % [what, s])


## A _turn run's steps: enough of them, the inside foot first (`left`:
## turning left; with `inside_first`), alternating, keeping up.
func _check_turn(run: Dictionary, left: bool, what: String, inside_first := true) -> void:
	var order: Array = run["order"]
	_check(order.size() >= TURN_MIN_STEPS, "%s: the feet step (%d)" % [what, order.size()])
	var inside := WalkGait.LEFT if left else WalkGait.RIGHT
	if inside_first:
		_check(not order.is_empty() and order[0] == inside, "%s: the inside foot steps first (%s)" % [what, order])
	var alt := true
	for k in range(1, order.size()):
		alt = alt and order[k] != order[k - 1]
	_check(alt, "%s: the feet alternate (%s)" % [what, order])
	_check(run["lag"] <= TURN_LAG_MAX, "%s: the feet keep up (lag %.2f of a step)" % [what, run["lag"]])


## Turns `g` for `seconds` at `rate` (rad/s, + = left), creeping forward at
## `fwd` m/s (`walking`), turn amount 1, and checks every frame (world
## space) that planted feet stay put and no foot jumps. Returns "order"
## (the feet in the order they came down: foot_down, footsteps) and "lag" (the most a planted foot
## fell behind, WalkGait.turn_lag, past the first step).
func _turn(def: CharacterDef, g: WalkGait, seconds: float, rate: float, fwd: float, walking: bool,
		what: String) -> Dictionary:
	var yaw := 0.0
	var body := Vector3.ZERO
	var order := []
	g.foot_down.connect(func(i: int) -> void: order.append(i))
	var lag := 0.0
	var drift := 0.0
	var steps: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	var prev: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var was_planted: Array[bool] = [true, true]
	var was_on := false
	for f in roundi(seconds / DT):
		var moved := Vector2(0.0, fwd * DT)
		g.advance(moved, rate * DT, DT, walking, not walking, 1.0, _rest(def, 0), _rest(def, 1))
		# The body moves along its old facing, then turns.
		body += Basis(Vector3.UP, yaw) * Vector3(moved.x, 0.0, -moved.y)
		yaw += rate * DT
		var on := g.mode() == WalkGait.Mode.TURN
		for i in 2:
			var w := body + Basis(Vector3.UP, yaw) * g.ground_spot(i)
			var planted := g.planted(i)
			var step := -1.0
			if on and was_on:
				step = w.distance_to(prev[i])
				if planted and was_planted[i]:
					drift = maxf(drift, step)
				if planted and order.size() >= 1:
					lag = maxf(lag, g.turn_lag(i))
			steps[i].append(step)
			prev[i] = w
			was_planted[i] = planted
		was_on = on
	_check(was_on, "%s: pivot steps (mode %d)" % [what, g.mode()])
	_check(drift <= PLANTED_DRIFT, "%s: planted feet stay put (drift %.5f m/frame)" % [what, drift])
	_check_pops(steps, what)
	return {"order": order, "lag": lag}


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


## The drawn legs keep out of each other's way in every direction, the knees
## point about ahead while the body turns as it walks, and quick taps don't
## leave the body hovering with both feet up.
func _test_legs(id: StringName, def: CharacterDef) -> void:
	var v := _walk_speed(def)
	var vis := FighterVisual.new()
	vis.preview_def = def
	add_child(vis)
	for deg in range(0, 360, 15):
		var dir := Vector2(sin(deg_to_rad(deg)), cos(deg_to_rad(deg)))
		var r := _legs_run(vis, [[WARMUP + 0.6, dir * v, 0.0]], WARMUP)
		_check(r["gap"] >= LEG_GAP, "%s walking %d deg: the legs stay apart (%.3f legs)" % [id, deg, r["gap"]])
	for share: float in [1.0, 0.5]:
		for fwd: float in [1.0, -1.0]:
			var r := _legs_run(vis, [[WARMUP + 1.0, Vector2(0, fwd * v * share), deg_to_rad(LEG_TURN_DEG)]], WARMUP)
			_check(r["knee"] <= KNEE_MAX_DEG, "%s turning while walking (%.1f of its speed): knees ahead (%.0f deg off)" % [
				id, fwd * share, r["knee"]])
	for dir: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var tap := [TAP_ON, dir * v, 0.0]
		var off := [TAP_OFF, Vector2.ZERO, 0.0]
		var r := _legs_run(vis, [tap, off, tap, off, tap, [0.5, Vector2.ZERO, 0.0]], 0.0)
		_check(r["air"] <= TAP_AIR_MAX, "%s tapping %s: no hovering (both feet up %.2f s)" % [id, dir, r["air"]])
	vis.queue_free()


## Drives `vis` through `plan` ([seconds, velocity, yaw rate (rad/s)] legs)
## from standing; from `since` (s) on, "gap": least distance between the
## legs' bones (leg lengths), "knee": furthest a knee points off the facing
## (deg), "air": longest with both feet up (s).
func _legs_run(vis: FighterVisual, plan: Array, since: float) -> Dictionary:
	var out := {"gap": INF, "knee": 0.0, "air": 0.0}
	var g := vis.gait()
	g.reset()
	var leg := g.leg
	var t := 0.0
	var air := 0.0
	for part: Array in plan:
		for f in roundi(float(part[0]) / DT):
			vis.drive_walk(part[1], DT, part[2])
			t += DT
			air = air + DT if not g.planted(0) and not g.planted(1) else 0.0
			if t <= since:
				continue
			out["air"] = maxf(out["air"], air)
			var facing := vis.global_transform.basis.orthonormalized()
			var at: Array = []
			for i in 2:
				var pts: Array[Vector3] = []
				for j: StringName in FighterVisual.LEG_JOINTS[i]:
					pts.append(facing.inverse() * (vis._joints[j] as Node3D).global_position)
				at.append(pts)
				var line := (pts[2] - pts[0]).normalized()
				var knee := pts[1] - pts[0]
				knee -= line * knee.dot(line)
				if knee.length() > KNEE_BENT * leg:
					out["knee"] = maxf(out["knee"], absf(rad_to_deg(atan2(knee.x, -knee.z))))
			for a in 2:
				for b in 2:
					var c := Geometry3D.get_closest_points_between_segments(at[0][a], at[0][a + 1], at[1][b], at[1][b + 1])
					out["gap"] = minf(out["gap"], c[0].distance_to(c[1]) / leg)
	return out


## Lowest world y of each boot (left, right).
func _feet(v: FighterVisual) -> Array[float]:
	var out: Array[float] = []
	for sfx in ["_l", "_r"]:
		var low := INF
		for p in FighterModel.posed_points(v._skeleton, PackedInt32Array([v._skeleton.find_bone("an" + sfx)])):
			low = minf(low, p.y)
		out.append(low)
	return out
