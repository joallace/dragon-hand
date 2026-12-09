extends Node
## Exploration probe: how CPU vs CPU rounds are actually won. Per level and
## pairing: damage share by move, hit/guard rates, defensive outcomes, time per
## state, and openings left unpunished (charging in range, a floored opponent).
##   godot --headless res://tools/cpu_probe.tscn -- runs=10 levels=3,7 a=brawler b=brawler

var _args := {"runs": "10", "levels": "3,7", "seed": "7", "a": "brawler", "b": "brawler"}
var _s := {}
var _last_serial := {}
var _level := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and _args.has(kv[0]):
			_args[kv[0]] = kv[1]
	for l in String(_args["levels"]).split(","):
		_s = {"dmg": {}, "cnt": {}, "state": {}, "ticks": 0, "rounds": 0, "ko": 0}
		_level = int(l)
		for i in int(_args["runs"]):
			_match(StringName(_args["a"]), StringName(_args["b"]), int(l), int(_args["seed"]) * 1000 + i)
		_report(int(l))
	get_tree().quit()


func _add(dict: String, key: String, v: float = 1.0) -> void:
	_s[dict][key] = _s[dict].get(key, 0.0) + v


func _short(id: StringName) -> String:
	var s := String(id)
	return s.substr(s.find("_") + 1) if s.find("_") >= 0 else s


func _match(a: StringName, b: StringName, level: int, seed_value: int) -> void:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.VERSUS_CPU)
	cfg.rng_seed = seed_value
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = a if i == 0 else b
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = level
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.round_ended.connect(func(_w: int, reason: StringName) -> void:
		_s["rounds"] += 1
		if reason == &"ko":
			_s["ko"] += 1)
	d.setup(cfg)
	var hooked := {}
	var cap := Tuning.match_rules.tick_rate * 900
	while d.tick < cap and d.phase != MatchDirector.Phase.MATCH_OVER:
		for f in d.fighters:
			if not hooked.has(f):
				hooked[f] = true
				f.event.connect(_on_event.bind(f, d))
		d.step()
		if d.fighters.size() == 2:
			_sample(d.fighters[0], d.fighters[1])
			_sample(d.fighters[1], d.fighters[0])
	remove_child(d)
	d.free()


func _sample(f: Fighter, o: Fighter) -> void:
	_s["ticks"] += 1
	_add("state", Fighter.STATE_NAMES[f.state])
	var dist := Vector2(f.global_position.x - o.global_position.x, f.global_position.z - o.global_position.z).length()
	var serial := f.current_move_serial() if f.state == Fighter.State.ATTACK else -1
	var fresh: bool = serial >= 0 and serial != int(_last_serial.get(f, -1))
	_last_serial[f] = serial
	if fresh and o.state == Fighter.State.KNOCKDOWN and not o.is_airborne():
		_add("cnt", "move started at floored opp")
		_add("cnt", "move started at floored opp: " + _short(f.current_move().id))
		# Before its slowest reaction the CPU may not have seen the landing yet.
		var c := Tuning.cpu
		var k := c.level_skill(_level)
		var slow := roundi(lerpf(c.reaction_frames.x, c.reaction_frames.y, k) + lerpf(c.reaction_jitter_frames.x, c.reaction_jitter_frames.y, k))
		if o.lying_frames() > slow:
			_add("cnt", "move started at floored opp, lying > %d frames" % slow)
	if o.state == Fighter.State.CHARGE:
		_add("cnt", "opp charging, frames")
		_add("cnt", "opp charging, me %s" % Fighter.STATE_NAMES[f.state])
		if dist > 8.0:
			_add("cnt", "opp charging >8m, frames")
		if dist < 5.0:
			_add("cnt", "opp charging <5m, frames")
	if o.state == Fighter.State.KNOCKDOWN and not o.is_airborne():
		_add("cnt", "opp floored, frames")
		_add("cnt", "opp floored, me %s" % Fighter.STATE_NAMES[f.state])


func _on_event(kind: StringName, data: Dictionary, f: Fighter, d: MatchDirector) -> void:
	match kind:
		&"hit":
			var att := d.fighter_for_slot(int(data["attacker_slot"]))
			var mid := "?"
			if att != null and att.current_move() != null:
				mid = _short(att.current_move().id)
			if att != null and att.state != Fighter.State.ATTACK:
				mid = "proj/" + Fighter.STATE_NAMES[att.state]
			var who := String(att.def.id) + " " if att != null and _args["a"] != _args["b"] else ""
			if data["blocked"]:
				_add("cnt", "blocked")
				_add("dmg", "(chip) " + who + mid, data["damage"])
			else:
				_add("cnt", "landed")
				_add("cnt", "landed by " + who)
				_add("dmg", who + mid, data["damage"])
				_add("cnt", "victim was %s" % Fighter.STATE_NAMES[f.state])
		&"dodge":
			_add("cnt", "dodge " + String(data["kind"]))
		_:
			# Mixed pairings: count each fighter's events apart.
			_add("cnt", (String(f.def.id) + " " if _args["a"] != _args["b"] else "") + String(kind))


func _report(level: int) -> void:
	var rounds := maxi(int(_s["rounds"]), 1)
	print("=== L%d %s vs %s: %d rounds (%d KO), %.1fs/round" % [level, _args["a"], _args["b"], _s["rounds"], _s["ko"],
		_s["ticks"] / 2.0 / 60.0 / rounds])
	var total := 0.0
	for v in _s["dmg"].values():
		total += v
	var keys: Array = _s["dmg"].keys()
	keys.sort_custom(func(x, y): return _s["dmg"][x] > _s["dmg"][y])
	print("-- damage share (total %.0f, %.0f per round)" % [total, total / rounds])
	for k in keys:
		print("  %-28s %5.1f%%" % [k, 100.0 * _s["dmg"][k] / total])
	print("-- per round")
	var ck: Array = _s["cnt"].keys()
	ck.sort()
	for k in ck:
		print("  %-34s %8.1f" % [k, _s["cnt"][k] / rounds])
	print("-- state share")
	var sk: Array = _s["state"].keys()
	sk.sort_custom(func(x, y): return _s["state"][x] > _s["state"][y])
	for k in sk:
		print("  %-12s %5.1f%%" % [k, 100.0 * _s["state"][k] / _s["ticks"]])
