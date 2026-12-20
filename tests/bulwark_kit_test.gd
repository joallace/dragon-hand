extends Node
## Story general kit test: Bulwark "the fortress" (`dragon_bulwark`,
## docs/story_generals_kits.md §4.6, §5, §6). Proves the Plate skill (armour
## by hit height, wear, breaking, unthrowable while plated, projectiles chip,
## Shrug cancel), the Stripped turn, the signature moves and specials
## (Helm butt, Avalanche rings, Fault line, Fortress fall), shop exclusion,
## the CPU's walk-through verbs and the save/load round trip.
##   godot --headless res://tests/bulwark_kit_test.tscn

const B := InputFrame.Btn

var _failures := 0
var _events: Array[Array] = []


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_def_and_shop,
		_test_plates_by_height,
		_test_breaking_a_piece,
		_test_break_beats_armour,
		_test_unthrowable_while_plated,
		_test_projectiles_chip,
		_test_shrug_cancel,
		_test_helm_butt_crushes_guard,
		_test_avalanche_rings,
		_test_ring_cleared_by_jump,
		_test_fault_line,
		_test_fortress_fall,
		_test_stripped_turn,
		_test_balanced_plates,
		_test_cpu_personality,
		_test_rollback_and_save_load,
	]
	for t in tests:
		t.call()
	print("BULWARK KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(c0: StringName = &"dragon_bulwark", c1: StringName = &"brawler", dist: float = 1.8,
		cpu0: int = -1, loadout0: Dictionary = {}, boss_stats: bool = true) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	_events.clear()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 42
	cfg.boss_stats = boss_stats
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = c0 if i == 0 else c1
		if i == 0 and cpu0 >= 0:
			p.input_kind = PlayerSlotConfig.InputKind.CPU
			p.cpu_level = cpu0
		cfg.players.append(p)
	if not loadout0.is_empty():
		cfg.story = StoryStageConfig.new()
		var b := StoryBuild.empty()
		b["loadout"] = loadout0
		cfg.story.builds.append({"slot": 0, "health_permille": 1000,
			"build": StoryBuild.normalized(b), "purse_slot": 0})
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(p: PlayerSlotConfig) -> InputSource:
		if p.input_kind == PlayerSlotConfig.InputKind.CPU:
			return CpuInput.new(p.cpu_level)
		return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var f0 := d.fighter_for_slot(0)
	var f1 := d.fighter_for_slot(1)
	f0.global_position = Vector3(0.0, 0.0, dist * 0.5)
	f1.global_position = Vector3(0.0, 0.0, -dist * 0.5)
	for f in [f0, f1]:
		var fs: Fighter = f
		fs.event.connect(func(kind: StringName, data: Dictionary) -> void: _events.append([kind, data]))
	for i in 12:
		d.step()
	return d


func _count(kind: StringName) -> int:
	var n := 0
	for e in _events:
		if e[0] == kind:
			n += 1
	return n


func _hazards(d: MatchDirector, shape: int = -1) -> Array[Hazard]:
	var out: Array[Hazard] = []
	for e in d.entities:
		if e is Hazard and not e.sim_dead and (shape < 0 or (e as Hazard).shape == shape):
			out.append(e as Hazard)
	return out


static func _press(s: ScriptedInput, tick: int, btn: int, v: Vector2 = Vector2.ZERO, held: int = 2) -> void:
	s.stick_at_tick(tick, tick + held, v)
	s.press_at_tick(tick, btn, held)


## Slot 1 (the Brawler) presses `btn` with stick `v`, then `frames` ticks run.
func _p2(d: MatchDirector, btn: int, v: Vector2 = Vector2.ZERO, frames: int = 40) -> void:
	_press(d.sources[1] as ScriptedInput, d.tick + 1, btn, v)
	for i in frames:
		d.step()


func _run(d: MatchDirector, frames: int) -> void:
	for i in frames:
		d.step()


# 1. Def, skill, kit roles, shop teaches only Club tail and Siege ram
func _test_def_and_shop() -> void:
	var def := CharacterRegistry.load_def(&"dragon_bulwark")
	_check(def.has_skill(&"plates"), "bulwark has the plates skill")
	_check(def.heavy == &"dragon_bulwark_hammer_fist" and def.heavy_high == &"dragon_bulwark_helm_butt"
			and def.heavy_low == &"dragon_bulwark_club_tail" and def.dash_attack == &"dragon_bulwark_siege_ram"
			and def.getup_attack == &"dragon_bulwark_quake_rise" and def.super1 == &"dragon_bulwark_avalanche"
			and def.super2 == &"dragon_bulwark_fault_line" and def.ultimate == &"dragon_bulwark_fortress_fall",
			"bulwark's signature moves fill their roles")
	var bad := StoryBuild.empty()
	bad["loadout"] = {"heavy": "dragon_bulwark/dragon_bulwark_hammer_fist"}
	_check(StoryBuild.from_dict(bad) == null, "a build with an exclusive Bulwark move is rejected")
	var base := StoryBuild.all_role_moves()
	var added: Array[String] = []
	for r in StoryBuild.all_role_moves([&"dragon_bulwark"]):
		if not base.has(r):
			added.append(r)
	added.sort()
	var want: Array[String] = ["dragon_bulwark/dragon_bulwark_club_tail", "dragon_bulwark/dragon_bulwark_siege_ram"]
	_check(added == want, "beating the bulwark teaches ONLY Club tail & Siege ram (%s)" % str(added))
	var d := _match(&"brawler", &"brawler", 1.6, -1, {"heavy_low": want[0]})
	var dummy := d.fighter_for_slot(1)
	var hp0 := dummy.health
	_press(d.sources[0] as ScriptedInput, d.tick + 1, B.HEAVY, Vector2(0, -1))
	_run(d, 45)
	_check(dummy.health < hp0 and dummy.current_state_name() in [&"knockdown", &"wakeup"],
		"a Brawler with the taught Club tail sweeps a dummy down (%s)" % dummy.current_state_name())


# 2. A plated height: a share of the damage, no flinch, that piece worn
func _test_plates_by_height() -> void:
	var d := _match()
	var b := d.fighter_for_slot(0)
	var full := b.plate_max()
	_check(full == Tuning.boss.plate_points and b.plate_points(Fighter.PIECE_HELM) == full
			and b.plate_points(Fighter.PIECE_BREAST) == full and b.plate_points(Fighter.PIECE_GREAVES) == full,
			"every piece starts full (%d)" % full)
	var hp0 := b.health
	var jab := CharacterRegistry.load_def(&"brawler").move(&"brawler_jab1")
	_p2(d, B.LIGHT, Vector2.ZERO, 6)
	var flinched := false
	for i in 20:
		d.step()
		flinched = flinched or b.current_state_name() == &"hitstun"
	var lost := hp0 - b.health
	var want := jab.damage * Tuning.boss.plate_damage_ratio
	_check(_count(&"plate_hit") == 1 and absf(lost - want) < 0.01,
		"a MID jab hits the breastplate: %.2f of %.2f gets through" % [lost, jab.damage])
	_check(not flinched, "the plated hit doesn't flinch it")
	_check(b.plate_points(Fighter.PIECE_BREAST) == full - Tuning.boss.plate_wear_light
			and b.plate_points(Fighter.PIECE_HELM) == full and b.plate_points(Fighter.PIECE_GREAVES) == full,
			"only the breastplate wears (%d)" % b.plate_points(Fighter.PIECE_BREAST))
	_run(d, 30)
	_p2(d, B.HEAVY, Vector2(0, 1), 40)
	_check(b.plate_points(Fighter.PIECE_HELM) == full - Tuning.boss.plate_wear_heavy,
		"a HIGH heavy (upper hook) wears the helm by the heavy rate (%d)" % b.plate_points(Fighter.PIECE_HELM))
	_run(d, 30)
	_p2(d, B.HEAVY, Vector2(0, -1), 40)
	_check(b.plate_points(Fighter.PIECE_GREAVES) == full - Tuning.boss.plate_wear_heavy,
		"a LOW heavy (sweep) wears the greaves (%d)" % b.plate_points(Fighter.PIECE_GREAVES))
	_check(b.current_state_name() != &"knockdown", "the plated sweep doesn't knock it down")


# 3. The breaking hit lands in full; the height is open afterwards
func _test_breaking_a_piece() -> void:
	var d := _match()
	var b := d.fighter_for_slot(0)
	b._plates[Fighter.PIECE_HELM] = 5
	var hp0 := b.health
	_p2(d, B.HEAVY, Vector2(0, 1), 30)
	var hook := CharacterRegistry.load_def(&"brawler").move(&"brawler_upper_hook")
	_check(b.plate_points(Fighter.PIECE_HELM) == 0 and _count(&"plate_broken") == 1,
		"a worn helm breaks off (plate_broken)")
	_check(hp0 - b.health > hook.damage * 0.5 and _count(&"knockdown") + _count(&"hit") > 0,
		"the breaking hit lands in full (%.1f lost)" % (hp0 - b.health))
	_run(d, 120)
	var hits := _count(&"plate_hit")
	var hp1 := b.health
	_p2(d, B.HEAVY, Vector2(0, 1), 30)
	_check(_count(&"plate_hit") == hits and hp1 - b.health > hook.damage * 0.5,
		"with the helm gone, HIGH hits land in full")


# 4. Throws slip off the breastplate; once it is broken it can be thrown
func _test_unthrowable_while_plated() -> void:
	var d := _match()
	var b := d.fighter_for_slot(0)
	_p2(d, B.THROW, Vector2.ZERO, 12)
	_check(b.current_state_name() != &"thrown" and _count(&"grab_slip") == 1,
		"a throw slips off the breastplate, once (%d grab_slip, %s)" % [_count(&"grab_slip"), b.current_state_name()])
	_run(d, 60)
	b._plates[Fighter.PIECE_BREAST] = 0
	_p2(d, B.THROW, Vector2.ZERO, 12)
	_check(b.current_state_name() == &"thrown" or _count(&"throw") > 0,
		"with the breastplate broken it can be thrown (%s)" % b.current_state_name())


# 5. Ki blasts only chip the plates
func _test_projectiles_chip() -> void:
	var d := _match(&"dragon_bulwark", &"brawler", 6.0)
	var b := d.fighter_for_slot(0)
	var full := b.plate_max()
	var hp0 := b.health
	var shot := CharacterRegistry.load_def(&"brawler").move(&"brawler_ki_blast").spawn_move
	_p2(d, B.BLAST, Vector2.ZERO, 40)
	var piece := Fighter.plate_piece_for(shot.height)
	_check(b.plate_points(piece) == full - Tuning.boss.plate_wear_ki,
		"a ki blast chips the plate by plate_wear_ki (%d)" % b.plate_points(piece))
	_check(absf((hp0 - b.health) - shot.damage * Tuning.boss.plate_ki_damage_ratio) < 0.01,
		"and only plate_ki_damage_ratio of its damage gets through (%.2f)" % (hp0 - b.health))
	_check(b.shrug_window() == 0, "a ki shot opens no Shrug window (only blows do)")


# 6. Shrug: HEAVY right after a plate absorbs a hit cancels into Hammer fist
func _test_shrug_cancel() -> void:
	var d := _match()
	var b := d.fighter_for_slot(0)
	var s0 := d.sources[0] as ScriptedInput
	# The bulwark starts its long Helm butt; the Brawler jabs it during the wind-up.
	_press(s0, d.tick + 1, B.HEAVY, Vector2(0, 1))
	_press(d.sources[1] as ScriptedInput, d.tick + 1, B.LIGHT)
	var absorbed_at := -1
	for i in 30:
		d.step()
		if absorbed_at < 0 and _count(&"plate_hit") > 0:
			absorbed_at = d.tick
			break
	_check(absorbed_at >= 0 and b.shrug_window() > 0 and b.current_move().id == &"dragon_bulwark_helm_butt",
		"a plate absorbs the jab mid-move and opens the Shrug window (%d)" % b.shrug_window())
	_press(s0, d.tick + 1, B.HEAVY)
	_run(d, 3)
	_check(b.current_move() != null and b.current_move().id == &"dragon_bulwark_hammer_fist"
			and _count(&"shrug_cancel") == 1, "HEAVY cancels straight into Hammer fist")
	# Out of the window the press does nothing special.
	var d2 := _match()
	var b2 := d2.fighter_for_slot(0)
	_press(d2.sources[0] as ScriptedInput, d2.tick + 1, B.HEAVY, Vector2(0, 1))
	_run(d2, 4)
	_press(d2.sources[0] as ScriptedInput, d2.tick + 1, B.HEAVY)
	_run(d2, 3)
	_check(b2.current_move().id == &"dragon_bulwark_helm_butt", "without an absorbed hit there is no cancel")
	# Never out of a super / the leap: Fortress fall keeps going.
	var d3 := _match(&"dragon_bulwark", &"brawler", 6.0)
	var b3 := d3.fighter_for_slot(0)
	b3._start_move_id(b3.def.ultimate)
	_run(d3, 20)
	b3._shrug_frames = Tuning.boss.shrug_cancel_frames
	_press(d3.sources[0] as ScriptedInput, d3.tick + 1, B.HEAVY)
	_run(d3, 3)
	_check(b3.current_move() != null and b3.current_move().id == b3.def.ultimate,
		"no Shrug cancel out of Fortress fall's leap")


# 3b. The breaking hit isn't eaten by the armour of an armoured move
func _test_break_beats_armour() -> void:
	var d := _match(&"dragon_bulwark", &"brawler", 1.8)
	var b := d.fighter_for_slot(0)
	b._plates[Fighter.PIECE_BREAST] = 1
	b._start_move_id(b.def.heavy)  # Hammer fist, armour 2
	var armour0 := b._armor_left
	_p2(d, B.LIGHT, Vector2.ZERO, 12)
	_check(b.plate_points(Fighter.PIECE_BREAST) == 0 and b._armor_left == armour0,
		"the jab that breaks the breastplate lands past the armour (armour %d -> %d)" % [armour0, b._armor_left])


# 7. Helm butt crushes a guard
func _test_helm_butt_crushes_guard() -> void:
	var d := _match()
	var p := d.fighter_for_slot(1)
	var s1 := d.sources[1] as ScriptedInput
	s1.press_at_tick(d.tick + 1, B.GUARD, 60)
	s1.stick_at_tick(d.tick + 1, d.tick + 60, Vector2(0, 1))  # high guard
	_press(d.sources[0] as ScriptedInput, d.tick + 4, B.HEAVY, Vector2(0, 1))
	var crashed := false
	for i in 50:
		d.step()
		crashed = crashed or p.current_state_name() == &"guard_break"
	_check(crashed, "Helm butt crashes the guard it meets")


# 8. Avalanche: three rings, a stomp apart, the last the biggest
func _test_avalanche_rings() -> void:
	var d := _match(&"dragon_bulwark", &"brawler", 6.0)
	var b := d.fighter_for_slot(0)
	var m := b.def.move(b.def.super1)
	b._start_move_id(b.def.super1)
	var spawned: Array[int] = []
	var lifetimes: Array[int] = []
	var seen := {}
	for i in m.total() + 2:
		d.step()
		for h in _hazards(d, Hazard.Shape.RING):
			if not seen.has(h.sim_id):
				seen[h.sim_id] = true
				spawned.append(b.state_frame())
				lifetimes.append(h.lifetime_frames)
	_check(spawned.size() == 3, "Avalanche lays three rings (%d)" % spawned.size())
	if spawned.size() == 3:
		_check(spawned[1] - spawned[0] == m.spawn_interval and spawned[2] - spawned[1] == m.spawn_interval,
			"one per stomp, spawn_interval apart (%s)" % str(spawned))
		_check(lifetimes[2] > lifetimes[0] and lifetimes[0] == lifetimes[1],
			"the last ring travels farther (%s)" % str(lifetimes))
	var p := d.fighter_for_slot(1)
	_check(p.health < p.tuning.max_health, "a grounded opponent in the rings' path is hit")


# 9. A ring's edge passes under a jumper
func _test_ring_cleared_by_jump() -> void:
	var dist := 4.0
	var hp_ground := _ring_test(dist, -1)
	var hp_jump := _ring_test(dist, 12)
	_check(hp_ground < 0.0, "a ring knocks a grounded opponent %.1f m away (%.1f)" % [dist, hp_ground])
	_check(hp_jump == 0.0, "jumping the ring clears it (%.1f)" % hp_jump)


## Health change of a Brawler `dist` m away from one Quake-free ring at the
## bulwark, jumping `jump_at` ticks after the ring spawns (-1 = stays down).
func _ring_test(dist: float, jump_at: int) -> float:
	var d := _match(&"dragon_bulwark", &"brawler", dist)
	var b := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	var hp0 := p.health
	Hazard.spawn_ring(d, b, b.def.move(b.def.super1).spawn_move, b.global_position)
	if jump_at >= 0:
		_press(d.sources[1] as ScriptedInput, d.tick + jump_at, B.JUMP)
	_run(d, 70)
	return p.health - hp0


# 10. Fault line: a crack runs along the floor and knocks you down
func _test_fault_line() -> void:
	var d := _match(&"dragon_bulwark", &"brawler", 7.0)
	var b := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	b._start_move_id(b.def.super2)
	var start_pos := Vector3.INF
	var moved := false
	var downed := false
	for i in 80:
		d.step()
		for h in _hazards(d, Hazard.Shape.CRACK):
			if start_pos == Vector3.INF:
				start_pos = h.global_position
			elif h.global_position.distance_to(start_pos) > 1.0:
				moved = true
		downed = downed or p.current_state_name() == &"knockdown"
	_check(start_pos != Vector3.INF and moved, "Fault line sends a crack running along the floor")
	_check(downed and p.health < p.tuning.max_health, "the crack knocks the opponent down")


# 11. Fortress fall lands where the target stood at take-off
func _test_fortress_fall() -> void:
	var d := _match(&"dragon_bulwark", &"brawler", 6.0)
	var b := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	var m := b.def.move(b.def.ultimate)
	b._start_move_id(b.def.ultimate)
	var take_off := Vector3.ZERO
	var max_y := 0.0
	for i in m.lunge_start + 1:
		d.step()
	take_off = Vector3(p.global_position.x, 0.0, p.global_position.z)
	_check(b._leap_to.distance_to(take_off) < 0.05 and _count(&"leap_target") == 1,
		"it latches the target's spot at take-off")
	# The target walks off sideways after take-off: it lands on the old spot.
	(d.sources[1] as ScriptedInput).stick_at_tick(d.tick + 1, d.tick + 40, Vector2(1, 0))
	var rings_before := _hazards(d, Hazard.Shape.RING).size()
	for i in m.lunge_frames:
		d.step()
		max_y = maxf(max_y, b.global_position.y)
	var landed := Vector3(b.global_position.x, 0.0, b.global_position.z)
	_check(max_y > m.leap_height * 0.8, "it leaps high (%.2f m)" % max_y)
	_check(landed.distance_to(take_off) < 0.1 and b.global_position.y < 0.01,
		"and lands on that spot (%.2f m off)" % landed.distance_to(take_off))
	_run(d, 2)
	_check(_hazards(d, Hazard.Shape.RING).size() > rings_before, "the landing sends out a ring")
	_check(b.current_move() != null and b.current_move().id == m.id and m.recovery >= 60,
		"then it is stuck in the floor (long recovery)")


# 12. Stripped: at the mid-fight turn the plates come off; faster, no armour
func _test_stripped_turn() -> void:
	var d0 := _match(&"dragon_bulwark", &"brawler", 9.0)
	var frames0 := _attack_frames(d0, d0.fighter_for_slot(0))
	var d := _match()
	var b := d.fighter_for_slot(0)
	var walk0 := b.walk_speed()
	var hammer := b.def.move(b.def.heavy)
	b._plates[Fighter.PIECE_BREAST] = 0  # so the jab below lands
	b.health = b.tuning.max_health * 0.5 + 1.0
	_p2(d, B.LIGHT, Vector2.ZERO, 20)
	_check(b.boss_phase == 1 and b.is_stripped(), "the mid-fight turn strips the bulwark")
	_check(b.plate_points(Fighter.PIECE_HELM) == 0 and b.plate_points(Fighter.PIECE_GREAVES) == 0
			and _count(&"plates_shed") == 1, "every plate left comes off (plates_shed)")
	_check(is_equal_approx(b.walk_speed(), walk0 * Tuning.boss.stripped_walk_speed_mult),
		"it walks faster (%.2f -> %.2f)" % [walk0, b.walk_speed()])
	_run(d, Tuning.boss.boss_phase_transition_frames + 40)
	d.fighter_for_slot(1).global_position = b.global_position + Vector3(0.0, 0.0, -9.0)
	_run(d, 2)
	var frames1 := _attack_frames(d, b)
	_check(frames1 < frames0, "its Hammer fist comes out and recovers faster (%d -> %d frames)" % [frames0, frames1])
	b._start_move_id(b.def.heavy)
	_check(b.armor_left() == 0 and hammer.armor_hits > 0, "and the armour is gone")
	_run(d, 80)


## Frames the bulwark spends in its heavy, started at once.
func _attack_frames(d: MatchDirector, b: Fighter) -> int:
	b._start_move_id(b.def.heavy)
	var n := 0
	while b.current_state_name() == &"attack" and n < 300:
		d.step()
		n += 1
	_run(d, 10)
	return n


# 13. A playable Bulwark in Balanced stats has thinner plates
func _test_balanced_plates() -> void:
	var d := _match(&"dragon_bulwark", &"brawler", 1.8, -1, {}, false)
	var b := d.fighter_for_slot(0)
	_check(b.balanced_general and b.plate_max() < Tuning.boss.plate_points
			and b.plate_points(Fighter.PIECE_HELM) == b.plate_max(),
			"Balanced: plates scaled to %d" % b.plate_max())


# 14. CPU: walks through (never dodges), answers through its armour
func _test_cpu_personality() -> void:
	var d := _match(&"dragon_bulwark", &"brawler", 1.8, 7)
	var b := d.fighter_for_slot(0)
	var s1 := d.sources[1] as ScriptedInput
	var dodged := false
	for i in 600:
		if i % 14 == 0:
			s1.press_at_tick(d.tick + 1, B.LIGHT, 2)
		d.step()
		dodged = dodged or b.current_state_name() == &"dodge"
		if b.is_stripped():
			break
	_check(not dodged, "the bulwark CPU never dodges")
	_check(_count(&"shrug_cancel") > 0, "and answers through its armour (%d shrug cancels)" % _count(&"shrug_cancel"))


# 15. Save/load round trips: worn plates, live rings, a crack, mid-leap
func _test_rollback_and_save_load() -> void:
	var d := _match(&"dragon_bulwark", &"brawler", 6.0)
	var b := d.fighter_for_slot(0)
	b._plates[Fighter.PIECE_HELM] = 37
	b._start_move_id(b.def.super1)
	_run(d, 30)
	_check(not _hazards(d, Hazard.Shape.RING).is_empty(), "rings alive at the snapshot")
	_round_trip(d, 60, "mid-Avalanche with live rings and worn plates")
	var d2 := _match(&"dragon_bulwark", &"brawler", 7.0)
	var b2 := d2.fighter_for_slot(0)
	b2._start_move_id(b2.def.super2)
	_run(d2, 28)
	_round_trip(d2, 40, "with a running crack")
	var d3 := _match(&"dragon_bulwark", &"brawler", 6.0)
	var b3 := d3.fighter_for_slot(0)
	b3._start_move_id(b3.def.ultimate)
	_run(d3, 30)
	_check(b3.global_position.y > 0.5, "mid-leap at the snapshot")
	_round_trip(d3, 60, "mid-Fortress fall")
	var d4 := _match()
	var b4 := d4.fighter_for_slot(0)
	b4.health = b4.tuning.max_health * 0.5
	d4.step()
	_round_trip(d4, 80, "through the Stripped turn")
	var snap := d4.save_state()
	var b4_plates := b4._plates.duplicate()
	d4.load_state(snap.duplicate(true))
	_check(d4.fighter_for_slot(0)._plates == b4_plates, "plates survive save/load")


func _round_trip(d: MatchDirector, frames: int, label: String) -> void:
	var snap := d.save_state().duplicate(true)
	_run(d, frames)
	var a := StateHash.of(d)
	d.load_state(snap.duplicate(true))
	_run(d, frames)
	_check(a == StateHash.of(d), "save/load round trip %s gives the same hash" % label)
