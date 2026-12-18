extends RefCounted
## Helpers for the story stage tests (story_gold_test, story_health_drop_test,
## pickup_rollback_test): a stage match from a StoryRun with idle players.
## preload("res://tests/story_stage_util.gd").


## Stage `stage` of a run for `characters`, every player on an idle scripted
## input, stepped to FIGHT. `edit` (optional) changes the MatchConfig first;
## `hud` (optional) is set up on the director before the match starts.
static func director(parent: Node, run_seed: int, characters: Array[StringName], stage := 0,
		edit: Callable = Callable(), hud: MatchHud = null) -> MatchDirector:
	var r := StoryRun.create(run_seed, characters)
	r.stage = stage
	var cfg := r.stage_config()
	if edit.is_valid():
		edit.call(cfg)
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	parent.add_child(d)
	if hud != null:
		parent.add_child(hud)
		hud.setup(d, null)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	return d


static func enemies(d: MatchDirector) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for f in d.fighters:
		if f.team == CoopRun.ENEMY_TEAM:
			out.append(f)
	return out


static func pickups(d: MatchDirector, kind := -1) -> Array[Pickup]:
	var out: Array[Pickup] = []
	for e in d.entities:
		var p := e as Pickup
		if p != null and not p.sim_dead and (kind < 0 or int(p.kind) == kind):
			out.append(p)
	return out


## Keep team 0 alive and unhurt by enemies (they would wipe idle players).
static func shield_team(d: MatchDirector) -> void:
	for f in d.fighters:
		if f.team == CoopRun.HUMAN_TEAM and not f.is_ko():
			f.health = maxf(f.health, f.tuning.max_health * 0.5)
