extends Node
## Story mode build step 4, moves for any character (docs/SPEC_story.md
## §7.1): every buyable role move (StoryBuild.all_role_moves) equipped on
## every character performs (the role starts that move and it connects with
## an idle dummy in front), a borrowed move brings the moves it runs into by
## itself (rush follow-ups) but not another character's LIGHT string, and a
## fighter rebuilt from its spawn descriptor (rollback) keeps the loadout.
## Run as a scene:
##   godot --headless res://tests/story_loadout_test.tscn

## Frames a move gets to connect.
const MAX_FRAMES := 240
## Dummy distance in front of the fighter (m).
const DUMMY_RANGE := 1.1
## Roles whose move only connects in a set-up the dummy can't give: the
## counter fires from a caught guard, the air smash teleports onto an
## airborne target, the get-up attack rises from the floor. They must still
## start; whether they hit is covered by their own tests on their owner.
const START_ONLY: Array[StringName] = [&"counter", &"air_smash", &"getup_attack"]

var _failures := 0


func _ready() -> void:
	_test_every_move_on_every_character()
	_test_linked_moves()
	_test_rebuilt_fighter()
	_test_invalid_loadout()
	print("STORY LOADOUT TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	if not cond:
		print("FAIL %s" % label)
		_failures += 1
	return cond


func _pass(label: String) -> void:
	print("PASS %s" % label)


## A 1v1 with `character` (slot 0, `loadout` as its story build) against an
## idle Brawler, stepped to FIGHT. Story builds apply to team 0's config
## players whenever MatchConfig.story is set.
func _director(character: StringName, loadout: Dictionary) -> MatchDirector:
	for c in get_children():
		remove_child(c)
		c.free()
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	cfg.round_time_seconds = 0
	for i in 2:
		var ps := PlayerSlotConfig.new()
		ps.slot = i
		ps.character_id = character if i == 0 else &"brawler"
		cfg.players.append(ps)
	cfg.story = StoryStageConfig.new()
	var b := StoryBuild.empty()
	b["loadout"] = loadout
	cfg.story.builds.append({"slot": 0, "health_permille": 1000, "build": StoryBuild.normalized(b), "purse_slot": 0})
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	d.setup(cfg)
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	return d


## Start `role` on slot 0 with the dummy close in front; true if its move
## `move_id` ran, and in `out["hit"]` whether it connected.
func _perform(d: MatchDirector, role: StringName, move_id: StringName, out: Dictionary) -> bool:
	var f := d.fighter_for_slot(0)
	var dummy := d.fighter_for_slot(1)
	var dir := dummy.global_position - f.global_position
	dir.y = 0.0
	dummy.global_position = f.global_position + dir.normalized() * DUMMY_RANGE
	f.ki = f.ki_max()  # supers cost ki
	d.step()
	if not f._start_move_id(f.def.get(role) as StringName):
		return false
	var ran := false
	out["hit"] = false
	for i in MAX_FRAMES:
		var m := f.current_move()
		if m != null and m.id == move_id:
			ran = true
		if dummy.health < dummy.tuning.max_health or dummy.current_state_name() == &"thrown":
			out["hit"] = true
			break
		d.step()
	return ran


func _test_every_move_on_every_character() -> void:
	var refs := StoryBuild.all_role_moves()
	_check(refs.size() >= CharacterRegistry.ids().size() * 8, "every character offers its role moves")
	var cases := 0
	for character in CharacterRegistry.ids():
		for ref in refs:
			var role := StoryBuild.role_of(ref)
			var m := StoryBuild.resolve_move(ref)
			if not _check(role != &"" and m != null, "%s resolves to a role move" % ref):
				continue
			var d := _director(character, {String(role): ref})
			var f := d.fighter_for_slot(0)
			var label := "%s on %s (%s)" % [ref, character, role]
			if not _check(f.def.get(role) == m.id and f.def.move(m.id) == m, "%s: the role points at the move" % label):
				continue
			var out := {}
			_check(_perform(d, role, m.id, out), "%s: starts" % label)
			if not role in START_ONLY:
				_check(bool(out.get("hit", false)), "%s: connects with a dummy in front" % label)
			cases += 1
	_check(CharacterRegistry.load_def(&"brawler").move(&"titan_skyline") == null,
			"the shared character defs are untouched")
	_pass("%d loadout cases on %d characters" % [cases, CharacterRegistry.ids().size()])


func _test_linked_moves() -> void:
	var titan := CharacterRegistry.load_def(&"titan")
	var rush := StoryBuild.move_ref(&"titan", titan.super1)
	var def := StoryBuild.loadout_def(CharacterRegistry.load_def(&"brawler"), {"super1": rush})
	var chain_ok := true
	var m := def.move(titan.super1)
	while m != null and m.auto_next_on_hit != &"":
		chain_ok = chain_ok and def.move(m.auto_next_on_hit) != null
		m = def.move(m.auto_next_on_hit)
	_check(def.super1 == titan.super1 and chain_ok, "a borrowed rush brings its follow-ups")
	var heavy := StoryBuild.move_ref(&"titan", titan.heavy_high)
	var hd := StoryBuild.loadout_def(CharacterRegistry.load_def(&"brawler"), {"heavy_high": heavy})
	var charged := titan.move(titan.heavy_high).charge_move
	_check(charged == &"" or hd.move(charged) != null, "a borrowed heavy brings its charged version")
	_check(hd.move(&"titan_jab1") == null and hd.light_string[0] == &"brawler_jab1",
			"a borrowed heavy doesn't bring the other character's LIGHT string")
	_check(StoryBuild.loadout_def(CharacterRegistry.load_def(&"brawler"), {}) == CharacterRegistry.load_def(&"brawler"),
			"an empty loadout keeps the shared def")
	_pass("linked moves")


func _test_rebuilt_fighter() -> void:
	var ref := StoryBuild.move_ref(&"sprite", CharacterRegistry.load_def(&"sprite").super2)
	var d := _director(&"bulk", {"super2": ref})
	var f := d.fighter_for_slot(0)
	var snap := d.save_state()
	# Rebuild the fighter the way load_state does when it is gone.
	d.remove_fighter(f)
	d.load_state(snap)
	var g := d.fighter_for_slot(0)
	_check(g != null and g != f and g.def.super2 == StoryBuild.resolve_move(ref).id,
			"a fighter rebuilt by load_state keeps its loadout")
	_check(StateHash.of(d) == StateHash.of_state(snap), "and the snapshot hashes the same")
	_pass("rebuilt fighter")


func _test_invalid_loadout() -> void:
	var bad := StoryBuild.empty()
	bad["loadout"] = {"light": "titan/titan_jab1"}
	_check(StoryBuild.from_dict(bad) == null, "a LIGHT-string role is refused")
	bad["loadout"] = {"counter": StoryBuild.move_ref(&"titan", CharacterRegistry.load_def(&"titan").super1)}
	_check(StoryBuild.from_dict(bad) == null, "a move in another role than its own is refused")
	bad["loadout"] = {"super1": "titan/no_such_move"}
	_check(StoryBuild.from_dict(bad) == null, "a move that doesn't exist is refused")
	bad["loadout"] = {"super1": "nobody/titan_rush"}
	_check(StoryBuild.from_dict(bad) == null, "an unknown character is refused")
	bad["loadout"] = {}
	bad["passives"] = ["flight"]
	_check(StoryBuild.from_dict(bad) == null, "an unknown passive is refused")
	_pass("invalid loadouts refused")
