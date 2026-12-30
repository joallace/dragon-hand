class_name StoryTuning
extends Resource
## Story mode ("The Dragon Clan", docs/SPEC_story.md §14). Edit
## data/tuning/story.tres. The stage arrays have one entry per stage index:
## 0..3 = the four generals' stages, the last = the HQ (final boss). Starting
## picks for coop_sim to tune, not playtested.
##
## Gold and health drops (build step 3): `Gold`, `Pickups`, `Health`.
## Shop (build step 4): `Shop`; item prices and passive numbers live in
## data/story/items (StoryItem).
## Generals (build step 5): `Run` pool, `Generals` health drops.
##
## The HQ's boss is the Dragon Emperor (build step 7, `Final boss`).

@export_group("Run")
## Generals met in one run (the stages before the HQ). The map's fights
## decide it (StoryMap.fight_count() - 1); keep this equal to it
## (tests/story_map_test checks).
@export_range(1, 8) var generals_per_run: int = 4
## Characters a general can be (drawn from the run seed, no repeats): the
## dragon generals (CharacterRegistry.GENERAL_IDS).
@export var general_pool: Array[StringName] = [
	&"dragon_grappler", &"dragon_zoner", &"dragon_clawer", &"dragon_warden", &"dragon_phantom", &"dragon_bulwark",
]
## The clan leader at the HQ (the last stage).
@export var final_boss: StringName = &"dragon_emperor"
## The world map a run walks (data/story/maps/<id>.tres, StoryMap): its
## fights give the stages and their arenas; its fork count must leave
## enough generals in the pool for every fight (else some repeat).
@export var map_id: StringName = &"world"
## Gold one press of Give hands over at a give node (§8; less if the player
## holds less).
@export_range(1, 1000) var give_step: int = 25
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

@export_group("Party (co-op runs, SPEC_story §12)")
## What each player past the first adds to a stage, percent of its solo
## value (party_scaled): minions per wave,
@export_range(0, 300) var party_enemies_percent: int = 50
## the general's (or final boss's) max health,
@export_range(0, 300) var party_boss_health_percent: int = 60
## the gold of the minions and of the general (purses are per player),
@export_range(0, 300) var party_gold_percent: int = 75
## and the minions' health orbs.
@export_range(0, 300) var party_health_drops_percent: int = 75

@export_group("Generals")
## True: every dragon general is playable from the start. False: a general
## joins the playable roster once beaten in story mode (StoryUnlocks.generals).
@export var generals_always_playable: bool = true
## The general enters once this share of the last wave's minions is down
## (1 = all of them: a duel), never before every one of them has entered.
@export_range(0.0, 1.0) var general_entry_ratio: float = 1.0
## Frames after the last minion falls before the general comes in (the KO
## gets its moment).
@export_range(0, 119) var general_entry_delay_frames: int = 45
## Length of the general's entrance when nobody else is left standing: it is
## intangible, the players can't act and the cameras go to it.
@export_range(1, 600) var general_entrance_frames: int = 200
## A general drops a big health orb when its health falls to this permille
## of its max (mid-fight), and another when beaten (§5.3).
@export_range(0, 1000) var general_health_drop_at: int = 500
## Heal of a boss's big orb, permille of max health.
@export_range(0, 1000) var boss_health_drop_permille: int = 300

## A beaten general's powers: each player picks one of at least this many
## moves (StoryRun.boon_offers).
@export_range(1, 3) var boon_min_choices: int = 2

@export_group("Final boss")
## Health (permille of max) at which he takes each later form
## (CharacterDef.phase_defs, in order). He drops a big orb at each.
@export var final_boss_phase_at: PackedInt32Array = PackedInt32Array([550, 1])

@export_group("Ringside")
## Stages whose fighters wait outside the ring and leap in with their wave
## (ArenaCatalog ids; elsewhere they appear at the ring's edge).
@export var ringside_arenas: Array[StringName] = [&"default", &"beach_bar", &"times_square", &"great_wall",
		&"eiffel_tower", &"cristo_redentor", &"taj_mahal", &"giza", &"dragon_hq"]
## Frames a minion's leap into the ring takes (intangible, can't act).
@export_range(1, 300) var ringside_entry_frames: int = 48
## The general waits at this bearing (degrees: 0 = +Z, 90 = +X, 180 = -Z),
## and nobody else within the clear angle on each side of it.
@export_range(0.0, 360.0) var general_seat_degrees: float = 180.0
@export_range(0.0, 90.0) var general_seat_clear_degrees: float = 5.0
## Angle between two neighbours of a wave, waiting on both sides of the
## general and landing in front of there.
@export_range(1.0, 60.0) var ringside_spacing_degrees: float = 5.0

@export_group("Health")
## Health ratio (of max) added when a stage starts, on top of the health
## carried from the last stage (SPEC_story §6.4).
@export_range(0.0, 1.0) var stage_start_heal_ratio: float = 0.25
## Minion health orbs per stage (one entry per stage index): that many
## minions, picked from the stage seed, drop an orb on their KO (§5.3).
@export var stage_health_drops: PackedInt32Array = PackedInt32Array([2, 2, 3, 3, 1])
## Heal of a minion's orb, permille of max health.
@export_range(0, 1000) var health_drop_permille: int = 150

@export_group("Gold (one entry per stage index)")
## Gold the stage's minions carry in total, split evenly over them (§5.1).
@export var stage_gold: PackedInt32Array = PackedInt32Array([100, 140, 180, 220, 120])
## Gold the stage's general carries on top of the budget (the HQ boss: none).
@export var general_gold: PackedInt32Array = PackedInt32Array([50, 60, 70, 80, 0])
## A carrier releases this much of its gold each time its health drops by
## the matching share; the rest drops on its KO.
@export_range(1, 1000) var gold_per_drop: int = 5

@export_group("Pickups")
## Frames a coin stays before it vanishes (its gold is lost).
@export_range(1, 6000) var coin_lifetime_frames: int = 600
## Frames a health orb stays.
@export_range(1, 6000) var health_lifetime_frames: int = 900
## Last frames of a pickup's life it blinks (presentation).
@export_range(0, 600) var pickup_blink_frames: int = 120
## Frames a dropped coin falls before anyone can take it (no pickup, no
## magnet): long enough to see it pop out (its coin_drop sound plays at the
## release); after it, the magnet floats it to the player.
@export_range(0, 600) var coin_grab_delay_frames: int = 60
## A fighter this close (metres, on the ground plane) collects a pickup.
@export_range(0.1, 5.0) var pickup_radius: float = 0.8
## Inside this radius a coin slides toward the nearest fighter that can take it.
@export_range(0.0, 10.0) var coin_magnet_radius: float = 2.5
## Slide speed of a magnetised coin (m/s).
@export_range(0.0, 30.0) var coin_magnet_speed: float = 6.0
## Most coins alive at once; past it a release spawns fewer, bigger coins.
@export_range(1, 200) var coin_max_alive: int = 40
## Coins one gold release pops (fewer when it carries less gold).
@export_range(1, 20) var coins_per_release: int = 2
## Sideways scatter speed of a dropped pickup (m/s, scaled 50-100% at random).
@export_range(0.0, 20.0) var pickup_scatter_speed: float = 2.5
## Upward pop speed of a dropped pickup (m/s).
@export_range(0.0, 20.0) var pickup_pop_speed: float = 5.0
## Fall acceleration of pickups (m/s²): low, so a drop hangs in the air
## about as long as coin_grab_delay_frames.
@export_range(0.0, 60.0) var pickup_gravity: float = 10.0
## Height pickups rest at (metres above the floor).
@export_range(0.0, 2.0) var pickup_rest_height: float = 0.35
## Height above the dropper's feet pickups pop from.
@export_range(0.0, 3.0) var pickup_spawn_height: float = 1.0
## Stage clear window (§5.3): frames between the last enemy falling and the
## match ending, while every pickup left flies to a fighter.
@export_range(1, 600) var stage_clear_frames: int = 90
## Lowest flight speed of a pickup during the clear window (m/s); faster when
## it would not arrive in time.
@export_range(0.1, 60.0) var clear_fly_speed: float = 12.0

@export_group("Shop")
## Price rise per purchase of the same item, integer percent (compounded).
@export_range(0, 500) var price_growth: int = 25
## Health a drink restores, ratio of max health.
@export_range(0.0, 1.0) var drink_heal_ratio: float = 0.35
## Max health per Max health upgrade, percent of the character's max health.
@export_range(0, 100) var max_health_step: int = 10
## Damage taken per Armour upgrade, percent less (summed over the upgrades).
@export_range(0, 50) var armor_step: int = 8
## Lowest damage taken armour can reach, percent.
@export_range(10, 100) var armor_floor_percent: int = 60
## Most ki bars a build reaches with Ki upgrades.
@export_range(1, 10) var max_ki_bars: int = 7
## Moves drawn for one shop stop (plus every move the player has unlocked).
@export_range(0, 12) var shop_move_offers: int = 3
## A hired ally's CPU level, one entry per stage index (the stage it plays).
@export var ally_level: PackedInt32Array = PackedInt32Array([2, 3, 4, 5, 5])


## Number of stages in a run: the generals' plus the HQ.
func stage_count() -> int:
	return generals_per_run + 1


## `base` for a party of `players`: `percent` more of it per player past the
## first, rounded (integers only: the same on every peer).
static func party_scaled(base: int, percent: int, players: int) -> int:
	return (base * (100 + percent * maxi(players - 1, 0)) + 50) / 100


## Entry `stage` of `values`, or its last entry past the end (1 when empty).
static func pick(values: PackedInt32Array, stage: int) -> int:
	if values.is_empty():
		return 1
	return values[clampi(stage, 0, values.size() - 1)]
