extends Node
## Screenshots the lobby in a few states (needs a window, no --headless):
##   godot res://tools/lobby_shot.tscn --resolution 1152x648 -- out=<dir> [only=versus2,versus4,coop,options,story,story_resume,story_options]
## Each state is saved as <out>/lobby_<state>.png. For eyeballing layout
## changes; tests/ui_layout_test checks the fit headless.

const SETTLE_FRAMES := 30
const STATES: Array[String] = ["versus2", "versus4", "coop", "options", "story", "story_resume", "story_options"]


func _ready() -> void:
	var out := "user://lobby_shots"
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
	for state in STATES:
		if not only.is_empty() and not state in only:
			continue
		LobbyModel._memory = {}
		LobbyModel._coop_memory = {}
		LobbyModel._story_memory = {}
		Lobby.pending_mode = MatchConfig.Mode.COOP if state == "coop" else MatchConfig.Mode.LOCAL_VERSUS
		if state.begins_with("story"):
			Lobby.pending_mode = MatchConfig.Mode.STORY
			StorySave.party_path = "user://story/lobby_shot_party.dat"  # never the player's
			StorySave.clear(true)
			if state != "story":
				var run := StoryRun.create(1, [&"brawler", &"titan", &"sprite", &"bulk"] as Array[StringName], false,
						PackedInt32Array([0, 1, 2, 3]))
				run.goto_stage(1)
				StorySave.save(run)
		var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
		j.auto_start = false
		j.auto_exit = false
		add_child(j)
		await get_tree().process_frame
		j.join(Bindings.Kind.PAD, 0)
		j.join(Bindings.Kind.KEYBOARD, -1)
		if state == "versus4":
			j.join(Bindings.Kind.PAD, 1)
			j.change_seat(3, LobbyModel.Row.SEAT_TYPE, 1)
		if state in ["options", "story_options"]:
			j.open_options()
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/lobby_%s.png" % [out, state]
		var err := get_viewport().get_texture().get_image().save_png(path)
		print("LOBBY_SHOT ", ProjectSettings.globalize_path(path), " ", error_string(err))
		remove_child(j)
		j.free()
		if state.begins_with("story"):
			StorySave.clear(true)
	get_tree().quit()
