class_name StoryRun
extends RefCounted
## One story mode run (docs/SPEC_story.md §2-§4): a ladder of stage matches
## ending at the HQ. Plain data between matches, never sim state: a stage is
## an ordinary co-op Waves match built by stage_config(), and its outcome
## (result_from(director), read from the sim at MATCH_OVER, the same on every
## peer) is folded in by apply_result(). Saved as to_dict() by StorySave.
##
## The map is the plain stage list of Tuning.story. Gold: each stage's
## budget and health drops come from Tuning.story (StoryStage plays them),
## each player's pickups add to their `gold`; the shop and builds come in
## later steps.

const FORMAT_VERSION := 1
const RUNNING := &""
const CLEARED := &"cleared"
const LOST := &"lost"
const FULL_PERMILLE := StoryStageConfig.FULL_PERMILLE
## from_dict() caps (structural sanity for file data).
const MAX_PLAYERS := 4
const MAX_GOLD := 1 << 30

var seed_value: int = 0
## Stages beaten so far = index of the next stage.
var stage: int = 0
## The generals drawn for this run, in stage order (the HQ's boss is
## Tuning.story.final_boss).
var generals: Array[StringName] = []
## One per human: {"slot", "character", "health_permille", "gold",
## "revived"}. health_permille is the health carried out of the last stage;
## stage_config adds the stage start top-up, except for a player who ended
## the stage down ("revived": they start at their revive health alone,
## SPEC_story §6.4).
var players: Array[Dictionary] = []
## RUNNING, CLEARED or LOST.
var result: StringName = RUNNING
## A stage match is under way: a run loaded in this state was quit mid-stage
## and is lost (no save inside a stage, SPEC_story §11).
var in_stage := false


## A new run for `characters` (one per human, slots 0..n-1), generals drawn
## from `run_seed` without repeats while the pool lasts.
static func create(run_seed: int, characters: Array[StringName]) -> StoryRun:
	var r := StoryRun.new()
	r.seed_value = run_seed
	r.generals = draw_generals(run_seed, Tuning.story.general_pool, Tuning.story.generals_per_run)
	for i in mini(characters.size(), MAX_PLAYERS):
		r.players.append({
			"slot": i, "character": characters[i], "health_permille": FULL_PERMILLE, "gold": 0, "revived": false,
		})
	return r


## `count` generals from `pool`, shuffled by `run_seed` (seeded RNG; the same
## draw on every peer). No repeats unless the pool is smaller than `count`.
static func draw_generals(run_seed: int, pool: Array[StringName], count: int) -> Array[StringName]:
	var out: Array[StringName] = []
	if pool.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	var bag: Array[StringName] = []
	while out.size() < count:
		if bag.is_empty():
			bag = pool.duplicate()
		var i := rng.randi_range(0, bag.size() - 1)
		out.append(bag[i])
		bag.remove_at(i)
	return out


func stage_count() -> int:
	return generals.size() + 1


func is_over() -> bool:
	return result != RUNNING


## The last stage, the clan leader's.
func is_hq(index: int) -> bool:
	return index == stage_count() - 1


## Boss of stage `index`: its general, or the final boss at the HQ.
func boss_for(index: int) -> StringName:
	return generals[index] if index < generals.size() else Tuning.story.final_boss


## Seed of stage `index`'s match, derived from the run seed (integer mix,
## the same everywhere).
func stage_seed(index: int) -> int:
	return (seed_value * 31 + (index + 1) * 0x9E3779B1) & 0x7FFFFFFF


## Health (permille of max) player `p` starts stage play with: carried
## health + Tuning.story.stage_start_heal_ratio, capped at full; a player
## who ended the last stage down starts at their revive health, no top-up.
static func start_health(p: Dictionary) -> int:
	var heal := 0 if bool(p.get("revived", false)) else roundi(Tuning.story.stage_start_heal_ratio * FULL_PERMILLE)
	return clampi(int(p["health_permille"]) + heal, 1, FULL_PERMILLE)


## The match for the next stage. `devices`: per player (same order), the
## local input {"device_kind", "device_id"} (per machine, not run data);
## missing entries play on the keyboard.
func stage_config(devices: Array = []) -> MatchConfig:
	var t := Tuning.story
	var i := stage
	var c := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	c.rng_seed = stage_seed(i)
	c.arena_id = t.arena_for(i)
	c.round_time_seconds = t.stage_time_seconds
	c.coop = CoopConfig.new()
	c.coop.structure = CoopConfig.Structure.WAVES
	c.coop.enemy_count = maxi(StoryTuning.pick(t.stage_enemies_per_wave, i), 1)
	c.coop.enemy_level = StoryTuning.pick(t.stage_level, i)
	c.coop.enemy_health_percent = clampi(StoryTuning.pick(t.stage_enemy_health_percent, i), 0,
			CoopConfig.FULL_HEALTH_PERCENT)
	var waves := maxi(StoryTuning.pick(t.stage_waves, i), 1)
	for w in waves:
		var wc := WaveConfig.new()
		if w == waves - 1:
			wc.boss = boss_for(i)
			wc.boss_level = StoryTuning.pick(t.general_level, i)
		c.coop.waves.append(wc)
	c.story = StoryStageConfig.new()
	c.story.stage_index = i
	c.story.general = boss_for(i)
	c.story.gold_budget = maxi(StoryTuning.pick(t.stage_gold, i), 0) if not t.stage_gold.is_empty() else 0
	c.story.health_drops = maxi(StoryTuning.pick(t.stage_health_drops, i), 0) \
			if not t.stage_health_drops.is_empty() else 0
	c.story.general_gold = maxi(StoryTuning.pick(t.general_gold, i), 0) if not t.general_gold.is_empty() else 0
	for k in players.size():
		var p := players[k]
		var ps := PlayerSlotConfig.new()
		ps.slot = int(p["slot"])
		ps.character_id = StringName(p["character"])
		ps.input_kind = PlayerSlotConfig.InputKind.LOCAL
		var dev: Dictionary = devices[k] if k < devices.size() and devices[k] is Dictionary else {}
		ps.device_kind = int(dev.get("device_kind", Bindings.Kind.KEYBOARD))
		ps.device_id = int(dev.get("device_id", -1))
		c.players.append(ps)
		c.story.builds.append({"slot": ps.slot, "health_permille": start_health(p)})
	return c


## A stage match's outcome, read from the sim at MATCH_OVER (the same on
## every peer): {"stage": int, "cleared": bool, "slots": {slot: {
## "health_permille": int, "out": bool, "revive_permille": int, "gold": int}}}
## for the config's players; revive_permille = the fighter's own revive
## health (Fighter.revived_health_ratio, lower per down), used when out;
## gold = picked up this stage (StoryStage purse).
static func result_from(d: MatchDirector) -> Dictionary:
	var slots := {}
	for p in d.config.players:
		var f := d.fighter_for_slot(p.slot)
		if f == null:
			continue
		slots[p.slot] = {
			"health_permille": roundi(f.health_ratio() * FULL_PERMILLE),
			"out": f.is_ko() or f.is_downed() or f.is_out(),
			"revive_permille": roundi(f.revived_health_ratio() * FULL_PERMILLE),
			"gold": d.story.purse(p.slot) if d.story != null else 0,
		}
	return {
		"stage": d.config.story.stage_index if d.config.story != null else -1,
		"cleared": d.last_winner_team == CoopRun.HUMAN_TEAM,
		"slots": slots,
	}


## The stage is about to be played (saved so a quit mid-stage loses the run).
func begin_stage() -> void:
	in_stage = true


## Fold a stage result (result_from) in: cleared = next stage (or the run is
## won after the HQ), carried health per player (a player who ended the
## stage down comes back at their revive health, without the next stage's
## top-up) and the gold each picked up; a wipe loses the run.
## A result for another stage than the current one is ignored.
func apply_result(res: Dictionary) -> void:
	if is_over() or int(res.get("stage", -1)) != stage:
		return
	in_stage = false
	if not bool(res.get("cleared", false)):
		result = LOST
		return
	var slots: Dictionary = res.get("slots", {})
	var revived := roundi(Tuning.coop.revive_health_for(1) * FULL_PERMILLE)
	for p in players:
		var s: Dictionary = slots.get(int(p["slot"]), {})
		if s.is_empty():
			continue
		var out := bool(s.get("out", false))
		var hp := int(s.get("revive_permille", revived)) if out else int(s.get("health_permille", FULL_PERMILLE))
		p["health_permille"] = clampi(hp, 1, FULL_PERMILLE)
		p["revived"] = out
		p["gold"] = clampi(int(p["gold"]) + maxi(int(s.get("gold", 0)), 0), 0, MAX_GOLD)
	stage += 1
	if stage >= stage_count():
		result = CLEARED


## The run was quit mid-stage (loaded with in_stage set): lost.
func abandon() -> void:
	in_stage = false
	if not is_over():
		result = LOST


func to_dict() -> Dictionary:
	var gs: Array = []
	for g in generals:
		gs.append(String(g))
	var ps: Array = []
	for p in players:
		ps.append({
			"slot": int(p["slot"]), "character": String(p["character"]),
			"health_permille": int(p["health_permille"]), "gold": int(p["gold"]),
			"revived": bool(p.get("revived", false)),
		})
	return {
		"format": FORMAT_VERSION, "seed": seed_value, "stage": stage, "generals": gs,
		"players": ps, "result": String(result), "in_stage": in_stage,
	}


## Inverse of to_dict(); null on another format, wrong types, unknown
## characters, a bad result or too many players (file data).
static func from_dict(d: Variant) -> StoryRun:
	if not d is Dictionary or d.get("format") != FORMAT_VERSION:
		return null
	var seed_v: Variant = d.get("seed")
	var gs: Variant = d.get("generals")
	var ps: Variant = d.get("players")
	var result_v: Variant = d.get("result")
	var in_stage_v: Variant = d.get("in_stage")
	if not seed_v is int or not gs is Array or not ps is Array or not (result_v is String) \
			or not in_stage_v is bool or (ps as Array).is_empty() or (ps as Array).size() > MAX_PLAYERS \
			or (gs as Array).size() > StoryStageConfig.MAX_STAGE:
		return null
	if not StringName(result_v) in [RUNNING, CLEARED, LOST]:
		return null
	var r := StoryRun.new()
	for g: Variant in gs:
		var id: Variant = MatchConfig.dict_character({"c": g}, "c")
		if id == null or id == &"":
			return null
		r.generals.append(id)
	# A running run has a stage left to play; an ended one may be past the end.
	var last := r.stage_count() - 1 if StringName(result_v) == RUNNING else r.stage_count()
	var stage_v: Variant = MatchConfig.dict_int(d, "stage", 0, 0, last, false)
	if stage_v == null:
		return null
	var seen := {}
	for pd: Variant in ps:
		if not pd is Dictionary:
			return null
		var slot_v: Variant = MatchConfig.dict_int(pd, "slot", -1, 0, MAX_PLAYERS - 1, false)
		var ch: Variant = MatchConfig.dict_character(pd, "character")
		var hp_v: Variant = MatchConfig.dict_int(pd, "health_permille", FULL_PERMILLE, 1, FULL_PERMILLE)
		var gold_v: Variant = MatchConfig.dict_int(pd, "gold", 0, 0, MAX_GOLD)
		var revived_v: Variant = (pd as Dictionary).get("revived", false)
		# dict_int returns the default unchecked when the key is missing.
		if not (pd as Dictionary).has("slot") or slot_v == null or ch == null or ch == &"" or hp_v == null \
				or gold_v == null or not revived_v is bool or seen.has(slot_v):
			return null
		seen[slot_v] = true
		r.players.append({
			"slot": slot_v, "character": ch, "health_permille": hp_v, "gold": gold_v, "revived": revived_v,
		})
	r.seed_value = seed_v
	r.stage = stage_v
	r.result = StringName(result_v)
	r.in_stage = in_stage_v
	return r
