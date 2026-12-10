extends Node
## Screenshots menu screens (needs a window, no --headless):
##   godot res://tools/menu_shot.tscn --resolution 1152x648 -- out=<dir> [only=main_menu,settings,controls,join_online,stage_picker pixel=3 stage=<n>]
## Each screen is saved as <out>/menu_<name>.png; `pixel=<n>` turns the pixel
## look (and so the pixel UI) on for this run only; `stage=<n>` focuses
## stage picker choice n (default 1). For eyeballing the skin.

const SETTLE_FRAMES := 40
const SCREENS := {
	"main_menu": Game.SCENE_MAIN_MENU,
	"settings": Game.SCENE_SETTINGS,
	"controls": Game.SCENE_CONTROLS,
	"join_online": Game.SCENE_JOIN_ONLINE,
	# Built in code (the lobby shows it once everyone is ready).
	"stage_picker": "",
}


func _ready() -> void:
	var out := "user://menu_shots"
	var only: PackedStringArray = []
	var stage := 1
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"out": out = kv[1]
			"only": only = kv[1].split(",", false)
			"pixel": ToolArgs.set_pixel_look(int(kv[1]))
			"stage": stage = int(kv[1])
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
			screen = (load(SCREENS[key]) as PackedScene).instantiate()
		add_child(screen)
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/menu_%s.png" % [out, key]
		var err := get_viewport().get_texture().get_image().save_png(path)
		print("MENU_SHOT ", ProjectSettings.globalize_path(path), " ", error_string(err))
		remove_child(screen)
		screen.free()
	get_tree().quit()
