class_name StoryStageConfig
extends Resource
## The story run's part of a stage match (MatchConfig.story, null outside
## story mode; docs/SPEC_story.md §3.2). Built by StoryRun.stage_config();
## the waves and the general themselves are in MatchConfig.coop. Integers
## only, so the wire, replays and hashes stay exact.

## Highest stage index from_dict() accepts (structural cap, not a rule).
const MAX_STAGE := 15
const FULL_PERMILLE := 1000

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
## Per team-0 slot: {"slot": int, "health_permille": int} = the health
## (of max, in permille) the slot starts the stage with. Slots not listed
## start at full health.
@export var builds: Array[Dictionary] = []


## Start health ratio of `slot` (1.0 when not listed).
func start_health_ratio(slot: int) -> float:
	for b in builds:
		if int(b["slot"]) == slot:
			return clampi(int(b["health_permille"]), 1, FULL_PERMILLE) / float(FULL_PERMILLE)
	return 1.0


func to_dict() -> Dictionary:
	var bs: Array = []
	for b in builds:
		bs.append({"slot": int(b["slot"]), "health_permille": int(b["health_permille"])})
	return {
		"stage_index": stage_index, "general": String(general),
		"gold_budget": gold_budget, "health_drops": health_drops, "general_gold": general_gold,
		"builds": bs,
	}


## Inverse of to_dict(); null on wrong types, an unknown character or a
## duplicate slot, numbers clamped (network / replay data).
static func from_dict(d: Variant) -> StoryStageConfig:
	if not d is Dictionary:
		return null
	var s := StoryStageConfig.new()
	var stage_v: Variant = MatchConfig.dict_int(d, "stage_index", 0, 0, MAX_STAGE)
	var general_v: Variant = MatchConfig.dict_character(d, "general")
	var gold_v: Variant = MatchConfig.dict_int(d, "gold_budget", 0, 0, 1 << 30)
	var drops_v: Variant = MatchConfig.dict_int(d, "health_drops", 0, 0, 1 << 10)
	var general_gold_v: Variant = MatchConfig.dict_int(d, "general_gold", 0, 0, 1 << 30)
	var bs: Variant = d.get("builds", [])
	if stage_v == null or general_v == null or gold_v == null or drops_v == null or general_gold_v == null \
			or not bs is Array or (bs as Array).size() > MatchConfig.MAX_PLAYERS:
		return null
	var seen := {}
	for bd: Variant in bs:
		if not bd is Dictionary:
			return null
		var slot_v: Variant = MatchConfig.dict_int(bd, "slot", -1, 0, PlayerSlotConfig.MAX_SLOT, false)
		var hp_v: Variant = MatchConfig.dict_int(bd, "health_permille", FULL_PERMILLE, 1, FULL_PERMILLE)
		# dict_int returns the default unchecked when the key is missing.
		if not (bd as Dictionary).has("slot") or slot_v == null or hp_v == null or seen.has(slot_v):
			return null
		seen[slot_v] = true
		s.builds.append({"slot": slot_v, "health_permille": hp_v})
	s.stage_index = stage_v
	s.general = general_v
	s.gold_budget = gold_v
	s.health_drops = drops_v
	s.general_gold = general_gold_v
	return s
