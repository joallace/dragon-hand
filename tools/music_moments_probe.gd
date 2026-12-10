extends Node
## How often the match's music moments happen in CPU vs CPU matches, through
## the real MatchMusic + MusicState: what a song can afford to react to
## (docs/music_hooks.md, "What gets noticed"). Per round: fight length, share
## of fight time each cue is on, how often it switches on, how long before
## the round's end danger first comes on, events per round and the share of
## rounds that have one.
##   godot --headless res://tools/music_moments_probe.tscn -- runs=4 level=7 a=brawler b=brawler rounds=2

const TICK := 1.0 / 60.0
const CUES: Array[StringName] = [&"danger", &"hurry", &"finale"]
const EVENTS: Array[StringName] = [&"hit", &"heavy_hit", &"block", &"guard_break", &"perfect_dodge",
	&"vanish", &"super", &"ultimate", &"ko", &"fight", &"round_start", &"round_end", &"final_ko", &"match_end"]
const LOW_LEVELS: Array[float] = [0.5, 0.3]

var _args := {"runs": "4", "level": "7", "a": "brawler", "b": "brawler", "rounds": "2", "seed": "3"}
var _fight_ticks := 0
var _cue_ticks := {}
var _cue_switches := {}
var _events := {}
var _rounds_with := {}
var _all_low := {}
var _round_secs: Array[float] = []
var _danger_lead: Array[float] = []
var _reasons := {}
var _last_count := {}
var _cue_prev := {}
var _round_events := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and _args.has(kv[0]):
			_args[kv[0]] = kv[1]
	for i in int(_args["runs"]):
		_match(int(_args["seed"]) * 1000 + i)
	_report()
	get_tree().quit()


func _match(seed_value: int) -> void:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.VERSUS_CPU)
	cfg.rng_seed = seed_value
	cfg.rounds_to_win = int(_args["rounds"])
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = StringName(_args["a"] if i == 0 else _args["b"])
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = int(_args["level"])
		cfg.players.append(p)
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
	for e in EVENTS:
		_last_count[e] = Music._state.event_count(e)
	for c in CUES:
		_cue_prev[c] = false
	var round_fight := 0
	var danger_at := -1
	var was_fight := false
	var cap := Tuning.match_rules.tick_rate * 1200
	while director.tick < cap and director.phase != MatchDirector.Phase.MATCH_OVER:
		director.step()
		music.publish()
		Music._state.update(TICK)
		var fighting := director.phase == MatchDirector.Phase.FIGHT
		if fighting and not was_fight:
			round_fight = 0
			danger_at = -1
			_round_events.clear()
		for e in EVENTS:
			var n: int = Music._state.event_count(e)
			if n != _last_count[e]:
				_events[e] = _events.get(e, 0) + (n - int(_last_count[e]))
				_round_events[e] = true
				_last_count[e] = n
		if fighting:
			round_fight += 1
			_fight_ticks += 1
			var top := 0.0
			for f in director.fighters:
				if is_instance_valid(f) and not f.is_ko():
					top = maxf(top, f.health_ratio())
			for level in LOW_LEVELS:
				if top < level:
					_all_low[level] = _all_low.get(level, 0) + 1
		for c in CUES:
			var on := Music.is_cue_on(c)
			if fighting and on:
				_cue_ticks[c] = _cue_ticks.get(c, 0) + 1
				if not _cue_prev[c]:
					_cue_switches[c] = _cue_switches.get(c, 0) + 1
				if c == &"danger" and danger_at < 0:
					danger_at = round_fight
			_cue_prev[c] = on
		if was_fight and not fighting:
			_round_secs.append(round_fight * TICK)
			_danger_lead.append((round_fight - danger_at) * TICK if danger_at >= 0 else -1.0)
			_reasons[director.end_reason] = _reasons.get(director.end_reason, 0) + 1
			for e in _round_events:
				_rounds_with[e] = _rounds_with.get(e, 0) + 1
			_round_events.clear()
		was_fight = fighting
	print("PROBE match seed=%d: %d rounds, %.0f s" % [seed_value, director.round_number, director.tick * TICK])
	for node: Node in [music, director, hub]:
		remove_child(node)
		node.free()


func _report() -> void:
	var rounds := maxi(_round_secs.size(), 1)
	var secs := _round_secs.duplicate()
	secs.sort()
	print("=== %s vs %s, level %s, first to %s: %d rounds %s, fight %.1f s/round (min %.0f, median %.0f, max %.0f)" % [
		_args["a"], _args["b"], _args["level"], _args["rounds"], _round_secs.size(), _reasons,
		_fight_ticks * TICK / rounds, secs[0], secs[secs.size() / 2], secs[-1]])
	print("-- cues: share of fight time on, times switched on per round")
	for c in CUES:
		print("  %-8s %5.1f%%  %.2f/round" % [c, 100.0 * _cue_ticks.get(c, 0) / maxi(_fight_ticks, 1),
			float(_cue_switches.get(c, 0)) / rounds])
	var leads: Array[float] = []
	for l in _danger_lead:
		if l >= 0.0:
			leads.append(l)
	leads.sort()
	if not leads.is_empty():
		var total := 0.0
		for l in leads:
			total += l
		print("  danger first on before the round's end: mean %.1f s, min %.1f, median %.1f, max %.1f (%d of %d rounds)" % [
			total / leads.size(), leads[0], leads[leads.size() / 2], leads[-1], leads.size(), _round_secs.size()])
	for level in LOW_LEVELS:
		print("  every standing fighter under %d%%: %.1f%% of fight time" % [roundi(level * 100.0),
			100.0 * _all_low.get(level, 0) / maxi(_fight_ticks, 1)])
	print("-- events: per round, share of rounds with one")
	for e in EVENTS:
		print("  %-14s %6.2f  %3.0f%%" % [e, float(_events.get(e, 0)) / rounds, 100.0 * _rounds_with.get(e, 0) / rounds])
