extends Node
## Bulk's own specials (docs/roster_kits.md): Belly burst (a fat, short-lived
## ki blast that swallows ordinary ones), Steamroller (armoured charge),
## Quake drop (leap + ring), Thunderclap (slaps, then a guard-crushing clap);
## their counters, the shop's side, the belly flop's floor contact and the
## save/load round trip.
##   godot --headless res://tests/bulk_kit_test.tscn

const B := InputFrame.Btn
const UNLOCKS_TMP := "user://bulk_kit_test_unlocks.cfg"
## How far (m) the drawn belly flop may float over or sink into the floor.
const FLOP_TOLERANCE := 0.05

var _failures := 0
var _events: Array[Array] = []


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_roles_and_shop, _test_unlocks_carry_over,
		_test_belly_burst_range, _test_belly_burst_swallows,
		_test_steamroller_crosses_and_hits, _test_steamroller_armor, _test_armor_counts, _test_steamroller_swayed,
		_test_cpu_links,
		_test_quake_drop_lands, _test_quake_ring, _test_quake_drop_from_the_air,
		_test_thunderclap_combo, _test_thunderclap_crushes_guard, _test_thunderclap_backflip,
		_test_flop_on_the_floor, _test_round_trips,
	]
	for t in tests:
		t.call()
	print("BULK KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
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
		p.character_id = &"bulk" if i == 0 else foe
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


## Slot `slot` presses the special of stick `y` (1 super1, 0 super2, -1 ultimate).
func _special(d: MatchDirector, y: float, slot: int = 0) -> void:
	var s := d.sources[slot] as ScriptedInput
	s.stick_at_tick(d.tick + 1, d.tick + 3, Vector2(0, y))
	s.press_at_tick(d.tick + 1, B.SPECIAL, 2)


func _entities(d: MatchDirector, type: StringName) -> Array[SimEntity]:
	var out: Array[SimEntity] = []
	for e in d.entities:
		if not e.sim_dead and e.spawn_type() == type:
			out.append(e)
	return out


# --- data ------------------------------------------------------------------------

func _test_roles_and_shop() -> void:
	var def := CharacterRegistry.load_def(&"bulk")
	_check(def.super1 == &"bulk_steamroller" and def.super2 == &"bulk_quake_drop"
		and def.ultimate == &"bulk_thunderclap", "his own specials fill the roles")
	_check(def.hit_fx == &"shock", "his hits have their own look")
	var brawler := CharacterRegistry.load_def(&"brawler")
	_check(MatchSfx._is_bodily(def.move(def.super2)) and not MatchSfx._is_bodily(brawler.move(brawler.super2)),
		"Quake drop doesn't sound like a charging beam; a real beam still does")
	var refs := StoryBuild.all_role_moves()
	_check(refs.has("bulk/bulk_steamroller") and refs.has("bulk/bulk_quake_drop"), "the shop sells both supers")
	_check(not refs.has("bulk/bulk_thunderclap"), "and never the ultimate")


func _test_unlocks_carry_over() -> void:
	var was := StoryUnlocks.path
	StoryUnlocks.path = UNLOCKS_TMP
	var cfg := ConfigFile.new()
	cfg.set_value(StoryUnlocks.SECTION, "moves", PackedStringArray(
		["bulk/bulk_rush", "bulk/bulk_beam", "bulk/bulk_ultimate", "brawler/brawler_rush"]))
	cfg.save(UNLOCKS_TMP)
	var have := StoryUnlocks.moves()
	StoryUnlocks.clear()
	StoryUnlocks.path = was
	var want: Array[String] = ["brawler/brawler_rush", "bulk/bulk_quake_drop", "bulk/bulk_steamroller"]
	_check(have == want, "a bought rush / beam becomes what replaced it (%s)" % str(have))


# --- Belly burst -------------------------------------------------------------------

func _test_belly_burst_range() -> void:
	for dist: float in [5.0, 12.0]:
		var d := _match(dist)
		(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, B.BLAST, 2)
		_run(d, 90)
		var near := dist < 8.0
		_check((_hits(false) == 1) == near, "Belly burst %s at %.0f m" % ["hits" if near else "dies out", dist])


func _test_belly_burst_swallows() -> void:
	var d := _match(7.0)
	for s in d.sources:
		(s as ScriptedInput).press_at_tick(d.tick + 1, B.BLAST, 2)
	_run(d, 80)
	_check(_count(&"ki_swallow") == 1, "Belly burst swallows an ordinary blast")
	_check(d.fighter_for_slot(0).health == d.fighter_for_slot(0).tuning.max_health, "which never reaches him")
	var held := d.fighter_for_slot(0).def.move(&"bulk_ki_blast_charged").spawn_move
	var theirs := d.fighter_for_slot(1).def.move(&"brawler_ki_blast_charged").spawn_move
	_check(held.ki_power > theirs.ki_power, "held, it outweighs a charged blast too")


# --- Steamroller -------------------------------------------------------------------

func _test_steamroller_crosses_and_hits() -> void:
	var d := _match(8.0)
	var foe := d.fighter_for_slot(1)
	var ki := d.fighter_for_slot(0).ki
	_special(d, 1.0)
	_run(d, 70)
	_check(_hits(false) == 1 and _count(&"knockdown") == 1, "Steamroller crosses 8 m and blows the foe away")
	_check(foe.health < foe.tuning.max_health, "for real damage")
	_check(d.fighter_for_slot(0).ki < ki, "and is paid for")


func _test_steamroller_armor() -> void:
	var d := _match(1.8)
	var bulk := d.fighter_for_slot(0)
	_special(d, 1.0)
	_run(d, 4)
	(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.LIGHT, 2)
	_run(d, 45)
	_check(bulk.health < bulk.tuning.max_health, "the jab lands on him first")
	_check(_hits(false) == 1, "and the Steamroller keeps going through it")


## Each special takes the jabs its armour is for and no more.
func _test_armor_counts() -> void:
	var jab := CharacterRegistry.load_def(&"brawler").move(&"brawler_jab1")
	for c: Array in [[&"bulk_steamroller", 2], [&"bulk_quake_drop", 1], [&"bulk_thunderclap", 2], [&"bulk_thunderclap_clap", 1]]:
		var d := _match(1.6)
		var bulk := d.fighter_for_slot(0)
		var foe := d.fighter_for_slot(1)
		bulk._start_move_id(c[0])
		var took := 0
		while took < 5:
			var hb := Hitbox.new()
			hb.move = jab
			hb.attacker = foe
			if not bulk._try_armor(hb):
				break
			took += 1
		_check(took == c[1], "%s shrugs off %d jabs (%d)" % [c[0], c[1], took])


## CPU Bulk ends a string with a super only when it catches the hitstun.
func _test_cpu_links() -> void:
	var d := _match(1.6)
	var bulk := d.fighter_for_slot(0)
	var brain := CpuBrain.new(7, 1)
	brain.me = bulk
	brain.opp = d.fighter_for_slot(1)
	for c: Array in [[&"bulk_jab1", false, false], [&"bulk_finisher_1", true, false]]:
		var m := bulk.def.move(c[0])
		bulk._start_move_id(c[0])
		_run(d, m.startup + 1)
		_check(brain._super_links(m, bulk.def.super1) == c[1], "%s into Steamroller: %s" % [c[0], c[1]])
		_check(brain._super_links(m, bulk.def.super2) == c[2], "%s into Quake drop: %s" % [c[0], c[2]])
	var ult := bulk.def.move(bulk.def.ultimate)
	_check(brain._neutral_options(3.6).has(&"ultimate"), "Thunderclap is an option in slapping distance")
	_check(not brain._neutral_options(5.5).has(&"ultimate") and brain._reach(ult) + 1.0 > 5.5,
		"but not where only its last hits would land")


func _test_steamroller_swayed() -> void:
	var d := _match(6.0)
	_special(d, 1.0)
	_run(d, 20)  # rolling: it can't turn any more
	d.fighter_for_slot(1).global_position.x += d.fighter_for_slot(1).tuning.sway_distance
	_run(d, 60)
	_check(_hits(false) == 0 and _hits(true) == 0, "a sway's width to the side, it rolls past")


# --- Quake drop -------------------------------------------------------------------

func _test_quake_drop_lands() -> void:
	var d := _match(6.0)
	var bulk := d.fighter_for_slot(0)
	var at := d.fighter_for_slot(1).global_position
	_special(d, 0.0)
	var top := 0.0
	for i in 44:
		d.step()
		top = maxf(top, bulk.global_position.y)
	_check(top > 2.0, "Quake drop leaves the floor (%.2f m)" % top)
	_check(Vector2(bulk.global_position.x - at.x, bulk.global_position.z - at.z).length() < 1.5,
		"and comes down on the foe's spot")
	_run(d, 10)
	_check(_hits(false) >= 1 and _count(&"knockdown") >= 1, "flattening whoever stayed there")


func _test_quake_ring() -> void:
	# Stepping back out of the landing: the ring catches a stander, a jump clears it.
	for jumps: bool in [false, true]:
		var d := _match(6.0)
		var foe := d.fighter_for_slot(1)
		_special(d, 0.0)
		while _count(&"leap_target") == 0:
			d.step()
		foe.global_position.z -= 3.0
		while _entities(d, EntityFactory.HAZARD).is_empty() and d.tick < 2000:
			d.step()
		_run(d, 2)
		if jumps:
			(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.JUMP, 4)
		_run(d, 45)
		_check((_hits(false) > 0) != jumps, "the ring %s" % ["is jumped" if jumps else "trips a bystander 3 m off"])
		_check(_entities(d, EntityFactory.HAZARD).is_empty(), "and is short-lived")


func _test_quake_drop_from_the_air() -> void:
	var d := _match(6.0)
	var bulk := d.fighter_for_slot(0)
	(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, B.JUMP, 4)
	_run(d, 7)
	_special(d, 0.0)
	var y := bulk.global_position.y
	for i in 60:
		y = bulk.global_position.y
		d.step()
		if _count(&"leap_target") > 0:
			break
	_check(_count(&"leap_target") == 1 and y > 0.5, "Quake drop can start in a jump (%.2f m up)" % y)
	_check(bulk.global_position.y > y - 0.2, "and leaps from there, not from the floor (%.2f m)" % bulk.global_position.y)
	_run(d, 40)
	_check(is_zero_approx(bulk.global_position.y), "and still lands on it")


# --- Thunderclap -------------------------------------------------------------------

func _test_thunderclap_combo() -> void:
	var d := _match(2.2)
	_special(d, -1.0)
	_run(d, Tuning.fighter.ultimate_freeze_frames + 150)
	_check(_hits(false) == 9, "eight slaps and the clap connect (%d hits)" % _hits(false))
	_check(_count(&"clap") == 1 and _count(&"knockdown") == 1, "only the clap blows away")
	_check(d.fighter_for_slot(1).health > 0.0, "and it doesn't kill from full health")


func _test_thunderclap_crushes_guard() -> void:
	var d := _match(2.2)
	(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.GUARD, 300)
	_run(d, 4)
	_special(d, -1.0)
	_run(d, Tuning.fighter.ultimate_freeze_frames + 90)
	_check(_hits(true) >= 8 and _hits(false) == 0, "a held guard takes the slaps (%d)" % _hits(true))
	_check(_count(&"guard_break") == 1, "and the clap crushes it")


func _test_thunderclap_backflip() -> void:
	var d := _match(2.2)
	var foe := d.fighter_for_slot(1)
	var s := d.sources[1] as ScriptedInput
	s.press_at_tick(d.tick + 1, B.GUARD, Tuning.fighter.ultimate_freeze_frames + 90)
	_run(d, 4)
	_special(d, -1.0)
	var clap := &"bulk_thunderclap_clap"
	var bulk := d.fighter_for_slot(0)
	for i in 300:
		d.step()
		if bulk.current_move() != null and bulk.current_move().id == clap:
			break
	s.flick(d.tick + 6 - s.start_tick, InputFrame.Dodge.BACK)
	var before := _hits(true) + _hits(false)
	while _count(&"clap") == 0 and bulk.current_move() != null:
		d.step()
	var gap := Vector2(bulk.global_position.x - foe.global_position.x, bulk.global_position.z - foe.global_position.z).length()
	var reach := bulk.def.move(clap).hitbox_radius + foe.tuning.body_radius
	_check(gap > reach, "a backflip ends out of the clap's reach (%.2f m, it reaches %.2f)" % [gap, reach])
	_run(d, 25)
	_check(_count(&"clap") == 1 and _hits(true) + _hits(false) == before and _count(&"guard_break") == 0,
		"after the last slap there is time to backflip out of the clap (%s)" % foe.current_state_name())


# --- drawing and rollback -----------------------------------------------------------

## Bulk's own body lies on the floor in the belly flop, neither over nor in it.
func _test_flop_on_the_floor() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	var v := FighterVisual.new()
	v.preview_def = CharacterRegistry.load_def(&"bulk")
	add_child(v)
	v.snap_to_pose(FighterVisual.POSES[&"idle"])
	var floor_y := _lowest(v)
	v.snap_to_pose(MoveTracks.KEY_POSES[&"quake_drop_flop"])
	var low := _lowest(v)
	_check(absf(low - floor_y) <= FLOP_TOLERANCE, "the belly flop rests on the floor (%.3f m off)" % (low - floor_y))
	var deepest := INF
	var deepest_u := 0.0
	for i in 41:  # from the landing to standing again
		var u := 1.0 + i * 0.05
		v.snap_to_pose(MoveTracks.sample(&"quake_drop", u, FighterVisual.POSES[&"idle"]))
		v.ground_feet(false)
		var y := _lowest(v) - floor_y
		if y < deepest:
			deepest = y
			deepest_u = u
	_check(deepest >= -FLOP_TOLERANCE, "and nothing goes through it on the way up (%.3f m at u %.2f)" % [deepest, deepest_u])


static func _lowest(v: FighterVisual) -> float:
	var all := PackedInt32Array()
	for i in v._rig.size():
		all.append(i)
	var lo := INF
	for p in FighterModel.posed_points(v._skeleton, all):
		lo = minf(lo, p.y)
	return lo


func _test_round_trips() -> void:
	for c: Array in [["mid-Steamroller", 1.0, 30, 7.0], ["mid-Quake drop leap", 0.0, 26, 6.0],
			["with the quake ring out", 0.0, 46, 6.0],
			["mid-Thunderclap", -1.0, Tuning.fighter.ultimate_freeze_frames + 40, 2.2],
			["into the clap", -1.0, Tuning.fighter.ultimate_freeze_frames + 75, 2.2]]:
		var d := _match(c[3])
		_special(d, c[1])
		_run(d, c[2])
		var snap := d.save_state().duplicate(true)
		_run(d, 60)
		var a := StateHash.of(d)
		d = _match(c[3])  # a fresh match: nothing left over hides a missing key
		d.load_state(snap.duplicate(true))
		_run(d, 60)
		_check(a == StateHash.of(d), "save/load round trip %s" % c[0])
