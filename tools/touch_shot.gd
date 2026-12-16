extends Node
## Screenshots the touch screen controls (needs a window, no --headless):
##   godot res://tools/touch_shot.tscn -- out=<dir>
##       [only=match,deck,overlay,blast,lobby,lobby_ready,how_to,menu,settings]
## Each state is saved as <out>/touch_<state>.png, with the touch screen as
## the last device used, in a pretend browser with the Fullscreen API
## (PlatformCaps.web / web_fullscreen: the main menu's fullscreen button,
## the Graphics row). match / deck / overlay: a touch player against a
## CPU in the fight, the left thumb pushing the stick forward and a finger
## sliding from Guard onto Light (deck / overlay set the upright layout, in
## memory only: pair them with an upright window). blast: the fighters far
## apart with ki, Heavy reading "Blast". lobby: the touch player joined by
## tap; lobby_ready: then ready and alone (Add CPU / Cancel). how_to: How
## to Play over the main menu. menu: the main menu. settings: the settings
## hub. An upright window lays the menus out upright (Settings turns the
## canvas). The window takes its size from user://video.cfg: isolate it
## with XDG_DATA_HOME (tools/CLAUDE.md). `canvas=648x1400`: each screen in an
## offscreen viewport of exactly that canvas (a phone's upright, taller
## than a monitor), saved at that size; TouchUi's Back isn't in it.

const SETTLE_FRAMES := 30
## Frames to let the match intro run before giving up on the fight.
const MAX_INTRO_FRAMES := 1200
const STATES: Array[String] = ["match", "deck", "overlay", "blast", "lobby", "lobby_ready", "how_to", "menu",
	"settings"]
## blast: how far apart the fighters stand, in close-combat ranges.
const BLAST_RANGES := 3.0

## The screen being shot: TouchUi asks the current scene (this tool)
## whether Back is wanted, so pass the question on.
var _shown: Node
## Where the screens go: this node, or the canvas=WxH viewport.
var _host: Node = self
## canvas=WxH (zero: the window's own).
var canvas := Vector2i.ZERO


func touch_back_visible() -> bool:
	return TouchUi._ask(_shown, &"touch_back_visible", true)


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
			"canvas":
				var wh := kv[1].split("x")
				canvas = Vector2i(int(wh[0]), int(wh[1]))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	# canvas=WxH: each screen in an offscreen viewport of that canvas (a
	# phone's, e.g. 648x1400 upright: taller than a monitor), saved at it.
	var shot: Viewport = get_viewport()
	if canvas != Vector2i.ZERO:
		var sub := SubViewport.new()
		sub.size = canvas
		sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(sub)
		_host = sub
		shot = sub
	var portrait_pref := Bindings.touch_portrait
	PlatformCaps.web = true
	PlatformCaps.web_fullscreen = true
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	Prompts.note_event(touch)
	for state in STATES:
		if not only.is_empty() and not state in only:
			continue
		var node: Node
		match state:
			"match", "deck", "overlay", "blast":
				Bindings.touch_portrait = Bindings.TouchPortrait.OVERLAY if state == "overlay" \
						else Bindings.TouchPortrait.DECK
				node = await _match(state == "blast")
			"lobby", "lobby_ready":
				node = await _lobby(state == "lobby_ready")
			"how_to", "menu":
				node = (load(Game.SCENE_MAIN_MENU) as PackedScene).instantiate()
				_host.add_child(node)
				await get_tree().process_frame
				if state == "how_to":
					node.call(&"_on_how_to_play")
			"settings":
				node = (load(Game.SCENE_SETTINGS) as PackedScene).instantiate()
				_host.add_child(node)
		_shown = node
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/touch_%s.png" % [out, state]
		var err := shot.get_texture().get_image().save_png(path)
		print("TOUCH_SHOT ", ProjectSettings.globalize_path(path), " ", shot.get_visible_rect().size,
				" ", error_string(err))
		_shown = null
		_host.remove_child(node)  # a match takes its fingers with it (TouchPad cleared)
		node.free()
		get_tree().paused = false
	Bindings.touch_portrait = portrait_pref
	get_tree().quit()


## `blast`: the fight held still with the fighters BLAST_RANGES close-combat
## ranges apart and the player's ki full, no fingers down (Heavy reads
## Blast); else the thumbs as above.
func _match(blast := false) -> MatchScene:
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
	_host.add_child(m)
	for i in MAX_INTRO_FRAMES:
		if m.director.phase == MatchDirector.Phase.FIGHT:
			break
		await get_tree().process_frame
	if blast:
		var d := m.director
		d.auto_step = false
		var far := d.fighters[0].tuning.close_combat_range * BLAST_RANGES
		for i in 2:
			var pos := Vector3(0, 0, far * 0.5 if i == 0 else -far * 0.5)
			d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		d.fighters[0].ki = d.fighters[0].ki_max()
		return m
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


## The touch player joined by tap; `ready`: then ready, alone (Add CPU /
## Cancel under their card).
func _lobby(ready := false) -> Lobby:
	LobbyModel._memory = {}
	LobbyModel._coop_memory = {}
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	j.auto_start = false
	j.auto_exit = false
	_host.add_child(j)
	await get_tree().process_frame
	var me := j.join(Bindings.Kind.TOUCH, -1)
	if ready:
		j._touch_card_button(me, true)
	return j
