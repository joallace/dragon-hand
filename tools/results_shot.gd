extends Node
## Screenshots the results screen for a few match outcomes, each at a few
## moments of its fighters' victory / defeat animations (needs a window, no
## --headless):
##   godot res://tools/results_shot.tscn --resolution 1152x648 -- out=<dir>
##       [only=versus,ffa,teams,draw,coop,wipe,online_coop] [at=0.5,1.4,3.5]
## Each shot is saved as <out>/results_<state>_<seconds>.png (`at`: seconds
## after the screen loads). For eyeballing; tests/ui_layout_test checks the
## fit headless, tests/results_lineup_test the wiring.

const STATES: Array[String] = ["versus", "ffa", "teams", "draw", "coop", "wipe", "online_coop"]
const DEFAULT_AT: Array[float] = [0.5, 1.4, 3.5]
## Fake remote peers / name for the online co-op shot (as tests/ui_layout_test).
const REMOTE_PEERS: Array[int] = [7, 8, 9]
const LONG_PLAYER_NAME := "Supercalifragili"
## Versus shots: rounds to win (their wins go up to this).
const VERSUS_ROUNDS := 2


func _ready() -> void:
	var out := "user://results_shots"
	var only: PackedStringArray = []
	var at: Array[float] = DEFAULT_AT.duplicate()
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"out": out = kv[1]
			"only": only = kv[1].split(",", false)
			"pixel": ToolArgs.set_pixel_look(int(kv[1]))
			"at":
				at.clear()
				for s in kv[1].split(",", false):
					at.append(float(s))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var saved := Game.last_result
	for state in STATES:
		if not only.is_empty() and not state in only:
			continue
		Game.last_result = _result(state)
		var r := (load(Game.SCENE_RESULTS) as PackedScene).instantiate() as ResultsScreen
		r.navigate = func(_path: String) -> void: pass
		add_child(r)
		var t := 0.0
		for when in at:
			await get_tree().create_timer(maxf(when - t, 0.0)).timeout
			t = when
			await RenderingServer.frame_post_draw
			var path := "%s/results_%s_%.1f.png" % [out, state, when]
			var err := get_viewport().get_texture().get_image().save_png(path)
			print("RESULTS_SHOT ", ProjectSettings.globalize_path(path), " ", error_string(err))
		remove_child(r)
		r.free()
		if Net.room != null:
			Net.leave()
	Game.last_result = saved
	get_tree().quit()


## Game.last_result for `state`.
func _result(state: String) -> Dictionary:
	var ids := CharacterRegistry.ids()
	match state:
		"ffa":
			var cfg := _versus(4, ids)
			return {"winner_slot": 2, "wins": PackedInt32Array([1, 0, 2, 1]), "config": cfg, "stats": _stats(cfg)}
		"teams":
			var cfg := _versus(4, ids)
			for p in cfg.players:
				p.team = p.slot % 2
			return {"winner_slot": 0, "wins": PackedInt32Array([2, 1]), "config": cfg, "stats": _stats(cfg)}
		"draw":
			var cfg := _versus(2, [ids[0], ids[2]])
			return {"winner_slot": -1, "wins": PackedInt32Array([1, 1]), "config": cfg, "stats": _stats(cfg)}
		"coop", "wipe":
			var n := 3 if state == "coop" else 2
			var cfg := _coop(n, ids)
			cfg.players[n - 1].input_kind = PlayerSlotConfig.InputKind.CPU
			var cleared := state == "coop"
			return {"winner_slot": 0 if cleared else -1, "wins": PackedInt32Array([1, 0]), "config": cfg,
					"stats": _stats(cfg),
					"run": {"cleared": cleared, "frames": 7380, "seconds": 123.0, "waves_cleared": 3}}
		"online_coop":
			var net := LoopbackNetwork.new(1)
			Net.start_host(net.create_host())
			var n := mini(Tuning.net.max_humans, Tuning.net.max_fighters)
			var cfg := _coop(n, ids)
			for p in cfg.players:
				p.owner_peer = Net.local_peer() if p.slot == 0 else REMOTE_PEERS[(p.slot - 1) % REMOTE_PEERS.size()]
				p.display_name = LONG_PLAYER_NAME
			Net.room.last_config = cfg
			Net.room._set_phase(OnlineRoom.Phase.MATCH)
			Net.room.match_finished()
			return {"winner_slot": 0, "wins": PackedInt32Array([1, 0]), "config": cfg, "stats": _stats(cfg),
					"run": {"cleared": true, "frames": 7380, "seconds": 123.0, "waves_cleared": 3},
					"cpu_takeovers": PackedInt32Array([n - 1])}
	var cfg := _versus(2, [ids[0], ids[3 % ids.size()]])
	cfg.players[1].input_kind = PlayerSlotConfig.InputKind.CPU
	return {"winner_slot": 0, "wins": PackedInt32Array([2, 1]), "config": cfg, "stats": _stats(cfg)}


func _versus(n: int, ids: Array) -> MatchConfig:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	# The shots' wins go up to 2: first to 2, so the plates' pips match.
	cfg.rounds_to_win = VERSUS_ROUNDS
	for i in n:
		cfg.players.append(_player(i, ids[i % ids.size()]))
	return cfg


func _coop(n: int, ids: Array) -> MatchConfig:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	cfg.coop = CoopConfig.new()
	cfg.coop.structure = CoopConfig.Structure.WAVES
	for i in n:
		cfg.players.append(_player(i, ids[i % ids.size()]))
	return cfg


func _player(slot: int, id: StringName) -> PlayerSlotConfig:
	var p := PlayerSlotConfig.new()
	p.slot = slot
	p.character_id = id
	return p


func _stats(cfg: MatchConfig) -> Dictionary:
	var stats := {}
	for p in cfg.players:
		stats[p.slot] = {RunStats.KOS: 12, RunStats.DAMAGE: 4321.0, RunStats.BEST_COMBO: 23,
				RunStats.REVIVES: 3, RunStats.PERFECT_DODGES: 17}
	return stats
