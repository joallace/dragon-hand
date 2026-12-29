extends Node
## Feet on lunging attacks (WalkGait STRIKE), on every body: a grounded
## attack that lunges at a target a few metres off carries the body over
## its feet instead of sliding them along the floor. A boot on the floor
## may glide at most GLIDE_SHARE of the body's travel over the attack (the
## rest are steps in the air), the feet step (footfalls) instead, and no
## foot jumps from one drawn frame to the next. Then, back in IDLE, the
## feet settle under the body (the stance's spots). Cases: a light string
## and a heavy from standing, a light after walking in, the dash attack.
##   godot --headless res://tests/strike_gait_test.tscn
## STRIKE_TRACE="<character> <case>" (e.g. "bulk heavy") prints that case
## frame by frame (feet, gait mode, strike offsets) and any floor jump.
## STRIKE_CHAR=<character> tests that body alone.

const B := InputFrame.Btn
const DT := 1.0 / 60.0
## Fighters this far apart (m): far enough that the first strike lunges.
const START_GAP := 3.0
## Fighters this close (m) for the low hits: in close range (further off a
## HEAVY is a ki blast).
const LOW_GAP := 1.6
## A low hit's steps begun per foot once the body stands (lunge over, drawn
## body under STANDING_SPEED m/s), at most: back into the stance (play-test
## 2026-12-12: the sweeping leg, held to the floor under the free height,
## stepped three times more to catch up with the track: flicker).
const MAX_STANDING_STEPS := 1
const STANDING_SPEED := 0.1
## Under hips this low (leg lengths over the floor) a low hit's boot on the
## floor stays within MAX_LOW_BACK_LEGS (leg lengths) behind its hip joint
## (play-test 2026-12-13: held where the stance had it, the leg lay flat out
## of the crouched body's back, then swung through it).
const LOW_HIPS_LEGS := 0.6
const MAX_LOW_BACK_LEGS := 0.25
## Frames watched after an attack ends (its settle into the stance).
const AFTER_FRAMES := 30
## The attack must carry the body at least this far (m), or the test is moot.
const MIN_TRAVEL := 0.3
## A boot counts as on the floor while its ankle is within this (m) of its
## standing height.
const FLOOR_BAND := 0.02
## Most of the body's travel a boot on the floor may cover (before STRIKE:
## 35-240% of it; now under 5%).
const GLIDE_SHARE := 0.08
## A boot on the floor in two drawn frames jumping more than this (m,
## world) between them is a pop (a lunge glides 0.16 m a frame).
## (Pushing off at full speed the boot leaves the floor within one frame.)
const MAX_FLOOR_FRAME := 0.06
## No foot is asked further from its hip than this share of the leg's length
## (play-test 2026-12-25: lunges left the rear leg up to 1.75 leg lengths
## behind, trailed out straight; a toe-off may outrun the leg a little).
const MAX_LEG_STRETCH := 1.15
## The same for a boot on the floor once the body stands (it hovered there on
## a straight leg, up to 1.25), STILL_FRAMES after it stopped (a toe-off's
## last bit eases in meanwhile).
const MAX_STANDING_STRETCH := 1.05
const STILL_FRAMES := 4
## Both boots down and the body stopped, the rear one is at most this far
## (leg lengths) ahead of its hip: steps aimed at a lunge the string's next
## hit cut short left the body sitting back behind both feet.
const MAX_BOTH_AHEAD := 0.1
## Stepping into a light string, the lower boot's sole is
## at most this far (m) over where it stands: the rear one pushes off on
## its toes (both floated ~0.1 m up for some 8 frames of the jab's step-in, up to 0.23 on the Titan). What is left is the
## straight leg drawing the toes up at full speed (the Sprite, one frame).
const MAX_FLOAT := 0.055
## An attack from standing draws at most this share of the walk's body
## overlay (it was eased in from nothing: up to ~0.85 on the first frames).
const MAX_STANDING_OVERLAY := 0.01
## Committed steps (play-test 2026-12-10: the feet flickered, 3-frame
## swings one after another): a strike swing lasts at least
## MIN_SWING_FRAMES, and a foot that lands stays down at least
## MIN_PLANT_FRAMES before stepping again.
const MIN_SWING_FRAMES := 6
const MIN_PLANT_FRAMES := 4
## An attack cut short by hitstun: over INTERRUPT_FRAMES after, no ankle
## moves more than this (m, world) further in one drawn frame than it does
## with the track alone (the kicking leg dropped to the floor at once).
const MAX_INTERRUPT_EXTRA := 0.03
const INTERRUPT_FRAMES := 10
## Fighters this close (m) for the cut-short heavy, the jabs pressed on
## these frames (a string: the Bulk's heavies armor the first hit).
const INTERRUPT_GAP := 1.3
const INTERRUPT_JABS: Array[int] = [3, 11, 19]
## Back in IDLE after this many frames, each ankle within this many leg
## lengths (horizontally) of where the standing pose puts it.
const SETTLE_FRAMES := 60
const SETTLE_LEGS := 0.12

var _ok := true


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_ok = false


func _ready() -> void:
	# FighterVisual starts each body's idle breath at a random phase: the
	# same one every run (STRIKE_SEED to try others).
	seed(int(OS.get_environment("STRIKE_SEED")) if OS.has_environment("STRIKE_SEED") else 1)
	# Roster only for now: the story generals' armoured heavies shrug off the
	# jabs the cut-short check relies on, and their strike steps on the
	# dragon body want the model pass first (SPEC_story §17 step 5).
	for id in CharacterRegistry.ids():
		if OS.has_environment("STRIKE_CHAR") and OS.get_environment("STRIKE_CHAR") != id:
			continue
		_test_attack(id, "light string", [[1, B.LIGHT], [9, B.LIGHT], [17, B.LIGHT]])
		_test_attack(id, "heavy", [[1, B.HEAVY]])
		# Walking in, then striking: the walk's feet carry on into the attack.
		_test_attack(id, "walk in", [[16, B.LIGHT]], 16)
		# The dash's attack out of its travel (the fastest lunge).
		_test_attack(id, "dash attack", [[1, B.DASH, 6], [10, B.LIGHT]])
		# Low hits: the sweep (back + HEAVY) and the duck kick.
		_test_attack(id, "sweep", [[2, B.HEAVY]], 0, [1, 4, Vector2(0, -1)], [], LOW_GAP, true)
		_test_attack(id, "duck kick", [[9, B.HEAVY]], 0, [], [1, InputFrame.Dodge.FORWARD], LOW_GAP, true)
		_test_interrupted(id)
	_check(MoveTracks.spins(&"charge_kick") and MoveTracks.spins(&"getup_kick")
			and not MoveTracks.spins(&"jab") and not MoveTracks.spins(&"kick"),
		"spinning moves (charge_kick, getup_kick) don't strike, the rest do")
	print("STRIKE GAIT TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


## Match in FIGHT, `id` (slot 0) facing a Brawler START_GAP m off, both on
## ScriptedInput, no round timer.
func _new_match(id: StringName, gap := START_GAP) -> MatchDirector:
	for c in get_children():
		c.free()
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
	for i in 2:
		var pos := Vector3(0, 0, gap * 0.5 if i == 0 else -gap * 0.5)
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	return d


func _visual(f: Fighter) -> FighterVisual:
	return f.get_node(^"Visual") as FighterVisual


## One sim tick and one 60 Hz drawn frame for every fighter.
func _tick(d: MatchDirector) -> void:
	d.step()
	for f in d.fighters:
		_visual(f).record()
		_visual(f)._process(DT)


func _ankles(v: FighterVisual) -> Array[Vector3]:
	return [(v._joints[&"an_l"] as Node3D).global_position, (v._joints[&"an_r"] as Node3D).global_position]


## How far from its hip joint the strike asks foot `i`'s ankle to be, over the
## leg's own length (rig units; past 1 the leg is out straight and short).
func _stretch(v: FighterVisual, i: int) -> float:
	var g := v.gait()
	var at := g._rest[i] + g.strike_offset(i)
	var h := g.strike_height(i)
	if h > 0.0:
		at.y = maxf(at.y, g.sole * g.body_scale.y) + h * g.body_scale.y
	var joints: Array = FighterVisual.LEG_JOINTS[i]
	var hip := v._ground_frame().affine_inverse() * (v._joints[joints[0]] as Node3D).global_position
	var full := (v._joints[joints[1]] as Node3D).position.length() + (v._joints[joints[2]] as Node3D).position.length()
	return ((at - hip) / g.body_scale).length() / full


## Height (m, world) of the lower boot's sole as drawn.
func _lower_sole(v: FighterVisual) -> float:
	v._ensure_soles()
	var low := INF
	for i in v._sole_points.size():
		low = minf(low, v._sole_low(i, (v._joints[FighterVisual.LEG_JOINTS[i][2]] as Node3D).global_transform))
	return low


## `id` starts its heavy (a kick: one leg up through its startup) at close
## range and the Brawler's jabs cut it short. The hitstun reaction itself
## swings the legs fast (its springs), so the check is against the same
## fight drawn without strike steps (FighterVisual.strike_steps off, the
## track alone): the strike's feet fade into the hitstun pose adding no
## jump of their own (converting to the walk's feet dropped the kicking
## leg to the floor in a frame and squared the boots).
func _test_interrupted(id: StringName) -> void:
	var off := _cut_run(id, false)
	var on := _cut_run(id, true)
	var tag := "%s heavy cut short" % id
	_check(on[0] >= 0 and on[0] == off[0], "%s: the jabs put it in hitstun out of its attack (frame %d)"
		% [tag, on[0]])
	var extra := 0.0
	var jumps_on: Array = on[1]
	var jumps_off: Array = off[1]
	for k in mini(jumps_on.size(), jumps_off.size()):
		extra = maxf(extra, (jumps_on[k] as float) - (jumps_off[k] as float))
	_check(extra <= MAX_INTERRUPT_EXTRA, "%s: strike steps add no ankle jump (at most %.3f m a frame, <= %.2f)"
		% [tag, extra, MAX_INTERRUPT_EXTRA])


## One cut-short heavy for _test_interrupted: [the frame hitstun cut the
## attack (-1 = never), each ankle's jump (m) per frame for
## INTERRUPT_FRAMES from there].
func _cut_run(id: StringName, strike_steps: bool) -> Array:
	var d := _new_match(id, INTERRUPT_GAP)
	var f := d.fighters[0]
	var v := _visual(f)
	v.strike_steps = strike_steps
	for i in 20:
		_tick(d)
	var src := d.sources[0] as ScriptedInput
	src.press(d.tick - src.start_tick + 1, B.HEAVY)
	var foe := d.sources[1] as ScriptedInput
	for at in INTERRUPT_JABS:
		foe.press(d.tick - foe.start_tick + at, B.LIGHT)
	var prev := _ankles(v)
	var was := &""
	var cut := -1
	var jumps: Array[float] = []
	for frame in 120:
		_tick(d)
		var st := f.current_state_name()
		if cut < 0 and was == &"attack" and st == &"hitstun":
			cut = frame
		was = st
		var now := _ankles(v)
		if cut >= 0 and frame - cut < INTERRUPT_FRAMES:
			for i in 2:
				jumps.append(now[i].distance_to(prev[i]))
		if strike_steps and OS.get_environment("STRIKE_TRACE") == "%s cut" % id and frame < 40:
			var g := v.gait()
			print("%3d %-8s mode %d w %.2f  L %s %.3f  R %s %.3f | body %s sf %d L swing %s p %.2f off %s to %s free %s" % [
				frame, st, g.mode(), g.weight, now[0], now[0].distance_to(prev[0]), now[1], now[1].distance_to(prev[1]),
				v.global_position, f.state_frame(), g._swinging[0], g._progress[0], g._s_off[0], g._s_to[0], g._s_free[0]])
		prev = now
	return [cut, jumps]


## `presses`: [frame, button(, frames held)]; `walk_frames`: the stick held
## forward from frame 1 that long (walking in); `stick`: [from, to, dir]
## (fighter stick, e.g. back for the low heavy); `flick`: [frame, dodge].
func _test_attack(id: StringName, what: String, presses: Array, walk_frames := 0,
		stick: Array = [], flick: Array = [], gap := START_GAP, low_hit := false) -> void:
	var d := _new_match(id, gap)
	var f := d.fighters[0]
	var v := _visual(f)
	for i in 20:  # stand a moment: the pose's springs at rest
		_tick(d)
	var stand := _ankles(v)
	var stand_sole := _lower_sole(v)
	var floated := 0.0
	var stand_local: Array[Vector3] = []
	for p in stand:
		stand_local.append(v.global_transform.affine_inverse() * p)
	var src := d.sources[0] as ScriptedInput
	for p: Array in presses:
		src.press(d.tick - src.start_tick + (p[0] as int), p[1] as int, p[2] if p.size() > 2 else 1)
	if walk_frames > 0:
		var at := d.tick - src.start_tick + 1
		src.stick(at, at + walk_frames, Vector2(0, 1))
	if not stick.is_empty():
		var at := d.tick - src.start_tick
		src.stick(at + (stick[0] as int), at + (stick[1] as int), stick[2] as Vector2)
	if not flick.is_empty():
		src.flick(d.tick - src.start_tick + (flick[0] as int), flick[1] as InputFrame.Dodge)
	var start := v.global_position
	var glide: Array[float] = [0.0, 0.0]
	var pop := 0.0
	var steps := [0]
	var on_step := func(_i: int) -> void: steps[0] += 1
	# Per foot: steps begun in the attack once the body stands (its lunge
	# over).
	var standing_steps: Array[int] = [0, 0]
	v.footstep.connect(on_step)
	var prev := _ankles(v)
	var attacked := false
	var frames := 0
	# From standing, no walk body overlay (bob, lean, arms) shows on the
	# attack's pose: weight * (1 - strike_share) is what of it is drawn.
	var from_standing := walk_frames == 0 and what != "dash attack"
	var overlay := 0.0
	# Committed steps, not flicker: per foot, the current run of frames in
	# the air (or down), whether it began striking, and the shortest whole
	# swing / the shortest stay down between two strike steps.
	var run: Array[int] = [0, 0]
	var run_air: Array[bool] = [false, false]
	var run_strike: Array[bool] = [false, false]
	var shortest_swing := 1000
	var shortest_plant := 1000
	# A planted boot past the reach (strike_max_reach_legs) is dragged: it
	# never falls further behind from one frame to the next (the legs would
	# stretch past full extension).
	var stretch := 0.0
	var off_was: Array[float] = [-1.0, -1.0]
	# Per foot: the track swept it along the floor (WalkGait._s_sweep).
	var swept: Array[bool] = [false, false]
	# Per foot: the track had it last frame (its move since is the track's).
	var followed: Array[bool] = [false, false]
	# The furthest a boot on the floor got behind its hip joint in the attack
	# (horizontal, leg lengths).
	var held_back := -INF
	# How far the feet were asked to be from their hips (leg lengths), in the
	# attack; and a planted one's once the body stands.
	var leg_stretch := 0.0
	var standing_stretch := 0.0
	var still := 0
	var both_ahead := -INF
	while frames < 240:
		_tick(d)
		frames += 1
		var st := f.current_state_name()
		var first := not attacked and st == &"attack"
		attacked = attacked or st == &"attack"
		var gait := v.gait()
		var striking := st == &"attack" and gait.mode() == WalkGait.Mode.STRIKE
		if striking:
			floated = maxf(floated, _lower_sole(v) - stand_sole)
			overlay = maxf(overlay, gait.weight * (1.0 - gait.strike_share))
			still = still + 1 if gait._s_lunge <= 0.0 and gait._s_vel.length() < STANDING_SPEED else 0
			for i in 2:
				if gait._s_free[i] and gait.planted(i):
					continue  # the track's leg
				var asked := _stretch(v, i)
				leg_stretch = maxf(leg_stretch, asked)
				if gait.planted(i) and still > STILL_FRAMES:
					standing_stretch = maxf(standing_stretch, asked)
			if gait.planted(0) and gait.planted(1) and not gait._s_free[0] and not gait._s_free[1] \
					and gait._s_vel.length() < STANDING_SPEED:
				var ahead := INF
				for i in 2:
					ahead = minf(ahead, -gait._from_hip(i, gait.strike_offset(i)).z / gait.leg)
				both_ahead = maxf(both_ahead, ahead)
		var reach := Tuning.anim.strike_max_reach_legs * gait.leg
		for i in 2:
			var held := striking and gait.planted(i) and not gait._s_free[i]
			var dist := gait.strike_offset(i).length() if held else -1.0
			if held and off_was[i] >= 0.0 and dist > reach + 1e-3:
				stretch = maxf(stretch, dist - maxf(off_was[i], reach))
			off_was[i] = dist
		for i in 2:
			var air := not gait.planted(i)
			if air == run_air[i]:
				run[i] += 1
				continue
			if air and striking and gait._s_lunge <= 0.0 and gait._s_vel.length() < STANDING_SPEED:
				standing_steps[i] += 1
			# A run ended, striking: a swing counts if it began striking (a
			# walk's swing carried in is partly done); a stay down counts if
			# it began with a landing (from a walk's step too: the strike
			# must not flick that foot straight back up).
			if striking:
				if run_air[i] and run_strike[i]:
					shortest_swing = mini(shortest_swing, run[i])
				elif not run_air[i] and run_strike[i]:
					shortest_plant = mini(shortest_plant, run[i])
			# For a stay down, run_strike = it began with a landing.
			run_strike[i] = striking if air else run_air[i]
			run_air[i] = air
			run[i] = 1
		var now := _ankles(v)
		for i in 2:
			var dh := Vector2(now[i].x - prev[i].x, now[i].z - prev[i].z).length()
			# On the floor in both frames and held there (a kicking leg's
			# sweep, along the floor too, is the track's, and so are feet
			# under deeply crouched hips; a step's swing the gait's).
			var on_floor := maxf(now[i].y, prev[i].y) <= stand[i].y + FLOOR_BAND
			var follows := gait.mode() == WalkGait.Mode.STRIKE \
					and (gait._s_sweep[i] or (gait._s_free[i] and gait.strike_crouched()))
			var low := on_floor and not follows and not followed[i]
			followed[i] = follows
			if gait.mode() == WalkGait.Mode.STRIKE and gait._s_sweep[i]:
				swept[i] = true
			# (Known, low hits: the Bulk's sweep's first pose puts its back
			# boot at strike_max_reach_legs, dragged 0.051 m that one frame
			# before it steps; it did before the sweep fix too.)
			if low and (st == &"attack" or attacked) and not (low_hit and first):
				pop = maxf(pop, dh)
				if dh > MAX_FLOOR_FRAME and OS.get_environment("STRIKE_TRACE") != "":
					print("jump: frame %d foot %d %.3f m (%s)" % [frames, i, dh, st])
			if on_floor and striking and gait.track_hip < LOW_HIPS_LEGS * gait.leg:
				var hip := (v._joints[[&"hip_l", &"hip_r"][i]] as Node3D).global_position
				var back := v.global_basis.z.normalized()
				var to_ankle := now[i] - hip
				held_back = maxf(held_back,
						Vector2(to_ankle.x, to_ankle.z).dot(Vector2(back.x, back.z)) / gait.leg)
			if low and st == &"attack" and not (low_hit and first):
				glide[i] += dh
				if dh > 1e-3 and OS.get_environment("STRIKE_TRACE") == "%s %s" % [id, what]:
					print("glide: frame %d foot %d %.3f m" % [frames, i, dh])
		if OS.get_environment("STRIKE_TRACE") == "%s %s" % [id, what]:
			var g := v.gait()
			var feet := ""
			for i in 2:
				# Per foot: ankle (world), on the floor / in the air, held up by
				# the track (free), the track's height over the floor and its
				# speed along it (m, m/s), the offset off the track's spot.
				feet += "  %s %.3f,%.3f,%.3f %s%s th %.3f tv %.1f off %s" % ["LR"[i], now[i].x, now[i].y, now[i].z,
					"air" if not g.planted(i) else "dn", "/free" if g._s_free[i] else "",
					g._rest[i].y - g.sole * g.body_scale.y, g._s_track_speed[i], g.strike_offset(i)]
			print("%3d %-7s f%-3d mode %d body %.3f,%.3f%s  ahead %.3f" % [frames,
				st if f.current_move() == null else String(f.current_move().id), f.state_frame(), g.mode(),
				v.global_position.x, v.global_position.z, feet, g._s_lunge])
		prev = now
		if attacked and st != &"attack":
			break
	v.footstep.disconnect(on_step)
	var travel := Vector2(v.global_position.x - start.x, v.global_position.z - start.z).length()
	var tag := "%s %s" % [id, what]
	# Out of the attack (into IDLE: settling) one foot stays down: the strike's
	# feet hand over where they are, never both lifted at once (a hop).
	var both_up := 0
	for k in AFTER_FRAMES:
		_tick(d)
		if not v.gait().planted(0) and not v.gait().planted(1):
			both_up += 1
	_check(both_up == 0, "%s: settling after the attack, never both feet up (%d frames)" % [tag, both_up])
	_check(attacked, "%s: the attack started" % tag)
	if not low_hit:
		_check(travel >= MIN_TRAVEL, "%s: the attack lunged %.2f m (>= %.2f)" % [tag, travel, MIN_TRAVEL])
	for i in 2:
		_check(glide[i] <= maxf(travel, MIN_TRAVEL) * GLIDE_SHARE,
			"%s: %s boot glides %.2f m on the floor over %.2f m of travel (<= %.0f%%)"
			% [tag, "left" if i == 0 else "right", glide[i], travel, GLIDE_SHARE * 100.0])
	if low_hit:
		# The kicking leg sweeps along the floor with the track, not stepping
		# again and again to catch up with it (flicker).
		for i in 2:
			_check(standing_steps[i] <= MAX_STANDING_STEPS,
				"%s: standing, the %s foot steps at most %d time (%d steps)" % [tag,
				"left" if i == 0 else "right", MAX_STANDING_STEPS, standing_steps[i]])
		# Crouched, the legs fold under the body (none left out of its back).
		_check(held_back > -INF, "%s: the hips crouch under %.2f leg lengths" % [tag, LOW_HIPS_LEGS])
		_check(held_back <= MAX_LOW_BACK_LEGS,
			"%s: crouched, a boot on the floor at most %.2f leg lengths behind its hip (%.3f)"
			% [tag, MAX_LOW_BACK_LEGS, held_back])
	else:
		_check(steps[0] >= 1, "%s: the feet step (%d footfalls)" % [tag, steps[0]])
		# (So the glide checks above see every boot on the floor.)
		_check(not swept[0] and not swept[1], "%s: the track's small drifts are held, not swept" % tag)
	_check(leg_stretch <= MAX_LEG_STRETCH, "%s: no leg trails past its length (%.2f leg lengths <= %.2f)"
		% [tag, leg_stretch, MAX_LEG_STRETCH])
	_check(standing_stretch <= MAX_STANDING_STRETCH,
		"%s: standing, a planted boot is within the leg's reach (%.2f <= %.2f)"
		% [tag, standing_stretch, MAX_STANDING_STRETCH])
	if not low_hit:  # (a sweep's own crouch sits behind its feet)
		_check(both_ahead <= MAX_BOTH_AHEAD, "%s: stopped, a foot stays under or behind the hips (%.2f ahead <= %.2f)"
			% [tag, both_ahead, MAX_BOTH_AHEAD])
	_check(stretch <= 1e-3, "%s: a planted boot past its reach is dragged, never left further behind (+%.3f m)"
		% [tag, stretch])
	_check(shortest_swing >= MIN_SWING_FRAMES, "%s: committed steps, the shortest swing %d frames (>= %d)"
		% [tag, shortest_swing, MIN_SWING_FRAMES])
	_check(shortest_plant >= MIN_PLANT_FRAMES, "%s: a foot stays down %d frames at least between steps (>= %d)"
		% [tag, shortest_plant, MIN_PLANT_FRAMES])
	if what == "light string":
		_check(floated <= MAX_FLOAT, "%s: a boot stays on the floor through the step-in (%.3f m up <= %.3f)"
			% [tag, floated, MAX_FLOAT])
	if from_standing:
		_check(overlay <= MAX_STANDING_OVERLAY, "%s: no walk overlay on the attack (%.2f drawn)" % [tag, overlay])
	_check(pop <= MAX_FLOOR_FRAME, "%s: no boot jumps on the floor (largest frame %.3f m)" % [tag, pop])
	# Standing again: the feet settle into the stance under the body.
	for i in SETTLE_FRAMES:
		_tick(d)
	var leg := FighterVisual.HIP_HEIGHT * f.def.body_scale.y
	var now := _ankles(v)
	for i in 2:
		# Where the stance puts the ankle now: the standing ankle carried
		# with the body.
		var want := v.global_transform * stand_local[i]
		var off := Vector2(now[i].x - want.x, now[i].z - want.z).length()
		_check(off <= SETTLE_LEGS * leg, "%s: %s foot settles under the body (%.3f m off)"
			% [tag, "left" if i == 0 else "right", off])
