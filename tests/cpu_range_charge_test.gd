extends Node
## CPU ranged moves and ki charging (CpuBrain._useful_range, _charge_up):
##   a ranged move is only an option inside its reach; past it the CPU closes in;
##   a super picked close up comes out (its CHARGE isn't let go before HEAVY);
##   ki is charged in one go, not in many short charges.
## Generals fight a CPU player who can't go down, in their story stage. Before:
## the Zoner breathed (7 m) from 35 m, and 19 of its 31 charges, 18 of the
## Bulwark's 24, ended within 40 frames. Run as a scene:
##   godot --headless res://tests/cpu_range_charge_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const S := Fighter.State
## The later ones only for a general that fired nothing so far (the Phantom
## shoots 1 or 2 times a fight, in some fights never).
const RUN_SEEDS: Array[int] = [21, 22, 23]
const SECONDS := 90
const PLAYER_LEVEL := 3
const MAX_STEPS := 30000
## A charge shorter than this gained less than half a bar.
const SHORT_CHARGE_FRAMES := 40
const MAX_SHORT_SHARE := 0.25
## Farther than any ranged move is useful (m), inside the arena.
const FAR := 30.0
const RANGED: Array[StringName] = [&"blast", &"beam", &"ultimate", &"rush"]
## The farthest a shot may start (m): the longest useful range, plus the steps
## the target takes between the decision and the move.
const DRIFT := 1.0

var _failures := 0
var _charges := 0  # by every general
var _short := 0


func _ready() -> void:
	Tuning.story.general_entry_ratio = 0.5  # minions fight beside the general here
	Tuning.story.ringside_arenas = []  # few charges per seed: seats would only reshuffle them
	_test_options()
	_test_close_super()
	_test_new_token()
	for id in CharacterRegistry.GENERAL_IDS:
		_test_general(id)
	# Over every general: one fight has only 1 or 2 charges, too few for a share.
	_check(_short <= _charges * MAX_SHORT_SHARE, "%d of %d ki charges short by choice" % [_short, _charges])
	print("CPU RANGE CHARGE TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1


## 1v1 against an idle target `distance` away, the CPU in slot 1 (full ki).
func _duel(id: StringName, distance: float) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.VERSUS_CPU)
	cfg.round_time_seconds = 0
	cfg.rng_seed = 5
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = Tuning.cpu.level_count() - 1
		p.character_id = id
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	d.sources[0] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in 2:
		var pos := Vector3(0, 0, distance * 0.5 if i == 0 else -distance * 0.5)
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		d.fighters[i].ki = d.fighters[i].ki_max()
	return d


func _test_options() -> void:
	for id in CharacterRegistry.all_ids():
		var d := _duel(id, FAR)
		var brain := (d.sources[1] as CpuInput).brain
		var far := brain._neutral_options(FAR)
		_check(not RANGED.any(func(k: StringName) -> bool: return far.has(k))
				and (far.has(&"close_in") or brain._p(brain.cfg.blast_chance) <= 0.0),
				"%s: nothing thrown from %.0f m, closes in (%s)" % [id, FAR, far.keys()])
		var near := brain._neutral_options(d.fighters[1].tuning.close_combat_range + 1.0)
		_check(near.has(&"blast") or brain._p(brain.cfg.blast_chance) <= 0.0,
				"%s: ki blasts stay an option at mid range" % id)
		for role: StringName in [&"ki_blast", &"super1", &"super2", &"ultimate"]:
			var m := d.fighters[1].def.move(d.fighters[1].def.get(role))
			if m != null and m.spawn_kind == &"beam":
				_check(brain._useful_range(m) < m.spawn_move.hitbox_offset.z + m.spawn_move.hitbox_length
						+ m.spawn_move.hitbox_radius, "%s: %s stays inside the beam's length" % [id, role])


## CHARGE + HEAVY planned next to the target: the super starts.
func _test_close_super() -> void:
	var d := _duel(&"brawler", 2.0)
	var cpu := d.fighters[1]
	var brain := (d.sources[1] as CpuInput).brain
	brain._clear_plan()
	brain._next_think = brain._clock + 60
	d.step()
	brain._special(brain._clock + 1, 1.0)
	var started := false
	for i in 10:
		d.step()
		started = started or (cpu.current_move() != null and cpu.current_move().id == cpu.def.super1)
	_check(started, "a super planned at 2 m comes out")


## A boss gets its token the moment it asks: the wake that follows must not
## let go of the super it just planned, out of a guard either.
func _test_new_token() -> void:
	var d := _boss_fight(&"dragon_bulwark", RUN_SEEDS[0])
	var boss := _boss(d)
	var brain := (d.sources[d.fighters.find(boss)] as CpuInput).brain
	# Tokens are only given in the target's view: have it face the boss.
	var to_boss := boss.global_position - boss.target.global_position
	to_boss.y = 0.0
	boss.target.global_basis = Basis.looking_at(to_boss.normalized())
	for from: int in [S.IDLE, S.GUARD, S.CHARGE]:
		d.encounter.release(boss)
		boss._enter(from)
		brain._clear_plan()
		brain._special(brain._clock, 0.0)
		brain._had_token = false
		d.encounter.request_token(boss, boss.target, EncounterDirector.Kind.RANGED)
		brain._wake_on_token()
		_check(brain._had_token and brain._special_planned(),
				"a new token keeps the planned super (from state %d)" % from)
	brain._clear_plan()
	brain._hold(InputFrame.Btn.CHARGE, brain._clock, 100)
	_check(not brain._special_planned(), "a plain ki charge is no super")


func _test_general(id: StringName) -> void:
	var charges := 0
	var short := 0
	var rushed := 0
	var shots := 0
	var farthest := {}
	for run_seed in RUN_SEEDS:
		if run_seed != RUN_SEEDS[0] and (shots > 0 or id in [&"dragon_grappler", &"dragon_clawer"]):
			break
		var d := _boss_fight(id, run_seed)
		var boss := _boss(d)
		if boss == null:
			_check(false, "%s comes out" % id)
			return
		var brain := (d.sources[d.fighters.find(boss)] as CpuInput).brain
		var was := boss.state
		var began := 0
		var cut_at := -1
		var serial := boss.current_move_serial()
		for i in SECONDS * Tuning.match_rules.tick_rate:
			var player := d.fighters[0]
			player.health = player.tuning.max_health
			boss.health = maxf(boss.health, boss.tuning.max_health * 0.6)
			d.step()
			if boss.state == S.CHARGE and was != S.CHARGE:
				began = i
				# (CHARGE is also how a super starts: only its ki charges count.)
				if cut_at >= 0 and not brain._special_planned():
					rushed += int(i - cut_at < brain.cfg.charge_retry_frames)
			elif was == S.CHARGE and boss.state != S.CHARGE and boss.state != S.ATTACK:
				charges += 1
				var closed_in := brain._dist() < brain.cfg.charge_abort_distance
				short += int(i - began < SHORT_CHARGE_FRAMES and not closed_in and boss.state == S.CHARGE_END)
				cut_at = i if closed_in else -1
			was = boss.state
			if boss.state == S.ATTACK and boss.current_move_serial() != serial:
				serial = boss.current_move_serial()
				var m := boss.current_move()
				# A lob is a held ki blast: decided at the blast's range.
				var blast := boss.def.move(boss.def.ki_blast)
				var limit := brain._useful_range(blast if m.id == blast.charge_move else m)
				if m.spawn_kind == &"hazard_line":
					limit = brain.cfg.ground_hazard_max_range
				if m.spawn_kind != &"" and limit < INF:
					shots += 1
					farthest[m.id] = maxf(farthest.get(m.id, -INF), brain._dist() - limit)
	_check((shots >= 1 or id in [&"dragon_grappler", &"dragon_clawer"]) and farthest.values().all(func(over: float) -> bool: return over <= DRIFT),
			"%s: %d ranged moves, all started in useful range (farthest past it: %s)" % [id, shots, farthest])
	_charges += charges
	_short += short
	_check(charges >= 1 and rushed == 0,
			"%s: %d ki charges, %d short by its own choice, %d retried right after being cut short"
			% [id, charges, short, rushed])


## `id` on the field with a couple of minions, against a CPU player.
func _boss_fight(id: StringName, run_seed: int) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	var chars: Array[StringName] = [&"brawler"]
	var run := StoryRun.create(run_seed, chars)
	run.generals[0] = id
	var cfg := run.stage_config()
	cfg.players[0].input_kind = PlayerSlotConfig.InputKind.CPU
	cfg.players[0].cpu_level = PLAYER_LEVEL
	cfg.round_time_seconds = 0
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in MAX_STEPS:
		var boss := _boss(d)
		if boss != null and not boss.is_entering():
			break
		Util.shield_team(d)
		var kept := 0
		for f in Util.enemies(d):
			if f == boss or f.is_ko() or f.is_entering():
				continue
			if d.coop.is_last_wave() and kept < 2:
				kept += 1
			else:
				f.health = 0.0
		d.step()
	return d


func _boss(d: MatchDirector) -> Fighter:
	for f in Util.enemies(d):
		if d.coop.is_boss_slot(f.slot) and not f.is_ko():
			return f
	return null
