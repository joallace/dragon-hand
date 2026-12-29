extends Node
## Headless test for the game -> music hooks that need no music engine:
## MusicState (signals, events, cues with hysteresis and hold) and MatchMusic
## (what a real match publishes). What a song does with them is in
## music_test (needs the extension).
##   godot --headless res://tests/music_hooks_test.tscn

const TICK := 1.0 / 60.0
const MATCH_TICKS := 2400
## Ticks allowed for the rest of a first-to-2 match once round 1 is over
## (up to two more rounds, each ended by the next hit).
const FINAL_TICKS := 4800
const COOP_TICKS := 3600
## Health the test leaves a fighter it wants KO'd: the CPU's next real hit
## does it (and fires the real `ko` event), however even the fight is.
const ONE_HIT_HEALTH := 1.0
## Every signal MatchMusic promises (its header).
const SIGNALS: Array[StringName] = [&"fighting", &"health_min", &"health_local", &"ki_max", &"charging",
	&"combo", &"timer", &"time_left", &"round_number", &"match_point", &"final_round", &"paused",
	&"wave", &"last_wave", &"breather", &"enemies_left", &"downed", &"boss_in"]
## Ticks allowed for the minions of a story stage's last wave to fall.
const BOSS_TICKS := 3600

var _failures := 0
var _changes: Array = []  # [cue, on]


func _ready() -> void:
	_test_cues()
	_test_snapshot()
	_test_default_cues()
	_test_match()
	_test_coop()
	_test_story_boss()
	print("music_hooks_test: %s" % ("FAIL" if _failures > 0 else "PASS"))
	get_tree().quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", what])


func _state(cues: Array[MusicCue]) -> MusicState:
	var state := MusicState.new(cues)
	_changes.clear()
	state.cue_changed.connect(func(cue: StringName, on: bool) -> void: _changes.append([cue, on]))
	return state


func _test_cues() -> void:
	var state := _state([
		MusicCue.make(&"low", "health < 0.3", "health > 0.4"),
		MusicCue.make(&"held", "heat > 0.5", "", 2.0),
		MusicCue.make(&"both", "health < 0.5 and heat > 0.5"),
		MusicCue.make(&"typo", "helth < 0.3"),
	])
	state.update(TICK)
	_check(not state.is_cue_on(&"low") and _changes.is_empty(), "no signals: every cue is off")

	state.set_signal(&"health", 1.0)
	state.set_signal(&"heat", 0.0)
	state.update(TICK)
	_check(not state.is_cue_on(&"low"), "cue off above its threshold")
	state.set_signal(&"health", 0.25)
	state.update(TICK)
	_check(state.is_cue_on(&"low") and _changes == [[&"low", true]], "cue on below it, cue_changed emitted %s" % [_changes])
	state.set_signal(&"health", 0.35)
	state.update(TICK)
	_check(state.is_cue_on(&"low"), "hysteresis: still on between the two thresholds")
	state.set_signal(&"health", 0.45)
	state.update(TICK)
	_check(not state.is_cue_on(&"low"), "off past the off threshold")
	state.set_signal(&"health", 0.35)
	state.update(TICK)
	_check(not state.is_cue_on(&"low"), "hysteresis: stays off between the two thresholds")

	state.set_signal(&"heat", 0.9)
	state.update(TICK)
	_check(state.is_cue_on(&"held") and state.is_cue_on(&"both"), "a condition over two signals")
	state.set_signal(&"heat", 0.0)
	state.update(1.0)
	_check(state.is_cue_on(&"held") and not state.is_cue_on(&"both"), "min_seconds holds a cue whose condition ended")
	state.update(1.5)
	_check(not state.is_cue_on(&"held"), "and lets it go afterwards")
	_check(not state.is_cue_on(&"typo"), "a condition naming an unknown signal is off (one warning above)")

	state.set_signal(&"health", 0.1)
	state.update(TICK)
	_changes.clear()
	state.clear()
	_check(not state.is_cue_on(&"low") and _changes == [[&"low", false]] and not state.has_signal_named(&"health"),
			"clear() drops the signals and turns the cues off")


func _test_snapshot() -> void:
	var state := _state([MusicCue.make(&"low", "health < 0.3")])
	state.set_signal(&"health", 0.2049)
	state.set_signal(&"bad", NAN)
	state.fire(&"ko")
	state.fire(&"ko")
	state.update(TICK)
	var snap := state.snapshot(0.01)
	_check(is_equal_approx(snap["health"], 0.2) and snap["bad"] == 0.0, "signals rounded, not-a-number is 0 %s" % [snap])
	_check(snap["ko"] == 2.0 and state.event_count(&"ko") == 2, "an event is a counter")
	_check(snap["low"] == 1.0, "a cue is 1 / 0")
	var moments := state.take_moments()
	_check(moments == PackedStringArray(["ko", "low"]) and state.take_moments().is_empty(),
			"moments: the events fired and cues changed since the last call, once %s" % [moments])
	state.set_signal(&"health", 0.2012)
	_check(state.snapshot(0.01) == snap, "a change below the precision is no change")
	state.clear()
	snap = state.snapshot(0.01)
	_check(not snap.has("health") and snap["ko"] == 2.0 and snap["low"] == 0.0, "after clear(): no signals, counters kept %s" % [snap])


## The shipped cue conditions parse against what MatchMusic publishes.
func _test_default_cues() -> void:
	var state := _state(Tuning.music.cues)
	for name in SIGNALS:
		state.set_signal(name, 0.0)
	state.set_signal(&"health_min", 1.0)
	state.set_signal(&"time_left", 99.0)
	state.update(TICK)
	_check(state.is_cue_on(&"calm") and not state.is_cue_on(&"danger"), "not fighting: calm")
	state.set_signal(&"fighting", 1.0)
	state.set_signal(&"health_min", 0.2)
	state.set_signal(&"time_left", 10.0)
	state.set_signal(&"final_round", 1.0)
	state.update(TICK)
	var on: Array[StringName] = []
	for cue in Tuning.music.cues:
		if state.is_cue_on(cue.name):
			on.append(cue.name)
	_check(on == [&"danger", &"hurry", &"finale"], "a desperate final round: %s" % [on])
	var late := _state([MusicCue.make(&"late", "round_number >= 3")])
	late.set_signal(&"round_number", 3.0)
	late.update(TICK)
	_check(late.is_cue_on(&"late"), "a cue can read round_number")
	var down := _state(Tuning.music.cues)
	for name in SIGNALS:
		down.set_signal(name, 1.0 if name in [&"fighting", &"health_min", &"downed"] else 0.0)
	down.update(TICK)
	_check(down.is_cue_on(&"danger"), "co-op: a player down is danger even with the rest healthy")


func _config(mode: MatchConfig.Mode, humans: int) -> MatchConfig:
	var cfg := MatchConfig.from_defaults(mode)
	cfg.rng_seed = 11
	for i in humans:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = Tuning.cpu.level_names.size() - 1
		cfg.players.append(p)
	return cfg


## A director with a hub and a MatchMusic, stepped by hand.
func _start(cfg: MatchConfig) -> Array:
	Music.clear_signals()
	var hub := MatchEventHub.new()
	add_child(hub)
	var director := MatchDirector.new()
	director.auto_step = false
	add_child(director)
	var music := MatchMusic.new()
	add_child(music)
	music.set_process(false)
	music.setup(director, hub)
	director.setup(cfg)
	return [director, hub, music]


func _weaken(fighters: Array) -> void:
	for f: Fighter in fighters:
		if is_instance_valid(f) and not f.is_ko():
			f.health = minf(f.health, ONE_HIT_HEALTH)


func _stop(nodes: Array) -> void:
	for node: Node in nodes:
		remove_child(node)
		node.free()


func _test_match() -> void:
	var cfg := _config(MatchConfig.Mode.LOCAL_VERSUS, 2)
	cfg.rounds_to_win = 2
	cfg.round_time_seconds = 180  # a timed round: the clock signals are checked
	var nodes := _start(cfg)
	var director: MatchDirector = nodes[0]
	var music: MatchMusic = nodes[2]
	var hits_before := Music._state.event_count(&"hit") + Music._state.event_count(&"heavy_hit")
	var starts_before := Music._state.event_count(&"round_start")
	var fights_before := Music._state.event_count(&"fight")
	var ends_before := Music._state.event_count(&"round_end")
	var finals_before := Music._state.event_count(&"final_ko")
	music.publish()
	var missing: Array[StringName] = []
	for name in SIGNALS:
		if not Music._state.has_signal_named(name):
			missing.append(name)
	_check(missing.is_empty(), "every signal is published from the start %s" % [missing])
	_check(Music.signal_value(&"fighting") == 0.0 and Music.signal_value(&"health_min") == 1.0
			and Music.signal_value(&"round_number") == 1.0, "round intro: not fighting, full health, round 1")

	var lowest := 1.0
	var in_range := true
	var saw_fighting := false
	var saw_match_point := false
	# An event and the cue flip it causes go out in one push (one moment):
	# the signals are already published when the event fires, before this
	# frame's publish().
	var in_step := true
	for i in MATCH_TICKS:
		var round_ends := Music._state.event_count(&"round_end")
		var fight_calls := Music._state.event_count(&"fight")
		director.step()
		if Music._state.event_count(&"round_end") > round_ends:
			in_step = in_step and Music.signal_value(&"fighting") == 0.0
		if Music._state.event_count(&"fight") > fight_calls:
			in_step = in_step and Music.signal_value(&"fighting") == 1.0
		music.publish()
		# Round 1 ends on a KO so round 2 starts in the window.
		if director.round_number == 1 and director.phase == MatchDirector.Phase.FIGHT:
			_weaken(director.fighters.slice(1))
		saw_fighting = saw_fighting or Music.signal_value(&"fighting") == 1.0
		saw_match_point = saw_match_point or Music.signal_value(&"match_point") == 1.0
		lowest = minf(lowest, Music.signal_value(&"health_min"))
		for name: StringName in [&"health_min", &"health_local", &"ki_max", &"timer"]:
			var v := Music.signal_value(name)
			in_range = in_range and v >= 0.0 and v <= 1.0
	var hits := Music._state.event_count(&"hit") + Music._state.event_count(&"heavy_hit") - hits_before
	_check(saw_fighting and Music._state.event_count(&"fight") > fights_before, "fighting goes to 1 and `fight` fires")
	_check(in_step, "FIGHT! and the round end publish `fighting` with the event (calm flips in the same push)")
	_check(Music._state.event_count(&"round_start") > starts_before, "`round_start` fires (confirmed stream)")
	_check(hits > 0, "CPU fight: %d hits" % hits)
	_check(lowest < 1.0, "health_min follows the damage (lowest %.2f)" % lowest)
	_check(in_range, "ratios stay within 0..1")
	_check(Music.signal_value(&"timer") < 1.0 and Music.signal_value(&"time_left") < cfg.round_time_seconds,
			"the round clock runs (time_left %.1f)" % Music.signal_value(&"time_left"))
	_check(Music.signal_value(&"wave") == 0.0 and Music.signal_value(&"downed") == 0.0, "co-op signals are 0 in versus")
	_check(Music._state.event_count(&"round_end") > ends_before and Music._state.event_count(&"final_ko") == finals_before,
			"a round that leaves the match open: round_end, no final_ko")

	# The round that decides it: final_ko, on the same tick as its round_end.
	var finals := Music._state.event_count(&"final_ko")
	var with_round_end := false
	for i in FINAL_TICKS:
		if director.phase == MatchDirector.Phase.MATCH_OVER:
			break
		var ends := Music._state.event_count(&"round_end")
		director.step()
		music.publish()
		if director.phase == MatchDirector.Phase.FIGHT:
			_weaken(director.fighters.slice(1))
		if Music._state.event_count(&"final_ko") > finals and not with_round_end:
			with_round_end = Music._state.event_count(&"round_end") > ends
	_check(director.phase == MatchDirector.Phase.MATCH_OVER and Music._state.event_count(&"final_ko") == finals + 1
			and with_round_end, "the deciding round fires final_ko once, with its round_end (wins %s)" % [director.wins])

	director.paused = true
	music.publish()
	_check(Music.signal_value(&"paused") == 1.0, "paused: signal set")
	director.paused = false

	# Round stakes read the wins.
	director.wins = PackedInt32Array([1, 0])
	music.publish()
	_check(Music.signal_value(&"match_point") == 1.0 and Music.signal_value(&"final_round") == 0.0, "one team a round away: match point")
	director.wins = PackedInt32Array([1, 1])
	music.publish()
	_check(Music.signal_value(&"final_round") == 1.0, "both a round away: final round")
	print("(saw match point during the fight: %s)" % saw_match_point)

	_stop(nodes)
	_check(not Music._state.has_signal_named(&"health_min"), "leaving the match clears the signals")


## A story stage's last wave: the boss cue is off until the general's
## entrance, on from its first tick, and off again after a restart.
func _test_story_boss() -> void:
	var chars: Array[StringName] = [&"brawler"]
	var cfg := StoryRun.create(21, chars).stage_config()
	cfg.players[0].input_kind = PlayerSlotConfig.InputKind.CPU
	cfg.players[0].cpu_level = Tuning.cpu.level_names.size() - 1
	cfg.coop.waves = [cfg.coop.waves[cfg.coop.waves.size() - 1]]
	var nodes := _start(cfg)
	var director: MatchDirector = nodes[0]
	var music: MatchMusic = nodes[2]
	var state := MusicState.new(Tuning.music.cues)
	var early := false
	for i in BOSS_TICKS:
		director.step()
		music.publish()
		if director.coop.entering_boss() != null:
			break
		early = early or Music.signal_value(&"boss_in") != 0.0
		_weaken(director.fighters.filter(func(f: Fighter) -> bool: return f.team != CoopRun.HUMAN_TEAM))
	_check(director.coop.in_entrance() and not early and Music.signal_value(&"boss_in") == 1.0,
			"story: boss_in rises with the general's entrance, not before")
	for name in SIGNALS:
		state.set_signal(name, Music.signal_value(name))
	state.update(TICK)
	_check(state.is_cue_on(&"boss"), "story: the boss cue is on during the entrance")
	director.restart()
	music.publish()
	_check(Music.signal_value(&"boss_in") == 0.0, "story: a restarted stage has no boss yet")
	_stop(nodes)


func _test_coop() -> void:
	var cfg := _config(MatchConfig.Mode.COOP, 2)
	if cfg.coop == null:
		cfg.coop = CoopConfig.new()
	cfg.coop.structure = CoopConfig.Structure.WAVES
	cfg.coop.endless = true
	cfg.coop.enemy_level = 0  # the players (strongest CPU) have to win some
	# Counted from before setup: the first wave starts in it (round intro).
	var fights := Music._state.event_count(&"fight")
	var wave_starts := Music._state.event_count(&"wave_start")
	var nodes := _start(cfg)
	var director: MatchDirector = nodes[0]
	var music: MatchMusic = nodes[2]
	var kos := Music._state.event_count(&"ko")
	var enemy_kos := Music._state.event_count(&"enemy_ko")
	for i in COOP_TICKS:
		director.step()
		music.publish()
		_weaken(director.fighters.filter(func(f: Fighter) -> bool: return f.team != CoopRun.HUMAN_TEAM))
	var waves := Music._state.event_count(&"wave_start") - wave_starts
	_check(waves >= 2 and Music._state.event_count(&"fight") - fights == waves,
			"co-op: a fight call for the first wave and for each one after a breather (%d waves, %d fights)" \
			% [waves, Music._state.event_count(&"fight") - fights])
	_check(Music._state.event_count(&"enemy_ko") > enemy_kos and Music._state.event_count(&"ko") == kos,
			"co-op: beaten enemies fire enemy_ko, not ko (enemy_ko +%d, ko +%d, downed_player %d, tick %d, phase %d)" % [Music._state.event_count(&"enemy_ko") - enemy_kos, Music._state.event_count(&"ko") - kos, Music._state.event_count(&"downed_player"), director.tick, director.phase])
	_check(director.coop != null and Music.signal_value(&"wave") >= 1.0, "co-op: wave counts from 1 (%s)" % Music.signal_value(&"wave"))
	_check(Music.signal_value(&"enemies_left") > 0.0, "co-op: enemies_left (%s)" % Music.signal_value(&"enemies_left"))
	_check(Music.signal_value(&"match_point") == 0.0 and Music.signal_value(&"final_round") == 0.0, "co-op: no round stakes")
	var finals := Music._state.event_count(&"final_ko")
	music._on_confirmed_event(director.tick, &"run_ended", {"cleared": false})
	_check(Music._state.event_count(&"final_ko") == finals + 1 and Music._state.event_count(&"run_end") > 0,
			"co-op: the end of the run is the final KO")
	_stop(nodes)
