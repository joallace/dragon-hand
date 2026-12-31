extends Node
## Screenshots menu screens (needs a window, no --headless):
##   godot res://tools/menu_shot.tscn --resolution 1152x648 -- out=<dir> [only=main_menu,settings,controls,join_online,story_select,story,story_continue,story_intro,story_walk,story_fork,story_start,story_fight,story_hq,story_spin,story_shop,story_boon,story_boon_taken,stage_picker,pad_setup_pick,pad_setup_capture,pad_setup_test pixel=3 stage=<n> pick=<id> settle=<n>]
## Each screen is saved as <out>/menu_<name>.png; `pixel=<n>` turns the pixel
## look (and so the pixel UI) on for this run only; `stage=<n>` focuses
## stage picker choice n (default 1); `pick=<id>` picks that fighter on
## story_select (e.g. titan, dragon_bulwark: the tall ones) and the beaten
## general of story_boon / story_boon_taken, and the item under the cursor in
## story_shop (ki_thief, move...); `settle=<n>` frames before each
## shot (a later moment of the power demos). The pad_setup_* shots are the web
## controller setup (PadSetupScreen) over the main menu, fed a made-up pad:
## picking one of two, a step mid-capture, the test view with a button, a
## stick and a Start hold read. `party=<n>`: the story shots with a run of n
## players (story_ready: everyone confirming a fight, 2 without it). For
## eyeballing the skin.

const SETTLE_FRAMES := 40
const SCREENS := {
	"main_menu": Game.SCENE_MAIN_MENU,
	"settings": Game.SCENE_SETTINGS,
	"controls": Game.SCENE_CONTROLS,
	"join_online": Game.SCENE_JOIN_ONLINE,
	# No run: the new-run fighter select (StoryFighterSelect).
	"story_select": Game.SCENE_STORY,
	# A run at stage 3 (Game.story_run, never the suspend file).
	"story": Game.SCENE_STORY,
	# The main menu with that run to go on with.
	"story_continue": Game.SCENE_MAIN_MENU,
	# A new run's opening partway in, then a walk out of a fork, the fork with the
	# cursor on its second exit, and the globe spun away.
	"story_intro": Game.SCENE_STORY,
	"story_walk": Game.SCENE_STORY,
	"story_fork": Game.SCENE_STORY,
	"story_spin": Game.SCENE_STORY,
	# Facing the general of a new run's first stage, of the third stage, and the clan leader at the HQ.
	"story_start": Game.SCENE_STORY,
	"story_fight": Game.SCENE_STORY,
	"story_hq": Game.SCENE_STORY,
	"story_ready": Game.SCENE_STORY,
	# The same run with the shop open (StoryShopPanel), some gold to spend.
	"story_shop": Game.SCENE_STORY,
	# A general just beaten: the choice of its powers, then one taken.
	"story_boon": Game.SCENE_STORY,
	"story_boon_taken": Game.SCENE_STORY,
	# Built in code (the lobby shows it once everyone is ready).
	"stage_picker": "",
	# Overlays opened over the main menu (see _open_pad_setup).
	"pad_setup_pick": Game.SCENE_MAIN_MENU,
	"pad_setup_capture": Game.SCENE_MAIN_MENU,
	"pad_setup_test": Game.SCENE_MAIN_MENU,
}
## A made-up pad id for the setup shots (no real pad uses it).
const SHOT_DEVICE := 7


## The browser side of the setup shots: pads at rest, nothing saved.
class ShotPads:
	extends PadSetupScreen.Backend

	var list := {}

	func pads() -> Dictionary:
		return list

	func raw(_device: int) -> Dictionary:
		var b := []
		b.resize(15)
		b.fill(0.0)
		return {"buttons": b, "axes": [0.0, 0.0, 0.0, -1.0, -1.0, 0.0, 0.0, 0.0, 0.0, 1.2857]}

	func mute(_device: int, _on: bool) -> void:
		pass

	func preview(_layouts: Dictionary) -> void:
		pass

	func saved_layouts() -> Dictionary:
		return {}

	func save(_key: String, _layout: String) -> void:
		pass


func _ready() -> void:
	var out := "user://menu_shots"
	var only: PackedStringArray = []
	var stage := 1
	var pick := &""
	var settle := SETTLE_FRAMES
	var party := 1
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"out": out = kv[1]
			"only": only = kv[1].split(",", false)
			"pixel": ToolArgs.set_pixel_look(int(kv[1]))
			"stage": stage = int(kv[1])
			"pick": pick = StringName(kv[1])
			"settle": settle = int(kv[1])
			"party": party = clampi(int(kv[1]), 1, StoryRun.MAX_PLAYERS)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	for key: String in SCREENS:
		if not only.is_empty() and not key in only:
			continue
		var screen: Node
		if key == "stage_picker":
			var root := Control.new()
			root.theme = UiTheme.get_theme()
			root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			root.add_child(AnimatedBackground.new())
			var picker := StagePicker.new()
			root.add_child(picker)
			picker.show_choice(stage)
			screen = root
		else:
			StorySave.path = StorySave.DEFAULT_PATH
			if key == "story_select":
				# No run: never the shared suspend file (a saved run would
				# show the ladder).
				Game.story_run = null
				StorySave.path = "user://story/menu_shot_none.dat"
			elif key.begins_with("story"):
				var chars: Array[StringName] = [&"brawler"]
				var colors := PackedInt32Array()
				var count := maxi(party, 2) if key == "story_ready" else party
				Game.story_devices = []
				if count > 1:
					chars.assign(([&"brawler", &"titan", &"sprite", &"bulk"] as Array).slice(0, count))
					colors = PackedInt32Array(range(count))
					for i in count:  # touch: always there, no pad needed
						Game.story_devices.append({"device_kind": Bindings.Kind.TOUCH, "device_id": -1})
				Game.story_run = StoryRun.create(1, chars, false, colors)
				for i in range(1, count):
					Game.story_run.players[i]["health_permille"] = 1000 - 250 * i
					Game.story_run.players[i]["gold"] = 85 * i
				if not key in ["story_intro", "story_start"]:
					Game.story_run.goto_stage(1 if key in ["story_fork", "story_walk"] else 2)
				if key == "story_hq":
					Game.story_run.goto_stage(Game.story_run.stage_count() - 1)
				if key in ["story_fight", "story_hq", "story_ready"]:
					while not Game.story_run.at_fight():
						Game.story_run.move_to(Game.story_run.exits()[0])
				Game.story_run.players[0]["health_permille"] = 640
				Game.story_run.players[0]["gold"] = 260
				if key.begins_with("story_boon"):
					Game.story_run.players[0]["boon"] = pick if pick != &"" else &"dragon_zoner"
			screen = (load(SCREENS[key]) as PackedScene).instantiate()
		add_child(screen)
		if key == "story_shop":
			await get_tree().process_frame
			(screen as StoryScreen).open_shop()
			await get_tree().process_frame
			_look_at(screen.find_child("Shop", true, false) as StoryShopPanel, pick)
		if key == "story_ready":
			await get_tree().process_frame
			(screen as StoryScreen)._on_fight()
		if key in ["story_intro", "story_walk", "story_fork", "story_spin"]:
			await get_tree().process_frame
			_stage_story(screen as StoryScreen, key)
		if key == "story_select" and pick != &"":
			await get_tree().process_frame
			var sel := screen.find_child("FighterSelect", true, false) as StoryFighterSelect
			if sel != null and sel.ids.has(pick):
				sel.set_pick(sel.ids.find(pick))
		if key == "story_boon_taken":
			await get_tree().process_frame
			var boon := screen.find_child("Boon", true, false) as StoryBoonPanel
			boon.persist = false  # never the shared suspend file
			boon._clock = boon.in_seconds()
			boon.pick(0)
		var setup: PadSetupScreen = null
		if key.begins_with("pad_setup"):
			await get_tree().process_frame
			setup = _open_pad_setup(key)
		for i in settle:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/menu_%s.png" % [out, key]
		var err := get_viewport().get_texture().get_image().save_png(path)
		print("MENU_SHOT ", ProjectSettings.globalize_path(path), " ", error_string(err))
		if setup != null:
			_pad_input(JOY_BUTTON_X, false)
			_pad_input(JOY_BUTTON_START, false)
			_pad_stick(0.0)
			setup.cancel()
			await get_tree().process_frame
		remove_child(screen)
		screen.free()
		Game.story_run = null
	get_tree().quit()


## The cursor on the shop's first tile of item `id` (&"": where it opens).
func _look_at(shop: StoryShopPanel, id: StringName) -> void:
	for i in shop.row_count():
		if shop.row_item(i)[0] == id:
			shop._focus_row(i)
			shop.start_live()
			return


## The story map in the state shot `key` shows (never through Go / Start Run:
## they write the suspend file).
func _stage_story(s: StoryScreen, key: String) -> void:
	var view := s.find_child("Map", true, false) as StoryMapView
	var ex := Game.story_run.exits()
	match key:
		"story_intro":
			(s.find_child("MapPanel", true, false) as Control).visible = false
			view.play_intro()
		"story_walk":
			Game.story_run.move_to(ex[-1])
			view.walk_to(ex[-1])
		"story_fork":
			(s.find_child("Go%d" % ex[-1], true, false) as Control).grab_focus()
		"story_spin":
			view.spin_by(Vector2(1.2, -0.3))


## The controller setup in the state shot `key` shows.
func _open_pad_setup(key: String) -> PadSetupScreen:
	var pads := ShotPads.new()
	pads.list[SHOT_DEVICE] = {"index": SHOT_DEVICE, "id": "8BitDo Ultimate 2 Wireless (Vendor: 2dc8 Product: 6012)",
		"key": "shot", "source": WebGamepads.Source.GUESS}
	if key == "pad_setup_pick":
		pads.list[SHOT_DEVICE + 1] = {"index": SHOT_DEVICE + 1, "id": "Xbox Wireless Controller (STANDARD GAMEPAD)",
			"key": "shot2", "source": WebGamepads.Source.BROWSER}
		return PadSetupScreen.open(-1, false, pads)
	var s := PadSetupScreen.open(SHOT_DEVICE, true, pads)
	s.set_physics_process(false)
	if key == "pad_setup_capture":
		s.calibration.captured = {"a": "b0", "b": "b1"}
		s.calibration.step = 2
		s.refresh()
		return s
	s.start_test()
	_pad_input(JOY_BUTTON_X, true)
	_pad_input(JOY_BUTTON_START, true)
	_pad_stick(-1.0)
	s.tick(UiTheme.tuning().pad_setup_hold_seconds * 0.5)
	return s


func _pad_input(button: JoyButton, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = SHOT_DEVICE
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _pad_stick(x: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = SHOT_DEVICE
	e.axis = JOY_AXIS_LEFT_X
	e.axis_value = x
	Input.parse_input_event(e)
	Input.flush_buffered_events()
