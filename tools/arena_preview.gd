extends Node3D
## Screenshots a stage from fixed spots, without a match; `match=1` instead
## shoots a CPU vs CPU match on it, as a player sees it. Needs a real window
## (no --headless). Add `--rendering-method gl_compatibility` to see what the
## web build's renderer draws.
##   godot res://tools/arena_preview.tscn --resolution 1280x720 -- arena=beach_bar radius=18 out=/some/dir
## With `match=1`: `players=<2-4>` CPU fighters, `teams=0,1,0,1` (default:
## free for all), e.g. to see the 3-4 fighter HUD; `split=1` gives every
## fighter its own split-screen view (local slots driven by CPUs).
## `pixel=<n>` previews Settings > Graphics > Pixel look at n (not saved).
## Light checks (not saved): `shadows=0|1|2` (Settings > Graphics > Shadows),
## `tonemap=<Environment.ToneMapper>`, `sun=<x> ambient=<x>` (times the
## stage's light, its renderer correction included: Arena.set_light_factors).

const SETTLE_FRAMES := 12
const MATCH_SHOTS := 3
const MATCH_SHOT_SECONDS := 6.0

var _players := 2
var _teams: Array = []
var _split := false


func _ready() -> void:
	var id := ArenaCatalog.BEACH_BAR
	var r := Tuning.match_rules.arena_radius
	var out := "user://"
	var in_match := false
	var tonemap := -1
	var sun_mult := 1.0
	var ambient_mult := 1.0
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"arena": id = StringName(kv[1])
			"radius": r = kv[1].to_float()
			"out": out = kv[1]
			"match": in_match = kv[1] == "1"
			"split": _split = kv[1] == "1"
			"players": _players = clampi(int(kv[1]), 2, Tuning.net.max_fighters)
			"teams": _teams = Array(kv[1].split(",")).map(func(s: String) -> int: return int(s))
			"pixel": ToolArgs.set_pixel_look(int(kv[1]))  # pixel look incl. UI; not saved
			"pixel": Settings.video.set_pixel_size(int(kv[1]))  # not saved
			"shadows": Settings.video.set_shadow_quality(int(kv[1]))  # 0 off, 1 low, 2 high; not saved
			"tonemap": tonemap = int(kv[1])  # Environment.ToneMapper over the arena's
			"sun": sun_mult = kv[1].to_float()  # x the arena's sun energy (calibrating)
			"ambient": ambient_mult = kv[1].to_float()  # x its ambient energy
	if in_match:
		_shoot_match(id, out)
		return
	var arena := Arena.create(id)
	arena.radius = r
	add_child(arena)
	if tonemap >= 0:
		var we := arena.get_node("WorldEnvironment") as WorldEnvironment
		we.environment.tonemap_mode = tonemap as Environment.ToneMapper
	arena.set_light_factors(arena.light_factors() * Vector3(sun_mult, ambient_mult, 1.0))
	var cam := Camera3D.new()
	cam.fov = Tuning.camera.fov_single
	cam.far = Tuning.camera.far
	add_child(cam)
	cam.make_current()
	var limit := r + Tuning.camera.radius_margin
	var shots := {
		"p1_opening": [Vector3(0.0, 2.2, 6.0), Vector3(0.0, 1.2, -4.0)],
		"p2_opening": [Vector3(0.0, 2.2, -6.0), Vector3(0.0, 1.2, 4.0)],
		"edge_tables": [Vector3(6.0, 2.2, -r + 8.0), Vector3(-1.0, 1.0, -r - 8.0)],
		"edge_sea": [Vector3(-5.0, 2.2, r - 6.0), Vector3(5.0, 1.4, r + 10.0)],
		"along_beach": [Vector3(-limit * 0.7, 2.6, 4.0), Vector3(limit, 2.0, -6.0)],
		"overview": [Vector3(limit * 0.9, 34.0, limit * 1.5), Vector3(0.0, 0.0, -8.0)],
	}
	for shot: String in shots:
		cam.global_position = shots[shot][0]
		cam.look_at(shots[shot][1])
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s_%s.png" % [out, id, shot]
		var err := get_viewport().get_texture().get_image().save_png(path)
		print("ARENA_PREVIEW ", path, " ", error_string(err))
	get_tree().quit()


func _cpu_sources(n: Node) -> void:
	if n is MatchDirector:
		(n as MatchDirector).source_factory = func(_p: PlayerSlotConfig) -> InputSource:
			return CpuInput.new()


func _shoot_match(id: StringName, out: String) -> void:
	var cfg := MatchScene.build_default_config()
	cfg.arena_id = id
	while cfg.players.size() < _players:
		var extra := PlayerSlotConfig.new()
		extra.slot = cfg.players.size()
		cfg.players.append(extra)
	for p in cfg.players:
		# split=1: local slots (a view each, split screen) driven by CPUs.
		p.input_kind = PlayerSlotConfig.InputKind.LOCAL if _split else PlayerSlotConfig.InputKind.CPU
		if p.slot < _teams.size():
			p.team = _teams[p.slot]
	Game.current_config = cfg
	if _split:
		get_tree().node_added.connect(_cpu_sources)
	var scene := MatchScene.new()
	add_child(scene)
	if _split:
		get_tree().node_added.disconnect(_cpu_sources)
	for i in MATCH_SHOTS:
		await get_tree().create_timer(MATCH_SHOT_SECONDS).timeout
		await RenderingServer.frame_post_draw
		var path := "%s/%s_match_%d.png" % [out, id, i]
		var err := get_viewport().get_texture().get_image().save_png(path)
		print("ARENA_PREVIEW ", path, " ", error_string(err))
	get_tree().quit()
