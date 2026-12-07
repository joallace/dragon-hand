extends Node
## Footsteps, landings and get-up sounds:
## - WalkGait signals each footfall (foot_down), FighterVisual forwards it
##   (footstep): steps at the walk's cadence, none standing still;
## - the sim emits &"land" when a fighter comes down: on its feet
##   (body false) or knocked down flat (body true), never for a slam's bounce
##   (that is &"ground_bounce");
## - MatchSfx: every stage has a surface whose step / land sounds exist,
##   heavier characters step lower and louder, and in a match it plays the
##   stage's steps while walking, a landing, a body fall and a get-up.
##   godot --headless res://tests/footstep_sfx_test.tscn

const B := InputFrame.Btn
const DT := 1.0 / 60.0

var _ok := true
var _events: Array = []  # [slot, kind, data]
var _played: Array[StringName] = []


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_ok = false


func _ready() -> void:
	_test_gait_footfalls()
	_test_visual_forwards()
	_test_land_events()
	_test_surfaces_and_weight()
	await _test_match_sounds()
	print("FOOTSTEP SFX TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


## Walking forward for 2 s lands about two feet per cycle; standing still,
## once settled, lands none.
func _test_gait_footfalls() -> void:
	for id in CharacterRegistry.ids():
		var def := CharacterRegistry.load_def(id)
		var g := WalkGait.new()
		var s := def.body_scale
		var style := def.build_gait(Tuning.anim.gait)
		var speed := def.build_tuning(Tuning.fighter).walk_speed
		g.setup(style, speed, s, FighterVisual.HIP_HEIGHT * s.y)
		var steps := [0]
		g.foot_down.connect(func(_i: int) -> void: steps[0] += 1)
		var rest: Array[Vector3] = [Vector3(-0.12 * s.x, 0, 0), Vector3(0.12 * s.x, 0, 0)]
		var seconds := 2.0
		for f in roundi(seconds / DT):
			g.advance(Vector2(0, speed) * DT, 0.0, DT, true, true, 0.0, rest[0], rest[1])
		var walked: int = steps[0]
		print("%s: %d footfalls in %.1f s walking" % [id, walked, seconds])
		_check(walked >= 4, "%s: walking lands footfalls (%d)" % [id, walked])
		# Stop and settle (a step or two), then stand: no more footfalls.
		for f in 90:
			g.advance(Vector2.ZERO, 0.0, DT, false, true, 0.0, rest[0], rest[1])
		var settled: int = steps[0]
		for f in 120:
			g.advance(Vector2.ZERO, 0.0, DT, false, true, 0.0, rest[0], rest[1])
		_check(steps[0] == settled, "%s: standing still lands no footfalls" % id)


## FighterVisual.footstep carries the gait's footfalls.
func _test_visual_forwards() -> void:
	var v := FighterVisual.new()
	add_child(v)
	var feet: Array[int] = []
	v.footstep.connect(func(i: int) -> void: feet.append(i))
	for f in 120:
		v.drive_walk(Vector2(0, Tuning.fighter.walk_speed), DT)
	_check(feet.size() >= 4, "FighterVisual forwards footfalls (%d)" % feet.size())
	_check(WalkGait.LEFT in feet and WalkGait.RIGHT in feet, "both feet step")
	v.free()


func _new_match() -> MatchDirector:
	for c in get_children():
		c.free()
	_events.clear()
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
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
	for i in 2:
		var pos := Vector3(0, 0, 2.0 if i == 0 else -2.0)
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		d.fighters[i].event.connect(func(kind: StringName, data: Dictionary) -> void:
			_events.append([i, kind, data]))
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	return d


func _lands(slot: int, body: bool) -> int:
	var n := 0
	for e: Array in _events:
		if e[0] == slot and e[1] == &"land" and bool(e[2].get("body", false)) == body:
			n += 1
	return n


func _run_until(d: MatchDirector, cond: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if cond.call():
			return true
		d.step()
	return cond.call()


func _test_land_events() -> void:
	# A jump comes down on its feet: one land, not a body fall.
	var d := _new_match()
	var p1 := d.fighters[0]
	(d.sources[0] as ScriptedInput).press(0, B.JUMP)
	_run_until(d, func() -> bool: return p1.is_airborne(), 20)
	_check(p1.is_airborne(), "jump leaves the floor")
	_check(_lands(0, false) == 0, "no land while rising")
	_run_until(d, func() -> bool: return not p1.is_airborne(), 120)
	d.step()
	_check(_lands(0, false) == 1 and _lands(0, true) == 0, "jump landing: one feet land (%d / body %d)" % [_lands(0, false), _lands(0, true)])
	_check(_events.filter(func(e: Array) -> bool: return e[1] == &"land")[0][2].has("position"), "land carries a position")

	# Launched into a knockdown: the body lands flat once.
	d = _new_match()
	var p2 := d.fighters[1]
	p2._enter(Fighter.State.KNOCKDOWN)
	p2._land_frame = -1
	p2.global_position.y = 1.0
	p2._vel = Vector3(0, 3.0, 0)
	_run_until(d, func() -> bool: return p2._land_frame >= 0, 120)
	d.step()
	_check(_lands(1, true) == 1 and _lands(1, false) == 0, "knockdown landing: one body land (%d / feet %d)" % [_lands(1, true), _lands(1, false)])

	# A slam: the first contact bounces (ground_bounce, no body land), the
	# second lands.
	d = _new_match()
	p2 = d.fighters[1]
	p2._enter(Fighter.State.KNOCKDOWN)
	p2._land_frame = -1
	p2._bounce_pending = true
	p2.global_position.y = 1.0
	p2._vel = Vector3(0, -2.0, 0)
	var bounced := [-1]
	_run_until(d, func() -> bool:
		for e: Array in _events:
			if e[1] == &"ground_bounce" and bounced[0] < 0:
				bounced[0] = _lands(1, true)
		return p2._land_frame >= 0, 200)
	d.step()
	_check(bounced[0] == 0, "no body land at the bounce (%d)" % bounced[0])
	_check(_lands(1, true) == 1, "the body lands once after bouncing (%d)" % _lands(1, true))
	for c in get_children():
		c.free()


func _test_surfaces_and_weight() -> void:
	for id in ArenaCatalog.IDS:
		var surface := MatchSfx.surface_for(id)
		_check(surface != &"", "%s has a footstep surface" % id)
		for s: StringName in [MatchSfx.step_sound(surface), MatchSfx.land_sound(surface)]:
			_check(Sfx.has(s), "%s: sound %s exists" % [id, s])
	_check(MatchSfx.surface_for(ArenaCatalog.BEACH_BAR) != MatchSfx.surface_for(ArenaCatalog.DEFAULT),
		"the beach sounds unlike the stone ring")
	_check(MatchSfx.surface_for(&"no_such_stage") == Tuning.sfx.default_surface, "unknown stage: default surface")
	for s: StringName in [&"body_fall", &"wakeup"]:
		_check(Sfx.has(s), "sound %s exists" % s)
	var sprite := MatchSfx.weight_offset(CharacterRegistry.load_def(&"sprite"))
	var brawler := MatchSfx.weight_offset(CharacterRegistry.load_def(&"brawler"))
	for heavy: StringName in [&"titan", &"bulk"]:
		var h := MatchSfx.weight_offset(CharacterRegistry.load_def(heavy))
		_check(h.x < brawler.x and h.y > brawler.y, "%s steps lower and louder than the brawler" % heavy)
	_check(sprite.x > brawler.x and sprite.y < brawler.y, "sprite steps higher and softer than the brawler")
	_check(MatchSfx.weight_offset(null) == Vector2.ZERO, "no def: no offset")


## The real MatchSfx on a match: walking plays the stage's steps, a jump
## its landing, a knockdown a body fall, getting up the wakeup.
func _test_match_sounds() -> void:
	var d := _new_match()
	var hub := MatchEventHub.new()
	add_child(hub)
	var sfx := MatchSfx.new()
	add_child(sfx)
	sfx.setup(d, hub)
	hub.watch(d.fighters)  # spawned before the hub was bound
	sfx.played.connect(func(id: StringName) -> void: _played.append(id))
	var surface := MatchSfx.surface_for(d.config.arena_id)
	var step := MatchSfx.step_sound(surface)
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	# Headless frames run faster than real time: no footstep budget while walking.
	var rate := Tuning.sfx.footstep_max_per_second
	var burst := Tuning.sfx.footstep_burst
	Tuning.sfx.footstep_max_per_second = 1e9
	Tuning.sfx.footstep_burst = 1e9
	var src := d.sources[0] as ScriptedInput
	src.stick(0, 90, Vector2(1, 0))
	for i in 90:
		d.step()
		await get_tree().process_frame
	_check(_played.count(step) >= 2, "walking plays %s (%d)" % [step, _played.count(step)])
	for i in 60:  # settle
		d.step()
		await get_tree().process_frame
	_played.clear()
	src.press(d.tick - src.start_tick + 1, B.JUMP)
	for i in 90:
		d.step()
		await get_tree().process_frame
	_check(MatchSfx.land_sound(surface) in _played, "jump landing plays %s (%s)" % [MatchSfx.land_sound(surface), _played])
	_played.clear()
	p2._enter(Fighter.State.KNOCKDOWN)
	p2._land_frame = -1
	p2.global_position.y = 1.0
	p2._vel = Vector3(0, 3.0, 0)
	for i in 200:
		d.step()
		await get_tree().process_frame
		if p2.current_state_name() == &"idle":
			break
	_check(&"body_fall" in _played, "knockdown landing plays body_fall (%s)" % [_played])
	_check(&"wakeup" in _played, "getting up plays wakeup (%s)" % [_played])
	_check(not p1.is_airborne(), "p1 back on the floor")
	# The footstep budget: a fresh bucket of 2 lets two fighters stepping in
	# the same instant both sound, a third footfall right after is dropped.
	var budget := MatchSfx.new()
	add_child(budget)
	budget.setup(d, hub)
	budget.played.connect(func(id: StringName) -> void: _played.append(id))
	Tuning.sfx.footstep_max_per_second = 0.001
	Tuning.sfx.footstep_burst = 2.0
	_played.clear()
	budget._on_footstep(WalkGait.LEFT, p1)
	budget._on_footstep(WalkGait.RIGHT, p2)
	_check(_played.count(step) == 2, "two fighters stepping together both sound (%d)" % _played.count(step))
	budget._on_footstep(WalkGait.RIGHT, p1)
	_check(_played.count(step) == 2, "a footfall over the budget is dropped (%d)" % _played.count(step))
	Tuning.sfx.footstep_max_per_second = rate
	Tuning.sfx.footstep_burst = burst
