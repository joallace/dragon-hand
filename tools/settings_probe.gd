extends Node
## tools/frame_probe.gd `mode=settings`: what each render setting costs on
## this device, in a running CPU vs CPU match on `arena`. After `settle`
## frames (first-use shader compiles and GPU clocks settle), every setting
## in SETTINGS runs `frames` frames, the whole list twice (an early and a
## late sample: a run's first seconds can be slower for reasons of their
## own). Per setting: frame time mean / p95, frames over 20 ms (a missed
## 60 Hz vsync), the renderer's share of the frame (frame_pre_draw ..
## frame_post_draw: draw submission, and the wait when the GPU is behind),
## draw calls and primitives. Settings change for this run only (never
## saved). Made for phones: open `https://<host>:8443/?mode=settings` on
## one and read the FRAME_PROBE lines (a desktop GPU barely notices them).
## Big MultiMeshes (BIG_MULTIMESH instances or more) stand for the stage's
## background scenery (trees, city, balusters).

const TAG := "FRAME_PROBE"
## A MultiMesh with at least this many instances counts as background
## scenery for the "scenery hidden" setting.
const BIG_MULTIMESH := 300
## A frame longer than this missed a 60 Hz vsync (shown for two).
const MISSED_VSYNC_MS := 20.0
## [label, shadow quality, MSAA 2x, glow, render scale, scenery hidden]
const SETTINGS: Array = [
	["defaults (shadows HIGH, MSAA 2x, glow, 100%)", 2, true, true, 1.0, false],
	["shadows LOW", 1, true, true, 1.0, false],
	["shadows OFF", 0, true, true, 1.0, false],
	["MSAA off", 2, false, true, 1.0, false],
	["glow off", 2, true, false, 1.0, false],
	["render scale 50%", 2, true, true, 0.5, false],
	["big scenery multimeshes hidden", 2, true, true, 1.0, true],
	["shadows OFF + MSAA off + glow off", 0, false, false, 1.0, false],
	["all light + 50% scale", 0, false, false, 0.5, false],
	["all light + 50% + scenery hidden", 0, false, false, 0.5, true],
]

var _args: Dictionary
var _match: MatchScene
var _draw_ms := 0.0
var _pre_usec := 0


func _init(args: Dictionary) -> void:
	_args = args
	name = "SettingsProbe"


func _ready() -> void:
	RenderingServer.frame_pre_draw.connect(func() -> void: _pre_usec = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void:
		_draw_ms += (Time.get_ticks_usec() - _pre_usec) / 1000.0)
	_run()


func _run() -> void:
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	cfg.rounds_to_win = MatchConfig.MAX_ROUNDS_TO_WIN
	cfg.arena_id = StringName(_args.arena)
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = int(_args.level)
		cfg.players.append(p)
	Game.current_config = cfg
	_match = (load(Game.SCENE_MATCH) as PackedScene).instantiate()
	add_child(_match)
	Game.match_revealed.emit()  # no curtain here: release the held director
	var tree := get_tree()
	var views: Array[SubViewport] = []
	for n in _match.find_children("*", "SubViewport", true, false):
		views.append(n as SubViewport)
	var env: Environment = (_match.arena.get_node("WorldEnvironment") as WorldEnvironment).environment
	var scenery: Array[GeometryInstance3D] = []
	for n in _match.arena.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh != null and mmi.multimesh.instance_count >= BIG_MULTIMESH:
			scenery.append(mmi)
	_out("start %s %s mode=settings arena %s window %s, %d scenery multimeshes" % [OS.get_name(),
			RenderingServer.get_current_rendering_method(), _args.arena, get_window().size, scenery.size()])
	var saved_shadows := Settings.video.shadow_quality
	for i in int(_args.settle):
		await tree.process_frame
	var n_frames := int(_args.frames)
	for pass_i in 2:
		_out("--- pass %d ---" % (pass_i + 1))
		for s: Array in SETTINGS:
			Settings.video.set_shadow_quality(s[1])
			Settings.apply_video()
			for vp in views:
				vp.msaa_3d = Viewport.MSAA_2X if s[2] else Viewport.MSAA_DISABLED
				vp.scaling_3d_scale = s[4]
			env.glow_enabled = s[3]
			for g in scenery:
				g.visible = not s[5]
			for i in int(_args.gap):
				await tree.process_frame
			var times := PackedFloat64Array()
			var draws := 0.0
			var prims := 0.0
			var over := 0
			_draw_ms = 0.0
			var last := Time.get_ticks_usec()
			for i in n_frames:
				await tree.process_frame
				var now := Time.get_ticks_usec()
				var ms := (now - last) / 1000.0
				last = now
				times.append(ms)
				over += int(ms > MISSED_VSYNC_MS)
				draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
				prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			times.sort()
			var mean := 0.0
			for t in times:
				mean += t
			mean /= maxi(times.size(), 1)
			_out("%-44s frame mean %5.2f p95 %5.2f ms, over %.0f ms %3d/%d, render %5.2f ms, draw calls %3.0f, primitives %4.0fk" % [
					s[0], mean, times[int(times.size() * 0.95)], MISSED_VSYNC_MS, over, n_frames, _draw_ms / n_frames,
					draws / n_frames, prims / n_frames / 1000.0])
	Settings.video.set_shadow_quality(saved_shadows)
	Settings.apply_video()
	_out("DONE")
	get_tree().quit(0)


func _out(s: String) -> void:
	print("%s %s" % [TAG, s])
