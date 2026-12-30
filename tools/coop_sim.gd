extends Node
## Headless co-op balance experiment: CPU-only Brawl runs (team 0 = CPU
## stand-ins for the players) with the experimental offscreen_attack_rule off
## and on, reporting clear rate, run length, hits taken by team 0 and the
## share of them that came from outside the victim's view cone
## (coop.offscreen_cone_half_angle). A scene, not --script, so autoloads exist:
##   godot --headless res://tools/coop_sim.tscn [-- runs=8 humans=1 enemies=4 level=3 enemy_level=3 seconds=120]
## Any `coop.<property>=<number>` argument overrides that Tuning.coop value
## for the session (e.g. coop.melee_tokens_per_player=1).
## `story=<stage>` (SPEC_story §15) plays that story stage instead, built by
## StoryRun.stage_config (its waves, general, levels), the offscreen rule
## off only, with `humans` CPU players at `level` (a party: the stage grows
## with it, Tuning.story party_*); `seconds` still caps a run, `seed` is the
## first run's (split a long batch over processes).
## It reports clear rate, stage length, when the general entered and the
## player's health left (what carries to the next stage). `general=<id>`
## (e.g. dragon_bulwark) makes that the stage's general instead of the drawn one.

## Attacker state name -> hits landed on team 0 without a token on the victim.
var _untokened_states: Dictionary = {}
var _args := {"runs": 8, "humans": 1, "enemies": 4, "level": 3, "enemy_level": 3, "seconds": 120, "story": -1, "seed": 1000}
var _general: StringName = &""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and kv[0] == "general":
			_general = StringName(kv[1])
		elif kv.size() == 2 and _args.has(kv[0]):
			_args[kv[0]] = int(kv[1])
		elif kv.size() == 2 and kv[0].begins_with("coop."):
			var prop := kv[0].trim_prefix("coop.")
			var cur: Variant = Tuning.coop.get(prop)
			Tuning.coop.set(prop, float(kv[1]) if cur is float else int(kv[1]))
			print("override coop.%s = %s" % [prop, Tuning.coop.get(prop)])
		elif kv.size() == 2 and kv[0].begins_with("story."):
			var prop := kv[0].trim_prefix("story.")
			var cur: Variant = Tuning.story.get(prop)
			Tuning.story.set(prop, float(kv[1]) if cur is float else int(kv[1]))
			print("override story.%s = %s" % [prop, Tuning.story.get(prop)])
	print("coop_sim ", _args)
	if _args["story"] >= 0:
		Tuning.coop.offscreen_attack_rule = false
		_story_batch(_args["story"])
		get_tree().quit(0)
		return
	for rule in [false, true]:
		Tuning.coop.offscreen_attack_rule = rule
		_batch(rule)
	get_tree().quit(0)


func _batch(rule: bool) -> void:
	var cleared := 0
	var frames := 0
	var hits := 0
	var behind := 0
	var damage := 0.0
	var untokened := 0
	var dealt := 0.0
	var kos := 0
	_untokened_states.clear()
	for i in _args["runs"]:
		var r := _run(1000 + i)
		cleared += int(r["cleared"])
		frames += r["frames"]
		hits += r["hits"]
		behind += r["behind"]
		damage += r["damage"]
		untokened += r["untokened"]
		dealt += r["dealt"]
		kos += r["kos"]
	var n: int = _args["runs"]
	print("offscreen_rule=%s  cleared %d/%d  mean %.1fs  hits on team0 %.1f/run  dmg %.0f/run  from outside cone %.0f%%  without a token %.0f%%" % [
		rule, cleared, n, frames / 60.0 / n, hits / float(n), damage / n, 100.0 * behind / maxf(hits, 1),
		100.0 * untokened / maxf(hits, 1)])
	print("    team0 dealt %.0f dmg/run, %.2f enemy KOs/run; untokened hits by attacker state: %s" % [
		dealt / n, kos / float(n), _untokened_states])


## Story stage `stage` (StoryRun.stage_config), one CPU player.
func _story_batch(stage: int) -> void:
	var cleared := 0
	var frames := 0
	var entry := 0
	var entries := 0
	var health := 0.0
	var n: int = _args["runs"]
	for i in n:
		var chars: Array[StringName] = []
		chars.resize(clampi(_args["humans"], 1, StoryRun.MAX_PLAYERS))
		chars.fill(&"brawler")
		var run := StoryRun.create(_args["seed"] + i, chars)
		run.stage = clampi(stage, 0, run.stage_count() - 1)
		if _general != &"" and run.stage < run.generals.size():
			run.generals[run.stage] = _general
		elif _general != &"":  # the HQ's boss isn't drawn
			Tuning.story.final_boss = _general
		var cfg := run.stage_config()
		for p in cfg.players:
			p.input_kind = PlayerSlotConfig.InputKind.CPU
			p.cpu_level = _args["level"]
		cfg.round_time_seconds = _args["seconds"]
		var entered := [-1]
		var r := _run(_args["seed"] + i, cfg, func(d: MatchDirector) -> void:
			if entered[0] < 0 and d.fighters.any(func(f: Fighter) -> bool: return f.boss):
				entered[0] = d.tick)
		cleared += int(r["cleared"])
		frames += r["frames"]
		health += r["health_left"]
		if entered[0] >= 0:
			entry += entered[0]
			entries += 1
	print("story stage %d%s  cleared %d/%d  mean %.1fs  general in %d/%d runs, at %.1fs (tick)  player health left %.0f%%" % [
		stage, " (HQ)" if stage >= Tuning.story.generals_per_run else "",
		cleared, n, frames / 60.0 / n, entries, n, entry / 60.0 / maxi(entries, 1), 100.0 * health / n])


func _run(seed_value: int, story_cfg: MatchConfig = null, per_tick := Callable()) -> Dictionary:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	cfg.round_time_seconds = _args["seconds"]
	cfg.rng_seed = seed_value
	cfg.coop = CoopConfig.new()
	cfg.coop.enemy_count = _args["enemies"]
	cfg.coop.enemy_level = _args["enemy_level"]
	for i in _args["humans"]:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = _args["level"]
		cfg.players.append(p)
	if story_cfg != null:
		cfg = story_cfg
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	var out := {"cleared": false, "frames": 0, "hits": 0, "behind": 0, "damage": 0.0, "untokened": 0, "dealt": 0.0, "kos": 0}
	var watch := func(f: Fighter) -> void:
		f.event.connect(func(kind: StringName, data: Dictionary) -> void:
			if kind == &"hit" and f.team != CoopRun.HUMAN_TEAM:
				out["dealt"] += float(data.get("damage", 0.0))
			if kind == &"ko" and f.team != CoopRun.HUMAN_TEAM:
				out["kos"] += 1
			if kind != &"hit" or f.team != CoopRun.HUMAN_TEAM or data.get("blocked", false):
				return
			var att := d.fighter_for_slot(data.get("attacker_slot", -1))
			if att == null or att.team == f.team:
				return
			out["hits"] += 1
			out["damage"] += float(data.get("damage", 0.0))
			var to := att.global_position - f.global_position
			var fwd := -f.global_basis.z
			to.y = 0.0
			fwd.y = 0.0
			if to.length() > 0.01 and rad_to_deg(fwd.angle_to(to)) > Tuning.coop.offscreen_cone_half_angle:
				out["behind"] += 1
			var enc := d.encounter
			if not (att.slot in enc.holders(f, EncounterDirector.Kind.MELEE) or att.slot in enc.holders(f, EncounterDirector.Kind.RANGED)):
				out["untokened"] += 1
				var key := String(att.current_state_name())
				_untokened_states[key] = _untokened_states.get(key, 0) + 1)
	d.fighters_spawned.connect(func(fs: Array[Fighter]) -> void:
		for f in fs:
			watch.call(f))
	d.entity_spawned.connect(func(e: SimEntity) -> void:
		if e is Fighter:
			watch.call(e))
	d.run_ended.connect(func(c: bool) -> void: out["cleared"] = c)
	d.setup(cfg)
	var start := -1
	while d.phase != MatchDirector.Phase.MATCH_OVER and d.tick < (_args["seconds"] + 10) * 60:
		d.step()
		if start < 0 and d.phase == MatchDirector.Phase.FIGHT:
			start = d.tick
		if per_tick.is_valid():
			per_tick.call(d)
	out["frames"] = d.tick - maxi(start, 0)
	var p0 := d.fighter_for_slot(cfg.players[0].slot) if not cfg.players.is_empty() else null
	out["health_left"] = p0.health_ratio() if p0 != null else 0.0
	d.queue_free()
	return out
