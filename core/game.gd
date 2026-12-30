extends Node
## Autoload "Game": app-level flow and the hand-off between menus and match.

const SCENE_MAIN_MENU := "res://scenes/menus/main_menu.tscn"
const SCENE_LOBBY := "res://scenes/menus/lobby.tscn"
const SCENE_JOIN_ONLINE := "res://scenes/menus/join_online_screen.tscn"
const SCENE_SETTINGS := "res://scenes/menus/settings_screen.tscn"
const SCENE_CONTROLS := "res://scenes/menus/controls_screen.tscn"
const SCENE_MATCH := "res://scenes/match/match.tscn"
const SCENE_RESULTS := "res://scenes/menus/results_screen.tscn"
const SCENE_STORY := "res://scenes/menus/story_screen.tscn"
## Loaded on the first match start (not at boot with this autoload).
const LOADING_CURTAIN_PATH := "res://scenes/menus/loading_curtain.gd"

## The loading screen while a match loads (null otherwise): a child of this
## autoload so it outlives the scene change. MatchScene holds an offline
## director until `match_revealed`.
signal match_revealed

## A LoadingCurtain (untyped: see LOADING_CURTAIN_PATH).
var curtain: CanvasLayer
## Config for the match about to start / in progress.
var current_config: MatchConfig
## Filled when a match ends: {"winner_slot": int, "wins": PackedInt32Array, "config": MatchConfig}
## plus, after a co-op run, RunStats.result(): "stats" (team-0 slot -> per-
## player counters) and "run" (cleared, frames, seconds, waves_cleared).
var last_result: Dictionary = {}
## The offline match behind the results screen, out of the tree (a
## MatchScene, untyped like `curtain`: the autoload doesn't pull in the
## match's scripts), kept for an in-place Rematch / Retry; null otherwise.
var parked_match: Node
## Black over the screen while a match restarts in place, fading out.
var _restart_cover: CanvasLayer
## The story run being played (docs/SPEC_story.md), null outside story mode.
## A story stage's result ("story" in finish_match's extra) is folded in
## when the match ends, and the run saved (StorySave), so leaving from the
## results screen keeps it.
var story_run: StoryRun
## Who plays story_run's players on this machine, in their order (never run
## data): {"device_kind", "device_id"}, or {"cpu": true} for one who isn't
## here. Set by the lobby's Story tab for a party; empty = a solo run, on the
## device used last.
var story_devices: Array[Dictionary] = []


## Start the next stage of story_run: marks it in progress (a quit mid-stage
## loses the run), saves, loads the match.
func start_story_stage(devices: Array = []) -> void:
	if story_run == null or story_run.is_over():
		return
	story_run.begin_stage()
	StorySave.save(story_run)
	start_match(story_run.stage_config(devices))


func start_match(config: MatchConfig) -> void:
	current_config = config
	_free_parked()
	_drop_curtain()
	get_tree().paused = false
	var c: CanvasLayer = (load(LOADING_CURTAIN_PATH) as Script).new(config, SCENE_MATCH)
	curtain = c
	c.connect(&"revealed", _on_curtain_revealed.bind(c))
	c.tree_exiting.connect(_on_curtain_gone.bind(c))
	add_child(c)


## True while the loading curtain hides a match that isn't revealed yet.
func is_loading() -> bool:
	return curtain != null and not curtain.get(&"is_revealed")


## The stage the loading curtain built ahead for arena `id` at `radius`
## (an Arena; handed over once), or null: the match scene builds its own.
func take_arena(id: StringName, radius: float) -> Node3D:
	if curtain == null or not curtain.has_method(&"take_arena"):
		return null
	return curtain.call(&"take_arena", id, radius) as Node3D


## Start the current match/run over with the same config (pause menu
## "Restart run", results "Rematch" / "Retry"). Does nothing without a
## config. An offline match of that config (the one playing, or the one
## parked behind the results screen) restarts in place: no curtain, no
## stage rebuild, no shader recompile (MatchScene.restart), from black.
## Anything else (online, a match still under its curtain, another config)
## loads it again through the curtain.
func restart_match() -> void:
	if current_config == null:
		return
	var m := _restart_target()
	if m == null:
		start_match(current_config)
		return
	_drop_curtain()
	get_tree().paused = false
	_cover_restart()
	# Deferred: Rematch is pressed inside the results scene this frees.
	_restart_in_place.call_deferred(m)


func finish_match(winner_slot: int, wins: PackedInt32Array, extra: Dictionary = {}) -> void:
	last_result = {"winner_slot": winner_slot, "wins": wins, "config": current_config}
	for k: Variant in extra:
		if not last_result.has(k):
			last_result[k] = extra[k]
	fold_story_result(extra)
	_free_parked()
	var scene := get_tree().current_scene
	if _restartable(scene):
		# Kept out of the tree behind the results screen, not freed.
		parked_match = scene
		_park.call_deferred(scene)
	_show(SCENE_RESULTS)


## A story stage just ended (current_config.story, its StoryRun.result_from
## in extra["story"]): fold it into story_run and save (an ended run
## deletes the suspend file).
func fold_story_result(extra: Dictionary) -> void:
	if story_run != null and current_config != null and current_config.story != null and extra.has("story"):
		var res: Dictionary = extra["story"]
		story_run.apply_result(res)
		StorySave.save(story_run)
		# Its powers are picked on the story screen (StoryRun.boon_offers).
		if bool(res.get("cleared", false)) and CharacterRegistry.is_general(current_config.story.general):
			StoryUnlocks.beat_general(current_config.story.general)


func goto(path: String) -> void:
	_free_parked()
	_show(path)


func _show(path: String) -> void:
	_drop_curtain()
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(path)


## An offline match that can restart in place (MatchScene.can_restart).
func _restartable(scene: Node) -> bool:
	return scene != null and is_instance_valid(scene) and scene.has_method(&"can_restart") \
			and bool(scene.call(&"can_restart"))


## What restart_match restarts in place: the parked match, else the current
## scene, when it is a restartable match of current_config; else null.
func _restart_target() -> Node:
	for m: Node in [parked_match, get_tree().current_scene]:
		if m != null and is_instance_valid(m) and m.get(&"config") == current_config \
				and (m == parked_match or _restartable(m)):
			return m
	return null


## Take `scene` out of the tree (before the results scene comes in); the
## scene change finds no current scene to free.
func _park(scene: Node) -> void:
	if scene == parked_match and scene.is_inside_tree():
		scene.get_parent().remove_child(scene)


func _free_parked() -> void:
	if parked_match != null and is_instance_valid(parked_match):
		parked_match.queue_free()
	parked_match = null


func _restart_in_place(m: Node) -> void:
	if not is_instance_valid(m):
		start_match(current_config)
		return
	if m == parked_match:
		parked_match = null
		var tree := get_tree()
		var shown := tree.current_scene
		if shown != null and shown != m:
			shown.get_parent().remove_child(shown)
			shown.queue_free()
		if not m.is_inside_tree():
			tree.root.add_child(m)
		tree.current_scene = m
		Music.follow_scene()
	m.call(&"restart")


## Black at once (no frame of the results screen / the old match's end
## after the press), fading out over the restarted round's intro.
func _cover_restart() -> void:
	if _restart_cover != null and is_instance_valid(_restart_cover):
		_restart_cover.queue_free()
	var layer := CanvasLayer.new()
	layer.name = "RestartCover"
	layer.layer = Tuning.loading.layer
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(black)
	add_child(layer)
	_restart_cover = layer
	var tw := layer.create_tween()
	tw.tween_property(black, "color:a", 0.0, Tuning.loading.restart_fade_sec)
	tw.tween_callback(layer.queue_free)


func _drop_curtain() -> void:
	if curtain != null and not curtain.get(&"is_revealed"):
		curtain.call(&"cancel")
	curtain = null


func _on_curtain_revealed(c: CanvasLayer) -> void:
	if c == curtain:
		match_revealed.emit()


func _on_curtain_gone(c: CanvasLayer) -> void:
	if c == curtain:
		curtain = null
