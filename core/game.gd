extends Node
## Autoload "Game": app-level flow and the hand-off between menus and match.

const SCENE_MAIN_MENU := "res://scenes/menus/main_menu.tscn"
const SCENE_LOBBY := "res://scenes/menus/lobby.tscn"
const SCENE_JOIN_ONLINE := "res://scenes/menus/join_online_screen.tscn"
const SCENE_SETTINGS := "res://scenes/menus/settings_screen.tscn"
const SCENE_CONTROLS := "res://scenes/menus/controls_screen.tscn"
const SCENE_MATCH := "res://scenes/match/match.tscn"
const SCENE_RESULTS := "res://scenes/menus/results_screen.tscn"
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


func start_match(config: MatchConfig) -> void:
	current_config = config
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
## "Restart run", results "Retry"). Does nothing without a config.
func restart_match() -> void:
	if current_config != null:
		start_match(current_config)


func finish_match(winner_slot: int, wins: PackedInt32Array, extra: Dictionary = {}) -> void:
	last_result = {"winner_slot": winner_slot, "wins": wins, "config": current_config}
	for k: Variant in extra:
		if not last_result.has(k):
			last_result[k] = extra[k]
	goto(SCENE_RESULTS)


func goto(path: String) -> void:
	_drop_curtain()
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(path)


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
