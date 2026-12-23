extends Node
## tools/frame_probe.gd `mode=load`: the hitches around a match rather than
## in it, through the real screens. Added to the root by the probe (scene
## changes free the probe's own scene, not this node):
## 1. lobby: the main menu (the boot scene: its first frames, behind the
##    boot splash in the game, warm the lobby lineup up), Game.goto(lobby)
##    (its open), then a lobby lineup shows each
##    roster character for the first time (what a player joining or
##    scrolling the character does: FighterVisual build, model merge, toon
##    shader compile), then powers the last one up (ki aura shaders).
## 2. curtain: Game.start_match (CPU vs CPU on `arena`), the real
##    LoadingCurtain's frames grouped by its row.
## 3. match: the first `frames` frames after the reveal, frames over
##    `spike_ms` with that frame's fighter events (first sounds, effects).
## 4. `rematch=N` times: the match ends to the results screen (its open),
##    then its Rematch (Game.restart_match: offline, the parked match
##    restarts in place, "in place" line; through the curtain again
##    otherwise) and the match frames: what a player waits for between two
##    matches.
## 5. `next=<id>,...`: then a match on each of those stages in turn, from
##    the results screen through the curtain (a later stage of a session:
##    only the shaders not compiled yet compile).
## 6. `story=1`: then story mode's fighter select, world map and shop.
## Prints FRAME_PROBE lines like the probe, "FRAME_PROBE DONE" last.

const TAG := "FRAME_PROBE"
## Frames each lobby step is given before the next one.
const LOBBY_FRAMES := 40
## Frames the main menu is given: its warm-up loads the generals one at a
## time after the first ones (LobbyLineup._warm_up_rest).
const MENU_FRAMES := 120
## Its once-per-session lobby warm-up flag is set to skip it (`warm=0`).
const MAIN_MENU_SCRIPT := "res://scenes/menus/main_menu.gd"

var _args: Dictionary
var _last_usec := 0
## What the next frame does: the label recorded with its wall time.
var _label := ""
var _labels: PackedStringArray = []
var _wall: PackedFloat64Array = []
## Per frame: the renderer's share of its wall time (frame_pre_draw ..
## frame_post_draw: draws and first-use shader compiles).
var _draw: PackedFloat64Array = []
var _pre_draw_usec := 0
var _last_draw_ms := 0.0
var _events: Array[String] = []
var _frame_events: Array[String] = []
## The curtain's staged first draw: groups seen put back so far.
var _seen_staged := 0


func _init(args: Dictionary) -> void:
	_args = args
	name = "LoadProbe"
	process_priority = -1000000  # first each frame: the previous one is complete
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_last_usec = Time.get_ticks_usec()
	RenderingServer.frame_pre_draw.connect(func() -> void: _pre_draw_usec = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void:
		_last_draw_ms += (Time.get_ticks_usec() - _pre_draw_usec) / 1000.0)
	if int(_args.shadows) >= 0:  # this run only: never saved
		Settings.video.set_shadow_quality(int(_args.shadows))
		Settings.apply_video()
	_out("start %s %s mode=load shadows %d %s" % [OS.get_name(), RenderingServer.get_current_rendering_method(),
			Settings.video.shadow_quality, _args])
	_run()


## Wall time since the previous frame, under the label the work in it ran
## with: the label as the previous frame left it (a curtain row begins in
## one frame and works in the next ones).
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	_wall.append((now - _last_usec) / 1000.0)
	_draw.append(_last_draw_ms)  # the previous frame's draw: inside this interval
	_last_draw_ms = 0.0
	_labels.append(_label)
	_frame_events.append(", ".join(_events))
	_events.clear()
	_last_usec = now
	var c: Node = Game.curtain
	if c != null and _label.begins_with("curtain"):
		var row: Variant = c.get(&"_active")
		if row != null:
			_label = "curtain " + LoadingCurtain.Step.keys()[(row as Object).get(&"step")]
		# Staged first draw: the groups put back this frame are drawn (and
		# compiled) before the next one: tag the next interval with them.
		var staged: Array = c.get(&"_staged")
		var next: int = c.get(&"_staged_next")
		if next > _seen_staged and next <= staged.size():
			for g in range(_seen_staged, next):
				_events.append(_group_name(staged[g]))
		_seen_staged = next


static func _group_name(group: Array) -> String:
	var gi: GeometryInstance3D = group[0][0] if not group.is_empty() and is_instance_valid(group[0][0]) else null
	if gi == null:
		return "(freed)"
	var key: Variant = LoadingCurtain.draw_key(gi)
	var what := "null"
	if key is Shader:
		what = (key as Shader).resource_path.get_file() if (key as Shader).resource_path != "" else "inline shader"
	elif key is Material:
		what = (key as Material).get_class()
	return "%s %s x%d (%s)" % [gi.name, gi.get_class(), group.size(), what]


func _run() -> void:
	await _frames(LOBBY_FRAMES)  # the probe scene's own start
	if _args.mode == "stages":
		_stages()
		_out("DONE")
		get_tree().quit(0)
		return
	await _main_menu()
	await _lobby()
	await _curtain()
	await _match()
	for i in int(_args.rematch):
		await _rematch(i + 1)
	for id in String(_args.next).split(",", false):
		await _next_stage(id)
	if bool(int(_args.story)):
		await _story()
	_out("DONE")
	get_tree().quit(0)


## `story=1`: last, story mode's screens: the new-run fighter select, then
## a run's world map and its shop. The run lives in memory only.
func _story() -> void:
	var save_path := StorySave.path
	StorySave.path = "user://story/load_probe_none.dat"
	Game.story_run = null
	var from := _mark("story")
	Game.goto(Game.SCENE_STORY)
	await _frames(LOBBY_FRAMES)
	_summary("story: fighter select", from)
	from = _mark("story map")
	Game.story_run = StoryRun.create(1, [&"brawler"] as Array[StringName])
	Game.story_run.goto_stage(2)
	Game.goto(Game.SCENE_STORY)
	await _frames(LOBBY_FRAMES)
	_summary("story: world map", from)
	from = _mark("story shop")
	(get_tree().current_scene as StoryScreen).open_shop()
	await _frames(LOBBY_FRAMES)
	_summary("story: shop", from)
	Game.story_run = null
	StorySave.path = save_path


# --- stages: every stage's build parts, timed ---------------------------------------

## mode=stages: each stage built off-tree one Arena.build_next() part at a
## time (what the loading curtain does a frame apart): the total and every
## part over `part_ms`.
func _stages() -> void:
	for id: StringName in ArenaCatalog.IDS:
		var arena := Arena.create(id)
		arena.radius = Tuning.match_rules.arena_radius
		var total := 0.0
		var worst := 0.0
		var parts := 0
		var slow := PackedStringArray()
		var more := true
		while more:
			var todo: Array[Callable] = arena.get(&"_build_todo")
			var part_name := String(todo[0].get_method()) if not todo.is_empty() else "build_parts"
			var t := Time.get_ticks_usec()
			more = arena.build_next()
			var ms := (Time.get_ticks_usec() - t) / 1000.0
			total += ms
			worst = maxf(worst, ms)
			parts += 1
			if ms > float(_args.part_ms):
				slow.append("%s %.1f" % [part_name, ms])
		_out("stage %-16s parts %3d  total %7.1f ms  worst part %6.1f ms  slow: %s" % [id, parts, total, worst,
				", ".join(slow)])
		_out("stage %-16s %s" % [id, _draw_load(arena)])
		arena.free()


## What a built stage hands the renderer: triangles per frame (MultiMesh
## instances counted; before shadow and extra light passes), the biggest
## contributors, and its distinct shaders (each a WebGL compile on first draw).
static func _draw_load(arena: Node) -> String:
	var tris := {}  # node name (xN for a MultiMesh) -> triangles
	var shaders := {}
	var total := 0
	for n in arena.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.visible:
			continue
		var key: Variant = LoadingCurtain.draw_key(gi)
		if key != null:
			shaders[key] = true
		var mesh: Mesh = null
		var count := 1
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
			count = (gi as MultiMeshInstance3D).multimesh.instance_count
		if mesh == null:
			continue
		var per := 0
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			if index is PackedInt32Array and not (index as PackedInt32Array).is_empty():
				per += (index as PackedInt32Array).size() / 3
			else:
				per += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var label := String(gi.name) + (" x%d" % count if count > 1 else "")
		tris[label] = int(tris.get(label, 0)) + per * count
		total += per * count
	var top: Array = []
	for k: String in tris:
		top.append([tris[k], k])
	top.sort()
	top.reverse()
	var biggest := PackedStringArray()
	for i in mini(4, top.size()):
		biggest.append("%s %dk" % [top[i][1], top[i][0] / 1000])
	return "triangles %4dk  shaders %d  biggest: %s" % [total / 1000, shaders.size(), ", ".join(biggest)]


# --- 1. main menu and lobby --------------------------------------------------------

## The game boots into the main menu, whose first frame runs behind the boot
## splash (its lobby warm-up drawn in it); here it is an ordinary frame.
## `warm=0` skips the warm-up (the menu's own cost; the lobby then pays).
func _main_menu() -> void:
	if not bool(int(_args.warm)):
		(load(MAIN_MENU_SCRIPT) as Script).set(&"_lineup_warmed", true)
	var from := _mark("main menu")
	Game.goto(Game.SCENE_MAIN_MENU)
	await _frames(MENU_FRAMES)
	_summary("main menu open (boot scene: splash in game)", from)
	_spikes("main menu", from)


func _lobby() -> void:
	var from := _mark("lobby open")
	Game.goto(Game.SCENE_LOBBY)
	await _frames(LOBBY_FRAMES)
	_summary("lobby open", from)
	_spikes("lobby open", from)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var lineup := LobbyLineup.new()
	var size := get_viewport().get_visible_rect().size
	lineup.size = Vector2(size.x, maxf(UiTheme.tuning().lineup_min_height, size.y * UiTheme.tuning().lineup_height_ratio))
	layer.add_child(lineup)
	lineup.set_slot_count(2)
	var ids := CharacterRegistry.ids()
	var count: int = ids.size() if int(_args.chars) <= 0 else mini(int(_args.chars), ids.size())
	var shown: StringName = &""
	for i in count:
		shown = ids[i]
		from = _mark("lineup " + String(shown))
		var t := Time.get_ticks_usec()
		lineup.show_slot(0, shown, Color.WHITE, false)
		var call_ms := (Time.get_ticks_usec() - t) / 1000.0
		await _frames(LOBBY_FRAMES)
		_summary("lineup %s (show_slot %.1f ms)" % [shown, call_ms], from)
	if shown != &"":
		from = _mark("lineup ready")
		lineup.show_slot(0, shown, Color.WHITE, true)
		await _frames(LOBBY_FRAMES)
		_summary("lineup ready (ki aura)", from)
	layer.queue_free()


# --- 2. curtain --------------------------------------------------------------------

func _curtain() -> void:
	var coop := bool(int(_args.coop))
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP if coop else MatchConfig.Mode.LOCAL_VERSUS)
	if coop:
		cfg.coop = CoopConfig.new()
		cfg.players.clear()
	cfg.arena_id = StringName(_args.arena)
	cfg.round_time_seconds = 0
	cfg.rounds_to_win = MatchConfig.MAX_ROUNDS_TO_WIN
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.cpu_level = int(_args.level)
		cfg.players.append(p)
	var from := _mark("curtain")
	Game.start_match(cfg)
	await _curtain_rows(from, "curtain")


## `rematch=N`: the match ends to the results screen, which opens, then its
## Rematch (Game.restart_match: the same config) loads the match again
## through the curtain, measured like the first load; then the match frames.
func _rematch(n: int) -> void:
	var from := _mark("results open")
	Game.finish_match(0, PackedInt32Array([1, 0]))
	await _frames(LOBBY_FRAMES)
	_summary("rematch %d: results open" % n, from)
	_spikes("results open", from)
	from = _mark("curtain")
	Game.restart_match()
	if Game.is_loading():
		await _curtain_rows(from, "rematch %d" % n)
	else:
		await _restart_in_place(from, "rematch %d" % n)
	await _match()


## `next=<id>,...`: the match ends to the results screen, then a new match
## on stage `id` loads through the curtain: a later stage of the session,
## which compiles only the shaders the earlier stages didn't.
func _next_stage(id: String) -> void:
	Game.finish_match(0, PackedInt32Array([1, 0]))
	await _frames(LOBBY_FRAMES)
	_args.arena = id
	await _curtain()
	await _match()


## An offline Rematch restarts the parked match in place (no curtain): the
## frames from the press until the restarted match has ticked.
func _restart_in_place(from: int, what: String) -> void:
	_label = "restart"
	var t := Time.get_ticks_usec()
	var m: MatchScene = null
	for i in LOBBY_FRAMES:
		await get_tree().process_frame
		m = get_tree().current_scene as MatchScene
		if m != null and m.director.tick > 0:
			break
	var total := (Time.get_ticks_usec() - t) / 1000.0
	await get_tree().process_frame
	_summary("%s: in place (%.0f ms to the first tick, arena %s)" % [what, total, _args.arena], from)
	_spikes("restart", from)


## Summaries of the curtain started at `from`: per row, the total, its
## spikes (each tagged with the shader groups put back that frame).
func _curtain_rows(from: int, what: String) -> void:
	_seen_staged = 0
	var t := Time.get_ticks_usec()
	while Game.is_loading():
		await get_tree().process_frame
	var total := (Time.get_ticks_usec() - t) / 1000.0
	await get_tree().process_frame  # the reveal frame's own time
	var rows := PackedStringArray()
	for i in range(from, _labels.size()):
		if not rows.has(_labels[i]):
			rows.append(_labels[i])
	for row in rows:
		_summary("%s: %s" % [what, row], from, row)
	_summary("%s: curtain total (%.0f ms to the reveal, arena %s)" % [what, total, _args.arena], from)
	var shown := 0
	for i in range(from, _wall.size()):
		if _wall[i] > float(_args.spike_ms) and shown < int(_args.max_spikes):
			shown += 1
			_out("curtain spike %-16s %7.1f ms (draw %7.1f) [%s]" % [_labels[i].trim_prefix("curtain "), _wall[i],
					_draw[i], _frame_events[i]])


# --- 3. match ----------------------------------------------------------------------

func _match() -> void:
	var m := get_tree().current_scene as MatchScene
	if m == null:
		_out("match: no MatchScene after the curtain")
		return
	m.hub.fighter_event.connect(func(f: Fighter, kind: StringName, _d: Dictionary) -> void:
		_events.append("%d:%s" % [f.slot, kind]))
	var from := _mark("match")
	# Co-op: the frame a KO'd enemy's body first goes see-through (KO fade).
	var fading := false
	for k in int(_args.frames):
		await get_tree().process_frame
		if fading or not is_instance_valid(m):
			continue
		for f: Fighter in m.director.fighters:
			var v := f.get_node_or_null(^"Visual") as FighterVisual
			if v != null and v.fade_amount() > 0.0:
				fading = true
				_events.append("ko_fade")
				_out("match ko_fade starts at frame %d" % (k + 1))
				break
	var spikes := 0
	for i in range(from, _wall.size()):
		if _wall[i] > float(_args.spike_ms):
			spikes += 1
			if spikes <= int(_args.max_spikes):
				_out("match spike frame %d %.1f ms events [%s]" % [i - from, _wall[i], _frame_events[i]])
	_summary("match first %d frames" % int(_args.frames), from)


# --- helpers -----------------------------------------------------------------------

## Start a labelled stretch; returns where its frames begin. Called from a
## coroutine, which resumes on process_frame, before this node's _process:
## the frame now running is the stretch's first.
func _mark(label: String) -> int:
	_label = label
	return _wall.size()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Frames from `from` on (those labelled `only`, if given): count, total,
## worst and how many went over spike_ms.
func _summary(what: String, from: int, only := "") -> void:
	var n := 0
	var total := 0.0
	var worst := 0.0
	var worst_draw := 0.0
	var draw := 0.0
	var over := 0
	var sorted := PackedFloat64Array()
	for i in range(from, _wall.size()):
		if only != "" and _labels[i] != only:
			continue
		n += 1
		total += _wall[i]
		draw += _draw[i]
		if _wall[i] > worst:
			worst = _wall[i]
			worst_draw = _draw[i]
		over += int(_wall[i] > float(_args.spike_ms))
		sorted.append(_wall[i])
	sorted.sort()
	var median := sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0
	_out("%-44s frames %4d  total %8.1f ms (draw %7.1f)  median %5.1f  worst %7.1f ms (draw %7.1f)  over %.0f ms: %d" % [
			what, n, total, draw, median, worst, worst_draw, float(_args.spike_ms), over])


## Each frame over spike_ms since `from`: its place in the stretch (1 = the
## stretch's first frame: the one its change was made in, drawn at its end).
func _spikes(what: String, from: int) -> void:
	for i in range(from, _wall.size()):
		if _wall[i] > float(_args.spike_ms):
			_out("%s spike frame %d %7.1f ms (draw %7.1f)" % [what, i - from, _wall[i], _draw[i]])


func _out(s: String) -> void:
	print("%s %s" % [TAG, s])
