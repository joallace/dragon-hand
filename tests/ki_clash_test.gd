extends Node
## Ki clashes (CombatSystem._clash_ki): opposing ki entities that touch
## compare MoveData.ki_power; the stronger swallows the weaker and keeps
## going, equal ki blasts cancel each other out. A small blast fired into a
## beam no longer flies through it and knocks the caster out of the beam.
## Save/load across a clash re-simulates identically. Run as a scene:
##   godot --headless res://tests/ki_clash_test.tscn

const B := InputFrame.Btn
const DIST := 12.0

var _failures := 0
var _hits: Array[int] = [0, 0]
var _swallows: Array[int] = [0, 0]


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_powers, _test_beam_swallows_blast, _test_equal_blasts_cancel,
		_test_charged_swallows_blast, _test_ultimate_swallows_beam, _test_teammates_pass,
		_test_save_load_across_clash,
	]
	for t in tests:
		t.call()
	print("KI CLASH TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


# --- harness ------------------------------------------------------------------

func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _new_match(distance: float = DIST) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	_hits = [0, 0]
	_swallows = [0, 0]
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	cfg.rng_seed = 7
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
		var pos := Vector3(0, 0, distance * 0.5 if i == 0 else -distance * 0.5)
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		d.fighters[i].ki = d.fighters[i].ki_max()
		d.fighters[i].event.connect(func(kind: StringName, _data: Dictionary) -> void:
			if kind == &"hit":
				_hits[i] += 1
			elif kind == &"ki_swallow":
				_swallows[i] += 1)
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	return d


func _src(d: MatchDirector, slot: int) -> ScriptedInput:
	return d.sources[slot] as ScriptedInput


func _next(d: MatchDirector, slot: int) -> int:
	return d.tick + 1 - _src(d, slot).start_tick


func _run(d: MatchDirector, n: int) -> void:
	for i in n:
		d.step()


func _run_until(d: MatchDirector, cond: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if cond.call():
			return true
		d.step()
	return cond.call()


func _shot(f: Fighter, move_id: StringName) -> MoveData:
	var m := f.def.move(move_id)
	return m.spawn_move if m != null else null


## Spawn a ki blast from `f` straight at `at` (chest height).
func _blast(d: MatchDirector, f: Fighter, shot: MoveData, at: Fighter) -> KiBlast:
	var blast := KiBlast.new()
	d.spawn_entity(blast)
	var up := Vector3.UP * shot.hitbox_offset.y
	blast.launch(f, shot, f.global_position + up - f.global_basis.z * shot.hitbox_offset.z, at.global_position + up)
	return blast


func _beams(d: MatchDirector) -> Array:
	return d.entities.filter(func(e: SimEntity) -> bool: return e is Beam and not e.sim_dead)


# --- tests ----------------------------------------------------------------------

func _test_powers() -> void:
	var d := _new_match()
	var f := d.fighters[0]
	var blast := _shot(f, f.def.ki_blast)
	var charged := _shot(f, &"brawler_ki_blast_charged")
	var beam := _shot(f, f.def.super2)
	var ult := _shot(f, f.def.ultimate)
	_check(blast != null and charged != null and beam != null and ult != null, "brawler has every ki payload")
	if blast == null or charged == null or beam == null or ult == null:
		return
	_check(blast.ki_power > 0 and blast.ki_power < charged.ki_power and charged.ki_power < beam.ki_power
		and beam.ki_power < ult.ki_power, "ki power: blast %d < charged %d < beam %d < ultimate %d"
		% [blast.ki_power, charged.ki_power, beam.ki_power, ult.ki_power])
	for id in CharacterRegistry.ids():
		for m in CharacterRegistry.load_def(id).moves:
			# A ground hazard (Bulk's ring) is no ki: it never clashes.
			if m.spawn_move != null and not String(m.spawn_kind).begins_with("hazard_"):
				_check(m.spawn_move.ki_power > 0, "%s: %s payload has ki power" % [id, m.id])


## The reported bug: P2 answers a beam with a small blast. The blast must
## die in the beam, the beam keeps going, and P1 is never hit.
func _test_beam_swallows_blast() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	_src(d, 0).press(0, B.SPECIAL)
	# P2 fires as the beam spawns, so the two meet mid-way.
	_run_until(d, func() -> bool: return not _beams(d).is_empty(), 200)
	var beam := _beams(d)[0] as Beam if not _beams(d).is_empty() else null
	if not _check(beam != null, "beam spawns"):
		return
	var blast := _blast(d, p2, _shot(p2, p2.def.ki_blast), p1)
	_run_until(d, func() -> bool: return blast.sim_dead, 60)
	_check(blast.sim_dead and _hits[0] == 0, "blast dies in the beam without hitting P1 (P1 hits taken %d)" % _hits[0])
	_check(not beam.sim_dead, "beam survives the clash")
	_check(_swallows[0] == 1, "P1 reports one ki_swallow (%d)" % _swallows[0])
	_run_until(d, func() -> bool: return beam.sim_dead, 200)
	_check(_hits[0] == 0 and is_equal_approx(p1.health, p1.tuning.max_health), "P1 untouched (hp %.1f)" % p1.health)
	_check(_hits[1] > 0, "beam still reaches P2 (%d hits)" % _hits[1])


func _test_equal_blasts_cancel() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	var a := _blast(d, p1, _shot(p1, p1.def.ki_blast), p2)
	var b := _blast(d, p2, _shot(p2, p2.def.ki_blast), p1)
	_run_until(d, func() -> bool: return a.sim_dead or b.sim_dead, 60)
	_check(a.sim_dead and b.sim_dead, "equal blasts cancel each other (dead %s / %s)" % [a.sim_dead, b.sim_dead])
	var gap := a.global_position.distance_to(b.global_position)
	_check(gap <= a.move.hitbox_radius + b.move.hitbox_radius + a.move.travel_speed / 30.0,
		"they die where they meet (%.2f m apart)" % gap)
	_run(d, 60)
	_check(_hits[0] == 0 and _hits[1] == 0, "nobody hit (%d / %d)" % _hits)


func _test_charged_swallows_blast() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	var big := _blast(d, p1, _shot(p1, &"brawler_ki_blast_charged"), p2)
	var small := _blast(d, p2, _shot(p2, p2.def.ki_blast), p1)
	_run_until(d, func() -> bool: return small.sim_dead, 60)
	_check(small.sim_dead and not big.sim_dead, "charged blast swallows the small one")
	_run_until(d, func() -> bool: return big.sim_dead, 120)
	_check(_hits[1] == 1 and _hits[0] == 0, "charged blast goes on to hit P2 (P2 %d, P1 %d)" % [_hits[1], _hits[0]])


## Ultimate vs beam (both fired by input): the beam is swallowed.
func _test_ultimate_swallows_beam() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	_src(d, 0).stick(0, 2, Vector2(0, -1)).press(0, B.SPECIAL)
	_run_until(d, func() -> bool: return not _beams(d).is_empty(), 300)
	var ult := _beams(d)[0] as Beam if not _beams(d).is_empty() else null
	if not _check(ult != null and ult.move == _shot(p1, p1.def.ultimate), "ultimate fires"):
		return
	_src(d, 1).press(_next(d, 1), B.SPECIAL)
	_run_until(d, func() -> bool: return _beams(d).size() > 1 or ult.sim_dead, 200)
	var beam: Beam = null
	for e in _beams(d):
		if e != ult:
			beam = e
	if not _check(beam != null, "P2's beam fires into the ultimate"):
		return
	_run_until(d, func() -> bool: return beam.sim_dead or ult.sim_dead, 120)
	_check(beam.sim_dead and not ult.sim_dead, "ultimate swallows the beam")
	_check(_hits[0] == 0, "P1 untouched (%d)" % _hits[0])


## Allies' projectiles don't swallow each other.
func _test_teammates_pass() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	p2.team = p1.team
	var a := _blast(d, p1, _shot(p1, &"brawler_ki_blast_charged"), p2)
	var b := _blast(d, p2, _shot(p2, p2.def.ki_blast), p1)
	_run(d, 8)
	_check(not a.sim_dead and not b.sim_dead, "same-team blasts pass through each other")


func _test_save_load_across_clash() -> void:
	var d := _new_match()
	var p1 := d.fighters[0]
	var p2 := d.fighters[1]
	_blast(d, p1, _shot(p1, &"brawler_ki_blast_charged"), p2)
	_blast(d, p2, _shot(p2, p2.def.ki_blast), p1)
	_run(d, 2)
	var snap := d.save_state()
	var trace := func() -> Array:
		var out := []
		for i in 30:
			d.step()
			out.append([d.entities.size(), p1.health, p2.health])
		return out
	var first: Array = trace.call()
	d.load_state(snap)
	var second: Array = trace.call()
	_check(first == second and first[0][0] == 2 and first[-1][0] < 2, "save/load across the clash re-simulates identically")
