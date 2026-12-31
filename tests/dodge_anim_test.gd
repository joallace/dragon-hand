extends Node
## Dodge animation (presentation/fighter/DodgeFlight, the StateTracks
## backflip and sway tracks, the duck's drop springs):
## - the backflip's curves: no turn, lift or travel through the crouch; the
##   turn eased (slow off the floor, fastest in the air, a stop at
##   touchdown); a gravity arc; the whole travel at the end; neither dodge
##   draws the body ahead of the sim;
## - the backflip track's keys sit on the flight's beats (launch at
##   takeoff, opening out at touchdown);
## - a real fighter's backflip on every body: holds its ground through the
##   crouch, goes upside down high off the floor and never through it,
##   the drawn body ends on the sim's, the turn ends at 0 (the foot IK runs
##   again), the landing dips on dodge_land;
## - a dodge from lying after a fall plays the same tracks, on every body;
## - an air tech, from any height, flips on from the falling pose without a
##   snap, one turn over the whole fall, landing upright on its feet;
## - a backflip or sway stopped at the ring's edge is never drawn past it;
## - a sway rides low and meets the sim; the duck drops in about 2 frames
##   and rises slower;
## - a preview (anim_viewer, pose_sheet) plays the backflip's flight.
##   godot --headless res://tests/dodge_anim_test.tscn

const D := InputFrame.Dodge
const DT := 1.0 / 60.0
## Idle ticks before the flick (the springs settle into the stance).
const WARMUP_TICKS := 40
## The opponent, straight ahead of a dodger at the origin.
const OPPONENT_AT := Vector3(0, 0, -6)
## The opponent off the world's axes (a dodger facing it is turned).
const YAWED_AT := Vector3(3.5, 0, -4.8)
## The backflip ended early at this state frame (still crouched, the sim
## already some way back).
const CUT_AT := 8
## Frames after it to ease onto the sim, and the most the drawn body may
## close on the sim's in one of them (m, the sim's own motion aside;
## flying, the drawn body moves about 0.13 a frame).
const CUT_SETTLE_FRAMES := 30
const CUT_MAX_STEP := 0.15
## Below the floor allowed (m; the posed model's lowest point).
const FLOOR_TOLERANCE := 0.02
## Drawn vs sim position allowed once the travel is over (m).
const MEET_TOLERANCE := 0.005
## Drawn travel allowed while the backflip crouches (m).
const CROUCH_DRIFT := 0.03
## Past the ring's edge allowed (m).
const EDGE_TOLERANCE := 0.01
## Heights an air tech starts from (m: just off the floor .. a high juggle).
const AIR_TECH_HEIGHTS: Array[float] = [0.1, 1.0, 3.0]
## Most the body may turn in one frame of an air tech (deg).
const AIR_TECH_MAX_TURN := 40.0
## Most the body may turn (deg) and the hips move up or down (m, before the
## body's scale; the backflip's own drop is about 0.19) in one frame of a
## get-up dodge.
const GET_UP_MAX_TURN := 50.0
const GET_UP_MAX_HIP_STEP := 0.25
## A get-up dodge's first frames, all rising, and the most the hips may sink
## in one of them (m).
const RISING_FRAMES := 4
const MAX_RISE_DIP := 0.03
## State frame a get-up sway is at when a rollback rewinds it.
const REWIND_AT := 3
## Below the floor allowed as it gets up (m; the Bulwark's tail tip dips 3 cm
## for a frame). Its first frame still lies there: no deeper than it lay (the
## generals' heads and chests lie in the floor).
const GET_UP_FLOOR_TOLERANCE := 0.04
## Curve sampling step (frames).
const STEP := 0.25

var _ok := true


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_ok = false


func _ready() -> void:
	SmoothedVisual.enabled = false  # the drawn body is the newest tick's
	_test_curves()
	_test_track_beats()
	for id in CharacterRegistry.ids():
		_test_backflip(id)
	_test_backflip(&"brawler", true)
	for id in CharacterRegistry.all_ids():
		_test_get_up(id, D.BACK)
		_test_get_up(id, D.LEFT)
		_test_get_up(id, D.RIGHT)
		for height: float in AIR_TECH_HEIGHTS:
			_test_air_tech(id, height)
	_test_air_tech(&"brawler", 1.0, true)
	_test_roll_rewound()
	_test_roll_from_standing()
	_test_cut_short()
	_test_edge(D.BACK)
	_test_edge(D.RIGHT)
	_test_sway()
	_test_duck()
	_test_preview()
	print("DODGE ANIM TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _test_curves() -> void:
	var t := Tuning.fighter
	var a := Tuning.anim
	var land := float(t.backflip_move_frames)
	var t0 := a.backflip_takeoff_frame
	var push := a.backflip_push_frames
	var prev := Vector3.ZERO
	var steps: Array[float] = []  # turn per STEP in the air
	var monotonic := true
	var max_jump := 0.0
	var ahead := 0.0
	var f := 0.0
	while f <= land + a.backflip_skid_frames + 1.0:
		var s := DodgeFlight.sample(DodgeFlight.BACKFLIP, f, t)
		if s.x < prev.x - 1e-4 or s.z < prev.z - 1e-6:
			monotonic = false
		max_jump = maxf(max_jump, s.z - prev.z)
		if f > t0 and f <= land:
			steps.append(s.x - prev.x)
		ahead = maxf(ahead, s.z - DodgeFlight.sim_share(DodgeFlight.BACKFLIP, f, t))
		prev = s
		f += STEP
	var crouch := DodgeFlight.sample(DodgeFlight.BACKFLIP, t0, t)
	_check(crouch.x == 0.0 and crouch.y == 0.0,
			"backflip: no turn or lift through the crouch (at takeoff: %.1f deg, %.3f m)" % [crouch.x, crouch.y])
	_check(DodgeFlight.sample(DodgeFlight.BACKFLIP, t0 - push, t).z == 0.0,
			"backflip: no travel before the push")
	var down := DodgeFlight.sample(DodgeFlight.BACKFLIP, land, t)
	_check(is_equal_approx(down.x, 360.0) and down.y == 0.0,
			"backflip: whole turn, back on the floor at touchdown (%.1f deg, %.3f m)" % [down.x, down.y])
	_check(DodgeFlight.sample(DodgeFlight.BACKFLIP, land + a.backflip_skid_frames, t).z == 1.0,
			"backflip: the whole distance after the skid")
	_check(monotonic, "backflip: turn and travel never go back")
	_check(max_jump < 0.02, "backflip: no jump in the travel (biggest %.3f of it per %.2f frame)" % [max_jump, STEP])
	var peak := 0.0
	var peak_at := 0
	for i in steps.size():
		if steps[i] > peak:
			peak = steps[i]
			peak_at = i
	var share := float(peak_at) / float(maxi(steps.size() - 1, 1))
	_check(share > 0.25 and share < 0.75, "backflip: turns fastest mid-air (%.2f of the way)" % share)
	_check(steps[0] < 0.5 * peak and steps[-1] < 0.5 * peak,
			"backflip: slow off the floor and into touchdown (%.2f / %.2f vs %.2f deg per step)" % [steps[0], steps[-1], peak])
	var apex := t0 + a.backflip_apex_share * (land - t0)
	var top := DodgeFlight.sample(DodgeFlight.BACKFLIP, apex, t)
	_check(is_equal_approx(top.y, a.backflip_height), "backflip: lift peaks at the apex (%.3f m)" % top.y)
	var rise := DodgeFlight.sample(DodgeFlight.BACKFLIP, t0 + 0.25 * (apex - t0), t).y
	_check(rise > 0.25 * a.backflip_height,
			"backflip: up fast, a gravity arc (%.3f m a quarter way up)" % rise)
	_check(ahead <= 1e-6, "backflip: never drawn ahead of the sim (by %.4f)" % ahead)
	ahead = 0.0
	var m := float(t.sway_move_frames)
	f = 0.0
	while f <= m + a.sway_skid_frames + 1.0:
		ahead = maxf(ahead, DodgeFlight.sway_travel(f, t) - DodgeFlight.sim_share(DodgeFlight.SWAY_R, f, t))
		f += STEP
	_check(ahead <= 1e-6, "sway: never drawn ahead of the sim (by %.4f)" % ahead)
	_check(DodgeFlight.sway_travel(m + a.sway_skid_frames, t) == 1.0
			and DodgeFlight.sway_travel(m, t) < 1.0, "sway: eases into the stop after the sim's")
	_check(DodgeFlight.drawn_scale(1.0, 0.5) == 1.0, "a drawn share past the sim's draws the sim's")


## The launch key on takeoff, the opening-out key on touchdown (to a frame).
func _test_track_beats() -> void:
	var t := Tuning.fighter
	var n := float(StateTracks.frames_of(&"backflip", t))
	var at := {}
	for k: Array in StateTracks.TRACKS[&"backflip"]["keys"]:
		if not at.has(k[1]):
			at[k[1]] = float(k[0]) * n
	_check(absf(at[&"backflip_launch"] - Tuning.anim.backflip_takeoff_frame) <= 1.0,
			"backflip track: launch key on takeoff (frame %.1f vs %.1f)" % [at[&"backflip_launch"], Tuning.anim.backflip_takeoff_frame])
	_check(absf(at[&"backflip_open"] - t.backflip_move_frames) <= 1.0,
			"backflip track: opening out on touchdown (frame %.1f vs %d)" % [at[&"backflip_open"], t.backflip_move_frames])
	_check(StateTracks.flight_of(&"backflip") == DodgeFlight.BACKFLIP
			and StateTracks.flight_of(&"sway_l") == DodgeFlight.SWAY_L
			and StateTracks.flight_of(&"sway_r") == DodgeFlight.SWAY_R
			and StateTracks.flight_of(&"idle") == &"", "tracks name their flights")


## Facing the opponent off the world's axes (the flight turned into the
## fighter's space and back); `smoothed`: drawn between ticks as in a match.
func _test_backflip(id: StringName, smoothed := false) -> void:
	SmoothedVisual.enabled = smoothed
	var d := _new_match(id, Vector3.ZERO, YAWED_AT)
	var f := d.fighters[0]
	var v := _visual(f)
	var t := f.tuning
	var a := Tuning.anim
	var name := "%s%s" % [id, " (smoothed)" if smoothed else ""]
	_tick(d, WARMUP_TICKS)
	var start := _drawn(v)
	var stand := _hips(v).y
	var land := t.backflip_move_frames
	_flick(d, D.BACK)
	var drift := 0.0
	var peak := 0.0
	var lowest := INF
	var upside_down := false
	var kicked_at := -1
	var met := -1.0  # not measured yet
	var turned := 0.0
	for i in t.backflip_total_frames + 2:
		_tick(d, 1)
		var sf := f.state_frame()
		var dodging := f.current_state_name() == &"dodge"
		var drawn := _drawn(v)
		if dodging and sf <= a.backflip_takeoff_frame - a.backflip_push_frames:
			drift = maxf(drift, drawn.distance_to(start))
		peak = maxf(peak, _hips(v).y)
		lowest = minf(lowest, _lowest(v))
		var spin := absf((v._joints[&"spin"] as Node3D).rotation_degrees.x)
		upside_down = upside_down or spin > 150.0
		if dodging and sf >= land + 2:
			turned = maxf(turned, spin)
		if kicked_at < 0 and v.last_land_scale() > 0.0:
			kicked_at = sf if dodging else -2
		if dodging and sf >= land + ceili(a.backflip_skid_frames) + 1:
			met = maxf(met, drawn.distance_to(_flat(v.global_position)))
	var sim := f.global_position - _flat(start)
	_check(Vector2(sim.x, sim.z).length() > t.backflip_distance * 0.95,
			"%s backflip: the sim went the distance (%.2f m)" % [name, sim.length()])
	_check(drift <= CROUCH_DRIFT, "%s backflip: holds its ground through the crouch (%.3f m)" % [name, drift])
	_check(peak > stand + 0.6 * a.backflip_height * v._body.scale.y,
			"%s backflip: high off the floor (hips %.2f, standing %.2f)" % [name, peak, stand])
	_check(upside_down, "%s backflip: turns upside down" % name)
	_check(lowest >= -FLOOR_TOLERANCE, "%s backflip: never through the floor (lowest %.3f)" % [name, lowest])
	_check(turned < 0.01, "%s backflip: the turn ends at 0 (%.3f deg after touchdown)" % [name, turned])
	_check(absf(kicked_at - (land + 1)) <= 1, "%s backflip: lands with a dip on dodge_land (state frame %d)" % [name, kicked_at])
	_check(met >= 0.0 and met <= MEET_TOLERANCE,
			"%s backflip: the drawn body is on the sim's once the skid ends (%.4f m off at most)" % [name, met])
	d.queue_free()
	SmoothedVisual.enabled = false


## A dodge flicked while lying after a fall (DodgeKind.ROLL) plays the same
## track and flight as one from standing, on every body, the generals'
## too: gets off its back into the crouch before the flip leaves the floor,
## its feet not through it, and ends upright on the sim's position.
func _test_get_up(id: StringName, dir: InputFrame.Dodge) -> void:
	var d := _new_match(id, Vector3.ZERO, YAWED_AT)
	var f := d.fighters[0]
	var v := _visual(f)
	var t := f.tuning
	var a := Tuning.anim
	var back := dir == D.BACK
	var key: StringName = &"backflip" if back else (&"sway_l" if dir == D.LEFT else &"sway_r")
	var name := "%s get-up %s" % [id, key]
	f._enter(Fighter.State.KNOCKDOWN)
	_tick(d, t.knockdown_min_frames + 4)
	var start := _drawn(v)
	var spin := v._joints[&"spin"] as Node3D
	var spin_was := spin.rotation_degrees.x
	var hips_was := _hips(v).y
	var lay := _lowest(v)
	var first_low := INF
	var turn := 0.0
	var hop := 0.0
	var sank := 0.0
	_flick(d, dir)
	var total := t.backflip_total_frames if back else t.sway_total_frames
	var rolled := false
	var track := &""
	var drift := 0.0
	var takeoff_spin := INF
	var lowest := INF
	for i in total:
		_tick(d, 1)
		if f.current_state_name() != &"dodge":
			continue
		var sf := f.state_frame()
		rolled = rolled or f.dodge_kind() == Fighter.DodgeKind.ROLL
		track = v._state_key
		turn = maxf(turn, absf(wrapf(spin.rotation_degrees.x - spin_was, -180.0, 180.0)))
		spin_was = spin.rotation_degrees.x
		hop = maxf(hop, absf(_hips(v).y - hips_was))
		if sf <= RISING_FRAMES:
			sank = maxf(sank, hips_was - _hips(v).y)
		hips_was = _hips(v).y
		if sf == 0:
			first_low = _lowest(v)
		elif sf <= t.backflip_move_frames:  # the landing is the standing flip's
			lowest = minf(lowest, _lowest(v))
		if sf <= a.backflip_takeoff_frame - a.backflip_push_frames:
			drift = maxf(drift, _drawn(v).distance_to(start))
		if sf == int(a.backflip_takeoff_frame):
			takeoff_spin = absf((v._joints[&"spin"] as Node3D).rotation_degrees.x)
	_check(rolled, "%s: rolls out of the knockdown" % name)
	_check(track == key, "%s: plays the dodge's track (%s)" % [name, track])
	_check(turn <= GET_UP_MAX_TURN, "%s: no jump in the turn (%.1f deg in a frame)" % [name, turn])
	_check(hop <= GET_UP_MAX_HIP_STEP * v._body.scale.y, "%s: the hips don't jump (%.2f m in a frame)" % [name, hop])
	_check(sank <= MAX_RISE_DIP, "%s: rises without bobbing (%.3f m)" % [name, sank])
	if back:
		_check(drift <= CROUCH_DRIFT, "%s: holds its ground through the crouch (%.3f m)" % [name, drift])
	_check(takeoff_spin < 15.0, "%s: off its back by takeoff (%.1f deg)" % [name, takeoff_spin])
	_check(first_low >= minf(lay, -FLOOR_TOLERANCE), "%s: starts no deeper than it lay (%.3f, lay %.3f)" % [name, first_low, lay])
	_check(lowest >= -GET_UP_FLOOR_TOLERANCE, "%s: not through the floor getting up (lowest %.3f)" % [name, lowest])
	_check(absf((v._joints[&"spin"] as Node3D).rotation_degrees.x) < 1.0, "%s: ends upright" % name)
	_check(_drawn(v).distance_to(_flat(v.global_position)) <= MEET_TOLERANCE, "%s: ends on the sim's position" % name)
	d.queue_free()


## A rollback puts a get-up roll back to its first frame while the body is
## still rising: it rises on from there, no snap upright.
func _test_roll_rewound() -> void:
	var d := _new_match(&"brawler", Vector3.ZERO, YAWED_AT)
	var f := d.fighters[0]
	var v := _visual(f)
	var spin := v._joints[&"spin"] as Node3D
	f._enter(Fighter.State.KNOCKDOWN)
	_tick(d, f.tuning.knockdown_min_frames + 4)
	_flick(d, D.RIGHT)
	while f.current_state_name() != &"dodge" or f.state_frame() < REWIND_AT:
		_tick(d, 1)
	var was := spin.rotation_degrees.x
	var hips := _hips(v).y
	f._state_frame = 0
	v._process(DT)
	var turn := absf(spin.rotation_degrees.x - was)
	var hop := absf(_hips(v).y - hips)
	_check(was > 20.0, "roll rewound: it was still rising (%.0f deg)" % was)
	_check(turn <= 10.0, "roll rewound: no snap in the turn (%.1f deg)" % turn)
	# (The legs go back to the first frame's, the boots staying on the floor.)
	_check(hop <= 0.15, "roll rewound: the hips stay (%.2f m)" % hop)
	d.queue_free()


## A get-up roll played by a body that stands (a Phantom's illusion, which
## doesn't lie down with it) starts from its stance, not with its arms thrown
## back as if lying.
func _test_roll_from_standing() -> void:
	for dir: InputFrame.Dodge in [D.BACK, D.RIGHT]:
		var most: Array[float] = []
		for kind: Fighter.DodgeKind in [Fighter.DodgeKind.DODGE, Fighter.DodgeKind.ROLL]:
			var d := _new_match(&"dragon_phantom", Vector3.ZERO, YAWED_AT)
			var f := d.fighters[0]
			var v := _visual(f)
			_tick(d, WARMUP_TICKS)
			f._dodge_buf_dir = dir
			f._dodge_buf_frames = 5
			f._try_dodge(kind)
			var arm := 0.0
			for i in RISING_FRAMES:
				_tick(d, 1)
				arm = maxf(arm, absf((v._joints[&"sh_l"] as Node3D).rotation_degrees.x))
			most.append(arm)
			d.queue_free()
		_check(absf(most[1] - most[0]) <= 5.0,"roll from standing: arms as in a plain dodge (%.0f vs %.0f deg)" % [most[1], most[0]])


## A dodge flicked in the air after a knockdown (DodgeKind.AIR_TECH).
func _test_air_tech(id: StringName, height: float, smoothed := false) -> void:
	SmoothedVisual.enabled = smoothed
	var d := _new_match(id, Vector3.ZERO, YAWED_AT)
	var f := d.fighters[0]
	var v := _visual(f)
	var spin := v._joints[&"spin"] as Node3D
	var name := "%s air tech from %.1f m%s" % [id, height, " (smoothed)" if smoothed else ""]
	f._enter(Fighter.State.KNOCKDOWN)
	f._land_frame = -1
	while f.state_frame() < f.tuning.air_tech_min_frames:
		f.global_position.y = height  # held up until the window opens
		f._vel = Vector3.ZERO
		_tick(d, 1)
	f.global_position.y = height
	_flick(d, D.BACK)
	var prev := spin.rotation_degrees.x
	var turn := 0.0
	var max_turn := 0.0
	var backward := 0.0
	var lowest := INF
	var teched := false
	var fall := -1
	var fall_moved := 0
	var last := 0.0
	for i in 120:
		_tick(d, 1)
		if f.current_state_name() != &"dodge":
			break
		teched = f.dodge_kind() == Fighter.DodgeKind.AIR_TECH and v._state_key == StateTracks.AIR_FLIP
		var total := f.state_frame() + f.frames_to_land()
		if fall >= 0:
			fall_moved = maxi(fall_moved, absi(total - fall))
		fall = total
		last = f.state_frame()
		var step := wrapf(spin.rotation_degrees.x - prev, -180.0, 180.0)
		prev = spin.rotation_degrees.x
		turn += step
		max_turn = maxf(max_turn, absf(step))
		backward = minf(backward, step)
		lowest = minf(lowest, _lowest(v))
	_check(teched, "%s: plays the air flip" % name)
	_check(fall_moved == 0 and int(last) == fall - 1,
			"%s: the fall's length is known from the start (%d frames, last seen %d)" % [name, fall, int(last)])
	_check(max_turn <= AIR_TECH_MAX_TURN and backward > -5.0,
			"%s: turns on from the fall, no snap (%.1f deg a frame at most, %.1f back)" % [name, max_turn, backward])
	_check(absf(turn - 320.0) < 15.0, "%s: from the fall's lean round to upright (%.0f deg)" % [name, turn])
	_check(lowest >= -FLOOR_TOLERANCE, "%s: never through the floor (lowest %.3f)" % [name, lowest])
	_check(f.current_state_name() == &"idle" and absf(spin.rotation_degrees.x) < 1.0 and v.last_land_scale() > 0.0,
			"%s: lands upright with a dip (%.1f deg)" % [name, spin.rotation_degrees.x])
	d.queue_free()
	SmoothedVisual.enabled = false


## A backflip ended early (as a counter off a perfect dodge does, or a hit):
## the drawn body, still near where it began, doesn't jump onto the sim's
## but slides onto it within a moment.
func _test_cut_short() -> void:
	# (The idle's rock between the feet moves the hips too: held still here,
	# this is about the dodge's travel.)
	var rock := Tuning.anim.stance_rock
	Tuning.anim.stance_rock = 0.0
	var d := _new_match(&"brawler", Vector3.ZERO, YAWED_AT)
	var f := d.fighters[0]
	var v := _visual(f)
	_tick(d, WARMUP_TICKS)
	_flick(d, D.BACK)
	while f.state_frame() < CUT_AT or f.current_state_name() != &"dodge":
		_tick(d, 1)
	var gap := _drawn(v).distance_to(_flat(v.global_position))
	f._enter(Fighter.State.IDLE)
	var was := _drawn(v) - _flat(v.global_position)
	var jump := 0.0
	for i in CUT_SETTLE_FRAMES:
		_tick(d, 1)
		var off := _drawn(v) - _flat(v.global_position)
		jump = maxf(jump, off.distance_to(was))
		was = off
	var off := _drawn(v).distance_to(_flat(v.global_position))
	_check(gap > 0.3, "cut short: the drawn body was well off the sim's (%.2f m)" % gap)
	_check(jump <= CUT_MAX_STEP, "cut short: no jump onto the sim's (%.3f m in a frame at most)" % jump)
	Tuning.anim.stance_rock = rock
	_check(off <= MEET_TOLERANCE, "cut short: on the sim's %d frames later (%.4f m off)" % [CUT_SETTLE_FRAMES, off])
	d.queue_free()


## A dodge toward the ring's edge from just inside it: the sim stops at the
## edge; the drawn body never passes it and ends on the sim's.
func _test_edge(dir: InputFrame.Dodge) -> void:
	var probe := _new_match(&"brawler", Vector3.ZERO, OPPONENT_AT)
	var limit := probe.arena_radius - probe.fighters[0].tuning.body_radius
	probe.queue_free()
	var at := Vector3(0, 0, limit - 0.6) if dir == D.BACK else Vector3(limit - 0.5, 0, 0)
	var d := _new_match(&"brawler", at, at + Vector3(0, 0, -4))
	var f := d.fighters[0]
	var v := _visual(f)
	_tick(d, WARMUP_TICKS)
	var start := f.global_position
	_flick(d, dir)
	var past := -INF
	var frames := f.tuning.backflip_total_frames if dir == D.BACK else f.tuning.sway_total_frames
	for i in frames:
		_tick(d, 1)
		past = maxf(past, Vector2(_drawn(v).x, _drawn(v).z).length() - limit)
	var name := "backflip" if dir == D.BACK else "sway"
	var full := f.tuning.backflip_distance if dir == D.BACK else f.tuning.sway_distance
	var went := (f.global_position - start).length()
	_check(went < full - 0.5, "%s at the edge: the sim is stopped short (%.2f of %.2f m)" % [name, went, full])
	_check(past <= EDGE_TOLERANCE, "%s at the edge: never drawn past it (%.3f m)" % [name, past])
	var off := _drawn(v) - f.global_position
	_check(Vector2(off.x, off.z).length() <= MEET_TOLERANCE, "%s at the edge: ends on the sim's position" % name)
	d.queue_free()


func _test_sway() -> void:
	var d := _new_match(&"brawler", Vector3.ZERO, OPPONENT_AT)
	var f := d.fighters[0]
	var v := _visual(f)
	var t := f.tuning
	_tick(d, WARMUP_TICKS)
	var stand := _hips(v).y
	_flick(d, D.RIGHT)
	var low := INF
	var lowest := INF
	var lifted := 0.0
	var met := INF
	for i in t.sway_total_frames:
		_tick(d, 1)
		var sf := f.state_frame()
		if sf >= 2 and sf <= t.sway_move_frames - 2:
			low = minf(low, stand - _hips(v).y)
		lowest = minf(lowest, _lowest(v))
		lifted = maxf(lifted, absf((v._joints[&"spin"] as Node3D).rotation_degrees.x))
		if sf >= t.sway_move_frames + ceili(Tuning.anim.sway_skid_frames):
			met = minf(met, -1.0)
			met = maxf(met, Vector2(_drawn(v).x - f.global_position.x, _drawn(v).z - f.global_position.z).length())
	_check(low > 0.15 * v._body.scale.y, "sway: rides low through the travel (hips at least %.2f m down)" % low)
	_check(lowest >= -FLOOR_TOLERANCE, "sway: never through the floor (lowest %.3f)" % lowest)
	_check(lifted == 0.0, "sway: no turn over the hips")
	_check(met <= MEET_TOLERANCE, "sway: the drawn body meets the sim's (%.4f m off)" % met)
	d.queue_free()


## Moves smoothly into the crouch over ~4-5 frames (no 1-frame teleport),
## stays low until duck_chain_from_frame, and rises smoothly afterward.
func _test_duck() -> void:
	var d := _new_match(&"brawler", Vector3.ZERO, OPPONENT_AT)
	var f := d.fighters[0]
	var v := _visual(f)
	var t := f.tuning
	_tick(d, WARMUP_TICKS)
	var stand := _hips(v).y
	_flick(d, D.FORWARD)
	var h := {}
	var lowest := INF
	for i in t.duck_total_frames:
		_tick(d, 1)
		h[f.state_frame()] = _hips(v).y
		lowest = minf(lowest, _lowest(v))
	var low: float = h[t.duck_chain_from_frame]
	var f0_drop := (stand - float(h[0])) / (stand - low)
	var f5_drop := (stand - float(h[5])) / (stand - low)
	var up: float = h[t.duck_chain_from_frame + 2]
	var rise := (up - low) / (stand - low)
	_check(stand - low > 0.3, "duck: down low (hips %.2f, standing %.2f)" % [low, stand])
	_check(f0_drop < 0.4, "duck: moves down smoothly, no 1-frame teleport (%.0f%% on state frame 0)" % (f0_drop * 100.0))
	_check(f5_drop >= 0.85, "duck: reaches low crouch by state frame 5 (%.0f%% of the way)" % (f5_drop * 100.0))
	_check(lowest >= -FLOOR_TOLERANCE, "duck: never through the floor (lowest %.3f)" % lowest)
	_check(rise < 0.8, "duck: rises smoothly (%.0f%% back up 2 frames in)" % (rise * 100.0))
	d.queue_free()


## A preview visual (no Fighter) playing the backflip track flies it.
func _test_preview() -> void:
	var anchor := Node3D.new()
	add_child(anchor)
	var v := FighterVisual.new()
	v.preview_live = true
	anchor.add_child(v)
	v.set_process(false)
	v.snap_to_pose(FighterVisual.POSES[&"idle"])
	v.preview_play_track(&"backflip")
	var lift := 0.0
	var spin := 0.0
	var n := 0
	while v.preview_is_playing() and n < 200:
		v._process(DT)
		lift = maxf(lift, v._body.position.y)
		spin = maxf(spin, absf((v._joints[&"spin"] as Node3D).rotation_degrees.x))
		n += 1
	v._process(DT)
	_check(lift > 0.5 * Tuning.anim.backflip_height, "preview backflip: lifts off (body %.2f m up)" % lift)
	_check(spin > 150.0, "preview backflip: turns over (%.0f deg)" % spin)
	_check(absf((v._joints[&"spin"] as Node3D).rotation_degrees.x) < 0.01, "preview backflip: ends upright")
	anchor.queue_free()


## A match in FIGHT: the dodger (slot 0, `id`) at `at` facing `other`, where
## the opponent stands; both on ScriptedInput, no round timer, visuals
## driven by hand (_tick).
func _new_match(id: StringName, at: Vector3, other: Vector3) -> MatchDirector:
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.character_id = id if i == 0 else &"brawler"
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var spots: Array[Vector3] = [at, other]
	for i in 2:
		var fi := d.fighters[i]
		fi.reset_for_round(Transform3D(Basis.looking_at(spots[1 - i] - spots[i]), spots[i]))
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
		var v := _visual(fi)
		v.set_process(false)
		v.set_physics_process(false)
		v.snap()
	return d


func _visual(f: Fighter) -> FighterVisual:
	return f.get_node(^"Visual") as FighterVisual


func _flick(d: MatchDirector, dir: InputFrame.Dodge) -> void:
	var src := d.sources[0] as ScriptedInput
	src.flick(d.tick + 1 - src.start_tick, dir)


## `n` sim ticks, each drawn once at 60 Hz.
func _tick(d: MatchDirector, n: int) -> void:
	for i in n:
		d.step()
		for f in d.fighters:
			_visual(f).record()
			_visual(f)._process(DT)


## Where the body is drawn on the floor (world: its origin, flight in).
func _drawn(v: FighterVisual) -> Vector3:
	return _flat(v._body.global_position)


func _flat(p: Vector3) -> Vector3:
	return Vector3(p.x, 0.0, p.z)


func _hips(v: FighterVisual) -> Vector3:
	return (v._joints[&"spin"] as Node3D).global_position


## The posed model's lowest point (world y).
func _lowest(v: FighterVisual) -> float:
	var low := INF
	if v._skeleton == null:
		return low
	for p in FighterModel.posed_points(v._skeleton):
		low = minf(low, p.y)
	return low
