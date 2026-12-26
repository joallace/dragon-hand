extends Node
## Sprite's own specials (docs/roster_kits.md): Twin darts (two curving
## shots), Pinball (three dash-throughs, each only after a hit), Fireflies
## (five homing orbs), Blink barrage (four teleport strikes and a drop kick);
## their counters, the shop's side, floor contacts and save/load round trips.
##   godot --headless res://tests/sprite_kit_test.tscn

const B := InputFrame.Btn
const UNLOCKS_TMP := "user://sprite_kit_test_unlocks.cfg"
## How far (m) a drawn pose may sink into the floor, or a landed one float.
const FLOOR_TOLERANCE := 0.05

var _failures := 0
var _events: Array[Array] = []


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_roles_and_shop, _test_twin_darts, _test_shots_converge,
		_test_pinball_hits, _test_pinball_at_the_rim, _test_pinball_guarded, _test_pinball_swayed,
		_test_fireflies, _test_fireflies_shot_down, _test_barrage_hits, _test_barrage_dodged,
		_test_poses_on_the_floor, _test_round_trips,
	]
	for t in tests:
		t.call()
	print("SPRITE KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(dist: float, foe: StringName = &"brawler") -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	_events.clear()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 42
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = &"sprite" if i == 0 else foe
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	d.fighter_for_slot(0).global_position = Vector3(0.0, 0.0, dist * 0.5)
	d.fighter_for_slot(1).global_position = Vector3(0.0, 0.0, -dist * 0.5)
	for f in d.fighters:
		f.event.connect(func(kind: StringName, data: Dictionary) -> void: _events.append([kind, data]))
		f.ki = f.ki_max()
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


## Sprite presses the special of stick `y` (1 super1, 0 super2, -1 ultimate).
func _special(d: MatchDirector, y: float) -> void:
	var s := d.sources[0] as ScriptedInput
	s.stick_at_tick(d.tick + 1, d.tick + 3, Vector2(0, y))
	s.press_at_tick(d.tick + 1, B.SPECIAL, 2)


func _press(d: MatchDirector, slot: int, btn: int, frames: int) -> void:
	(d.sources[slot] as ScriptedInput).press_at_tick(d.tick + 1, btn, frames)


func _shots(d: MatchDirector, slot: int) -> Array[KiBlast]:
	var out: Array[KiBlast] = []
	for e in d.entities:
		if e is KiBlast and not e.sim_dead and (e as KiBlast).caster.slot == slot:
			out.append(e)
	return out


## Steps until Sprite is in move `id` (or `most` frames passed).
func _until_move(d: MatchDirector, id: StringName, most: int = 300) -> bool:
	for i in most:
		var m := d.fighter_for_slot(0).current_move()
		if m != null and m.id == id:
			return true
		d.step()
	return false


# --- data ------------------------------------------------------------------------

func _test_roles_and_shop() -> void:
	var def := CharacterRegistry.load_def(&"sprite")
	_check(def.super1 == &"sprite_pinball" and def.super2 == &"sprite_fireflies"
		and def.ultimate == &"sprite_blink_barrage", "its own specials fill the roles")
	_check(def.hit_fx == &"star", "its hits have their own look")
	var refs := StoryBuild.all_role_moves()
	_check(refs.has("sprite/sprite_pinball") and refs.has("sprite/sprite_fireflies"), "the shop sells both supers")
	_check(not refs.has("sprite/sprite_blink_barrage"), "and never the ultimate")
	var taught := StoryBuild.loadout_def(CharacterRegistry.load_def(&"brawler"), {"super1": "sprite/sprite_pinball"})
	_check(taught.super1 == &"sprite_pinball" and taught.move(&"sprite_pinball_3") != null,
		"a bought Pinball comes with all three passes")
	var was := StoryUnlocks.path
	StoryUnlocks.path = UNLOCKS_TMP
	var cfg := ConfigFile.new()
	cfg.set_value(StoryUnlocks.SECTION, "moves", PackedStringArray(["sprite/sprite_rush", "sprite/sprite_beam"]))
	cfg.save(UNLOCKS_TMP)
	var have := StoryUnlocks.moves()
	StoryUnlocks.clear()
	StoryUnlocks.path = was
	_check(have.has("sprite/sprite_pinball") and have.has("sprite/sprite_fireflies") and have.size() == 2,
		"a bought rush / beam becomes what replaced it (%s)" % str(have))


# --- Twin darts --------------------------------------------------------------------

func _test_twin_darts() -> void:
	var d := _match(7.0)
	_press(d, 0, B.BLAST, 2)
	var most := 0
	var wide := 0.0
	for i in 60:
		d.step()
		var shots := _shots(d, 0)
		most = maxi(most, shots.size())
		for s in shots:
			wide = maxf(wide, absf(s.global_position.x))
	_check(most == 2, "two darts (%d)" % most)
	_check(wide > 0.4, "thrown wide (%.2f m)" % wide)
	_check(_hits(false) == 2, "and both curve into a foe who stands there (%d)" % _hits(false))


## Tapped, charged and Fireflies: every shot finds a foe who stands still, at
## any distance, on a thin body or a wide one. (Point blank the outermost
## fireflies swing past: they are let go nearly sideways.)
func _test_shots_converge() -> void:
	for foe: StringName in [&"brawler", &"sprite", &"bulk"]:
		for c: Array in [["darts", 2, 2], ["charged darts", 60, 2], ["fireflies", 0, 5]]:
			var missed: Array[String] = []
			for dist: float in [1.5, 2.5, 3.5, 4.5, 5.5, 7.0, 9.0]:
				if c[2] == 5 and dist < 2.0:
					continue
				var d := _match(dist, foe)
				if c[1] > 0:
					_press(d, 0, B.BLAST, c[1])
				else:
					_special(d, 0.0)
				_run(d, 130 if c[1] > 0 else 260)
				if _hits(false) != c[2]:
					missed.append("%d at %.1f m" % [_hits(false), dist])
			_check(missed.is_empty(), "all %d %s hit a standing %s %s" % [c[2], c[0], foe, missed])


# --- Pinball -----------------------------------------------------------------------

## A foe with its back to the ring's edge is still in the way.
func _test_pinball_at_the_rim() -> void:
	for foe: StringName in [&"sprite", &"brawler"]:
		var missed: Array[String] = []
		for off: float in [0.0, 0.8]:
			for deg: float in [0.0, 25.0, 50.0]:
				for dist: float in [4.0, 7.0]:
					var d := _match(5.0, foe)
					var f := d.fighter_for_slot(1)
					f.global_position = Vector3(d.arena_radius - f.tuning.body_radius - off, 0.0, 0.0)
					d.fighter_for_slot(0).global_position = f.global_position \
						+ Vector3(-dist, 0.0, 0.0).rotated(Vector3.UP, deg_to_rad(deg))
					_run(d, 20)
					_special(d, 1.0)
					_run(d, 110)
					if _hits(false) != 3:
						missed.append("%d hits: %.1f m off, %.0f deg, from %.0f m" % [_hits(false), off, deg, dist])
		_check(missed.is_empty(), "Pinball lands all three on a %s at the ring's edge %s" % [foe, missed])


func _test_pinball_hits() -> void:
	var d := _match(5.0)
	_special(d, 1.0)
	_run(d, 110)
	_check(_hits(false) == 3 and _count(&"dash_through") == 3, "Pinball goes through three times (%d hits)" % _hits(false))
	_check(_count(&"knockdown") == 1, "and only the last pass blows away")


func _test_pinball_guarded() -> void:
	var d := _match(5.0)
	_press(d, 1, B.GUARD, 120)
	_run(d, 4)
	_special(d, 1.0)
	_run(d, 32)
	_check(_hits(true) == 1 and _count(&"dash_through") == 1, "guarded, there is no second pass (%d)" % _hits(true))
	var f := d.fighter_for_slot(0)
	_check(f.current_move() != null and f.current_move().id == &"sprite_pinball", "and it is stuck in its recovery")


func _test_pinball_swayed() -> void:
	var d := _match(5.0)
	_special(d, 1.0)
	_run(d, 7)
	(d.sources[1] as ScriptedInput).flick(d.tick + 4 - (d.sources[1] as ScriptedInput).start_tick, InputFrame.Dodge.LEFT)
	_run(d, 60)
	_check(_hits(false) == 0 and _count(&"dash_through") == 1, "swayed, it flies past once (%d hits)" % _hits(false))


# --- Fireflies ----------------------------------------------------------------------

func _test_fireflies() -> void:
	var d := _match(8.0)
	_special(d, 0.0)
	var most := 0
	for i in 40:
		d.step()
		most = maxi(most, _shots(d, 0).size())
	_check(most == 5, "five fireflies (%d)" % most)
	_check(_hits(false) == 0, "slow enough to see coming")
	_run(d, 230)
	_check(_hits(false) >= 4, "that find whoever stands still (%d)" % _hits(false))
	_check(_shots(d, 0).is_empty(), "and burn out")


func _test_fireflies_shot_down() -> void:
	var d := _match(10.0)
	_special(d, 0.0)
	while _shots(d, 0).size() < 5 and d.tick < 2000:
		d.step()
	_press(d, 1, B.BLAST, 2)
	_run(d, 45)
	_check(_shots(d, 0).size() == 4 and _hits(false) == 0, "an ordinary blast puts one out (%d left)" % _shots(d, 0).size())


# --- Blink barrage -------------------------------------------------------------------

func _test_barrage_hits() -> void:
	var d := _match(6.0)
	var foe := d.fighter_for_slot(1)
	_special(d, -1.0)
	_run(d, Tuning.fighter.ultimate_freeze_frames + 170)
	_check(_hits(false) == 5 and _count(&"blink") == 4, "four blink strikes and the drop kick land (%d hits)" % _hits(false))
	_check(_count(&"knockdown") == 1 and _count(&"ground_bounce") == 1, "the kick bounces them off the floor")
	_check(foe.health > 0.0, "and it doesn't kill from full health")
	_check(is_zero_approx(d.fighter_for_slot(0).global_position.y), "Sprite ends on the floor")


func _test_barrage_dodged() -> void:
	var d := _match(6.0)
	_special(d, -1.0)
	while _count(&"reappear") == 0 and d.tick < 2000:
		d.step()
	var s := d.sources[1] as ScriptedInput
	s.flick(d.tick + 3 - s.start_tick, InputFrame.Dodge.LEFT)
	_run(d, 60)
	_check(_hits(false) == 0 and _count(&"blink") == 1, "the first strike dodged, nothing follows (%d hits)" % _hits(false))


# --- drawing and rollback -------------------------------------------------------------

func _test_poses_on_the_floor() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	var v := FighterVisual.new()
	v.preview_def = CharacterRegistry.load_def(&"sprite")
	add_child(v)
	v.snap_to_pose(FighterVisual.POSES[&"idle"])
	var floor_y := _lowest(v)
	for c: Array in [[&"pinball", 0.0], [&"drop_kick", 1.0]]:
		var deepest := INF
		var deepest_u := 0.0
		for i in 61:
			var u := i * 0.05
			if u < c[1]:
				continue
			v.snap_to_pose(MoveTracks.sample(c[0], u, FighterVisual.POSES[&"idle"]))
			v.ground_feet(false)
			var y := _lowest(v) - floor_y
			if y < deepest:
				deepest = y
				deepest_u = u
		_check(deepest >= -FLOOR_TOLERANCE, "%s stays out of the floor (%.3f m at u %.2f)" % [c[0], deepest, deepest_u])
	v.snap_to_pose(MoveTracks.sample(&"drop_kick", 2.0, FighterVisual.POSES[&"idle"]))
	v.ground_feet(false)
	var stand := _lowest(v) - floor_y
	_check(absf(stand) <= FLOOR_TOLERANCE, "landed from the drop kick it stands on the floor (%.3f m)" % stand)


static func _lowest(v: FighterVisual) -> float:
	var all := PackedInt32Array()
	for i in v._rig.size():
		all.append(i)
	var lo := INF
	for p in FighterModel.posed_points(v._skeleton, all):
		lo = minf(lo, p.y)
	return lo


func _test_round_trips() -> void:
	for c: Array in [["mid-pass of Pinball 2", 1.0, 5.0, &"sprite_pinball_2", 12],
			["with fireflies out", 0.0, 8.0, &"sprite_fireflies", 45],
			["gone in the first blink", -1.0, 6.0, &"sprite_blink_barrage", -1],
			["between blinks", -1.0, 6.0, &"sprite_blink_barrage_3", 10],
			["in the drop kick's leap", -1.0, 6.0, &"sprite_blink_barrage_drop", 14]]:
		var d := _match(c[2])
		_special(d, c[1])
		if not _check(_until_move(d, c[3]), "%s comes out" % c[3]):
			continue
		_run(d, maxi(c[4], 0))
		if c[4] < 0:  # once it is gone (past the ultimate's freeze)
			for i in 90:
				if d.fighter_for_slot(0).is_vanished():
					break
				d.step()
			_check(d.fighter_for_slot(0).is_vanished(), "vanished at the snapshot")
		var snap := d.save_state().duplicate(true)
		_run(d, 70)
		var a := StateHash.of(d)
		d = _match(c[2])  # a fresh match: nothing left over hides a missing key
		d.load_state(snap.duplicate(true))
		_run(d, 70)
		_check(a == StateHash.of(d), "save/load round trip %s" % c[0])
