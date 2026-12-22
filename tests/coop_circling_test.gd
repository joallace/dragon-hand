extends Node
## Co-op: how the enemies wait their turn (CpuBrain "Crowds", God Hand's
## crowd rules in docs/god_hand_reference.md "Enemies as a group"). Default
## Brawl of 4 at level 3, all Brawlers and all Sprites (faster than the
## player), against a player who can't go down and:
##   stands still - waiting enemies circle at a stalking pace without flipping
##     direction all the time, someone is close in front, the others hang back;
##   walks at its target and jabs in reach - it gets there, and the jab
##     connects (hit or guarded) instead of missing one that ran past.
## Before the circling rules (level 3): Sprites circled at 7 m/s and turned
## round ~100 times a minute. Run as a scene:
##   godot --headless res://tests/coop_circling_test.tscn

const S := Fighter.State
const SECONDS := 60
const SEEDS: Array[int] = [1234, 77]
const CHARACTERS: Array[StringName] = [&"brawler", &"sprite"]
## States an enemy waits in.
const WAITING: Array[int] = [S.IDLE, S.WALK, S.GUARD, S.CHARGE, S.CHARGE_END]
const FRONT_HALF_ANGLE := 70.0
const CLOSE := 3.2
## Limits.
const MAX_SIDE_SPEED := 3.0
const MAX_FLIPS_PER_MIN := 25.0
const RIM_SECONDS := 30
## Walking on the spot against the rim, in frames.
const MAX_STUCK_FRAMES := 45
const MIN_CLOSE_IN_FRONT := 0.6
const MIN_JABS_PER_MIN := 20.0
const MIN_CAUGHT := 0.7

var _failures := 0


class Chaser extends InputSource:
	## Walks at the target and jabs (one jab, then walks again) in reach.
	var me: Fighter
	var reach := 0.0
	var _rest := 0

	func _sample(_tick: int) -> InputFrame:
		var f := InputFrame.new()
		f.set_move(Vector2(0.0, 1.0))
		_rest = maxi(_rest - 1, 0)
		if me != null and me.target != null and _rest == 0 and me.state in [S.IDLE, S.WALK]:
			var to := me.target.global_position - me.global_position
			if Vector2(to.x, to.z).length() <= reach:
				f.held = InputFrame.Btn.LIGHT
				_rest = 20
		return f


func _ready() -> void:
	for ch in CHARACTERS:
		for seed_value in SEEDS:
			var tag := "%s, seed %d" % [ch, seed_value]
			var m := _measure(ch, seed_value, ScriptedInput.new())
			print("%s: side speed %.2f m/s, flips %.1f/min, close in front %.1f%%, hits %d" % [
				tag, m.side_speed, m.flips, m.close * 100.0, m.hits])
			_check(m.side_speed <= MAX_SIDE_SPEED, "%s: waiting enemies circle at a stalking pace" % tag)
			_check(m.flips <= MAX_FLIPS_PER_MIN, "%s: they keep their direction" % tag)
			_check(m.close >= MIN_CLOSE_IN_FRONT, "%s: someone is close in front of the player" % tag)
			var c := _measure(ch, seed_value, Chaser.new())
			print("%s: chaser's jabs %d (%.1f/min), connected %.1f%%" % [tag, c.jabs, c.jabs * 60.0 / SECONDS, c.caught * 100.0])
			_check(c.jabs * 60.0 / SECONDS >= MIN_JABS_PER_MIN, "%s: walking at an enemy gets in reach" % tag)
			_check(c.caught >= MIN_CAUGHT, "%s: a jab in reach connects" % tag)
	_test_rim()
	_test_rules()
	print("COOP CIRCLING TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1


func _new_run(character: StringName, seed_value: int, source: InputSource) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	cfg.round_time_seconds = 0
	cfg.rng_seed = seed_value
	cfg.coop = CoopConfig.new()
	cfg.coop.enemy_character = character
	var p := PlayerSlotConfig.new()
	p.slot = 0
	p.input_kind = PlayerSlotConfig.InputKind.CPU
	cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	d.sources[0] = source
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	return d


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _measure(character: StringName, seed_value: int, source: InputSource) -> Dictionary:
	var d := _new_run(character, seed_value, source)
	var player := d.fighters[0]
	var hits := [0]
	player.event.connect(func(kind: StringName, data: Dictionary) -> void:
		if kind == &"hit" and data.get("slot", -1) == 0:
			hits[0] += 1)
	var jabs := {}
	var landed := {}
	var jab := player.def.move(player.def.light_string[0])
	var jab_reach := jab.hitbox_offset.z + jab.hitbox_length + jab.hitbox_radius \
			+ jab.lunge_speed * jab.lunge_frames / 60.0 + player.tuning.body_radius
	if source is Chaser:
		(source as Chaser).me = player
		(source as Chaser).reach = jab_reach
	for f in d.fighters:
		if f.team != 0:
			f.event.connect(func(kind: StringName, data: Dictionary) -> void:
				if kind == &"hit" and data.get("attacker_slot", -1) == 0:
					landed[player.current_move_serial()] = true)
	var ticks := SECONDS * 60
	var last_pos := {}
	var last_side := {}
	var side_sum := 0.0
	var side_ticks := 0
	var wait_ticks := 0
	var flips := 0
	var close := 0
	for n in ticks:
		d.step()
		player.health = player.tuning.max_health
		var here := _flat(player.global_position)
		var fwd := _flat(-player.global_basis.z).normalized()
		var in_front := false
		for f in d.fighters:
			if f == null or f.team == 0 or f.is_ko():
				continue
			var rel := _flat(f.global_position) - here
			if rel.length() <= CLOSE and absf(rad_to_deg(fwd.angle_to(rel))) <= FRONT_HALF_ANGLE:
				in_front = true
			var waiting: bool = f.state in WAITING and not d.encounter.holds_token(f, EncounterDirector.Kind.MELEE) \
					and not d.encounter.holds_token(f, EncounterDirector.Kind.RANGED)
			if waiting:
				wait_ticks += 1
			if waiting and last_pos.has(f.slot) and f.state == S.WALK:
				var step: Vector2 = _flat(f.global_position) - last_pos[f.slot]
				var side := step.dot(rel.normalized().orthogonal()) * 60.0
				if absf(side) > 0.5:
					side_sum += absf(side)
					side_ticks += 1
					if last_side.has(f.slot) and signf(side) != last_side[f.slot]:
						flips += 1
					last_side[f.slot] = signf(side)
			last_pos[f.slot] = _flat(f.global_position)
		if in_front:
			close += 1
		if player.state == S.ATTACK:
			jabs[player.current_move_serial()] = true
		for f in d.fighters:
			if f != null and f.team != 0 and not f.is_ko():
				f.health = f.tuning.max_health
	return {
		"side_speed": side_sum / maxi(side_ticks, 1), "flips": flips * 3600.0 / maxi(wait_ticks, 1),
		"close": float(close) / ticks, "jabs": jabs.size(), "caught": float(landed.size()) / maxi(jabs.size(), 1), "hits": hits[0],
	}


## Player at the arena's rim: no waiting enemy walks on the spot against it.
func _test_rim() -> void:
	var d := _new_run(&"brawler", SEEDS[0], ScriptedInput.new())
	var player := d.fighters[0]
	var stuck := {}
	var longest := 0
	var last := {}
	for n in RIM_SECONDS * 60:
		player.global_position = Vector3(d.arena_radius - player.tuning.body_radius, player.global_position.y, 0.0)
		d.step()
		player.health = player.tuning.max_health
		for f in d.fighters:
			if f.team == 0:
				continue
			var pos := _flat(f.global_position)
			var still: bool = f.state == S.WALK and last.has(f.slot) and pos.distance_to(last[f.slot]) < 0.003
			stuck[f.slot] = stuck.get(f.slot, 0) + 1 if still else 0
			longest = maxi(longest, stuck[f.slot])
			last[f.slot] = pos
	print("rim: longest walk on the spot %d frames" % longest)
	_check(longest <= MAX_STUCK_FRAMES, "at the rim nobody walks on the spot")


func _brain(d: MatchDirector, f: Fighter) -> CpuBrain:
	return (d.sources[f.slot] as CpuInput).brain


## Who the crowd rules apply to, who counts in the queue, when a turn is over.
func _test_rules() -> void:
	var d := _new_run(&"dragon_warden", SEEDS[0], ScriptedInput.new())
	for n in 60:
		d.step()
	_check(not _brain(d, d.fighters[1])._crowded(), "a general as an ordinary enemy keeps its own style")
	d = _new_run(&"brawler", SEEDS[0], ScriptedInput.new())
	for n in 60:
		d.step()
	var f := d.fighters[1]
	var b := _brain(d, f)
	_check(b._crowded(), "an ordinary enemy follows the crowd rules")
	_check(b._crowd_place() < 4 and b._crowd_place() >= 0, "it has a place in the queue")
	# A token lost without an attack doesn't end the turn; a used one does.
	d.encounter.release(f)
	b._rest_until = 0
	b._turn_until = b._clock + 100
	b._token_used = false
	b._had_token = true
	b._wake_on_token()
	_check(b._turn_until > 0 and b._rest_until == 0, "an unused token keeps the turn")
	b._token_used = true
	b._wake_on_token()
	_check(b._turn_until == 0 and b._rest_until > b._clock, "an attack ends the turn and starts the pause")
	var saved := b.save_state()
	b._detour_until = 999
	b._rest_until = 999
	b._circle_dir = -b._circle_dir
	b.load_state(saved)
	_check(var_to_str(b.save_state()) == var_to_str(saved), "crowd state round-trips")
	# At full ki, no waiting enemy keeps charging.
	var over := 0
	var longest := 0
	for n in 1800:
		f.ki = f.ki_max()
		d.step()
		d.fighters[0].health = d.fighters[0].tuning.max_health
		over = over + 1 if f.state == S.CHARGE else 0
		longest = maxi(longest, over)
	_check(longest <= 60, "full ki ends a waiting charge (longest %d frames)" % longest)
