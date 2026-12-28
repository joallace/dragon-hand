extends Node
## Screenshots of a story stage's ringside and the general's entrance on the
## real match scene (needs a window: tools/offscreen.sh story_shot):
##   -- out=<dir> [arena=beach_bar players=1 general=<id> seed=21 only=crowd,wave,entrance,fight]
## Minions are downed as they come in; the players stand idle.

const Util := preload("res://tests/story_stage_util.gd")

var _args := {"out": "user://shots", "arena": "beach_bar", "players": "1", "general": "", "seed": "21",
		"only": "crowd,wave,entrance,fight"}
var _scene: MatchScene
var _down := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	DirAccess.make_dir_recursive_absolute(_args["out"])
	var chars: Array[StringName] = []
	for i in int(_args["players"]):
		chars.append([&"brawler", &"sprite", &"bulk", &"titan"][i % 4])
	var cfg := StoryRun.create(int(_args["seed"]), chars).stage_config()
	cfg.arena_id = StringName(_args["arena"])
	cfg.story.ringside = cfg.arena_id in Tuning.story.ringside_arenas
	if _args["general"] != "":
		cfg.story.general = StringName(_args["general"])
		cfg.coop.waves[-1].boss = cfg.story.general
	Game.current_config = cfg
	_scene = load("res://scenes/match/match.tscn").instantiate()
	add_child(_scene)
	_run.call_deferred()


func _physics_process(_delta: float) -> void:
	if _scene == null or _scene.director == null:
		return
	Util.shield_team(_scene.director)
	if _down:
		for f in Util.enemies(_scene.director):
			if not f.boss and not f.is_entering():
				f.health = 0.0


func _run() -> void:
	var only: PackedStringArray = _args["only"].split(",")
	var d := _scene.director
	for i in 5:
		if "crowd" in only:
			await _shot("crowd_%d" % i)
		await _ticks(12)
	_down = true
	_skip(func() -> bool: return d.coop.wave >= 1)
	_down = false
	for i in 5:
		if "wave" in only:
			await _shot("wave_%d" % i)
		await _ticks(10)
	_down = true
	_skip(func() -> bool: return d.coop.in_entrance())
	for i in 10:
		if "entrance" in only:
			await _shot("entrance_%d" % i)
		await _ticks(20)
	if "fight" in only:
		await _ticks(60)
		await _shot("fight_0")
		for f in d.fighters:
			if f.boss:
				f.health = f.tuning.max_health * 0.37
		await _ticks(20)
		await _shot("fight_1")
	get_tree().quit()


## Step the sim at once until `until` says stop.
func _skip(until: Callable) -> void:
	for i in 6000:
		if until.call():
			return
		_physics_process(0.0)
		_scene.director.step()


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_args["out"], shot_name])
