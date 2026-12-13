extends Node
## Screenshots the touch screen controls (needs a window, no --headless):
##   godot res://tools/touch_shot.tscn -- out=<dir> [only=match,deck,overlay,lobby,how_to,menu]
## Each state is saved as <out>/touch_<state>.png, with the touch screen as
## the last device used. match / deck / overlay: a touch player against a
## CPU in the fight, the left thumb pushing the stick forward and a finger
## sliding from Guard onto Light (deck / overlay set the upright layout, in
## memory only: pair them with an upright window). lobby: the touch player
## joined by tap. how_to: How to Play over the main menu. menu: the main
## menu (upright: the rotate card). The window takes its size from
## user://video.cfg: isolate it with XDG_DATA_HOME (tools/CLAUDE.md).

const SETTLE_FRAMES := 30
## Frames to let the match intro run before giving up on the fight.
const MAX_INTRO_FRAMES := 1200
const STATES: Array[String] = ["match", "deck", "overlay", "lobby", "how_to", "menu"]

## The screen being shot: TouchUi asks the current scene (this tool)
## whether Back / the rotate card are wanted, so pass the question on.
var _shown: Node


func touch_back_visible() -> bool:
	return TouchUi._ask(_shown, &"touch_back_visible", true)


func touch_rotate_hint() -> bool:
	return TouchUi._ask(_shown, &"touch_rotate_hint", true)


func _ready() -> void:
	var out := "user://touch_shots"
	var only: PackedStringArray = []
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"out": out = kv[1]
			"only": only = kv[1].split(",", false)
			"pixel": ToolArgs.set_pixel_look(int(kv[1]))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var portrait_pref := Bindings.touch_portrait
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	Prompts.note_event(touch)
	for state in STATES:
		if not only.is_empty() and not state in only:
			continue
		var node: Node
		match state:
			"match", "deck", "overlay":
				Bindings.touch_portrait = Bindings.TouchPortrait.OVERLAY if state == "overlay" \
						else Bindings.TouchPortrait.DECK
				node = await _match()
			"lobby":
				node = await _lobby()
			"how_to", "menu":
				node = (load(Game.SCENE_MAIN_MENU) as PackedScene).instantiate()
				add_child(node)
				await get_tree().process_frame
				if state == "how_to":
					node.call(&"_on_how_to_play")
		_shown = node
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/touch_%s.png" % [out, state]
		var err := get_viewport().get_texture().get_image().save_png(path)
		print("TOUCH_SHOT ", ProjectSettings.globalize_path(path), " ", get_viewport().get_visible_rect().size,
				" ", error_string(err))
		_shown = null
		remove_child(node)  # a match takes its fingers with it (TouchPad cleared)
		node.free()
		get_tree().paused = false
	Bindings.touch_portrait = portrait_pref
	get_tree().quit()


func _match() -> MatchScene:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	var p0 := PlayerSlotConfig.new()
	p0.slot = 0
	p0.device_kind = Bindings.Kind.TOUCH
	var p1 := PlayerSlotConfig.new()
	p1.slot = 1
	p1.input_kind = PlayerSlotConfig.InputKind.CPU
	cfg.players.append(p0)
	cfg.players.append(p1)
	Game.current_config = cfg
	var m := (load(Game.SCENE_MATCH) as PackedScene).instantiate() as MatchScene
	add_child(m)
	for i in MAX_INTRO_FRAMES:
		if m.director.phase == MatchDirector.Phase.FIGHT:
			break
		await get_tree().process_frame
	# Left thumb: down on the stick, pushed forward; right: Guard, slid onto Light.
	var stick: Vector2 = m.touch.gestures.stick_home
	var r: float = m.touch.gestures.stick_radius
	_finger(m, 0, stick, true)
	_drag(m, 0, stick + Vector2(0.0, -0.8 * r))
	var guard: Dictionary = m.touch.control("GUARD")
	var light: Dictionary = m.touch.control("LIGHT")
	_finger(m, 1, guard["center"], true)
	_drag(m, 1, light["center"])
	return m


func _finger(m: MatchScene, index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	m.touch._input(e)


func _drag(m: MatchScene, index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	m.touch._input(e)


func _lobby() -> Lobby:
	LobbyModel._memory = {}
	LobbyModel._coop_memory = {}
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	j.auto_start = false
	j.auto_exit = false
	add_child(j)
	await get_tree().process_frame
	j.join(Bindings.Kind.TOUCH, -1)
	return j
