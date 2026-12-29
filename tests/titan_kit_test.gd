extends Node
## Titan's own specials (docs/roster_kits.md): Lance (a long thin shot),
## Rising colossus (flying knee, then a hammer from above), Skyline (a high
## sweeping beam), Eclipse (a lobbed ball that bursts in a ring); their
## counters, the shop's side, floor contacts and save/load round trips.
##   godot --headless res://tests/titan_kit_test.tscn

const B := InputFrame.Btn
const UNLOCKS_TMP := "user://titan_kit_test_unlocks.cfg"
const FOES: Array[StringName] = [&"brawler", &"sprite", &"bulk", &"titan"]
## How far (m) a drawn pose may sink into the floor, or a landed one float.
const FLOOR_TOLERANCE := 0.05

var _failures := 0
var _events: Array[Array] = []


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_roles_and_shop, _test_lance, _test_lance_is_long, _test_lances_land, _test_lance_guarded,
		_test_colossus_hits, _test_colossus_guarded, _test_colossus_swayed,
		_test_skyline_hits, _test_skyline_ducked, _test_skyline_never_low, _test_skyline_not_swayed,
		_test_eclipse_hits, _test_eclipse_left_and_jumped, _test_eclipse_ring_trips, _test_eclipse_through_guard,
		_test_cpu_timing, _test_cpu_links, _test_cpu_answers, _test_poses_on_the_floor, _test_round_trips,
	]
	for t in tests:
		t.call()
	print("TITAN KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


## Titan (slot 0) against `foe`, `dist` apart along z; `cpu` >= 0: the foe is
## played by the CPU at that level.
func _match(dist: float, foe: StringName = &"brawler", cpu: int = -1, seed_value: int = 42) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	_events.clear()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = seed_value
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = &"titan" if i == 0 else foe
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(p: PlayerSlotConfig) -> InputSource:
		return CpuInput.new(cpu) if p.slot == 1 and cpu >= 0 else ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	d.fighter_for_slot(0).global_position = Vector3(0.0, 0.0, dist * 0.5)
	d.fighter_for_slot(1).global_position = Vector3(0.0, 0.0, -dist * 0.5)
	for f in d.fighters:
		f.event.connect(func(kind: StringName, data: Dictionary) -> void: _events.append([kind, data]))
		f.ki = f.ki_max()
	if cpu < 0:
		_run(d, 12)
	return d


func _run(d: MatchDirector, frames: int) -> void:
	for i in frames:
		d.step()


func _count(kind: StringName) -> int:
	var n := 0
	for e in _events:
		if e[0] == kind:
			n += 1
	return n


## Hits slot 1 took (blocked: only the blocked ones; else only the clean ones).
func _hits(blocked: bool) -> int:
	var n := 0
	for e in _events:
		if e[0] == &"hit" and e[1]["slot"] == 1 and e[1]["blocked"] == blocked:
			n += 1
	return n


## Titan presses the special of stick `y` (1 super1, 0 super2, -1 ultimate),
## with the stick `x` to the side.
func _special(d: MatchDirector, y: float, x: float = 0.0) -> void:
	var s := d.sources[0] as ScriptedInput
	s.stick_at_tick(d.tick + 1, d.tick + 3, Vector2(x, y))
	s.press_at_tick(d.tick + 1, B.SPECIAL, 2)


func _press(d: MatchDirector, slot: int, btn: int, frames: int) -> void:
	(d.sources[slot] as ScriptedInput).press_at_tick(d.tick + 1, btn, frames)


func _flick(d: MatchDirector, dir: int) -> void:
	var s := d.sources[1] as ScriptedInput
	s.flick(d.tick + 1 - s.start_tick, dir)


func _shot(d: MatchDirector) -> KiBlast:
	for e in d.entities:
		if e is KiBlast and not e.sim_dead:
			return e
	return null


func _beam(d: MatchDirector) -> Beam:
	for e in d.entities:
		if e is Beam and not e.sim_dead:
			return e
	return null


## Steps until Titan is in move `id` (or `most` frames passed).
func _until_move(d: MatchDirector, id: StringName, most: int = 300) -> bool:
	for i in most:
		var m := d.fighter_for_slot(0).current_move()
		if m != null and m.id == id:
			return true
		d.step()
	return false


func _until(d: MatchDirector, cond: Callable, most: int = 200) -> bool:
	for i in most:
		if cond.call():
			return true
		d.step()
	return false


# --- data ------------------------------------------------------------------------

func _test_roles_and_shop() -> void:
	var def := CharacterRegistry.load_def(&"titan")
	_check(def.super1 == &"titan_rising_colossus" and def.super2 == &"titan_skyline"
		and def.ultimate == &"titan_eclipse", "his own specials fill the roles")
	_check(def.hit_fx == &"slash", "his hits have their own look")
	var refs := StoryBuild.all_role_moves()
	_check(refs.has("titan/titan_rising_colossus") and refs.has("titan/titan_skyline"), "the shop sells both supers")
	_check(not refs.has("titan/titan_eclipse"), "and never the ultimate")
	var taught := StoryBuild.loadout_def(CharacterRegistry.load_def(&"brawler"),
			{"super1": "titan/titan_rising_colossus"})
	_check(taught.super1 == &"titan_rising_colossus" and taught.move(&"titan_rising_colossus_hammer") != null,
		"a bought Rising colossus comes with its hammer")
	var was := StoryUnlocks.path
	StoryUnlocks.path = UNLOCKS_TMP
	var cfg := ConfigFile.new()
	cfg.set_value(StoryUnlocks.SECTION, "moves", PackedStringArray(["titan/titan_rush", "titan/titan_beam"]))
	cfg.save(UNLOCKS_TMP)
	var have := StoryUnlocks.moves()
	StoryUnlocks.clear()
	StoryUnlocks.path = was
	_check(have.has("titan/titan_rising_colossus") and have.has("titan/titan_skyline") and have.size() == 2,
		"a bought rush / beam becomes what replaced it (%s)" % str(have))


# --- Lance -------------------------------------------------------------------------

func _test_lance() -> void:
	var mine := CharacterRegistry.load_def(&"titan").move(&"titan_ki_blast")
	var his := CharacterRegistry.load_def(&"brawler").move(&"brawler_ki_blast")
	_check(mine.startup > his.startup and mine.spawn_move.travel_speed > his.spawn_move.travel_speed
		and mine.spawn_move.hitbox_radius < his.spawn_move.hitbox_radius, "slower to throw, faster and thinner in the air")


## Its whole length hits, and none of it sticks out behind the hand at first.
func _test_lance_is_long() -> void:
	var d := _match(16.0)
	_press(d, 0, B.BLAST, 2)
	_check(_until(d, func() -> bool: return _shot(d) != null), "a lance is thrown")
	var shot := _shot(d)
	var from := shot.global_position
	var behind := 0.0
	var longest := 0.0
	for i in 12:
		var hb := shot.get_active_hitboxes()[0]
		longest = maxf(longest, hb.a.distance_to(hb.b))
		behind = maxf(behind, hb.b.z - from.z)
		d.step()
	_check(is_equal_approx(longest, shot.move.hitbox_length), "%.2f m long" % longest)
	_check(behind < 0.7, "nothing of it behind his hand (%.2f m)" % behind)


func _test_lances_land() -> void:
	for foe in FOES:
		for hold: int in [2, 60]:
			var missed: Array[String] = []
			for dist: float in [1.5, 3.0, 5.0, 8.0, 12.0, 18.0]:
				var d := _match(dist, foe)
				_press(d, 0, B.BLAST, hold)
				_run(d, 130)
				if _hits(false) != 1:
					missed.append("%d at %.1f m" % [_hits(false), dist])
			_check(missed.is_empty(), "a lance held %d f finds a standing %s once %s" % [hold, foe, missed])


## Faced and guarded, it is blocked wherever its head is on the first frame it
## touches (it covers more than a thin body's radius each frame).
func _test_lance_guarded() -> void:
	for foe: StringName in [&"sprite", &"brawler"]:
		for hold: int in [2, 60]:
			var through: Array[String] = []
			for i in 24:
				var dist := 2.0 + i * 0.13
				var d := _match(dist, foe)
				_press(d, 1, B.GUARD, 200)
				_press(d, 0, B.BLAST, hold)
				_run(d, 90)
				if _hits(false) != 0 or _hits(true) != 1:
					through.append("%.2f m" % dist)
			_check(through.is_empty(), "a guard stops a lance held %d f, %s %s" % [hold, foe, through])


# --- Rising colossus -----------------------------------------------------------------

func _test_colossus_hits() -> void:
	for foe in FOES:
		var missed: Array[String] = []
		for dist: float in [1.0, 2.0, 3.0, 4.0, 4.5]:
			for rim: float in [-1.0, 0.0, 0.8]:  # (in the open, or its back to the ring's edge)
				var d := _match(dist, foe)
				if rim >= 0.0:
					var f := d.fighter_for_slot(1)
					f.global_position = Vector3(0.0, 0.0, -(d.arena_radius - f.tuning.body_radius - rim))
					d.fighter_for_slot(0).global_position = f.global_position + Vector3(0.0, 0.0, dist)
					_run(d, 6)
				_special(d, 1.0)
				_run(d, 150)
				if _hits(false) != 2 or _count(&"ground_bounce") != 1:
					missed.append("%d hits at %.1f m, rim %.1f" % [_hits(false), dist, rim])
		_check(missed.is_empty(), "knee and hammer both land on a standing %s, and it bounces %s" % [foe, missed])


func _test_colossus_guarded() -> void:
	var d := _match(3.0)
	_press(d, 1, B.GUARD, 200)
	_run(d, 4)
	_special(d, 1.0)
	_run(d, 50)
	_check(_hits(true) == 1 and _hits(false) == 0, "guarded, no hammer follows (%d blocked)" % _hits(true))
	var m := d.fighter_for_slot(0).current_move()
	_check(m != null and m.id == &"titan_rising_colossus", "and he is stuck in the knee's recovery")


func _test_colossus_swayed() -> void:
	var d := _match(3.5)
	_special(d, 1.0)
	_run(d, 12)
	_flick(d, InputFrame.Dodge.LEFT)
	_run(d, 60)
	_check(_hits(false) == 0 and _hits(true) == 0, "swayed, the knee goes by")


# --- Skyline ---------------------------------------------------------------------------

func _test_skyline_hits() -> void:
	for foe in FOES:
		var missed: Array[String] = []
		for dist: float in [1.0, 2.0, 4.0, 7.0, 11.0]:
			var d := _match(dist, foe)
			_special(d, 0.0)
			_run(d, 90)
			if _hits(false) != 1:
				missed.append("%d at %.1f m" % [_hits(false), dist])
		_check(missed.is_empty(), "Skyline hits a standing %s once %s" % [foe, missed])


## Ducked as it comes round, it passes overhead: every body, near and far.
func _test_skyline_ducked() -> void:
	for foe in FOES:
		var hit: Array[String] = []
		for dist: float in [2.0, 4.0, 8.0]:
			var d := _match(dist, foe)
			_special(d, 0.0)
			var f := d.fighter_for_slot(1)
			var ducked := false
			for i in 90:
				var b := _beam(d)
				if b != null and not ducked and absf(rad_to_deg(b._head_dir.signed_angle_to(b._dir, Vector3.UP))) \
						< rad_to_deg((b.move.hitbox_radius + f.tuning.body_radius) / dist) + 9.0:
					ducked = true
					_flick(d, InputFrame.Dodge.FORWARD)
				d.step()
			if _hits(false) + _hits(true) != 0 or not ducked:
				hit.append("%.1f m" % dist)
		_check(hit.is_empty(), "one duck lets it pass over %s %s" % [foe, hit])


## The stick picks the furnace's height, never this one's.
func _test_skyline_never_low() -> void:
	for x: float in [-1.0, 1.0]:
		for wait in 2:  # (with no stick the furnace alternates by tick)
			var d := _match(5.0)
			_run(d, wait)
			_special(d, 0.0, x)
			if not _until(d, func() -> bool: return _beam(d) != null):
				_check(false, "Skyline fires with the stick at %.0f" % x)
				continue
			var y := _beam(d).head_position().y
			_check(is_equal_approx(y, Tuning.boss.furnace_high_y), "stick %.0f: swept high (%.2f m)" % [x, y])


func _test_skyline_not_swayed() -> void:
	for dir: int in [InputFrame.Dodge.LEFT, InputFrame.Dodge.RIGHT]:
		var d := _match(5.0)
		_special(d, 0.0)
		_run(d, 5)
		_flick(d, dir)  # (as it winds up: over before the beam comes round)
		_run(d, 90)
		_check(_hits(false) == 1, "an early sway doesn't get out of its way (%d hits)" % _hits(false))


# --- Eclipse ----------------------------------------------------------------------------

func _test_eclipse_hits() -> void:
	for foe in FOES:
		var bad: Array[String] = []
		for dist: float in [1.5, 4.0, 8.0, 14.0]:
			var d := _match(dist, foe)
			var f := d.fighter_for_slot(1)
			_special(d, -1.0)
			_run(d, Tuning.fighter.ultimate_freeze_frames + 150)
			if _hits(false) != 1 or f.health <= 0.0 or _count(&"stomp") != 1:
				bad.append("%d hits, %d bursts, %.0f health at %.1f m" % [_hits(false), _count(&"stomp"), f.health, dist])
		_check(bad.is_empty(), "Eclipse lands once on a standing %s, bursts, and doesn't kill it %s" % [foe, bad])


## Off the spot, only the ring is left to deal with: a jump clears it.
func _test_eclipse_left_and_jumped() -> void:
	var d := _eclipse_away()
	var f := d.fighter_for_slot(1)
	for i in 70:
		var r := _ring(d)
		if r != null and f.global_position.distance_to(r.global_position) - r.radius < 1.4 and not f.is_airborne():
			_press(d, 1, B.JUMP, 2)
		d.step()
	_check(_hits(false) == 0 and _hits(true) == 0, "stepped off and jumped, it does nothing (%d hits)" % _hits(false))


func _test_eclipse_ring_trips() -> void:
	var d := _eclipse_away()
	_run(d, 70)
	_check(_hits(false) == 1 and _count(&"knockdown") == 1, "standing there, the ring trips them (%d hits)" % _hits(false))


## No guard holds an ultimate, however much ki is behind it.
func _test_eclipse_through_guard() -> void:
	var d := _match(7.0)
	_special(d, -1.0)
	_run(d, 20)
	_press(d, 1, B.GUARD, 300)
	_run(d, Tuning.fighter.ultimate_freeze_frames + 120)
	_check(_hits(true) == 0 and _hits(false) == 1, "a guard doesn't hold it (%d blocked, %d clean)" % [_hits(true), _hits(false)])


## An Eclipse on its way to a foe who has since moved 4 m off the spot.
func _eclipse_away() -> MatchDirector:
	var d := _match(8.0)
	_special(d, -1.0)
	_until(d, func() -> bool: return _shot(d) != null)
	d.fighter_for_slot(1).global_position += Vector3(4.0, 0.0, 0.0)
	_until(d, func() -> bool: return _ring(d) != null)
	return d


func _ring(d: MatchDirector) -> Hazard:
	for e in d.entities:
		if e is Hazard and not e.sim_dead:
			return e
	return null


# --- CPU --------------------------------------------------------------------------------

## When the CPU expects Skyline and Eclipse to touch it is when they do.
func _test_cpu_timing() -> void:
	for foe in FOES:
		var off: Array[String] = []
		for c: Array in [[0.0, 2.0], [0.0, 5.0], [0.0, 9.0], [-1.0, 2.0], [-1.0, 4.0], [-1.0, 7.0], [-1.0, 12.0]]:
			var d := _match(c[1], foe)
			var brain := CpuBrain.new(9)
			brain.me = d.fighter_for_slot(1)
			var a := d.fighter_for_slot(0)
			_special(d, c[0])
			if not _until(d, func() -> bool: return _shot(d) != null or _beam(d) != null):
				off.append("never fired")
				continue
			var want := brain._shot_frames_to(a.current_move().spawn_move, a)
			var took := 0
			while _hits(false) == 0 and took < 100:
				d.step()
				took += 1
			if absi(took - want) > 2:
				off.append("%s from %.0f m: %d f, not %d" % ["Skyline" if c[0] == 0.0 else "Eclipse", c[1], took, want])
		_check(off.is_empty(), "the CPU as %s knows when his shots arrive %s" % [foe, off])


## Skyline comes round too late to catch the hitstun of a jab.
func _test_cpu_links() -> void:
	var d := _match(1.5)
	var brain := CpuBrain.new(9)
	brain.me = d.fighter_for_slot(0)
	brain.opp = d.fighter_for_slot(1)
	var jab := brain.me.def.move(brain.me.def.light_string[0])
	_check(not brain._super_links(jab, &"titan_skyline"), "the CPU doesn't cancel a jab into Skyline")


## A strong CPU ducks Skyline and gets out of Eclipse on time.
func _test_cpu_answers() -> void:
	for c: Array in [[0.0, "Skyline", 6.0, 100, 8], [-1.0, "Eclipse", 9.0, 150, 3]]:
		var perfect := 0
		var hurt := 0
		for s in 24:
			var d := _match(c[2], &"brawler", 9, s + 1)
			_special(d, c[0])
			_run(d, c[3])
			perfect += 1 if _count(&"perfect_dodge") > 0 else 0
			hurt += 1 if _hits(false) > 0 else 0
		_check(perfect >= c[4], "a top CPU dodges %s on the frame (%d of 24, hurt %d)" % [c[1], perfect, hurt])


# --- drawing and rollback -------------------------------------------------------------

func _test_poses_on_the_floor() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	var v := FighterVisual.new()
	v.preview_def = CharacterRegistry.load_def(&"titan")
	add_child(v)
	v.snap_to_pose(FighterVisual.POSES[&"idle"])
	var floor_y := _lowest(v)
	for t: StringName in [&"lance", &"flying_knee", &"colossus_hammer", &"skyline", &"eclipse"]:
		var deepest := INF
		var deepest_u := 0.0
		for i in 61:
			var u := i * 0.05
			if t == &"colossus_hammer" and u < 1.0:
				continue  # (up on its leap)
			v.snap_to_pose(MoveTracks.sample(t, u, FighterVisual.POSES[&"idle"]))
			v.ground_feet(false)
			var y := _lowest(v) - floor_y
			if y < deepest:
				deepest = y
				deepest_u = u
		_check(deepest >= -FLOOR_TOLERANCE, "%s stays out of the floor (%.3f m at u %.2f)" % [t, deepest, deepest_u])
		v.snap_to_pose(MoveTracks.sample(t, 2.5, FighterVisual.POSES[&"idle"]))
		v.ground_feet(false)
		var stand := _lowest(v) - floor_y
		_check(absf(stand) <= FLOOR_TOLERANCE, "%s ends standing on it (%.3f m)" % [t, stand])


static func _lowest(v: FighterVisual) -> float:
	var all := PackedInt32Array()
	for i in v._rig.size():
		all.append(i)
	var lo := INF
	for p in FighterModel.posed_points(v._skeleton, all):
		lo = minf(lo, p.y)
	return lo


func _test_round_trips() -> void:
	for c: Array in [["with a lance out", NAN, 14.0, func(d: MatchDirector) -> bool: return _shot(d) != null, 3],
			["in the hammer's leap", 1.0, 3.0, func(d: MatchDirector) -> bool:
				return d.fighter_for_slot(0).is_airborne(), 4],
			["mid-sweep", 0.0, 6.0, func(d: MatchDirector) -> bool: return _beam(d) != null, 9],
			["with the ball in the air", -1.0, 9.0, func(d: MatchDirector) -> bool: return _shot(d) != null, 15],
			["with its ring running", -1.0, 9.0, func(d: MatchDirector) -> bool: return _ring(d) != null, 6]]:
		var d := _match(c[2])
		if is_nan(c[1]):
			_press(d, 0, B.BLAST, 2)
		else:
			_special(d, c[1])
		if not _check(_until(d, (c[3] as Callable).bind(d), 300), "reached: %s" % c[0]):
			continue
		_run(d, c[4])
		var snap := d.save_state().duplicate(true)
		_run(d, 70)
		var a := StateHash.of(d)
		d = _match(c[2])  # a fresh match: nothing left over hides a missing key
		d.load_state(snap.duplicate(true))
		_run(d, 70)
		_check(a == StateHash.of(d), "save/load round trip %s" % c[0])
