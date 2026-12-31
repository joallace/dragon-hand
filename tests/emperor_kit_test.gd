extends Node
## The final boss, the Dragon Emperor (docs/SPEC_story.md §10.3): one fighter
## whose def changes with its phase (CharacterDef.phase_defs). Proves the
## swap (moves, skills, stats, health kept), the orb per change in the HQ
## stage, the greatsword (reach along the whole blade, pommel, swings, a missed heavy
## sticking), Slip and its winded opening, the CPU following the form, and
## save/load across the change, both ways.
##   godot --headless res://tests/emperor_kit_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const B := InputFrame.Btn
const SWORD := &"dragon_emperor"
const HAND := &"dragon_emperor_hand"
const GOLD := &"dragon_emperor_gold"

var _failures := 0
var _events: Array[Array] = []


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_defs, _test_form_change, _test_round_reset, _test_reach, _test_pommel,
		_test_level_cut_all_round, _test_blade_stuck, _test_slip, _test_slip_limits, _test_winded,
		_test_specials_start, _test_cpu_follows_form, _test_save_load, _test_stage_orbs,
		_test_golden_change, _test_scene_holds_everyone, _test_scene_keeps_charge, _test_scene_save_load,
		_test_scene_drawing, _test_gilded, _test_gilded_loopholes, _test_bite, _test_hugging,
		_test_sword_hand,
	]
	for t in tests:
		t.call()
	print("EMPEROR KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


## Slot 0 = the Emperor (a CPU at `cpu0` >= 0), slot 1 = a Brawler, `dist` apart.
func _match(dist: float = 3.0, c0: StringName = SWORD, cpu0: int = -1, c1: StringName = &"brawler") -> MatchDirector:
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
		p.character_id = c0 if i == 0 else c1
		if i == 0 and cpu0 >= 0:
			p.input_kind = PlayerSlotConfig.InputKind.CPU
			p.cpu_level = cpu0
		cfg.players.append(p)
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
	for i in 2:
		var f := d.fighter_for_slot(i)
		f.global_position = Vector3(0.0, 0.0, dist * (0.5 if i == 0 else -0.5))
		f.event.connect(func(kind: StringName, data: Dictionary) -> void: _events.append([kind, i, data]))
	for i in 12:
		d.step()
	return d


func _count(kind: StringName, who: int = 0) -> int:
	return _events.filter(func(e: Array) -> bool: return e[0] == kind and e[1] == who).size()


func _press(d: MatchDirector, who: int, btn: int, stick := Vector2.ZERO, held := 2) -> void:
	var s := d.sources[who] as ScriptedInput
	s.stick_at_tick(d.tick + 1, d.tick + 1 + held, stick)
	s.press_at_tick(d.tick + 1, btn, held)


func _run(d: MatchDirector, frames: int) -> void:
	for i in frames:
		d.step()


## The Emperor (slot 0) at the health where he changes, the change played out.
func _to_second_form(d: MatchDirector) -> Fighter:
	var f := d.fighter_for_slot(0)
	f.health = f.tuning.max_health * Tuning.story.final_boss_phase_at[0] / 1000.0
	_run(d, Tuning.boss.blade_change_frames + Tuning.boss.change_grace_frames + 5)
	return f


func _test_defs() -> void:
	var sword := CharacterRegistry.load_def(SWORD)
	var hand := CharacterRegistry.load_def(HAND)
	_check(sword.id == SWORD and hand.id == HAND and sword.phase_defs == ([HAND, GOLD] as Array[StringName]),
			"the forms exist, the first leads to the others")
	_check(sword.display_name == "Dragon Emperor" and hand.display_name == "Dragon Emperor", "both are named Dragon Emperor")
	_check(sword.stat_overrides["max_health"] == hand.stat_overrides["max_health"], "both forms share one health")
	_check(Tuning.story.final_boss == SWORD, "he is the HQ's boss")
	for id: StringName in CharacterRegistry.BOSS_IDS:
		_check(not id in CharacterRegistry.ids() and not CharacterRegistry.is_general(id)
				and not id in CharacterRegistry.playable_ids(), "%s: not playable, not a general" % id)
		var d := CharacterRegistry.load_def(id)
		var missing := []
		for role: StringName in [d.heavy, d.heavy_high, d.heavy_low, d.dash_attack, d.ki_blast, d.throw, d.super1,
				d.super2, d.ultimate, d.getup_attack, d.jump_attack, d.jump_heavy, d.duck_heavy] + d.light_string:
			if d.move(role) == null:
				missing.append(role)
		for m in d.moves:
			for next: StringName in [m.chain_next, m.auto_next_on_hit, m.charge_move] + m.cancel_into:
				if next != &"" and d.move(next) == null:
					missing.append("%s -> %s" % [m.id, next])
		_check(missing.is_empty(), "%s: every role and follow-up exists %s" % [id, missing])
		_check(d.moves.all(func(m: MoveData) -> bool: return m.exclusive), "%s: nothing for the shop" % id)
	_check(hand.moves.all(func(m: MoveData) -> bool: return m.armor_hits == 0), "the Dragon Hand has no armour")
	_check(MatchConfig.dict_character({"b": "dragon_emperor"}, "b", true) == SWORD
			and MatchConfig.dict_character({"b": "dragon_emperor"}, "b") == null, "accepted as a boss only")


func _test_form_change() -> void:
	var d := _match()
	var f := d.fighter_for_slot(0)
	f.health = f.tuning.max_health * Tuning.story.final_boss_phase_at[0] / 1000.0 + 2.0
	_run(d, 3)
	_check(f.boss_phase == 0 and f.def.id == SWORD, "above the mark: still the sword")
	var id := f.sim_id
	f.health = f.tuning.max_health * Tuning.story.final_boss_phase_at[0] / 1000.0
	var health := f.health
	d.step()
	_check(f.boss_phase == 1 and f.def.id == HAND and f.current_state_name() == &"phase_turn", "at the mark he takes the Dragon Hand")
	_check(f.sim_id == id and is_equal_approx(f.health, health), "same fighter, same health")
	_check(f.has_skill(&"slip") and not f.has_skill(&"heavy_blade")
			and is_equal_approx(f.tuning.walk_speed, CharacterRegistry.load_def(HAND).stat_overrides["walk_speed"]),
			"the form's skills and stats")
	_check(f.get_hurtbox().is_empty() and _count(&"boss_phase_changed") == 1, "untouchable while he changes, announced once")
	_check(Vector2(f.planted_blade_position().x, f.planted_blade_position().z).length() <= d.arena_radius, "the sword stands in the ring")
	_run(d, Tuning.boss.blade_change_frames + 5)
	_check(f.in_change_grace() and not d.in_scene() and f.get_hurtbox().is_empty(), "the scene over, he stands a moment")
	_run(d, Tuning.boss.change_grace_frames)
	_check(f.current_state_name() == &"idle", "then he fights on")
	f.health = f.tuning.max_health * 0.05
	_run(d, 3)
	_check(f.boss_phase == 1 and _count(&"boss_phase_changed") == 1, "nearly beaten, still the Dragon Hand")


func _test_round_reset() -> void:
	var d := _match()
	var f := _to_second_form(d)
	f.reset_for_round(f.global_transform)
	_check(f.def.id == SWORD and f.boss_phase == 0 and is_equal_approx(f.health, f.tuning.max_health), "a new round starts with the sword")


## Damage slot 1 takes from one move of slot 0 started `dist` away.
func _damage_from(move: StringName, dist: float, frames := 90, where := Vector3.ZERO) -> float:
	var d := _match(dist)
	var foe := d.fighter_for_slot(1)
	if where != Vector3.ZERO:
		foe.global_position = d.fighter_for_slot(0).global_position + where
	var before := foe.health
	d.fighter_for_slot(0)._start_move_id(move)
	_run(d, frames)
	return before - foe.health


func _test_reach() -> void:
	var reap := &"dragon_emperor_reap"
	_check(_damage_from(reap, 4.0) > 0.0, "the reap reaches 4 m")
	_check(_damage_from(reap, 6.5) == 0.0, "and not 6.5 m")
	_check(_damage_from(reap, 1.25) > 0.0, "and hits someone hugging him")


func _test_pommel() -> void:
	var d := _match(1.6)
	_press(d, 0, B.LIGHT)
	_run(d, 4)
	var f := d.fighter_for_slot(0)
	_check(f.current_move() != null and f.current_move().id == &"dragon_emperor_pommel", "light up close: the pommel")
	_run(d, 50)
	_check(f.global_position.distance_to(d.fighter_for_slot(1).global_position) > 2.6, "it shoves you out to where the blade cuts")
	d = _match(3.5)
	_press(d, 0, B.LIGHT)
	_run(d, 4)
	_check(d.fighter_for_slot(0).current_move().id == &"dragon_emperor_cut1", "light at sword range: the cut")


func _test_level_cut_all_round() -> void:
	var level := &"dragon_emperor_level"
	var tracking := CharacterRegistry.load_def(SWORD).move(level).track_frames
	for deg: float in [0.0, 90.0, 180.0, 270.0]:
		var d := _match(3.2)
		var f := d.fighter_for_slot(0)
		var foe := d.fighter_for_slot(1)
		f._start_move_id(level)
		_run(d, tracking + 2)
		foe.global_position = f.global_position + f._fwd().rotated(Vector3.UP, deg_to_rad(deg)) * 3.2
		var before := foe.health
		_run(d, 30)
		_check(foe.health < before and before - foe.health <= CharacterRegistry.load_def(SWORD).move(level).damage + 0.01,
				"the level cut hits once at %d deg" % int(deg))
	# Under it.
	var d2 := _match(3.2)
	var foe2 := d2.fighter_for_slot(1)
	d2.fighter_for_slot(0)._start_move_id(level)
	var before2 := foe2.health
	for i in 60:
		if foe2.current_state_name() == &"idle":
			foe2._dodge_dir = InputFrame.Dodge.FORWARD
			foe2._dodge_kind = Fighter.DodgeKind.DODGE
			foe2._enter(Fighter.State.DODGE)
		d2.step()
	_check(foe2.health == before2, "ducking goes under it")


func _test_blade_stuck() -> void:
	var m := CharacterRegistry.load_def(SWORD).move(&"dragon_emperor_reap")
	var d := _match(9.0)
	var f := d.fighter_for_slot(0)
	f._start_move_id(m.id)
	_run(d, m.total() + Tuning.boss.blade_stuck_frames - 4)
	_check(f.current_state_name() == &"attack" and _count(&"blade_stuck") == 1, "a missed heavy sticks in the floor")
	_run(d, 8)
	_check(f.current_state_name() != &"attack", "then comes free")
	d = _match(3.5)
	f = d.fighter_for_slot(0)
	f._start_move_id(m.id)
	_run(d, m.total() + 14)  # hitstop aside
	_check(f.current_state_name() != &"attack" and _count(&"blade_stuck") == 0, "a landed one doesn't")


## The Brawler jabs him from close up, over and over.
func _jab(d: MatchDirector) -> void:
	var foe := d.fighter_for_slot(1)
	var f := d.fighter_for_slot(0)
	foe._enter(Fighter.State.IDLE)
	foe.global_position = f.global_position + f._fwd() * 1.4
	foe._face_target(TAU)
	foe._start_move_id(&"brawler_jab1")
	_run(d, 14)


func _test_slip() -> void:
	var d := _match(1.4, HAND)
	var f := d.fighter_for_slot(0)
	var before := f.health
	_check(f.slips_left() == Tuning.boss.slip_rings, "three rings to start")
	_jab(d)
	_check(f.health == before and f.slips_left() == Tuning.boss.slip_rings - 1 and _count(&"slip") == 1,
			"a jab finds him swaying, for a ring")
	_run(d, Tuning.boss.slip_refill_frames + 5)
	_check(f.slips_left() == Tuning.boss.slip_rings, "left alone, the ring comes back")


func _test_slip_limits() -> void:
	var d := _match(1.4, HAND)
	var f := d.fighter_for_slot(0)
	var before := f.health
	f._start_move_id(&"dragon_emperor_hand_talon")
	_jab(d)
	_check(f.health < before and _count(&"slip") == 0, "caught during his own attack, he can't slip")
	d = _match(1.4, HAND)
	f = d.fighter_for_slot(0)
	before = f.health
	d.fighter_for_slot(1)._start_move_id(&"brawler_kick_mid")
	_run(d, 24)
	_check(f.health < before and _count(&"slip") == 0, "heavies aren't slipped")


func _test_winded() -> void:
	var d := _match(1.4, HAND)
	var f := d.fighter_for_slot(0)
	for i in Tuning.boss.slip_rings:
		for wait in 90:
			if f.current_state_name() == &"idle" and f._invuln_frames <= 0:
				break
			d.step()
		_jab(d)
	_run(d, 60)
	_check(_count(&"winded") == 1 and f.current_state_name() == &"guard_break", "out of rings: winded")
	var before := f.health
	_jab(d)
	_check(f.health < before, "and open")
	_run(d, Tuning.boss.slip_winded_frames + 40)
	_check(f.slips_left() == Tuning.boss.slip_rings, "the rings are back after it")


func _test_specials_start() -> void:
	for c: StringName in CharacterRegistry.BOSS_IDS:
		var def := CharacterRegistry.load_def(c)
		for pair: Array in [[def.super1, 1.0], [def.super2, 0.0], [def.ultimate, -1.0]]:
			var d := _match(3.5, c)
			var f := d.fighter_for_slot(0)
			var foe := d.fighter_for_slot(1)
			f.ki = f.ki_max()
			var before := foe.health
			_press(d, 0, B.SPECIAL, Vector2(0.0, pair[1]))
			var started := false
			for i in 240:
				d.step()
				started = started or (f.current_move() != null and f.current_move().id == pair[0])
			_check(started and foe.health < before, "%s comes out and hits (%.0f)" % [pair[0], before - foe.health])


func _test_cpu_follows_form() -> void:
	var d := _match(4.0, SWORD, 7)
	var brain := (d.sources[0] as CpuInput).brain
	_run(d, 5)
	var sword_cfg := brain.cfg
	_check(sword_cfg == Tuning.cpu.for_character(SWORD) and sword_cfg != Tuning.cpu, "the CPU plays the sword's profile")
	_to_second_form(d)
	_check(brain.cfg == Tuning.cpu.for_character(HAND) and brain.cfg != sword_cfg, "then the Dragon Hand's")


func _test_save_load() -> void:
	var d := _match(1.8, SWORD, 7)
	var before := d.save_state()
	var f := _to_second_form(d)
	_run(d, 120)
	var after := d.save_state()
	d.load_state(before)
	_check(d.fighter_for_slot(0) == f and f.def.id == SWORD, "loading a tick before the change puts the sword back")
	d.load_state(after)
	_check(f.def.id == HAND and f.boss_phase == 1, "and one after it, the Dragon Hand")
	_check(var_to_bytes(d.save_state()) == var_to_bytes(after), "same state bit for bit")
	_run(d, 200)
	var a := var_to_bytes(d.save_state())
	d.load_state(after)
	_run(d, 200)
	_check(var_to_bytes(d.save_state()) == a, "and it plays on the same")
	# Across the last change, and a while into the golden form.
	f._set_health(0.0)
	var last := d.save_state()
	_run(d, Tuning.boss.golden_transition_frames + 240)
	_check(f.def.id == GOLD, "the golden form")
	a = var_to_bytes(d.save_state())
	d.load_state(last)
	_check(f.def.id == HAND, "back before it")
	_run(d, Tuning.boss.golden_transition_frames + 240)
	_check(var_to_bytes(d.save_state()) == a, "and through it again the same")


func _test_stage_orbs() -> void:
	for c in get_children():
		c.free()
	var chars: Array[StringName] = [&"brawler"]
	var d: MatchDirector = Util.director(self, 21, chars, Tuning.story.stage_count() - 1)
	var boss: Fighter = null
	for i in 30000:
		Util.shield_team(d)
		for f in Util.enemies(d):
			if d.coop.is_boss_slot(f.slot) and not f.is_entering():
				boss = f
			elif not d.coop.is_boss_slot(f.slot) and not f.is_ko() and not f.is_entering():
				f.health = 0.0
		if boss != null:
			break
		d.step()
	if not _check(boss != null and boss.def.id == SWORD, "the Dragon Emperor comes out at the HQ"):
		return
	var seen := {}
	boss.health = boss.tuning.max_health * Tuning.story.final_boss_phase_at[0] / 1000.0
	_run(d, 3)
	var orbs := func() -> int:
		for p in Util.pickups(d, Pickup.Kind.HEALTH):
			if p.value == Tuning.story.boss_health_drop_permille:
				seen[p.sim_id] = true
		return seen.size()
	_check(orbs.call() == 1 and boss.def.id == HAND, "his change drops one big orb")
	_run(d, 30)
	_check(orbs.call() == 1, "only one")
	_run(d, Tuning.boss.blade_change_frames + Tuning.boss.change_grace_frames)
	boss._set_health(0.0)
	_run(d, 5)
	_check(orbs.call() == 2 and boss.def.id == GOLD and d.phase == MatchDirector.Phase.FIGHT and not d.coop.is_ended() and not d.coop.is_clearing(),
			"beaten there, he drops another and the stage goes on")
	_run(d, Tuning.boss.golden_transition_frames + Tuning.boss.change_grace_frames)
	boss._set_health(0.0)
	_run(d, 5)
	_check(boss.is_ko() and orbs.call() == 2, "the Golden Emperor beaten is beaten, and drops none")


## The Emperor in his last form, the change played out.
func _to_gold(d: MatchDirector) -> Fighter:
	var f := _to_second_form(d)
	f._set_health(0.0)
	_run(d, Tuning.boss.golden_transition_frames + Tuning.boss.change_grace_frames + 5)
	return f


func _test_golden_change() -> void:
	var d := _match(1.6)
	var f := _to_second_form(d)
	var foe := d.fighter_for_slot(1)
	f.health = 3.0
	var id := f.sim_id
	f._enter(Fighter.State.TAUNT)  # (nothing to slip or dodge with)
	foe.global_position = f.global_position + f._fwd() * 1.6
	foe._start_move_id(foe.def.heavy)
	for i in 40:
		d.step()
		if f.boss_phase == 2:
			break
	_check(not f.is_ko() and f.boss_phase == 2 and f.def.id == GOLD and f.sim_id == id, "the last blow brings the Golden Emperor on")
	_check(_count(&"ko") == 0 and is_equal_approx(f.health, f.tuning.max_health)
			and is_equal_approx(f.tuning.max_health, CharacterRegistry.load_def(GOLD).stat_overrides["max_health"]),
			"no KO: a full health bar of his own")
	_check(f.def.display_name == "Golden Emperor" and f.tuning.body_height > 3.8, "named so, and about 4 m tall")
	_check(f.get_hurtbox().is_empty(), "untouchable on his way through the hoard")
	_run(d, Tuning.boss.golden_transition_frames + Tuning.boss.change_grace_frames + 25)  # (the blow's hitstop too)
	_check(f.current_state_name() == &"idle" and _count(&"hoard_burst") == 1, "out of it, he fights on (%s, %d)" % [f.current_state_name(), _count(&"hoard_burst")])
	# One monstrous blow in the first form still goes through the second.
	d = _match()
	f = d.fighter_for_slot(0)
	f._set_health(-500.0)
	_run(d, 3)
	_check(f.boss_phase == 1 and f.def.id == HAND, "one form at a time, however hard the blow")


## Both changes are scenes: the beats in order, everyone else held, thrown back
## and unhurt, the clock stopped.
func _test_scene_holds_everyone() -> void:
	var d := _match(2.0)
	d.config.round_time_seconds = 99
	d.round_frames_left = 5000
	var f := d.fighter_for_slot(0)
	var foe := d.fighter_for_slot(1)
	for golden: bool in [false, true]:
		var what := "last change" if golden else "first change"
		foe.global_position = f.global_position + f._fwd() * 2.0
		_events.clear()
		if golden:
			f._set_health(0.0)
		else:
			f.health = f.tuning.max_health * Tuning.story.final_boss_phase_at[0] / 1000.0
		while not f.in_form_change():
			d.step()
		var length := Tuning.boss.golden_transition_frames if golden else Tuning.boss.blade_change_frames
		var clock := d.round_frames_left
		var health := foe.health
		var spot := f.global_position
		var acted := false
		var furthest := 0.0
		for i in length - 3:
			if i % 20 == 0:
				_press(d, 1, B.LIGHT, Vector2(0.0, 1.0), 6)
			if i == 30:
				foe._set_health(foe.health - 20.0)
			d.step()
			acted = acted or foe.current_move() != null
			furthest = maxf(furthest, Vector2(foe.global_position.x - spot.x, foe.global_position.z - spot.z).length())
		_check(f.in_form_change() and d.in_scene(), "%s: a scene to its end" % what)
		_check(not acted, "%s: nobody else can act" % what)
		_check(is_equal_approx(foe.health, health), "%s: nor be hurt" % what)
		_check(furthest > 4.0, "%s: but is thrown back (%.1f m)" % [what, furthest])
		_check(absi(d.round_frames_left - clock) <= 1, "%s: the clock waits (%d)" % [what, clock - d.round_frames_left])
		var beats: Array[StringName] = [&"fire_wave", &"hoard_leap", &"hoard_dive", &"hoard_rumble", &"hoard_burst", &"hoard_land"]
		if not golden:
			beats = [&"blade_planted", &"knuckles"]
		var heard: Array = _events.map(func(e: Array) -> StringName: return e[0]).filter(
				func(k: StringName) -> bool: return k in beats)
		_check(heard == Array(beats), "%s: its beats once each, in order %s" % [what, heard])
		if golden:
			_check(f.global_position.is_equal_approx(spot), "in the sim he never left his spot")
		_run(d, 12)
		clock = d.round_frames_left
		_press(d, 1, B.LIGHT, Vector2.ZERO, 4)
		_run(d, 6)
		_check(not d.in_scene() and d.round_frames_left == clock - 6 and foe.current_move() != null,
				"%s: then clock and players go on" % what)
		_run(d, Tuning.boss.change_grace_frames + 60)


## A smash being charged as the scene starts waits: the held input isn't a
## release. (Out of the sword's shove, which would end it.)
func _test_scene_keeps_charge() -> void:
	for charged: bool in [false, true]:  # held just a moment; charging
		var d := _match(8.0)
		var f := d.fighter_for_slot(0)
		var foe := d.fighter_for_slot(1)
		var hold := foe.tuning.charge_hold_frames
		var m := foe.def.move(foe.def.move(foe.def.heavy).charge_move)
		_press(d, 1, B.HEAVY, Vector2.ZERO, 900)
		_run(d, hold + m.charge_frame + 6 if charged else hold - 2)
		_check(foe.is_charging_strike() == charged and foe.current_move() != null, "a smash on the way (charged: %s)" % charged)
		f.health = f.tuning.max_health * Tuning.story.final_boss_phase_at[0] / 1000.0
		_run(d, 5)
		var ratio := foe.charge_ratio()
		_run(d, Tuning.boss.blade_change_frames - 10)
		_check(d.in_scene() and _count(&"charge_release", 1) == 0 and foe.current_move() != null
				and is_equal_approx(foe.charge_ratio(), ratio), "it waits the scene out")
		_run(d, 40)
		_check(not d.in_scene() and (foe.charge_ratio() > ratio or _count(&"charge_release", 1) == 1), "and goes on after it")


## A rollback into the middle of either scene plays on the same, and a restart
## out of one leaves nothing behind.
func _test_scene_save_load() -> void:
	var d := _match(1.8)
	var f := d.fighter_for_slot(0)
	for golden: bool in [false, true]:
		f._set_health(0.0 if golden else f.tuning.max_health * Tuning.story.final_boss_phase_at[0] / 1000.0)
		_run(d, 100 if golden else 50)
		_check(f.in_form_change(), "in the middle of it")
		var mid := d.save_state()
		_run(d, 400)
		var a := var_to_bytes(d.save_state())
		d.load_state(mid)
		_check(var_to_bytes(d.save_state()) == var_to_bytes(mid), "a scene saves and loads bit for bit")
		_run(d, 400)
		_check(var_to_bytes(d.save_state()) == a, "and plays on the same")
		if golden:
			d.load_state(mid)
	_check(f.in_form_change(), "restarting from inside a scene")
	d.step()
	d.restart()
	_check(not d.in_scene() and d.scene_boss() == null and d.fighter_for_slot(0).def.id == SWORD, "no scene left")


## What is drawn (BossChange) meets the sim where it must, and cuts where meant.
func _test_scene_drawing() -> void:
	var b := Tuning.boss
	var gold := BossChange.Kind.GOLD
	var home := Transform3D(Basis(Vector3.UP, 2.0), Vector3(3.0, 0.0, 1.0))
	var arena := Arena.create(&"dragon_hq")
	var spot: Vector3 = arena.boss_dive_spot()
	arena.free()
	_check(spot.y > 2.0 and Vector2(spot.x, spot.z).length() > Tuning.match_rules.arena_radius, "he dives outside the ring, up the slope %s" % spot)
	for frame: float in [0.0, b.golden_leap_frame, b.golden_land_frame, b.golden_transition_frames]:
		_check(BossChange.body_transform(home, spot, frame, 3.0).origin.is_equal_approx(home.origin), "on his spot at %d" % int(frame))
	_check(BossChange.body_transform(home, spot, b.golden_dive_frame, 3.0).origin.distance_to(spot) < 3.0, "at the gold when he dives")
	var top := 0.0
	var jump := 0.0
	var last := home.origin
	for i in range(1, b.golden_transition_frames):
		var p := BossChange.body_transform(home, spot, i, 3.0).origin
		if not BossChange.is_buried(gold, i) and i != b.golden_burst_frame:
			jump = maxf(jump, p.distance_to(last))
		last = p
		top = maxf(top, p.y)
	_check(top > spot.y + 3.0 and jump < 2.5, "a leap without a skip (top %.1f, step %.2f)" % [top, jump])
	_check(BossChange.is_buried(gold, b.golden_burst_frame - 1.0) and not BossChange.is_buried(gold, b.golden_burst_frame), "out of it as it erupts")
	for kind: BossChange.Kind in [BossChange.Kind.BLADE, gold]:
		var length := BossChange.length_of(kind)
		var keys := BossChange.keys_of(kind)
		var ordered := true
		for i in range(1, keys.size()):
			ordered = ordered and float(keys[i][0]) > float(keys[i - 1][0])
		_check(ordered and float(keys[-1][0]) == length, "his key poses are in order")
		_check(BossChange.shot_weight(kind, 0.0) == 1.0 and is_zero_approx(BossChange.shot_weight(kind, length))
				and is_zero_approx(BossChange.band_weight(kind, 0.0)) and is_zero_approx(BossChange.band_weight(kind, length)),
				"the camera cuts in and eases back")
		var cuts := 0
		var s: Array = []
		for i in length:
			var at := BossChange.body_transform(home, spot, i, 3.0).origin if kind == gold else home.origin
			var now := BossChange.shot(kind, i, home, at, spot, 3.0, home.origin + Vector3.RIGHT)
			if not s.is_empty() and now[2] != s[2]:
				cuts += 1
			_check_quiet((now[0] as Vector3).distance_to(now[1]) > 1.0 and (now[0] as Vector3).is_finite(), "camera clear of its look point at %d" % i)
			s = now
		_check(cuts == (4 if kind == gold else 1), "as many cuts as shots (%d)" % cuts)


func _check_quiet(cond: bool, label: String) -> void:
	if not cond:
		_check(false, label)


func _test_gilded() -> void:
	var d := _match(2.0)
	var f := _to_gold(d)
	var foe := d.fighter_for_slot(1)
	foe.global_position = f.global_position + f._fwd() * 1.7
	var before := f.health
	f._start_move_id(&"dragon_emperor_gold_right")
	foe._start_move_id(foe.def.light_string[0])
	_run(d, 14)
	_check(f.health < before and f.current_move() != null and f.current_move().id == &"dragon_emperor_gold_right",
			"hit mid-swing, he swings on")
	d = _match(2.0)
	f = _to_gold(d)
	foe = d.fighter_for_slot(1)
	foe.global_position = f.global_position + f._fwd() * 1.7
	foe._start_move_id(foe.def.throw)
	_run(d, 20)
	_check(f.current_state_name() == &"idle" and _count(&"grab_slip") == 1, "nobody throws him")
	_press(d, 0, B.GUARD, Vector2.ZERO, 20)
	_run(d, 10)
	_check(f.current_state_name() != &"guard", "he never guards")
	# The stagger, filled by real hits.
	var hits := 0
	for i in 1200:
		if foe.current_state_name() == &"idle":
			foe.global_position = f.global_position + f._fwd() * 1.7
			foe._start_move_id(foe.def.heavy)
			hits += 1
		d.step()
		if f.is_kneeling():
			break
	_check(f.is_kneeling() and hits > 1 and _count(&"kneel") == 1, "enough damage drops him to one knee (%d heavies)" % hits)
	_check(f.gild_ratio() == 0.0, "the stagger starts over")
	_press(d, 0, B.LIGHT, Vector2.ZERO, 2)
	_run(d, Tuning.boss.gilded_kneel_frames - 20)
	_check(f.is_kneeling(), "he can't mash out of it")
	_run(d, 40)
	_check(not f.is_kneeling(), "then he gets up")


## Golden, on his knee, `c1` standing in front of him.
func _kneeling(c1: StringName) -> MatchDirector:
	var d := _match(2.0, SWORD, -1, c1)
	var f := _to_gold(d)
	d.fighter_for_slot(1).global_position = f.global_position + f._fwd() * 1.9
	f._gild_damage = Tuning.boss.gilded_stagger_damage
	_run(d, 3)
	return d


## Nothing takes the kneel away, and nobody gets round "never thrown".
func _test_gilded_loopholes() -> void:
	var d := _kneeling(&"brawler")
	var f := d.fighter_for_slot(0)
	f._hold_for_teleport(28)
	_run(d, 60)
	_check(f.is_kneeling(), "a teleport follow-up leaves him on his knee")
	d = _kneeling(&"dragon_warden")
	f = d.fighter_for_slot(0)
	f._add_frost(Tuning.boss.frost_max)
	_run(d, 10)
	_check(f.is_kneeling(), "frost doesn't freeze him out of it")
	# The Grappler: his iron grip, then his arm-lock counter.
	d = _match(2.0, SWORD, -1, &"dragon_grappler")
	f = _to_gold(d)
	var foe := d.fighter_for_slot(1)
	foe.global_position = f.global_position + f._fwd() * 2.0
	f._start_move_id(&"dragon_emperor_gold_bite")
	var thrown := false
	var bitten := false
	for i in 90:
		d.step()
		thrown = thrown or f.current_state_name() == &"thrown"
		bitten = bitten or foe.current_state_name() == &"thrown"
	_check(bitten and not thrown, "the maw bites a Grappler, no iron grip about it")
	d = _match(2.0, SWORD, -1, &"dragon_grappler")
	f = _to_gold(d)
	foe = d.fighter_for_slot(1)
	foe.global_position = f.global_position + f._fwd() * 2.0
	foe._face_target(TAU)
	var fist := CharacterRegistry.load_def(GOLD).move(&"dragon_emperor_gold_fist1")
	f._start_move_id(fist.id)
	thrown = false
	for i in fist.total() + 30:
		if f.state_frame() == fist.startup - 1 and _count(&"counter_guard", 1) == 0:
			foe._enter(Fighter.State.COUNTER)
		d.step()
		thrown = thrown or f.current_state_name() == &"thrown"
	_check(_count(&"counter_guard", 1) == 1 and not thrown, "a throw counter stops his fist, but doesn't hold him")
	# A perfect duck: no free kneel, a share of the stagger.
	d = _match(2.0)
	f = _to_gold(d)
	foe = d.fighter_for_slot(1)
	var hb := Hitbox.new()
	hb.attacker = f
	hb.is_melee = true
	foe._dodge_dir = InputFrame.Dodge.FORWARD
	foe._on_perfect_dodge(hb)
	_check(not f.is_kneeling() and is_equal_approx(f._gild_damage, Tuning.boss.gilded_duck_stagger),
			"a perfect duck fills his stagger")


## The maw: a second lunge after a miss; held, the victim takes the ticks, and
## mashing gets it out sooner.
func _test_bite() -> void:
	var bite := CharacterRegistry.load_def(GOLD).move(&"dragon_emperor_gold_bite")
	var d := _match(2.2)
	var f := _to_gold(d)
	var foe := d.fighter_for_slot(1)
	foe.global_position = Vector3(0.0, 0.0, -9.0)
	f.global_position = Vector3(0.0, 0.0, 9.0)
	f._start_move_id(bite.id)
	_run(d, bite.total() + 4)
	_check(f.current_move() != null and f.current_move().id == &"dragon_emperor_gold_bite_2", "a missed bite lunges again")
	var held := [0, 0]
	for mash in 2:
		d = _match(2.2)
		f = _to_gold(d)
		foe = d.fighter_for_slot(1)
		foe.global_position = f.global_position + f._fwd() * 2.2
		var before := foe.health
		f._start_move_id(bite.id)
		for i in 240:
			if mash == 1 and foe.current_state_name() == &"thrown" and i % 5 == 0:
				_press(d, 1, B.LIGHT, Vector2.ZERO, 2)
			d.step()
			held[mash] += int(foe.current_state_name() == &"thrown")
		_check(foe.health < before and not foe.is_ko(), "the bite hurts (%.0f) and doesn't kill" % (before - foe.health))
	_check(held[0] >= bite.hold_frames and held[1] < held[0] - 15, "mashing gets out sooner (%s frames)" % [held])


## The whole blade cuts, from his body to its point: every blade move, every
## body, held at every distance from touching him to the end of the sword.
func _test_hugging() -> void:
	const TIP := 4.2
	for id: StringName in [&"dragon_emperor_cut1", &"dragon_emperor_cut2", &"dragon_emperor_cut3", &"dragon_emperor_cleave",
			&"dragon_emperor_level", &"dragon_emperor_reap", &"dragon_emperor_shove_cut", &"dragon_emperor_triumph",
			&"dragon_emperor_triumph_2", &"dragon_emperor_triumph_3"]:
		var missed := []
		for c in CharacterRegistry.ids():
			for share: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
				var d := _match(1.6, SWORD, -1, c)
				var f := d.fighter_for_slot(0)
				var foe := d.fighter_for_slot(1)
				var gap := lerpf(f.tuning.body_radius + foe.tuning.body_radius + 0.02, TIP, share)
				f._start_move_id(id)
				var m := f.current_move()
				var before := foe.health
				for i in m.startup + m.active + 1:
					foe.global_position = f.global_position + f._fwd() * gap
					d.step()
				if foe.health == before:
					missed.append("%s at %.2f m" % [c, gap])
		_check(missed.is_empty(), "%s cuts all along the blade %s" % [id, missed])


## Degrees the drawn right hand is turned from its wrist joint.
func _hand_turn(v: FighterVisual) -> float:
	var bone := v._skeleton.find_bone(&"wr_r")
	return rad_to_deg(v._skeleton.get_bone_pose_rotation(bone).angle_to((v._joints[&"wr_r"] as Node3D).quaternion))


## The drawn hand turns round the greatsword's grip while he holds it, through
## the change until he lets go of it in the floor, and is a plain claw from
## then on (round the grip again on a new round).
func _test_sword_hand() -> void:
	var d := _match()
	var f := d.fighter_for_slot(0)
	var turn := func() -> float:
		(f.get_node(^"Visual") as FighterVisual)._process(1.0 / 60.0)  # (looked up: a new form replaces it)
		return _hand_turn(f.get_node(^"Visual"))
	if not f.has_node(^"Visual"):
		var v := FighterVisual.new()
		v.name = "Visual"
		f.add_child(v)
	_check(absf(turn.call() - FighterVisual.WEAPON_HAND_TURN) < 0.1, "the hand is turned round the grip")
	f.health = f.tuning.max_health * Tuning.story.final_boss_phase_at[0] / 1000.0
	d.step()
	_check(f.boss_phase == 1 and absf(turn.call() - FighterVisual.WEAPON_HAND_TURN) < 0.1, "still on it as the change starts")
	_run(d, Tuning.boss.blade_release_frame - 2 - f.state_frame())
	_check(absf(turn.call() - FighterVisual.WEAPON_HAND_TURN) < 0.1, "and until he lets go")
	_run(d, 4)
	_check(turn.call() < 0.1, "let go: a plain hand")
	_run(d, Tuning.boss.blade_change_frames)
	_check(f.current_state_name() == &"idle" and turn.call() < 0.1, "and in the Dragon Hand's fight")
	f.reset_for_round(f.global_transform)
	_check(absf(turn.call() - FighterVisual.WEAPON_HAND_TURN) < 0.1, "a new round: round the grip again")
