extends Node
## Story general kit test: Zoner "the furnace" (`dragon_zoner`,
## docs/story_generals_kits.md §4.2, §5, §6). Proves every exclusive skill rule,
## signature move, special, the Stoked turn, shop exclusion, CPU personality
## verbs, and rollback/save-load determinism.
##   godot --headless res://tests/zoner_kit_test.tscn

const B := InputFrame.Btn
const D := InputFrame.Dodge

var _failures := 0


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_def_and_shop,
		_test_heat_cool_and_vent,
		_test_fireballs_eat_ki,
		_test_lobbed_fireball_and_burning_ground,
		_test_ground_breath_and_flame_burst,
		_test_retreating_breath,
		_test_firestorm_and_fire_breath_ki_guard,
		_test_dragons_furnace_high_and_low,
		_test_the_turn_stoked,
		_test_cpu_personality,
		_test_rollback_and_save_load,
	]
	for t in tests:
		t.call()
	print("ZONER KIT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _match(c0: StringName = &"dragon_zoner", c1: StringName = &"brawler", dist: float = 5.0,
		cpu0: int = -1, loadout0: Dictionary = {}) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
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
	for i in 12:
		d.step()
	return d


func _hazards(d: MatchDirector) -> Array[Hazard]:
	var out: Array[Hazard] = []
	for e in d.entities:
		if e is Hazard and not e.sim_dead:
			out.append(e as Hazard)
	return out


func _blasts(d: MatchDirector) -> Array[KiBlast]:
	var out: Array[KiBlast] = []
	for e in d.entities:
		if e is KiBlast and not e.sim_dead:
			out.append(e as KiBlast)
	return out


static func _press_with_stick(s: ScriptedInput, tick: int, btn: int, v: Vector2, held: int = 2) -> void:
	s.stick_at_tick(tick, tick + held, v)
	s.press_at_tick(tick, btn, held)


# 1. Def, skills, short string, no counter, shop exclusion & taught moves
func _test_def_and_shop() -> void:
	var def := CharacterRegistry.load_def(&"dragon_zoner")
	_check(def.has_skill(&"furnace") and def.has_skill(&"retreating_breath"),
		"zoner has exclusive skills furnace + retreating_breath")
	_check(def.light_string.size() == 2 and def.counter == &"" and def.move(&"dragon_zoner_jab2").cancel_into.is_empty(),
		"zoner is weak up close: 2-hit light string (jab2 terminates), no counter")
	var bad_build := StoryBuild.empty()
	bad_build["loadout"] = {"ultimate": "dragon_zoner/dragon_zoner_furnace"}
	_check(StoryBuild.from_dict(bad_build) == null, "StoryBuild.from_dict rejects exclusive boss moves")
	var base := StoryBuild.all_role_moves()
	var with_z := StoryBuild.all_role_moves([&"dragon_zoner"])
	var added: Array[String] = []
	for r in with_z:
		if not base.has(r):
			added.append(r)
	added.sort()
	var want: Array[String] = [
		"dragon_zoner/dragon_zoner_flame_burst",
		"dragon_zoner/dragon_zoner_ground_breath",
	]
	_check(added == want, "beating zoner teaches ONLY Flame burst & Ground breath (%s)" % str(added))
	# Verify both taught moves equip on Brawler and connect with a dummy at 1.1 m.
	for role: String in ["heavy", "heavy_low"]:
		var ref := want[0] if role == "heavy" else want[1]
		var d := _match(&"brawler", &"brawler", 1.1, -1, {role: ref})
		var dummy := d.fighter_for_slot(1)
		var hp0 := dummy.health
		var s0 := d.sources[0] as ScriptedInput
		_press_with_stick(s0, d.tick + 1, B.HEAVY, Vector2(0, 0 if role == "heavy" else -1))
		for i in 45:
			d.step()
		_check(dummy.health < hp0, "brawler with taught %s connects on dummy" % ref)


# 2. Heat gain, cooling, overheating -> VENT + extra damage
func _test_heat_cool_and_vent() -> void:
	# First measure normal idle jab damage on Zoner.
	var d_norm := _match(&"dragon_zoner", &"brawler", 1.0)
	var zn := d_norm.fighter_for_slot(0)
	var hp_norm0 := zn.health
	(d_norm.sources[1] as ScriptedInput).press_at_tick(d_norm.tick + 1, B.LIGHT)
	for i in 15:
		d_norm.step()
	var norm_dmg := hp_norm0 - zn.health

	var d := _match(&"dragon_zoner", &"brawler", 6.0)
	var z := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	var s0 := d.sources[0] as ScriptedInput
	var s1 := d.sources[1] as ScriptedInput
	z.ki = z.ki_max()
	var flags := {"vented": false}
	z.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"vent_start":
			flags["vented"] = true
	)
	# Fire one Ember: heat increases.
	s0.press_at_tick(d.tick + 1, B.BLAST)
	for i in 22:
		d.step()
	var h1 := z.heat()
	_check(h1 > 0, "firing Ember adds heat (%d)" % h1)
	# Wait past cool delay -> heat cools down.
	for i in Tuning.boss.heat_cool_delay_frames + Tuning.boss.heat_cool_per_frames * 3:
		d.step()
	_check(z.heat() < h1, "heat cools slowly when not breathing (%d -> %d)" % [h1, z.heat()])
	# Spam Fire breath until heat hits cap -> enters VENT (keep Brawler out of breath range).
	p.global_position = Vector3(0.0, 0.0, -11.0)
	var guard_loop := 0
	while not z.is_venting() and guard_loop < 600:
		z.ki = z.ki_max()
		if z.current_state_name() == &"idle":
			s0.press_at_tick(d.tick + 1, B.SPECIAL)
		d.step()
		guard_loop += 1
	_check(z.is_venting() and flags["vented"], "hitting heat cap forces VENT state (ticks %d)" % guard_loop)
	# Hit venting zoner with the same jab.
	p.global_position = z.global_position + Vector3(0.0, 0.0, -1.0)
	var hp_v0 := z.health
	s1.press_at_tick(d.tick + 1, B.LIGHT)
	for i in 15:
		d.step()
	var vent_dmg := hp_v0 - z.health
	_check(norm_dmg > 0.0 and vent_dmg > norm_dmg * 1.25,
		"venting zoner takes extra damage (%.2f vs %.2f)" % [vent_dmg, norm_dmg])
	_check(z.heat() == 0, "heat resets to 0 after being punished out of vent")


# 3. Fireballs eat player ki blasts (high ki_power)
func _test_fireballs_eat_ki() -> void:
	var d := _match(&"dragon_zoner", &"brawler", 8.0)
	var z := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	z.ki = z.ki_max()
	p.ki = p.ki_max()
	var flags := {"swallowed": false}
	z.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"ki_swallow":
			flags["swallowed"] = true
	)
	var hp0 := p.health
	(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, B.BLAST)
	(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.BLAST)
	for i in 60:
		d.step()
	_check(flags["swallowed"] and p.health < hp0 and is_equal_approx(z.health, z.tuning.max_health),
		"zoner fireball swallows brawler ki blast and hits brawler")
	# Equal-tier Beam super swallows Zoner's fireball instead of letting it pass through.
	var d2 := _match(&"dragon_zoner", &"brawler", 7.0)
	var z2 := d2.fighter_for_slot(0)
	var p2 := d2.fighter_for_slot(1)
	z2.ki = z2.ki_max()
	p2.ki = p2.ki_max()
	var bflags := {"beam_swallow": false}
	p2.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"ki_swallow":
			bflags["beam_swallow"] = true
	)
	var p2_hp0 := p2.health
	(d2.sources[1] as ScriptedInput).press_at_tick(d2.tick + 1, B.SPECIAL)
	(d2.sources[0] as ScriptedInput).press_at_tick(d2.tick + 12, B.BLAST)
	for i in 55:
		d2.step()
	_check(bflags["beam_swallow"] and is_equal_approx(p2.health, p2_hp0),
		"player Beam super swallows Zoner Ember instead of letting it pass through")


# 4. Lobbed fireball arcs under gravity and leaves burning ground; jump clears fire
func _test_lobbed_fireball_and_burning_ground() -> void:
	var d := _match(&"dragon_zoner", &"brawler", 7.5)
	var z := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	z.ki = z.ki_max()
	var s0 := d.sources[0] as ScriptedInput
	# Hold BLAST past charge_hold_frames -> Lobbed fireball.
	s0.press_at_tick(d.tick + 1, B.BLAST, z.tuning.charge_hold_frames + 10)
	var saw_lob := false
	var saw_patch := false
	for i in 110:
		d.step()
		if z.current_move() != null and z.current_move().id == &"dragon_zoner_lobbed_fireball":
			saw_lob = true
		if not _hazards(d).is_empty():
			saw_patch = true
			break
	_check(saw_lob and saw_patch, "held ki blast fires Lobbed fireball and leaves a fire patch")
	# Place Brawler in the fire patch: takes periodic burn damage.
	var h := _hazards(d)[0]
	p.global_position = Vector3(h.global_position.x, 0.0, h.global_position.z)
	var hp_before := p.health
	for i in Tuning.boss.fire_patch_hit_interval_frames + 6:
		d.step()
	var burned_once := p.health < hp_before
	var hp_mid := p.health
	for i in Tuning.boss.fire_patch_hit_interval_frames + 6:
		d.step()
	_check(burned_once and p.health < hp_mid, "burning ground hurts standing victim repeatedly")
	_test_overlapping_fire()
	# Place Brawler jumping above patch height: takes 0 damage while airborne above height.
	var d2 := _match(&"dragon_zoner", &"brawler", 6.0)
	var z2 := d2.fighter_for_slot(0)
	var p2 := d2.fighter_for_slot(1)
	(d2.sources[1] as ScriptedInput).press_at_tick(d2.tick + 1, B.JUMP)
	var jumped_high := false
	for i in 18:
		d2.step()
		if p2.global_position.y > Tuning.boss.fire_patch_height:
			jumped_high = true
			break
	var patch_move := CharacterRegistry.load_def(&"dragon_zoner").move(&"dragon_zoner_ground_breath").spawn_move
	Hazard.spawn_fire_patch(d2, z2, patch_move, p2.global_position, false)
	var hp_jump0 := p2.health
	var hp_air_end := hp_jump0
	for i in 12:
		d2.step()
		if p2.global_position.y > Tuning.boss.fire_patch_height:
			hp_air_end = p2.health
	_check(jumped_high and is_equal_approx(hp_air_end, hp_jump0), "jumping clears burning ground cleanly")


## Standing where several patches overlap burns like one patch: once per
## interval, also across a save / load between two burns.
func _test_overlapping_fire() -> void:
	var interval := Tuning.boss.fire_patch_hit_interval_frames
	var patch_move := CharacterRegistry.load_def(&"dragon_zoner").move(&"dragon_zoner_ground_breath").spawn_move
	var burns: Array[int] = []
	for patches: int in [1, 3]:
		var d := _match(&"dragon_zoner", &"brawler", 8.0)
		var p := d.fighter_for_slot(1)
		for i in patches:
			# Laid a few ticks apart, as a breath does: their intervals don't line up.
			Hazard.spawn_fire_patch(d, d.fighter_for_slot(0), patch_move, p.global_position)
			for k in 5:
				d.step()
		var n := 0
		var hp := p.health
		for i in interval * 4:
			d.step()
			if p.health < hp:
				n += 1
			hp = p.health
		burns.append(n)
		if patches == 3:
			var snap := d.save_state().duplicate(true)
			_check(p._burn_wait > 0, "saved between two burns (%d frames to go)" % p._burn_wait)
			for i in interval * 2:
				d.step()
			var want := StateHash.of(d)
			p._burn_wait = 0
			d.load_state(snap.duplicate(true))
			for i in interval * 2:
				d.step()
			_check(StateHash.of(d) == want, "the wait between burns survives save / load")
	_check(burns[0] >= 3 and absi(burns[1] - burns[0]) <= 1,
			"three overlapping patches burn like one (%d vs %d burns)" % [burns[1], burns[0]])


# 5. Ground breath (heavy_low at range) & Flame burst (radial push-off, long recovery)
func _test_ground_breath_and_flame_burst() -> void:
	var d := _match(&"dragon_zoner", &"brawler", 5.5)
	var s0 := d.sources[0] as ScriptedInput
	_press_with_stick(s0, d.tick + 1, B.HEAVY, Vector2(0, -1))
	for i in 24:
		d.step()
	_check(_hazards(d).size() == Tuning.boss.ground_breath_patch_count,
		"Ground breath (back+HEAVY at mid range) spawns %d fire patches in a line" % _hazards(d).size())
	# Flame burst: radial, pushes off a guarding fighter, long recovery.
	var d2 := _match(&"dragon_zoner", &"brawler", 1.8)
	var z2 := d2.fighter_for_slot(0)
	var p2 := d2.fighter_for_slot(1)
	var flags := {"pushed": false}
	p2.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"push_off":
			flags["pushed"] = true
	)
	(d2.sources[1] as ScriptedInput).press_at_tick(d2.tick + 1, B.GUARD, 30)
	(d2.sources[0] as ScriptedInput).press_at_tick(d2.tick + 1, B.HEAVY)
	var fb := z2.def.move(&"dragon_zoner_flame_burst")
	for i in 25:
		d2.step()
	_check(flags["pushed"] and fb.radial and fb.recovery >= 30,
		"Flame burst is radial, pushes off guard, and has long recovery (%df)" % fb.recovery)


# 6. Retreating breath: backflip cancels into Fire breath (super2)
func _test_retreating_breath() -> void:
	var d := _match(&"dragon_zoner", &"brawler", 3.5)
	var z := d.fighter_for_slot(0)
	z.ki = z.ki_max()
	var s0 := d.sources[0] as ScriptedInput
	var t0 := d.tick + 1
	s0.flick(t0, D.BACK)
	s0.press_at_tick(t0 + Tuning.boss.retreat_breath_from_frame, B.SPECIAL)
	var saw_backflip := false
	var cancelled_to_breath := false
	for i in 40:
		d.step()
		if z.current_state_name() == &"dodge" and z.dodge_direction() == D.BACK:
			saw_backflip = true
		if saw_backflip and z.current_move() != null and z.current_move().id == &"dragon_zoner_beam":
			cancelled_to_breath = true
			break
	_check(saw_backflip and cancelled_to_breath, "backflip cancels into Fire breath (Retreating breath)")


# 7. Firestorm (3 fanned fireballs) & Fire breath (ki guard drains ki)
func _test_firestorm_and_fire_breath_ki_guard() -> void:
	var d := _match(&"dragon_zoner", &"brawler", 7.0)
	var z := d.fighter_for_slot(0)
	z.ki = z.ki_max()
	_press_with_stick(d.sources[0] as ScriptedInput, d.tick + 1, B.SPECIAL, Vector2(0, 1))
	var max_blasts := 0
	for i in 24:
		d.step()
		max_blasts = maxi(max_blasts, _blasts(d).size())
	_check(max_blasts == 3, "Firestorm (super1) spawns 3 fanned fireballs (%d)" % max_blasts)
	# Fire breath vs guarding opponent: drains guard ki and crashes at 0 ki.
	var d2 := _match(&"dragon_zoner", &"brawler", 4.5)
	var z2 := d2.fighter_for_slot(0)
	var p2 := d2.fighter_for_slot(1)
	z2.ki = z2.ki_max()
	p2.ki = 18.0
	var ki0 := p2.ki
	var flags := {"crashed": false}
	p2.event.connect(func(k: StringName, _data: Dictionary) -> void:
		if k == &"guard_break":
			flags["crashed"] = true
	)
	(d2.sources[1] as ScriptedInput).press_at_tick(d2.tick + 1, B.GUARD, 70)
	(d2.sources[0] as ScriptedInput).press_at_tick(d2.tick + 1, B.SPECIAL)
	for i in 70:
		d2.step()
	_check(p2.ki < ki0 and flags["crashed"], "Fire breath drains guard ki and crashes guard at 0 ki")


# 8. Dragon's furnace: HIGH sweep (duckable) vs LOW sweep (jumpable + burning ground)
func _test_dragons_furnace_high_and_low() -> void:
	# HIGH sweep: hits standing Brawler, whiffs over ducking Brawler.
	var d_stand := _match(&"dragon_zoner", &"brawler", 5.0)
	var zs := d_stand.fighter_for_slot(0)
	var ps := d_stand.fighter_for_slot(1)
	zs.ki = zs.ki_max()
	var hp_s0 := ps.health
	_press_with_stick(d_stand.sources[0] as ScriptedInput, d_stand.tick + 1, B.SPECIAL, Vector2(0.8, -1.0))
	var pose_hi := &""
	for i in 120:
		d_stand.step()
		if zs.current_move() != null and zs.current_move().id == &"dragon_zoner_furnace":
			pose_hi = zs.current_pose()
	_check(pose_hi == &"furnace_high" and ps.health < hp_s0,
		"Dragon's furnace HIGH sweep plays furnace_high tell and hits standing fighter")

	var d_duck := _match(&"dragon_zoner", &"bulk", 5.0)
	var zd := d_duck.fighter_for_slot(0)
	var pd := d_duck.fighter_for_slot(1)
	zd.ki = zd.ki_max()
	var hp_d0 := pd.health
	var t0 := d_duck.tick + 1
	_press_with_stick(d_duck.sources[0] as ScriptedInput, t0, B.SPECIAL, Vector2(0.8, -1.0))
	# Duck early enough that duck invulnerability expires before center crossing (~65f after freeze):
	# even Bulk (duck_height 1.20 m) clears HIGH Dragon's furnace on geometry alone.
	var freeze := zd.tuning.ultimate_freeze_frames
	(d_duck.sources[1] as ScriptedInput).flick(t0 + freeze + 48, D.FORWARD)
	(d_duck.sources[1] as ScriptedInput).flick(t0 + freeze + 62, D.FORWARD)
	for i in 140:
		d_duck.step()
	_check(is_equal_approx(pd.health, hp_d0), "even Bulk ducking goes cleanly underneath HIGH Dragon's furnace")
	# Standing Sprite (shortest fighter, 1.45 m) is still hit by HIGH Dragon's furnace.
	var d_sprite := _match(&"dragon_zoner", &"sprite", 5.0)
	var zsp := d_sprite.fighter_for_slot(0)
	var psp := d_sprite.fighter_for_slot(1)
	zsp.ki = zsp.ki_max()
	var hp_sp0 := psp.health
	_press_with_stick(d_sprite.sources[0] as ScriptedInput, d_sprite.tick + 1, B.SPECIAL, Vector2(0.8, -1.0))
	for i in 120:
		d_sprite.step()
	_check(psp.health < hp_sp0, "standing Sprite is hit by HIGH Dragon's furnace")

	# LOW sweep: hits standing, cleared by jump, leaves burning ground.
	var d_low := _match(&"dragon_zoner", &"brawler", 5.0)
	var zl := d_low.fighter_for_slot(0)
	var pl := d_low.fighter_for_slot(1)
	zl.ki = zl.ki_max()
	var hp_l0 := pl.health
	_press_with_stick(d_low.sources[0] as ScriptedInput, d_low.tick + 1, B.SPECIAL, Vector2(-0.8, -1.0))
	var pose_lo := &""
	var low_patches := 0
	for i in 130:
		d_low.step()
		if zl.current_move() != null and zl.current_move().id == &"dragon_zoner_furnace":
			pose_lo = zl.current_pose()
		low_patches = maxi(low_patches, _hazards(d_low).size())
	_check(pose_lo == &"furnace_low" and pl.health < hp_l0 and low_patches >= 2,
		"Dragon's furnace LOW sweep plays furnace_low tell, hits grounded, lays %d fire patches" % low_patches)

	var d_jump := _match(&"dragon_zoner", &"brawler", 5.0)
	var zj := d_jump.fighter_for_slot(0)
	var pj := d_jump.fighter_for_slot(1)
	zj.ki = zj.ki_max()
	var hp_j0 := pj.health
	var tj := d_jump.tick + 1
	_press_with_stick(d_jump.sources[0] as ScriptedInput, tj, B.SPECIAL, Vector2(-0.8, -1.0))
	(d_jump.sources[1] as ScriptedInput).press_at_tick(tj + freeze + 54, B.JUMP)
	var jumped_sweep_ok := true
	for i in 115:
		d_jump.step()
		if i == freeze + 72:
			jumped_sweep_ok = is_equal_approx(pj.health, hp_j0)
	_check(jumped_sweep_ok, "jumping clears LOW Dragon's furnace sweep cleanly")


# 9. The turn (Stoked): 50% HP phase transition, longer fire, Ember patches, higher heat cap & longer vent
func _test_the_turn_stoked() -> void:
	var d := _match(&"dragon_zoner", &"brawler", 1.2)
	var z := d.fighter_for_slot(0)
	var p := d.fighter_for_slot(1)
	var flags := {"phase": false}
	z.event.connect(func(k: StringName, data: Dictionary) -> void:
		if k == &"boss_phase_changed" and int(data.get("phase", 0)) == 1:
			flags["phase"] = true
	)
	var cap0 := z.heat_max()
	z.health = z.tuning.max_health * 0.5
	d.step()
	_check(flags["phase"] and z.boss_phase == 1 and z.current_state_name() == &"phase_turn",
		"50% HP triggers Stoked turn (PHASE_TURN state + boss_phase_changed)")
	# Unhittable and unable to act during transition.
	var hp_turn := z.health
	(d.sources[1] as ScriptedInput).press_at_tick(d.tick + 1, B.LIGHT)
	(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, B.LIGHT)
	for i in 20:
		d.step()
	_check(is_equal_approx(z.health, hp_turn) and z.current_state_name() == &"phase_turn",
		"boss is unhittable and unable to act during phase transition")
	for i in Tuning.boss.boss_phase_transition_frames:
		d.step()
	_check(z.current_state_name() == &"idle" and z.heat_max() > cap0,
		"after turn: back to idle, heat cap rose (%d -> %d)" % [cap0, z.heat_max()])
	# Stoked Ember leaves a small fire patch on hit, with Stoked longer lifetime!
	p.global_position = z.global_position + Vector3(5.0, 0.0, 0.0)
	z.ki = z.ki_max()
	(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, B.BLAST)
	for i in 35:
		d.step()
		if not _hazards(d).is_empty():
			break
	var hs := _hazards(d)
	var expected_life := roundi(Tuning.boss.fire_patch_small_lifetime_frames * Tuning.boss.stoked_hazard_lifetime_mult)
	_check(not hs.is_empty() and hs[0].lifetime_frames == expected_life,
		"Stoked Ember leaves small fire patch with extended lifetime (%d)" % (hs[0].lifetime_frames if not hs.is_empty() else 0))


# 10. CPU personality verbs: backs off when close, cools off near full heat at high level
func _test_cpu_personality() -> void:
	# High-level Zoner CPU near full heat pauses firing to cool off instead of venting!
	var d := _match(&"dragon_zoner", &"brawler", 6.5, 7)
	var z := d.fighter_for_slot(0)
	while z.current_state_name() != &"idle" and z.current_state_name() != &"walk":
		d.step()
	z.ki = z.ki_max()
	z._heat = 85
	z._heat_cool_delay = 0
	z._heat_cool_tick = 0
	(d.sources[0] as CpuInput).brain._clear_plan()
	var vented := false
	var cooled := false
	for i in 90:
		d.step()
		if z.is_venting():
			vented = true
		if z.heat() < 85:
			cooled = true
	_check(cooled and not vented, "high-level Zoner CPU pauses near full heat to cool off (heat %d)" % z.heat())
	# Close opponent -> Zoner CPU backs off or uses Flame burst instead of walking in.
	var d2 := _match(&"dragon_zoner", &"brawler", 2.0, 6)
	var z2 := d2.fighter_for_slot(0)
	var p2 := d2.fighter_for_slot(1)
	var used_burst_or_backed := false
	for i in 60:
		d2.step()
		var dist := z2.global_position.distance_to(p2.global_position)
		if dist > 2.6 or (z2.current_move() != null and z2.current_move().id == &"dragon_zoner_flame_burst") \
				or (z2.current_state_name() == &"dodge" and z2.dodge_direction() == D.BACK):
			used_burst_or_backed = true
			break
	_check(used_burst_or_backed, "Zoner CPU keeps range band (backs off / backflips / Flame bursts up close)")


# 11. Rollback / save_state round trip across hazards, phase turn, vent & sweeping furnace
func _test_rollback_and_save_load() -> void:
	var d := _match(&"dragon_zoner", &"brawler", 5.0)
	var z := d.fighter_for_slot(0)
	z.ki = z.ki_max()
	# Spawn a fire patch line, then trigger LOW Dragon's furnace sweep.
	_press_with_stick(d.sources[0] as ScriptedInput, d.tick + 1, B.HEAVY, Vector2(0, -1))
	for i in 45:
		d.step()
	z.ki = z.ki_max()
	_press_with_stick(d.sources[0] as ScriptedInput, d.tick + 1, B.SPECIAL, Vector2(-0.8, -1.0))
	for i in 50:
		d.step()
	var snap := d.save_state().duplicate(true)
	for i in 60:
		d.step()
	var hash_a := StateHash.of(d)
	d.load_state(snap.duplicate(true))
	for i in 60:
		d.step()
	var hash_b := StateHash.of(d)
	_check(hash_a == hash_b, "save/load round trip with live hazards + sweeping furnace produces identical hash")
	# Also verify save/load mid-PHASE_TURN and mid-VENT.
	var d2 := _match(&"dragon_zoner", &"brawler", 5.0)
	var z2 := d2.fighter_for_slot(0)
	z2.health = z2.tuning.max_health * 0.5
	d2.step()
	var snap_p := d2.save_state().duplicate(true)
	for i in 40:
		d2.step()
	var hp_a := StateHash.of(d2)
	d2.load_state(snap_p.duplicate(true))
	for i in 40:
		d2.step()
	var hp_b := StateHash.of(d2)
	_check(hp_a == hp_b, "save/load round trip mid-PHASE_TURN produces identical hash")
	z2._add_heat(200)
	z2._enter_vent()
	for i in 10:
		d2.step()
	var snap_v := d2.save_state().duplicate(true)
	for i in 50:
		d2.step()
	var hv_a := StateHash.of(d2)
	d2.load_state(snap_v.duplicate(true))
	for i in 50:
		d2.step()
	var hv_b := StateHash.of(d2)
	_check(hv_a == hv_b, "save/load round trip mid-VENT produces identical hash")
