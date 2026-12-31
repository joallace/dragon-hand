extends Node
## The Dragon Emperor's blade (docs/SPEC_story.md §10.3): nothing but the
## right dodge stops it. Every blade move against every dodge, guard pose and
## a guard press on the hit, through the sim; that its wind-up looks like what
## it is (the drawn blade: level and out to the side for a swing, straight up
## for a chop); and that the CPU answers each with the right dodge.
##   godot --headless res://tests/emperor_blade_test.tscn [-- probe=1 | part=dodges]
## part= runs one group (data, dodges, guard, string, cpu, armor, ground, wind_up, taunt);
## probe=1 only prints the drawn blade's pitch / yaw / height, to tune poses.

const EMPEROR := &"dragon_emperor"
const DT := 1.0 / 60.0
const D := InputFrame.Dodge
const SWINGS: Array[StringName] = [&"dragon_emperor_cut1", &"dragon_emperor_cut2", &"dragon_emperor_level",
	&"dragon_emperor_reap", &"dragon_emperor_shove_cut", &"dragon_emperor_triumph", &"dragon_emperor_triumph_2"]
const CHOPS: Array[StringName] = [&"dragon_emperor_cut3", &"dragon_emperor_cleave", &"dragon_emperor_triumph_3"]
const THRUST := &"dragon_emperor_thrust"
const FALL := &"dragon_emperor_heavens_fall"
const DODGES := {D.FORWARD: "duck", D.BACK: "backflip", D.LEFT: "sway left", D.RIGHT: "sway right"}
## A dodge pressed this many frames before the blade lands beats it. (Before
## the perfect-dodge frames run out, and well after.)
const LEADS: Array[int] = [2, 6]
## Nearer than two bodies can stand (m): they are pushed apart to touching.
const HUG := 1.2
## Least time from the start of a blade move to its hit, and from the tell.
const MIN_STARTUP := 22
const MIN_TELL := 12
## A swing's hold: at most this far off level, at least this far round to a
## side (deg, 0 = at you, 180 = hidden behind him). A chop's: at least this steep.
const LEVEL_PITCH := 22.0
const SIDE_YAW := Vector2(55.0, 125.0)
const UPRIGHT_PITCH := 62.0
## The drawn blade as it crosses in front: within this of the hitbox's height (m).
const CROSS_HEIGHT := 0.4
## His taunt ends with the blade on you: its point at most this far off his
## middle, between these heights (m).
const TAUNT_ASIDE := 0.25
const TAUNT_POINT_HEIGHT := Vector2(0.9, 1.6)

var _failures := 0


func _ready() -> void:
	SmoothedVisual.enabled = false
	if "probe=1" in OS.get_cmdline_user_args():
		for id in SWINGS + CHOPS + ([THRUST] as Array[StringName]):
			_probe(id)
		get_tree().quit()
		return
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("part="):
			part = a.trim_prefix("part=")
	var tests := {"data": _test_data, "dodges": _test_dodges, "guard": _test_guard, "string": _test_string,
		"cpu": _test_cpu_answers, "armor": _test_armor, "ground": _test_stands_ground, "wind_up": _test_wind_up,
		"taunt": _test_taunt}
	for t: String in tests:
		if part in ["", t]:
			(tests[t] as Callable).call()
	print("EMPEROR BLADE TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(dist: float, foe_id: StringName = &"brawler", cpu := -1) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 42
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = EMPEROR if i == 0 else foe_id
		if i == 1 and cpu >= 0:
			p.input_kind = PlayerSlotConfig.InputKind.CPU
			p.cpu_level = cpu
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(p: PlayerSlotConfig) -> InputSource:
		return CpuInput.new(p.cpu_level) if p.input_kind == PlayerSlotConfig.InputKind.CPU else ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in 2:
		var at := Vector3(0, 0, dist * (0.5 if i == 0 else -0.5))
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-at), at))
	d.step()
	return d


## The victim's dodge flick, read on the next tick.
func _flick(d: MatchDirector, dir: int) -> void:
	var src := d.sources[1] as ScriptedInput
	src.flick(d.tick + 1 - src.start_tick, dir as InputFrame.Dodge)


func _move(id: StringName) -> MoveData:
	return CharacterRegistry.load_def(EMPEROR).move(id)


## Damage a `foe` standing `dist` off takes from `id`, doing `dodge` `lead`
## frames before it lands (its follow-ups are kept from starting).
## `lands`: the frame it hits on, when known (_contact_frame).
func _hurt_by(id: StringName, dodge: int, lead: int, dist := 3.4, foe_id: StringName = &"brawler", lands := -1) -> float:
	var d := _match(dist, foe_id)
	var f := d.fighters[0]
	var foe := d.fighters[1]
	f._start_move_id(id)
	var m := f.current_move()
	var before := foe.health
	# The frame a swing passes straight ahead, else its first active one.
	if lands < 0:
		lands = m.startup
		if m.swing_deg != Vector2.ZERO:
			lands += int(m.swing_deg.x / (m.swing_deg.x - m.swing_deg.y) * m.active)
	for i in m.total() + 20:
		if f.current_move() != m:
			break
		if f.state_frame() == lands - lead and foe.current_state_name() == &"idle":
			_flick(d, dodge)
		d.step()
	return before - foe.health


## The frame of `id` that hits a `foe` who does nothing. (Up close the blade's
## breadth meets a body well before it points at them.)
func _contact_frame(id: StringName, dist: float, foe_id: StringName) -> int:
	var d := _match(dist, foe_id)
	var f := d.fighters[0]
	var before := d.fighters[1].health
	f._start_move_id(id)
	for i in f.current_move().total():
		d.step()
		if d.fighters[1].health < before:
			return f.state_frame()
	return -1


func _test_data() -> void:
	for id: StringName in SWINGS + CHOPS + ([THRUST, FALL] as Array[StringName]):
		var m := _move(id)
		_check(m.is_unblockable and not m.z_counterable and m.dodge_answers != 0, "%s: dodge only" % id)
		var tell := m.startup - m.tell_frame(Tuning.boss.blade_tell_lead_frames)
		_check(m.startup >= MIN_STARTUP and tell >= MIN_TELL, "%s: time to read it (%d frames, %d from the tell)" % [id, m.startup, tell])
	for id in SWINGS:
		var m := _move(id)
		for c in CharacterRegistry.ids():
			var t := _match(3.4, c).fighters[1].tuning
			_check(m.hitbox_offset.y - m.hitbox_radius > t.duck_height and m.hitbox_offset.y - m.hitbox_radius < t.body_height,
					"%s passes over %s's duck, not over it standing" % [id, c])


func _test_dodges() -> void:
	for id: StringName in SWINGS + CHOPS + ([THRUST] as Array[StringName]):
		var swing := id in SWINGS
		_check(_hurt_by(id, D.NONE, 0) > 0.0, "%s hits someone standing there" % id)
		for dodge: int in DODGES:
			var right := (dodge == D.FORWARD or dodge == D.BACK) == swing
			for lead in LEADS:
				var hurt := _hurt_by(id, dodge, lead)
				_check((hurt == 0.0) == right, "%s, %s %d frames before: %s (%.0f)" % [id, DODGES[dodge], lead,
						"clear" if right else "caught", hurt])
	# Pressed against him too: the right dodge is the way out, for every body.
	for foe: StringName in CharacterRegistry.ids():
		var bad := []
		for id: StringName in SWINGS + CHOPS + ([THRUST] as Array[StringName]):
			var lands := _contact_frame(id, HUG, foe)
			if not _check(lands >= 0, "%s hits %s hugging him" % [id, foe]):
				continue
			for dodge: int in DODGES:
				var right := (dodge == D.FORWARD or dodge == D.BACK) == (id in SWINGS)
				for lead in LEADS:
					if (_hurt_by(id, dodge, lead, HUG, foe, lands) == 0.0) != right:
						bad.append("%s/%s/%d" % [id, DODGES[dodge], lead])
		_check(bad.is_empty(), "%s hugging him: only the right dodge clears the blade %s" % [foe, bad])
	# The wrong dodge is no way out for any body (Sprite ducks lowest).
	for foe: StringName in CharacterRegistry.ids():
		var out := []
		for id: StringName in CHOPS + ([THRUST] as Array[StringName]):
			for lead in LEADS:
				if _hurt_by(id, D.FORWARD, lead, 3.4, foe) == 0.0:
					out.append("%s/%d" % [id, lead])
		_check(out.is_empty(), "%s ducks under nothing that comes straight %s" % [foe, out])
	# Swayed a reaction after the cue, Heaven's fall misses.
	_check(_hurt_by(FALL, D.LEFT, 4, 5.0) < _move(FALL).damage * 0.8, "Heaven's fall: its cue leaves time to sway")
	# The biggest and the smallest body.
	for foe: StringName in [&"bulk", &"sprite"]:
		_check(_hurt_by(&"dragon_emperor_level", D.FORWARD, 4, 3.4, foe) == 0.0
				and _hurt_by(&"dragon_emperor_cleave", D.RIGHT, 4, 3.4, foe) == 0.0, "%s gets out of both too" % foe)
	# Heaven's fall: he lands on you; the ring after it takes any dodge or a jump.
	var hit := {}
	for dodge: int in DODGES:
		hit[dodge] = _hurt_by(FALL, dodge, 3, 5.0) >= _move(FALL).damage * 0.8
	_check(hit[D.FORWARD] and hit[D.BACK] and not hit[D.LEFT] and not hit[D.RIGHT], "Heaven's fall is swayed %s" % [hit])


func _test_guard() -> void:
	for id: StringName in SWINGS + CHOPS + ([THRUST] as Array[StringName]):
		var m := _move(id)
		for y: float in [0.0, 1.0, -1.0]:
			var d := _match(3.4)
			var foe := d.fighters[1]
			foe.ki = foe.ki_max()
			var src := d.sources[1] as ScriptedInput
			src.stick_at_tick(d.tick + 1, d.tick + 1 + m.total(), Vector2(0, y))
			src.press_at_tick(d.tick + 1, InputFrame.Btn.GUARD, m.total())
			_run(d, 10)
			var before := foe.health
			d.fighters[0]._start_move_id(id)
			_run(d, m.startup + m.active + 14)
			_check(before - foe.health >= m.damage * 0.8, "%s goes through a guard (stick %.0f: %.1f)" % [id, y, before - foe.health])
		# A guard press right on it: no vanish either.
		var d2 := _match(3.4)
		var foe2 := d2.fighters[1]
		foe2.ki = foe2.ki_max()
		d2.fighters[0]._start_move_id(id)
		var before2 := foe2.health
		_run(d2, m.startup - 2)
		(d2.sources[1] as ScriptedInput).press_at_tick(d2.tick + 1, InputFrame.Btn.GUARD, 8)
		_run(d2, m.active + 16)
		_check(foe2.health < before2, "%s isn't vanished from" % id)


## The whole light string, dodged: two ducks and a sway. Hit by its first
## cut, there is time to dodge the next.
func _test_string() -> void:
	for open in 2:
		var d := _match(3.4)
		var f := d.fighters[0]
		var foe := d.fighters[1]
		f._start_move_id(SWINGS[0])
		var seen := {}
		var hits := [0]
		foe.event.connect(func(kind: StringName, _data: Dictionary) -> void: hits[0] += int(kind == &"hit"))
		for i in 260:
			var m := f.current_move()
			if m != null:
				seen[m.id] = true
				if i % 3 == 0:
					(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, InputFrame.Btn.LIGHT, 1)
				var skip := open == 1 and m.id == SWINGS[0]
				if not skip and f.state_frame() == m.startup - 3:
					_flick(d, D.FORWARD if m.id in SWINGS else D.LEFT)
			if m == null and seen.size() > 2:
				break
			d.step()
		var want := 0 if open == 0 else 1
		_check(hits[0] == want, "the string, %s: hit %d times (saw %s)" % ["dodged from the start" if open == 0 else "hit by its first cut", hits[0], seen.keys()])


func _test_cpu_answers() -> void:
	var d := _match(3.4, &"brawler", 7)
	var brain := (d.sources[1] as CpuInput).brain
	brain.cfg = brain.cfg.duplicate()
	brain.cfg.smart_dodge_chance = Vector2.ONE
	for id: StringName in SWINGS + CHOPS + ([THRUST, FALL] as Array[StringName]):
		var m := _move(id)
		_check(m.dodged_by(brain._dodge_for(m)), "the CPU knows the dodge for %s" % id)
	# A learned opener it can't block: it never reads it with a guard.
	var foe := d.fighters[0]
	var guards := 0
	var reads := 0
	brain.cfg.habit_read_chance = Vector2.ONE
	brain.cfg.habit_guard_weight = 1000.0
	for i in 60:
		brain._habit_move = SWINGS[0]
		brain._habit_heat = 1.0
		brain._habit_delay = 6
		brain._opp_attack_end = brain._clock
		brain._read_until = 0
		brain._read_hit_at = -1
		brain._opp_seen_state = foe.state
		if brain._read_habit():
			reads += 1
			guards += int(brain._plan.any(func(p: PackedInt32Array) -> bool: return p[2] == InputFrame.Btn.GUARD))
		d.fighters[1]._enter(Fighter.State.IDLE)
	_check(reads > 0 and guards == 0, "nor guards it out of habit (%d reads, %d guards)" % [reads, guards])


## Blows of any weight don't stop a swing, and take half their damage.
func _test_armor() -> void:
	for id: StringName in SWINGS + CHOPS + ([THRUST] as Array[StringName]):
		var stopped := []
		for blow: StringName in [&"brawler_jab1", &"brawler_finisher", &"brawler_sweep"]:
			var d := _match(1.5)
			var f := d.fighters[0]
			f._start_move_id(id)
			var before := f.health
			var foe := d.fighters[1]
			foe._start_move_id(blow)
			var full := foe.current_move().damage
			var hit := false
			for i in _move(id).startup - 1:
				d.step()
				if f.health < before and not hit:
					hit = true
					if before - f.health > full * f.tuning.armor_damage_ratio + 0.01:
						stopped.append("%s full damage" % blow)
			if not hit or f.current_move() == null or f.current_move().id != id:
				stopped.append(blow)
		_check(stopped.is_empty(), "%s goes through blows %s" % [id, stopped])


## Jab him without pause: he stops flinching, shoves and cuts. The cut hits
## who keeps swinging or runs back in; every body can duck or flip it.
func _test_stands_ground() -> void:
	for foe_id: StringName in CharacterRegistry.ids():
		for dodge: int in [-1, D.FORWARD, D.BACK]:
			var d := _match(1.5, foe_id)
			var f := d.fighters[0]
			var foe := d.fighters[1]
			var src := d.sources[1] as ScriptedInput
			var seen := {"stood": -1, "tell": -1, "hits": 0, "cut": false}
			f.event.connect(func(kind: StringName, data: Dictionary) -> void:
				if kind == &"stand_ground":
					seen["stood"] = seen["hits"]
				elif kind == &"blade_tell":
					seen["tell"] = d.tick
				elif kind == &"hit" and data["attacker_slot"] == 1:
					seen["hits"] += 1)
			foe.event.connect(func(kind: StringName, data: Dictionary) -> void:
				if kind == &"hit" and f.current_move() != null and f.current_move().id == &"dragon_emperor_shove_cut":
					seen["cut"] = true)
			for i in 400:
				var now := d.tick - src.start_tick
				if seen["stood"] < 0 or dodge < 0:
					if i % 6 == 0:
						src.press_at_tick(now + 1, InputFrame.Btn.LIGHT, 2)
					src.stick_at_tick(now + 1, now + 2, Vector2(0.0, 1.0))
				elif seen["tell"] >= 0 and d.tick == seen["tell"] + 9:
					_flick(d, dodge)
				d.step()
				if seen["tell"] >= 0 and d.tick > seen["tell"] + 40:
					break
			var how: String = "keeps swinging" if dodge < 0 else DODGES[dodge]
			_check(seen["stood"] >= 0 and seen["tell"] >= 0 and seen["cut"] == (dodge < 0),
				"%s beats on him, then %s: %s (%s)" % [foe_id, how, "cut" if dodge < 0 else "safe", seen])
	# A cut dodged buys more blows, a perfect dodge too; one away from it doesn't.
	for c: Array in [[3.4, 6, true], [3.4, 1, true], [9.0, 6, false]]:
		var dm := _match(c[0])
		var em := dm.fighters[0]
		em._start_move_id(SWINGS[0])
		for i in 60:
			if em.state_frame() == _move(SWINGS[0]).startup - int(c[1]):
				_flick(dm, D.FORWARD)
			dm.step()
			if em._beaten_hits < 0 or em.current_state_name() == &"idle":
				break
		_check((em._beaten_hits < 0) == c[2], "ducked %d frames ahead at %.1f m: credit %s" % [c[1], c[0], c[2]])
	# Tanked damage still brings on his next form.
	var dp := _match(1.5)
	var ep := dp.fighters[0]
	ep.health = ep.tuning.max_health * 0.551
	ep._start_move_id(SWINGS[0])
	dp.fighters[1]._start_move_id(&"brawler_finisher")
	_run(dp, 20)
	_check(ep.boss_phase == 1, "a tanked blow over the threshold changes his form")
	# Rollback: the count survives a save and load.
	var d := _match(1.5)
	var f := d.fighters[0]
	f._beaten_hits = -3
	f._beaten_frames = 41
	var s := f.save_state()
	f._beaten_hits = 0
	f._beaten_frames = 0
	f.load_state(s)
	_check(f._beaten_hits == -3 and f._beaten_frames == 41, "the count is saved and loaded")


func _run(d: MatchDirector, frames: int) -> void:
	for i in frames:
		d.step()


## [pitch (deg up), yaw (deg from his front, + = his right), middle's height
## (m)] of the drawn blade on every frame of `id`.
func _blade_through(id: StringName) -> Array[Vector3]:
	var d := _match(9.0)
	var f := d.fighters[0]
	var v := f.get_node(^"Visual") as FighterVisual
	v.set_process(false)
	v.set_physics_process(false)
	v.snap()
	for i in 40:
		_draw(d, v)
	f._start_move_id(id)
	var m := f.current_move()
	var out: Array[Vector3] = []
	while f.current_move() == m and f.state_frame() < m.total() - 1:
		_draw(d, v)
		var line := v.blade_line()
		var way := f.global_basis.inverse() * (line[1] - line[0]).normalized()
		out.append(Vector3(rad_to_deg(asin(clampf(way.y, -1.0, 1.0))), rad_to_deg(atan2(way.x, -way.z)), (line[0].y + line[1].y) * 0.5))
	return out


func _draw(d: MatchDirector, v: FighterVisual) -> void:
	d.step()
	v.record()
	v._process(DT)


func _probe(id: StringName) -> void:
	var m := _move(id)
	var b := _blade_through(id)
	var s := ""
	for i in range(0, b.size(), 3):
		s += "%s%d:%d/%d/%.1f " % ["*" if m.is_active_frame(i + 1) else "", i + 1, b[i].x, b[i].y, b[i].z]
	print("BLADE %s startup %d (frame:pitch/yaw/height)\n  %s" % [id, m.startup, s])


func _test_wind_up() -> void:
	for id: StringName in SWINGS + CHOPS:
		var m := _move(id)
		var b := _blade_through(id)
		var bad := ""
		# From halfway through the wind-up until just before it comes.
		for i in range(m.startup / 2, m.startup - 5):
			var ok := b[i].x >= UPRIGHT_PITCH
			if id in SWINGS:
				ok = absf(b[i].x) <= LEVEL_PITCH and absf(b[i].y) >= SIDE_YAW.x and absf(b[i].y) <= SIDE_YAW.y
			if not ok:
				bad += "%d:%d/%d " % [i + 1, b[i].x, b[i].y]
		_check(bad == "", "%s: the wind-up shows what is coming %s" % [id, bad])
		if id in SWINGS:
			var side := signf(b[m.startup - 6].y)
			_check(side == signf(m.swing_deg.x), "%s comes from the side it is held on" % id)
			var off := 9.0
			for i in range(m.startup - 1, m.startup + m.active + 1):
				if absf(b[i].y) < 60.0:
					off = minf(off, absf(b[i].z - m.hitbox_offset.y))
			_check(off <= CROSS_HEIGHT, "%s: drawn where it hits (%.2f m off)" % [id, off])


## Each form taunts its own way; the greatsword leaves his shoulder from where
## he carries it, never goes through the floor and ends pointing at you.
func _test_taunt() -> void:
	var keys := {}
	for id: StringName in CharacterRegistry.BOSS_IDS:
		keys[StateTracks.key_for(&"taunt", &"", Fighter.DodgeKind.DODGE, id)] = true
	_check(keys.size() == CharacterRegistry.BOSS_IDS.size() and not keys.has(&"taunt"),
		"a taunt of its own per form (%s)" % [keys.keys()])
	var v := FighterVisual.new()
	v.preview_def = CharacterRegistry.load_def(EMPEROR)
	add_child(v)
	var tuning := v.preview_def.build_tuning(Tuning.fighter)
	var key := StateTracks.key_for(&"taunt", &"", Fighter.DodgeKind.DODGE, EMPEROR)
	v.snap_to_pose(v.stance_pose())
	var carried := v.blade_line()[1]
	v._reset_springs(FighterVisual.complete_pose(v.stance_pose()))
	v.preview_play_track(key)
	v._preview_process(DT)
	_check(v.blade_line()[1].distance_to(carried) < 0.1, "it starts from his own stance (%.2f m off)"
		% v.blade_line()[1].distance_to(carried))
	var low := INF
	for frame in StateTracks.frames_of(key, tuning) + 1:
		v.snap_to_pose(StateTracks.sample(key, frame, tuning, v.stance_pose()))
		for p in v.blade_line():
			low = minf(low, p.y)
	_check(low > 0.5, "the blade stays clear of the floor (lowest %.2f m)" % low)
	var line := v.blade_line()
	_check(absf(line[1].x) < TAUNT_ASIDE and line[1].z < line[0].z - 2.0
		and line[1].y > TAUNT_POINT_HEIGHT.x and line[1].y < TAUNT_POINT_HEIGHT.y,
		"it ends with the point on you (%s)" % line[1])
	v.queue_free()
