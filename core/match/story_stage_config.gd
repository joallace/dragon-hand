class_name StoryStageConfig
extends Resource
## The story run's part of a stage match (MatchConfig.story, null outside
## story mode; docs/SPEC_story.md §3.2). Built by StoryRun.stage_config();
## the waves and the general themselves are in MatchConfig.coop. Integers
## only, so the wire, replays and hashes stay exact.

## Highest stage index from_dict() accepts (structural cap, not a rule).
const MAX_STAGE := 15
const FULL_PERMILLE := 1000
## boss_health_percent of an unscaled boss, and the most from_dict() accepts.
const FULL_BOSS_HEALTH := 100
const MAX_BOSS_HEALTH := 1000

## 0-based; the last stage of a run is the HQ.
@export var stage_index: int = 0
## The stage's general (or the final boss at the HQ); &"" = none.
@export var general: StringName = &""
## Total gold the stage's minions carry (SPEC_story §5.1; build step 3).
@export var gold_budget: int = 0
## Minion health drops this stage (SPEC_story §5.3; build step 3).
@export var health_drops: int = 0
## Gold the general carries on top of the budget (SPEC_story §5.1).
@export var general_gold: int = 0
## The boss's max health, percent of its normal one (more for a party,
## Tuning.story.party_boss_health_percent).
@export var boss_health_percent: int = FULL_BOSS_HEALTH
## The stage's enemies wait outside the ring and leap in with their wave
## (CoopRun ringside; Tuning.story.ringside_arenas).
@export var ringside: bool = false
## Per team-0 slot: {"slot": int, "health_permille": int, "build":
## StoryBuild dict, "purse_slot": int} = the health (of max, in permille)
## the slot starts the stage with, its shop build (applied at spawn,
## Fighter.story_build) and whose purse its pickups fill (a hired ally's
## go to its hirer, §5.4). Slots not listed start at full health, no
## build, their own purse.
@export var builds: Array[Dictionary] = []


func _entry(slot: int) -> Dictionary:
	for b in builds:
		if int(b["slot"]) == slot:
			return b
	return {}


## Boss max health as a multiplier of its normal one (Fighter.health_scale).
func boss_health_scale() -> float:
	return boss_health_percent / float(FULL_BOSS_HEALTH)


## Start health ratio of `slot` (1.0 when not listed).
func start_health_ratio(slot: int) -> float:
	var b := _entry(slot)
	if b.is_empty():
		return 1.0
	return clampi(int(b["health_permille"]), 1, FULL_PERMILLE) / float(FULL_PERMILLE)


## StoryBuild dict of `slot` (empty build when not listed).
func build_for(slot: int) -> Dictionary:
	var b := _entry(slot)
	return b.get("build", StoryBuild.empty()) if not b.is_empty() else StoryBuild.empty()


## Slot whose purse `slot`'s pickups fill.
func purse_slot(slot: int) -> int:
	var b := _entry(slot)
	return int(b.get("purse_slot", slot)) if not b.is_empty() else slot


func to_dict() -> Dictionary:
	var bs: Array = []
	for b in builds:
		bs.append({"slot": int(b["slot"]), "health_permille": int(b["health_permille"]),
				"build": StoryBuild.normalized(b.get("build", StoryBuild.empty())),
				"purse_slot": int(b.get("purse_slot", b["slot"]))})
	return {
		"stage_index": stage_index, "general": String(general),
		"gold_budget": gold_budget, "health_drops": health_drops, "general_gold": general_gold,
		"boss_health_percent": boss_health_percent, "ringside": ringside,
		"builds": bs,
	}


## Inverse of to_dict(); null on wrong types, an unknown character or a
## duplicate slot, numbers clamped (network / replay data).
static func from_dict(d: Variant) -> StoryStageConfig:
	if not d is Dictionary:
		return null
	var s := StoryStageConfig.new()
	var stage_v: Variant = MatchConfig.dict_int(d, "stage_index", 0, 0, MAX_STAGE)
	var general_v: Variant = MatchConfig.dict_character(d, "general", true)
	var gold_v: Variant = MatchConfig.dict_int(d, "gold_budget", 0, 0, 1 << 30)
	var drops_v: Variant = MatchConfig.dict_int(d, "health_drops", 0, 0, 1 << 10)
	var general_gold_v: Variant = MatchConfig.dict_int(d, "general_gold", 0, 0, 1 << 30)
	# Missing (boss health, ringside): an older replay.
	var boss_hp_v: Variant = MatchConfig.dict_int(d, "boss_health_percent", FULL_BOSS_HEALTH, 1, MAX_BOSS_HEALTH)
	var ringside_v: Variant = d.get("ringside", false)
	var bs: Variant = d.get("builds", [])
	if boss_hp_v == null or stage_v == null or general_v == null or gold_v == null or drops_v == null or general_gold_v == null \
			or not ringside_v is bool or not bs is Array or (bs as Array).size() > MatchConfig.MAX_PLAYERS:
		return null
	var seen := {}
	for bd: Variant in bs:
		if not bd is Dictionary:
			return null
		var slot_v: Variant = MatchConfig.dict_int(bd, "slot", -1, 0, PlayerSlotConfig.MAX_SLOT, false)
		var hp_v: Variant = MatchConfig.dict_int(bd, "health_permille", FULL_PERMILLE, 1, FULL_PERMILLE)
		var build_v: Variant = StoryBuild.from_dict((bd as Dictionary).get("build", StoryBuild.empty()))
		var purse_v: Variant = MatchConfig.dict_int(bd, "purse_slot", slot_v if slot_v != null else 0, 0,
				PlayerSlotConfig.MAX_SLOT, false)
		# dict_int returns the default unchecked when the key is missing.
		if not (bd as Dictionary).has("slot") or slot_v == null or hp_v == null or build_v == null \
				or purse_v == null or seen.has(slot_v):
			return null
		seen[slot_v] = true
		s.builds.append({"slot": slot_v, "health_permille": hp_v, "build": build_v, "purse_slot": purse_v})
	s.stage_index = stage_v
	s.general = general_v
	s.gold_budget = gold_v
	s.health_drops = drops_v
	s.general_gold = general_gold_v
	s.boss_health_percent = boss_hp_v
	s.ringside = ringside_v
	return s
