extends Node
## Co-op crowd pressure on one player: a default co-op run (default enemy
## count and level) against a player who stands still and can't go down.
## God Hand's crowd feel: one enemy attacks at a time, with breathers in
## between, but the crowd keeps attacking. Measures how often more than one
## enemy threatens the player at once (an attack, throw or teleport aimed at
## them, or a live projectile of theirs), how many hits land right after
## another enemy's hit, and how much of the time no enemy threatens at all.
## Before the fix (2 melee + 1 ranged attackers, no breather): 58%
## multi-threat, 53% crossfire hits, 9.5% quiet. Run as a scene:
##   godot --headless res://tests/coop_pressure_test.tscn

const S := Fighter.State
const THREAT_STATES: Array[int] = [S.ATTACK, S.THROW, S.TELEPORT]
const SECONDS := 60
const SEEDS: Array[int] = [1234, 77]
## Hits by a different enemy within this many frames of the previous hit
## count as a crossfire hit (no time to react between them).
const CROSSFIRE_FRAMES := 30
## Limits (shares of the run).
const MAX_MULTI_THREAT := 0.05
const MAX_CROSSFIRE := 0.10
const MIN_QUIET := 0.25
## The crowd still attacks: unblocked hits on the idle player per minute.
const MIN_HITS := 30

var _failures := 0


func _ready() -> void:
	for seed_value in SEEDS:
		var m := _measure(seed_value)
		var tag := "seed %d" % seed_value
		print("%s: multi-threat %.1f%%, quiet %.1f%%, hits %d, crossfire %d (%.1f%%), max threats %d" % [
			tag, m.multi * 100.0, m.quiet * 100.0, m.hits, m.crossfire, m.cross_share * 100.0, m.max_threats])
		_check(m.multi <= MAX_MULTI_THREAT, "%s: rarely more than one enemy attacking at once (%.1f%%)" % [tag, m.multi * 100.0])
		_check(m.cross_share <= MAX_CROSSFIRE, "%s: few hits right after another enemy's (%.1f%%)" % [tag, m.cross_share * 100.0])
		_check(m.quiet >= MIN_QUIET, "%s: breathers between attacks (%.1f%% quiet)" % [tag, m.quiet * 100.0])
		_check(m.hits >= MIN_HITS, "%s: the crowd still attacks (%d hits)" % [tag, m.hits])
	print("COOP PRESSURE TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _new_run(seed_value: int) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	cfg.round_time_seconds = 0
	cfg.rng_seed = seed_value
	cfg.coop = CoopConfig.new()
	cfg.coop.endless = true
	var p := PlayerSlotConfig.new()
	p.slot = 0
	p.input_kind = PlayerSlotConfig.InputKind.CPU
	cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	d.sources[0] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	return d


func _measure(seed_value: int) -> Dictionary:
	var d := _new_run(seed_value)
	var player := d.fighters[0]
	var hits: Array[Vector2i] = []  # (tick, attacker slot)
	player.event.connect(func(kind: StringName, data: Dictionary) -> void:
		if kind == &"hit" and data.get("slot", -1) == 0 and not data.get("blocked", false):
			hits.append(Vector2i(d.tick, data.get("attacker_slot", -1))))
	var ticks := SECONDS * 60
	var multi := 0
	var quiet := 0
	var max_threats := 0
	for n in ticks:
		d.step()
		player.health = player.tuning.max_health
		var threats := {}
		for f in d.fighters:
			if f != null and f.team != 0 and f.target == player and f.state in THREAT_STATES:
				threats[f.slot] = true
		for e in d.entities:
			var caster: Variant = e.get(&"caster")
			if not e.sim_dead and caster is Fighter and (caster as Fighter).team != 0:
				threats[(caster as Fighter).slot] = true
		max_threats = maxi(max_threats, threats.size())
		if threats.size() >= 2:
			multi += 1
		elif threats.is_empty():
			quiet += 1
	var crossfire := 0
	for i in range(1, hits.size()):
		if hits[i].y != hits[i - 1].y and hits[i].x - hits[i - 1].x <= CROSSFIRE_FRAMES:
			crossfire += 1
	return {
		"multi": float(multi) / ticks, "quiet": float(quiet) / ticks, "hits": hits.size(),
		"crossfire": crossfire, "cross_share": float(crossfire) / maxi(hits.size(), 1),
		"max_threats": max_threats,
	}
