extends Node
## Restart in place (docs/web_performance.md, rematch open item A):
## MatchDirector.restart() must put the sim exactly where a freshly built
## director starts, so a restarted match plays out tick for tick like a new
## one (same config, same seed). Run as a scene:
##   godot --headless res://tests/restart_test.tscn

## Ticks compared after each restart, and the hash stride.
const COMPARE := 1500
const STRIDE := 50
## Ticks played before restarting: mid-fight, and long enough to end it.
const MID := 700
const LONG := 6000

var _failures := 0


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_versus_mid_fight, _test_versus_after_match_over, _test_coop_mid_run,
		_test_coop_after_run, _test_restart_twice, _test_paused_and_commands,
		_test_no_restart_point,
	]
	for t in tests:
		t.call()
	print("RESTART TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _versus() -> MatchConfig:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.VERSUS_CPU)
	cfg.round_time_seconds = 20
	cfg.rounds_to_win = 1
	cfg.rng_seed = 77
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = 7
		cfg.players.append(p)
	return cfg


func _coop() -> MatchConfig:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	cfg.round_time_seconds = 30
	cfg.rng_seed = 4321
	cfg.coop = CoopConfig.new()
	cfg.coop.enemy_count = 6
	cfg.coop.enemy_level = 3
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = 7
		cfg.players.append(p)
	return cfg


func _director(cfg: MatchConfig) -> MatchDirector:
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	return d


func _drop(d: MatchDirector) -> void:
	remove_child(d)
	d.queue_free()


## StateHash at tick 0 and every STRIDE ticks up to COMPARE (stops early at
## MATCH_OVER + a little, like the real match scene would).
func _trace(d: MatchDirector) -> PackedInt64Array:
	var out := PackedInt64Array([StateHash.of(d)])
	for i in COMPARE:
		d.step()
		if d.tick % STRIDE == 0:
			out.append(StateHash.of(d))
	return out


## A fresh director's trace vs one restarted after `before` ticks.
func _compare(cfg: MatchConfig, before: int, label: String) -> MatchDirector:
	var fresh := _director(cfg)
	var want := _trace(fresh)
	_drop(fresh)
	var d := _director(cfg)
	for i in before:
		d.step()
	var played := d.tick
	d.restart()
	_check(d.tick == 0 and d.phase == MatchDirector.Phase.INTRO and d.round_number == 1,
			"%s: restart is back to the first round's intro (played %d ticks)" % [label, played])
	var got := _trace(d)
	var first_bad := -1
	for i in mini(want.size(), got.size()):
		if want[i] != got[i]:
			first_bad = i * STRIDE
			break
	_check(want.size() == got.size() and first_bad < 0,
			"%s: hashes match a fresh match for %d ticks (first mismatch: %d)" % [label, COMPARE, first_bad])
	return d


func _test_versus_mid_fight() -> void:
	_drop(_compare(_versus(), MID, "versus mid-fight"))


func _test_versus_after_match_over() -> void:
	var cfg := _versus()
	var d := _director(cfg)
	var ended := false
	for i in LONG:
		d.step()
		if d.phase == MatchDirector.Phase.MATCH_OVER:
			ended = true
			break
	_check(ended, "versus: the CPU match ends (to restart from MATCH_OVER)")
	var end_tick := d.tick
	_drop(d)
	_drop(_compare(cfg, end_tick + 30 if ended else LONG, "versus after match over"))


func _test_coop_mid_run() -> void:
	var cfg := _coop()
	var d := _compare(cfg, MID, "co-op mid-run")
	_drop(d)


func _test_coop_after_run() -> void:
	var cfg := _coop()
	var d := _director(cfg)
	for i in LONG:
		d.step()
		if d.phase == MatchDirector.Phase.MATCH_OVER:
			break
	var enemies_before := d.fighters.size() - cfg.players.size()
	var removed: Array[SimEntity] = []  # (a lambda captures an int by value)
	d.entity_removed.connect(func(e: SimEntity) -> void: if e is Fighter: removed.append(e))
	d.restart()
	_check(d.fighters.size() >= cfg.players.size() and d.coop.enemies_left() == cfg.coop.enemy_count,
			"co-op: the restarted run queues its enemies again (left %d)" % d.coop.enemies_left())
	_check(enemies_before > 0 and removed.size() == enemies_before,
			"co-op: enemies from the last run leave through entity_removed (%d of %d)" % [removed.size(), enemies_before])
	_drop(d)
	_drop(_compare(cfg, LONG, "co-op after the run"))


func _test_restart_twice() -> void:
	var cfg := _versus()
	var fresh := _director(cfg)
	var want := _trace(fresh)
	_drop(fresh)
	var d := _director(cfg)
	for i in MID:
		d.step()
	d.restart()
	for i in MID / 2:
		d.step()
	d.restart()
	var got := _trace(d)
	_check(got == want, "a second restart is still a fresh match")
	var ids := d.fighters.map(func(f: Fighter) -> int: return f.sim_id)
	_check(ids == [1, 2], "config fighters keep their sim_ids: %s" % [ids])
	_drop(d)


func _test_paused_and_commands() -> void:
	var d := _director(_versus())
	var started: Array[int] = []
	var phases: Array = []
	var seconds: Array[int] = []
	for i in 200:
		d.step()
	d.paused = true
	d.paused = false  # logs a RESYNC_INPUTS command
	d.add_command({"tick": d.tick + 5, "kind": MatchDirector.CommandKind.FORFEIT, "team": 1})
	d.paused = true
	d.round_started.connect(func(n: int) -> void: started.append(n))
	d.phase_changed.connect(func(p: MatchDirector.Phase) -> void: phases.append(p))
	d.timer_changed.connect(func(s: int) -> void: seconds.append(s))
	d.restart()
	_check(not d.paused, "restart unpauses the sim")
	_check(d.commands().is_empty(), "restart clears the command log")
	_check(started == [1] and phases == [MatchDirector.Phase.INTRO] and seconds == [20],
			"restart fires the first round's signals (round %s, phases %s, timer %s)" % [started, phases, seconds])
	for i in 300:
		d.step()
	_check(d.phase != MatchDirector.Phase.MATCH_OVER, "the old match's forfeit command didn't carry over")
	_drop(d)


func _test_no_restart_point() -> void:
	var d := MatchDirector.new()
	add_child(d)
	_check(not d.can_restart(), "no restart point before setup()")
	_drop(d)
