class_name StoryTuning
extends Resource
## Story mode ("The Dragon Clan", docs/SPEC_story.md §14). Edit
## data/tuning/story.tres. The stage arrays have one entry per stage index:
## 0..3 = the four generals' stages, the last = the HQ (final boss). Starting
## picks for coop_sim to tune, not playtested.
##
## Until the dragon generals exist (build step 5) the general pool and the
## final boss are roster characters at a higher CPU level.

@export_group("Run")
## Generals drawn for one run (the stages before the HQ).
@export_range(1, 8) var generals_per_run: int = 4
## Characters a general can be (drawn from the run seed, no repeats).
@export var general_pool: Array[StringName] = [&"brawler", &"titan", &"bulk", &"sprite"]
## The clan leader at the HQ (the last stage).
@export var final_boss: StringName = &"titan"
## Arena of each stage, in order; the last one is the HQ.
@export var stage_arenas: Array[StringName] = [
	&"beach_bar", &"great_wall", &"taj_mahal", &"times_square", &"giza",
]
## Seconds per stage (0 = no time limit).
@export_range(0, 999) var stage_time_seconds: int = 0

@export_group("Stages (one entry per stage index)")
## Waves of minions in each stage (the general enters during the last one).
@export var stage_waves: PackedInt32Array = PackedInt32Array([3, 3, 3, 3, 1])
## Minions per wave.
@export var stage_enemies_per_wave: PackedInt32Array = PackedInt32Array([3, 4, 4, 5, 3])
## Minions' CPU level (index into Tuning.cpu.level_names).
@export var stage_level: PackedInt32Array = PackedInt32Array([0, 1, 2, 3, 3])
## Minions' max health, percent of their normal one.
@export var stage_enemy_health_percent: PackedInt32Array = PackedInt32Array([40, 50, 60, 70, 70])
## The stage's general (the last: the final boss) CPU level.
@export var general_level: PackedInt32Array = PackedInt32Array([3, 4, 5, 6, 7])

@export_group("Generals")
## The general enters once this share of the last wave's minions is down
## (or at once when that wave has none left standing).
@export_range(0.0, 1.0) var general_entry_ratio: float = 0.5

@export_group("Health")
## Health ratio (of max) added when a stage starts, on top of the health
## carried from the last stage (SPEC_story §6.4).
@export_range(0.0, 1.0) var stage_start_heal_ratio: float = 0.25


## Number of stages in a run: the generals' plus the HQ.
func stage_count() -> int:
	return generals_per_run + 1


## Entry `stage` of `values`, or its last entry past the end (1 when empty).
static func pick(values: PackedInt32Array, stage: int) -> int:
	if values.is_empty():
		return 1
	return values[clampi(stage, 0, values.size() - 1)]


## Arena of `stage`: its entry, else the last one, else the default arena.
func arena_for(stage: int) -> StringName:
	if stage_arenas.is_empty():
		return ArenaCatalog.DEFAULT
	return stage_arenas[clampi(stage, 0, stage_arenas.size() - 1)]
