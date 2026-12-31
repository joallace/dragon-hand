extends Node
## Screenshots of a story stage's ringside and the general's entrance on the
## real match scene (needs a window: tools/offscreen.sh story_shot):
##   -- out=<dir> [arena=beach_bar players=1 general=<id> seed=21 only=crowd,wave,entrance,fight stage=0]
## only=bench (alone): the waiting crowd from its own camera, before and
## while the seated wave gets up (steps=9 shots of that, half a second apart);
## react=cheer,roar,groan,welcome,wave_lost: first three shots through each.
## arena=dragon_hq stage=4 only=blade,golden[,kneel] [at=middle]: the final boss's changes.
## Minions are downed as they come in; the players stand idle.

const Util := preload("res://tests/story_stage_util.gd")

var _args := {"out": "user://shots", "arena": "beach_bar", "players": "1", "general": "", "seed": "21", "stage": "0", "steps": "9", "react": "", "at": "",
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
	var run := StoryRun.create(int(_args["seed"]), chars)
	run.goto_stage(int(_args["stage"]))
	var cfg := run.stage_config()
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


## The waiting crowd from a camera of its own: seated, then (the wave at the
## rope gone in) the seated ones getting up and walking to it.
func _bench() -> void:
	var d := _scene.director
	var sp := _scene.spectators
	var world := sp._cameras[0].get_parent()
	sp._cameras.clear()  # everyone drawn and posed, whatever the players see
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	var middle := sp.spot(CoopRun.BOSS_SEAT)
	var out := middle.normalized()
	var right := out.cross(Vector3.UP)
	var views := {
		"front": [middle - out * 9.0 + Vector3.UP * 3.2, middle + out * 2.0],
		"side": [middle + right * 11.0 + out * 1.0 + Vector3.UP * 3.0, middle + out * 2.0],
	}
	# Up close, from the side of the first chairs taken.
	for b: StorySpectators.Body in sp._bodies:
		if b.has_chair and views.size() < 5:
			var c := b.chair
			views["chair%d" % b.index] = [c * Vector3(2.0, 1.2, -0.5), c.origin]
	var shoot := func(shot_name: String) -> void:
		for view: String in views:
			cam.look_at_from_position(views[view][0], views[view][1] + Vector3.UP * 0.5)
			await get_tree().process_frame
			await _shot("bench_%s_%s" % [view, shot_name])
	await _ticks(90)
	await shoot.call("0")
	for r: String in _args["react"].to_upper().split(",", false):
		sp.reset()
		await _ticks(20)
		sp.react(StorySpectators.React[r])
		for i in 3:
			await _ticks(28)
			await shoot.call("%s_%d" % [r.to_lower(), i])
	if int(_args["steps"]) <= 0:
		get_tree().quit()
		return
	_down = true
	_skip(func() -> bool: return d.coop.wave >= 1)
	_down = false
	for i in int(_args["steps"]):
		await _ticks(30)
		await shoot.call(str(i + 1))
	get_tree().quit()


func _run() -> void:
	var only: PackedStringArray = _args["only"].split(",")
	var d := _scene.director
	if "bench" in only:
		await _bench()
		return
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
	if ("golden" in only or "blade" in only) and not ("entrance" in only or "fight" in only):
		_skip(func() -> bool: return not d.coop.in_entrance())  # straight to his changes
	for i in 10 if d.coop.in_entrance() else 0:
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
		await _ticks(Tuning.boss.boss_phase_transition_frames)  # the boss's turn played out
		await _shot("fight_2")
	if "golden" in only or "blade" in only:  # the final boss's changes, then his last form's fight
		for f in d.fighters:
			if f.boss and not f.base_def().phase_defs.is_empty():
				if _args["at"] == "middle":  # not where the entrance left them, by the rope
					d.fighters[0].global_position = Vector3(1.0, 0.0, 2.0)
					f.global_position = Vector3(0.0, 0.0, -0.5)
					await _ticks(30)
				while f.boss_phase < 1:
					f._set_health(f.tuning.max_health * 0.3)
					await _ticks(1)
				if "blade" in only:
					await _change_shots(f, "blade_turn", 8)
				_skip(func() -> bool: return not f.in_form_change())
				await _ticks(5)
				if "golden" not in only:
					break
				f._set_health(0.0)
				await _ticks(1)
				if "kneel" in only:  # straight to his knee
					await _ticks(Tuning.boss.golden_transition_frames + Tuning.boss.change_grace_frames + 10)
				else:
					await _change_shots(f, "golden_turn", 12)
					for i in 8:
						await _ticks(35)
						await _shot("golden_fight_%d" % i)
				f._gild_damage = Tuning.boss.gilded_stagger_damage
				await _ticks(60)
				await _shot("golden_kneel")
				break
	get_tree().quit()


## `f`'s change (BossChange), a shot every `every` frames of it, named by frame.
func _change_shots(f: Fighter, shot_name: String, every: int) -> void:
	var next := 0
	while f.in_form_change():
		if f.state_frame() >= next:
			next = f.state_frame() + every
			await _shot("%s_%03d" % [shot_name, f.state_frame()])
		await _ticks(1)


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
