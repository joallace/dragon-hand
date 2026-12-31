extends Node
## Headless: how natural the drawn legs stay (FighterVisual.drive_walk, the
## real leg IK) over steady walks in every direction, every swap between two
## directions at several moments of the step, taps, stops and walks while
## turning. Prints the worst of each measure per scenario group, with the case
## it happened in. Per frame, on the joints as drawn:
##   gap    least distance between the two legs' bones, cm (legs passing
##          through each other when small)
##   knee   furthest a knee points off the body's facing, deg (+ = outward)
##   knee_in  the same inward (knock-kneed)
##   thigh  fastest thigh swing, deg per frame
##   reach  furthest an ankle is from under its hip, leg lengths
##   cross  furthest the feet are crossed, leg lengths
##   off    furthest the feet's midpoint is from under the hips, leg lengths
##   air    longest time with both feet off the floor, ms
##   flick  shortest swing, ms (lift-off to landing)
##   miss   furthest the IK leaves an ankle from its footfall, cm
## and "bad": the share of frames (%) past BAD's limits (how often it looks
## wrong, where the worst only says how much).
##   godot --headless res://tools/gait_probe.tscn -- [char=brawler] [only=steady]
##       [by=case] (each case's measures, not each group's worst)
##       [anim.<AnimTuning prop>=<n>] (try a tuning value)
##       [rate=720] (the turning walks at that many deg/s)
##       [trace="steady d=45 s=1.00"] (that case frame by frame)

const DT := 1.0 / 60.0
const WARMUP := 1.0
## Swaps start at this many moments spread over one cycle.
const PHASES := 6
const SETTLED := 0.9
const LEGS := [[&"hip_l", &"kn_l", &"an_l"], [&"hip_r", &"kn_r", &"an_r"]]
const LEAST := [&"gap", &"flick"]
const MEASURES := [&"gap", &"knee", &"knee_in", &"thigh", &"reach", &"cross", &"off", &"air", &"flick", &"miss"]

## Past these a frame counts as bad: the legs' bones closer than a leg is
## thick (cm), a knee or thigh wrung sideways (deg), feet both off to one side
## (leg lengths), a leg too short for its footfall (cm).
const BAD := {&"gap": 5.0, &"knee": 30.0, &"knee_in": 20.0, &"off": 0.3, &"miss": 6.0}

var _v: FighterVisual
## Group -> measure -> [bad frames, frames].
var _bad := {}
var _speed := 6.0
var _leg := 0.95
var _worst := {}
var _group := ""
var _trace := ""
var _by_case := false
## Yaw rates (deg/s) of the turning walks.
var _turn_rates: Array[int] = [-240, -90, 90, 240]


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	for key: String in args:
		if key.begins_with("anim."):
			Tuning.anim.set(key.trim_prefix("anim."), float(args[key]))
	if args.has("rate"):
		_turn_rates = [-int(args["rate"]), int(args["rate"])]
	_trace = args.get("trace", "")
	_by_case = args.get("by", "") == "case"
	var only: String = args.get("only", "")
	for id in CharacterRegistry.all_ids():
		if args.has("char") and StringName(args["char"]) != id:
			continue
		var def := CharacterRegistry.load_def(id)
		_v = FighterVisual.new()
		_v.preview_def = def
		add_child(_v)
		_speed = def.build_tuning(Tuning.fighter).walk_speed
		_leg = FighterVisual.HIP_HEIGHT * def.body_scale.y
		_worst = {}
		_bad = {}
		if only in ["", "steady"]:
			_steady()
		if only in ["", "swap"]:
			_swaps()
		if only in ["", "tap"]:
			_taps()
		if only in ["", "turn"]:
			_turning()
		for g: String in _worst:
			if _by_case:
				print("%-32s %s" % [g, " ".join(MEASURES.filter(func(m: StringName) -> bool: return _worst[g].has(m))
					.map(func(m: StringName) -> String: return "%s=%.2f" % [m, _worst[g][m][0]]))])
				continue
			print("== %s %s" % [id, g])
			print("   bad%%  %s" % "  ".join(BAD.keys().map(func(m: StringName) -> String:
				var n: Array = _bad[g].get(m, [0, 1])
				return "%s=%.1f" % [m, 100.0 * n[0] / n[1]])))
			for m: StringName in MEASURES:
				if (_worst[g] as Dictionary).has(m):
					var w: Array = _worst[g][m]
					print("   %-8s %8.2f   %s" % [m, w[0], w[1]])
		_v.free()
	get_tree().quit()


static func _dir(deg: float) -> Vector2:
	return Vector2(sin(deg_to_rad(deg)), cos(deg_to_rad(deg)))


func _steady() -> void:
	for s: float in [1.0, 0.6, 0.3]:
		_group = "steady %.1f" % s
		for d in range(0, 360, 15):
			_run_case("steady d=%d s=%.2f" % [d, s], [[WARMUP + 1.0, _dir(d) * _speed * s, 0.0]], WARMUP)


func _swaps() -> void:
	var cycle := 2.0 * _leg / _speed
	for from in range(0, 360, 45):
		for to in range(0, 360, 45):
			if from == to:
				continue
			var turn := absi(posmod(to - from + 180, 360) - 180)
			_group = "swap %d" % turn
			for p in PHASES:
				var t := WARMUP + cycle * p / PHASES
				_run_case("swap %d>%d p=%d" % [from, to, p],
					[[t, _dir(from) * _speed, 0.0], [SETTLED, _dir(to) * _speed, 0.0]], t)


## Short presses from standing, then letting go, and tapped again.
func _taps() -> void:
	for d in range(0, 360, 45):
		for n in [3, 6, 10, 16, 24]:
			_group = "tap"
			_run_case("tap d=%d n=%d" % [d, n], [[n * DT, _dir(d) * _speed, 0.0], [0.6, Vector2.ZERO, 0.0]], 0.0)
			_group = "double tap"
			for d2 in [d, d + 90, d + 180]:
				_run_case("double tap d=%d>%d n=%d" % [d, d2 % 360, n], [[n * DT, _dir(d) * _speed, 0.0],
					[4 * DT, Vector2.ZERO, 0.0], [n * DT, _dir(d2) * _speed, 0.0], [0.6, Vector2.ZERO, 0.0]], 0.0)


## Walking while the body turns: free roam's stick turn, and circling a
## target (the strafe's own yaw).
func _turning() -> void:
	for d in range(0, 360, 45):
		for r: int in _turn_rates:
			for s: float in [1.0, 0.5, 0.2]:
				_group = "turn %d s=%.1f" % [absi(r), s]
				_run_case("turn d=%d r=%d s=%.1f" % [d, r, s],
					[[WARMUP + 1.0, _dir(d) * _speed * s, deg_to_rad(r)]], WARMUP)


func _note(m: StringName, value: float, what: String) -> void:
	var g: Dictionary = _worst.get_or_add(_group, {})
	if not g.has(m) or (value < g[m][0] if m in LEAST else value > g[m][0]):
		g[m] = [value, what]


## Plays `plan` ([seconds, velocity, yaw rate (rad/s)] legs) from standing and
## notes the measures from `since` (s) on.
func _run_case(what: String, plan: Array, since: float) -> void:
	if _trace != "" and what != _trace:
		return
	if _by_case:
		_group = what
	var g := _v.gait()
	g.reset()
	for i in 30:
		_v.drive_walk(Vector2.ZERO, DT)
	g.reset()
	var t := 0.0
	var air := 0.0
	var up: Array[float] = [-1.0, -1.0]
	var was_thigh: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var body: Node3D = _v._body
	for leg: Array in plan:
		for f in roundi(float(leg[0]) / DT):
			_v.drive_walk(leg[1], DT, leg[2])
			t += DT
			var inv := body.global_transform.affine_inverse()
			var s := body.global_transform.basis.get_scale()
			var at := []
			var row := {}
			for i in 2:
				var pts: Array[Vector3] = []
				for j: StringName in LEGS[i]:
					pts.append(((inv * (_v._joints[j] as Node3D).global_position) * s))
				at.append(pts)
				var th := (pts[1] - pts[0]).normalized()
				if was_thigh[i] != Vector3.ZERO:
					row[&"thigh"] = maxf(row.get(&"thigh", 0.0), rad_to_deg(th.angle_to(was_thigh[i])))
				was_thigh[i] = th
				# The way the shin folds: square to the hip-ankle line.
				var line := (pts[2] - pts[0]).normalized()
				var k := pts[1] - pts[0]
				k -= line * k.dot(line)
				if k.length() > 0.03 * _leg:
					var out := rad_to_deg(atan2(k.x, -k.z)) * (-1.0 if i == 0 else 1.0)
					row[&"knee"] = maxf(row.get(&"knee", -180.0), out)
					row[&"knee_in"] = maxf(row.get(&"knee_in", -180.0), -out)
				var off := Vector2(pts[2].x - pts[0].x, pts[2].z - pts[0].z).length() / _leg
				row[&"reach"] = maxf(row.get(&"reach", 0.0), off)
				if g.mode() != WalkGait.Mode.OFF:
					var want := g.foot(i, inv * _v._ground_frame()).origin * s
					if g.weight > 0.99:
						row[&"miss"] = maxf(row.get(&"miss", 0.0), 100.0 * want.distance_to(pts[2]))
				if g.planted(i):
					if up[i] > 0.0 and t >= since:
						_note(&"flick", 1000.0 * up[i], what)
					up[i] = 0.0
				elif up[i] >= 0.0:
					up[i] += DT
			var l: Array[Vector3] = at[0]
			var r: Array[Vector3] = at[1]
			var gap := INF
			for a in 2:
				for b in 2:
					var c := Geometry3D.get_closest_points_between_segments(l[a], l[a + 1], r[b], r[b + 1])
					gap = minf(gap, c[0].distance_to(c[1]))
			row[&"gap"] = 100.0 * gap
			row[&"cross"] = (l[2].x - r[2].x) / _leg
			var mid := (l[2] + r[2] - l[0] - r[0]) * 0.5
			row[&"off"] = Vector2(mid.x, mid.z).length() / _leg
			air = air + DT if not g.planted(0) and not g.planted(1) else 0.0
			row[&"air"] = 1000.0 * air
			if t >= since:
				for m: StringName in row:
					_note(m, row[m], what)
				var bad: Dictionary = _bad.get_or_add(_group, {})
				for m: StringName in BAD:
					var n: Array = bad.get_or_add(m, [0, 0])
					n[1] += 1
					if row.has(m) and (row[m] < BAD[m] if m in LEAST else row[m] > BAD[m]):
						n[0] += 1
			if _trace != "":
				print("%.3f ph=%.2f/%.2f %s%s L(%.2f %.2f %.2f) R(%.2f %.2f %.2f) w=%.2f ax=(%.2f %.2f)" % [t, g.local_phase(0),
					g.local_phase(1), "_" if g.planted(0) else "^", "_" if g.planted(1) else "^",
					l[2].x, l[2].y, l[2].z, r[2].x, r[2].y, r[2].z, g.weight, g.axis.x, g.axis.y],
					" ", MEASURES.map(func(m: StringName) -> String: return "%s=%.0f" % [m, row[m] * (100.0 if m in [&"reach", &"cross", &"off"] else 1.0)] if row.has(m) else ""))
