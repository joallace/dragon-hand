class_name CpuTuning
extends Resource
## CPU opponent difficulty (data/tuning/cpu.tres).
##
## Every Vector2 below is (weakest level, strongest level): level i of
## `level_names` uses lerp(x, y, i / (levels - 1)). Add or remove names to
## change how many levels the menus offer. Chances are 0..1, durations are sim
## frames (60/s), distances meters. The CPU never cheats: harder levels only
## react sooner, decide more often and pick better options.

@export var level_names: PackedStringArray = PackedStringArray([
	"Punching Bag", "Rookie", "Easy", "Normal", "Hard", "Expert", "Master", "God Hand",
])
## One-line description per level (shown on the join screen).
@export var level_blurbs: PackedStringArray = PackedStringArray([
	"Barely fights back. Learn the controls.",
	"Slow reactions, short combos.",
	"Blocks now and then, rarely punishes.",
	"Guards and dodges some attacks, finishes its strings.",
	"Quick reactions, punishes mistakes, uses ki.",
	"Perfect dodges often, teleports after launchers.",
	"Near-instant reactions, wins most vanish battles.",
	"Frame-perfect. Good luck.",
])
@export var default_level: int = 3

@export_group("Perception")
## Frames between an opponent action starting and the CPU noticing it.
@export var reaction_frames: Vector2 = Vector2(30, 5)
## Random extra frames added to each reaction (0..value).
@export var reaction_jitter_frames: Vector2 = Vector2(12, 2)
## Frames between neutral-game decisions (movement, attacks, charging).
@export var think_interval: Vector2 = Vector2(40, 6)

@export_group("Defense")
## Chance to respond at all to a noticed incoming attack.
@export var defend_chance: Vector2 = Vector2(0.08, 0.92)
## Of those responses, the share that are dodges (the rest guard).
@export var dodge_preference: Vector2 = Vector2(0.15, 0.7)
## Chance to pick the right dodge (duck highs, sway the rest) over a random one.
@export var smart_dodge_chance: Vector2 = Vector2(0.2, 0.95)
## Max frames a dodge is fired off the ideal perfect-dodge timing (either way).
@export var dodge_timing_error: Vector2 = Vector2(10, 0)
## Chance to tap guard just before a melee hit to vanish (needs the ki).
@export var guard_vanish_chance: Vector2 = Vector2(0.0, 0.35)
## Chance to vanish out of hitstun when it has the ki.
@export var vanish_escape_chance: Vector2 = Vector2(0.0, 0.45)
## Chance to hijack an air smash coming down on it (GUARD once the attacker is
## overhead, Fighter.incoming_air_smash; it needs the ki, and the reaction
## time to fit before the hit). Negative = never.
@export var air_smash_hijack_chance: Vector2 = Vector2(-0.1, 0.5)
## Chance to answer each vanish-battle exchange (it still needs the reaction
## time to fit in the shrinking window).
@export var vanish_respond_chance: Vector2 = Vector2(0.05, 0.9)
## Chance to guard or sway an incoming ki blast / beam.
@export var projectile_defend_chance: Vector2 = Vector2(0.1, 0.9)
## Guarding a plain ki blast: chance to time the press and bat it away.
@export var guard_deflect_chance: Vector2 = Vector2(0.0, 0.5)
## Chance to flip back onto the feet when launched (air tech).
@export var air_tech_chance: Vector2 = Vector2(0.0, 0.85)
## Chance to get up early (quick rise or roll) instead of staying down.
@export var wakeup_option_chance: Vector2 = Vector2(0.1, 0.9)
## Of those early get-ups, the share that roll away.
@export var wakeup_roll_chance: Vector2 = Vector2(0.2, 0.6)
## Of the rest, the share that rise with the get-up strike (LIGHT) when the
## target is within its reach; the others quick rise.
@export var wakeup_attack_chance: Vector2 = Vector2(0.15, 0.6)
## Chance to read a guarded attack and hold the guard pose its guard results
## favour (low vs low kicks repels them, etc.); a miss keeps a mid guard.
@export var guard_pose_chance: Vector2 = Vector2(0.1, 0.95)
## Chance to try breaking a grab with a clean GUARD press (it still needs the
## reaction time to fit in throw_break_frames).
@export var throw_break_chance: Vector2 = Vector2(0.0, 0.8)
## Chance to counter guard (stick forward + LIGHT from a held guard) a
## noticed string opener. Negative = never: only the top levels try.
@export var counter_guard_chance: Vector2 = Vector2(-0.15, 0.12)
## Chance to mash out of a guard crash / stagger...
@export var stun_mash_chance: Vector2 = Vector2(0.1, 0.95)
## ...and frames between mash presses (2 = every other frame, the fastest).
@export var stun_mash_interval_frames: Vector2 = Vector2(12, 3)
## Out of hitstun with the attacker still in reach and not punishable (they
## are the ones at frame advantage): chance to guard first instead of
## pressing a button into their next strike (a jab looped after a gap)...
@export var wary_chance: Vector2 = Vector2(0.05, 0.95)
## ...and for how many frames (each blocked hit extends it again). Seen
## recovery inside it is still punished.
@export var wary_frames: Vector2 = Vector2(8, 24)

@export_group("Adaptation")
## The CPU remembers the opponent's habit: the melee string opener it keeps
## starting in reach, its usual delay after their previous attack ends, and
## how often it lands.
## Heat (0..1) gained each time that opener starts again within
## habit_delay_max_frames of their previous attack ending (jab, wait, jab)...
@export var habit_gain: Vector2 = Vector2(0.04, 0.35)
## ...and extra heat each time it lands as a fresh combo on this CPU.
@export var habit_hit_gain: Vector2 = Vector2(0.03, 0.3)
## Frames for full heat to fade away when the habit stops (longer memory up top).
@export var habit_memory_frames: Vector2 = Vector2(300, 1500)
## How far full heat pushes the CPU toward answers: added to wary_chance and
## taken off close-range aggression (heat x this).
@export var habit_max_bias: Vector2 = Vector2(0.25, 1.0)
## Once heat x habit_max_bias reaches habit_read_heat and the delay is known:
## chance to act on the predicted next opener (timed dodge, counter guard,
## back off out of reach, or guard) before it is even seen.
@export var habit_read_chance: Vector2 = Vector2(-0.1, 0.9)

@export_group("Offense")
## Neutral game: chance to press forward / attack rather than wait or guard.
@export var aggression: Vector2 = Vector2(0.2, 0.8)
## Chance to punish a staggered or recovering opponent.
@export var punish_chance: Vector2 = Vector2(0.1, 0.95)
## Chance, per link, to stop a combo that is hitting.
@export var combo_drop_chance: Vector2 = Vector2(0.55, 0.03)
## Max random lateness (frames) of combo inputs; late enough drops the link.
@export var link_error_frames: Vector2 = Vector2(14, 0)
## Chance to stop a string that whiffed or was blocked instead of mashing on.
@export var string_discipline: Vector2 = Vector2(0.0, 0.85)
## Chance to vary attacks: high/low heavies and charge strikes.
@export var mixup_chance: Vector2 = Vector2(0.1, 0.6)
## Chance to teleport after a landed finisher and keep the combo going.
@export var teleport_chase_chance: Vector2 = Vector2(0.0, 0.8)
## Target in the air within the air smash's reach (jumping, launched,
## juggled) and the air smash available (Fighter.can_air_smash: a bar, one
## per combo): chance to teleport onto it and hammer it into a ground bounce
## (stick back + HEAVY). Rolled once per time they are seen up there (from
## idle, walk or guard), right off its own knockdown melee hit, and at the
## last planned hit of a juggle string (see air_smash_chase_share for
## launchers). Negative = never.
@export var air_smash_chance: Vector2 = Vector2(-0.15, 0.6)
## Mid-string HEAVY against a target seen ducking: chance to go low (back +
## HEAVY, the sweep) on purpose; otherwise mid or low, never the high
## launcher that whiffs over a duck. God Hand's enemies pick their low attack
## ~56% of the time against a ducking Gene (the top level's value).
@export var duck_low_chance: Vector2 = Vector2(0.2, 0.56)
## Chance to spend ki on a super when one is affordable and makes sense.
@export var special_chance: Vector2 = Vector2(0.1, 0.75)
## Close range vs an opponent seen guarding: chance to throw (beats guard).
@export var throw_chance: Vector2 = Vector2(0.05, 0.45)
## Close range vs a seen counter stance: chance to hold back (guard) rather
## than swing into it.
@export var counter_respect_chance: Vector2 = Vector2(0.0, 0.8)
## Chance a charged smash is released with the stick held (directional smash).
@export var smash_direction_chance: Vector2 = Vector2(0.0, 0.6)
## Target seen charging ki: chance, once per charge seen, to go after it (dash
## attack in reach, else a blast or a dash in), breaking off its own charge.
@export var contest_charge_chance: Vector2 = Vector2(0.05, 0.75)
## Target lying on the floor (no hurtbox, then an invulnerable get-up): chance
## per neutral decision to charge ki when it is at least charge_abort_distance
## away, rather than wait for the get-up at its get-up strike's edge.
@export var floored_charge_chance: Vector2 = Vector2(0.15, 0.6)
## Chance per neutral decision to taunt when it looks safe (opponent knocked
## down or far). Stronger levels decide more often, so theirs is lower.
@export var taunt_chance: Vector2 = Vector2(0.03, 0.005)

@export_group("Ki")
## Chance to charge ki when the opponent is far enough away.
@export var charge_chance: Vector2 = Vector2(0.3, 0.7)
## Charges until this many bars are full.
@export var charge_target_bars: Vector2 = Vector2(2, 5)
## A charge only starts with at least this many bars missing to that target:
## one long charge instead of many short ones (each costs a wind-up and a
## release lag).
@export_range(0.0, 5.0) var charge_min_bars: float = 0.5
## Frames without a new charge after the opponent closed in on one.
@export_range(0, 1200) var charge_retry_frames: int = 180
## Chance to fire a ki blast at range instead of closing in.
@export var blast_chance: Vector2 = Vector2(0.15, 0.35)

@export_group("Spacing (all levels)")
## Charging is only considered with the opponent at least this far away.
@export var safe_charge_distance: float = 8.0
## Stop charging when the opponent gets this close.
@export var charge_abort_distance: float = 5.0
## Charging while waiting for a turn, or out of ki, starts from this far out:
## past charge_abort_distance, or a step from the opponent cuts it short.
@export var charge_start_distance: float = 6.0
## Ranged moves (ki blasts, beams, ranged supers) are only used within their
## reach less this margin (m)...
@export_range(0.0, 10.0) var ranged_reach_margin: float = 1.0
## ...and no farther than the shot or beam head travels in this many frames
## (24 = 8.8 m for a ki blast): from farther off it closes in first.
@export_range(1, 240) var ranged_max_travel_frames: int = 24
## A lob that bursts in a ring (Titan's Eclipse) comes down on its target's
## spot in its own time from any distance: used from up to this far (m).
@export_range(1.0, 40.0) var ranged_burst_lob_range: float = 14.0
## Homing shots (slow, they chase) are used within this share of their reach.
@export_range(0.0, 1.0) var ranged_homing_share: float = 0.5
## Extra meters added to an attack's reach when judging threats / range.
@export var reach_margin: float = 0.4
## Beyond this the CPU closes in with a dash rather than walking.
@export var dash_distance: float = 5.0
## Frames spent strafing out of a beam's line after swaying it.
@export var beam_strafe_frames: int = 40
## Frames a ki blast may still need to arrive for the CPU to react to it.
@export var blast_look_ahead_frames: int = 30
## Hold LIGHT/HEAVY this many extra frames past the charge frame (scaled by
## a random 0.5..1) when going for a charge strike.
@export var charge_strike_hold_frames: int = 40
## Opponent ki ratio under which blocked strings go for a ki-guard crush.
@export_range(0.0, 1.0) var guard_crush_ratio: float = 0.5
## Target lying on the floor: the CPU waits this far past the reach of the
## target's get-up strike (backing off or closing in to it), guarding.
@export var wakeup_spacing: float = 0.6
## Taunting is considered with the opponent (not attacking) this far away.
@export var taunt_safe_distance: float = 10.0

## Habit: an opener starting later than this after their previous attack
## ended isn't a loop (no heat, delay not learned).
@export var habit_delay_max_frames: int = 90
## Habit: a seen opener this many frames off the read's predicted hit is
## off-beat: the read is dropped and the CPU defends as usual.
@export var habit_read_slack_frames: int = 3
## Habit: heat x habit_max_bias needed before the predicted opener is read.
@export_range(0.0, 1.0) var habit_read_heat: float = 0.35
## Habit: only a predicted hit at most this many frames ahead is read.
@export var habit_read_horizon_frames: int = 40
## Habit: share of the heat kept when the opponent switches to another opener.
@export_range(0.0, 1.0) var habit_switch_keep: float = 0.5

@export_group("Option weights (all levels)")
## Reading a habit (see habit_read_chance): timed dodge (perfect dodge ->
## counter), counter guard, back off out of reach (whiff -> punish), guard.
@export var habit_dodge_weight: float = 1.0
@export var habit_counter_guard_weight: float = 0.6
@export var habit_backoff_weight: float = 0.6
@export var habit_guard_weight: float = 0.4
## Neutral-game pick weights, each multiplied by the level's chance for it.
@export var charge_weight: float = 2.0
@export var beam_weight: float = 0.4
@export var ultimate_weight: float = 0.5
## Health share it must be down to before its ultimate is an option (1 = any).
@export_range(0.0, 1.0) var ultimate_below_health: float = 1.0
@export var rush_weight: float = 0.3
## Contesting a charging target out of dash attack reach: share that fire a ki
## blast (with the ki) rather than close in.
@export_range(0.0, 1.0) var contest_blast_share: float = 0.4
## Close range, not attacking: guard (the rest back off / sidestep).
@export_range(0.0, 1.0) var close_guard_share: float = 0.5
## Close range mixups: charge strikes (the rest are directional heavies).
@export_range(0.0, 1.0) var charge_strike_share: float = 0.35
## Close range vs a guarding opponent: charge strike (the rest low kicks).
@export_range(0.0, 1.0) var guard_crush_charge_share: float = 0.5
## Close range: share of successful special rolls that throw out a rush.
@export_range(0.0, 1.0) var close_rush_share: float = 0.25
## Landed strings: share of successful special rolls that super cancel...
@export_range(0.0, 1.0) var super_cancel_share: float = 0.5
## ...and of those, the share that are rushes (the rest beams).
@export_range(0.0, 1.0) var super_cancel_rush_share: float = 0.6
## A melee ultimate that walks its hits in and chains on (Thunderclap): share
## of the walk counted as range. The whole of it would land only the last hits.
@export_range(0.0, 1.0) var march_reach_share: float = 0.5
## Throws: share thrown behind (stick back) instead of forward.
@export_range(0.0, 1.0) var back_throw_share: float = 0.3
## Teleport chases: share reappearing at a flank instead of behind.
@export_range(0.0, 1.0) var teleport_flank_share: float = 0.3
## A launcher landed for a teleport chase: share that air smash straight off
## the hit instead (the rest teleport behind and juggle, and may end the
## juggle string with it: air_smash_chance).
@export_range(0.0, 1.0) var air_smash_chase_share: float = 0.35
## Max sideways stick while walking in.
@export_range(0.0, 1.0) var approach_strafe: float = 0.4
## Random +- frames on every think interval (keeps it from feeling metronomic).
@export var think_jitter_frames: int = 2
## Random +- LIGHT presses on the string length a level aims for.
@export var string_length_jitter: int = 1
## Extra frames guard stays up after an expected hit.
@export var guard_tail_frames: int = 4
## Shortest charge strike hold, as a share of charge_strike_hold_frames.
@export_range(0.0, 1.0) var charge_strike_min_share: float = 0.5
## A dash attack is pressed when the gap left is this share of its reach.
@export_range(0.0, 1.0) var dash_attack_reach_share: float = 0.7

@export_group("Crowds (co-op, all levels)")
## Target choice among several enemies (score = higher is better):
## minimum frames a chosen target is kept before re-scoring.
@export_range(0, 1200) var target_min_hold_frames: int = 90
## Score lost per meter to the candidate.
@export_range(0.0, 10.0) var target_distance_weight: float = 0.25
## Score bonus for whoever hit this CPU last.
@export_range(0.0, 10.0) var target_last_hit_bonus: float = 1.0
## Score bonus when a melee token on the candidate is free (spreads enemies).
@export_range(0.0, 10.0) var target_free_token_bonus: float = 1.5
## Score bonus per missing health ratio of the candidate (finish the weak).
@export_range(0.0, 10.0) var target_low_health_weight: float = 1.0
## God Hand's crowd rules for co-op enemies waiting for an attack token
## (docs/god_hand_reference.md "Enemies as a group"; distances in m). An
## enemy's place = how many others on its target are nearer.
## Places (by level) that stand close and may attack in melee...
@export var crowd_front_places: Vector2 = Vector2(1, 3)
## ...at this distance; they don't back off when the target walks in.
@export_range(0.0, 30.0) var crowd_front_distance: float = 2.4
## Behind them: places under crowd_wedge_places, under crowd_far_place, rest.
@export_range(0.0, 30.0) var crowd_mid_distance: float = 4.5
@export_range(0.0, 30.0) var crowd_back_distance: float = 7.0
@export_range(0.0, 30.0) var crowd_far_distance: float = 10.0
@export_range(1, 16) var crowd_far_place: int = 6
## Within this much of its ring (outside it), an enemy has arrived.
@export_range(0.0, 5.0) var crowd_ring_slack: float = 0.5
## Enemies behind the front places step back when closer than this...
@export_range(0.0, 30.0) var crowd_make_room_distance: float = 3.0
## ...at this speed (m/s). Speeds here are the same for every character.
@export_range(0.0, 10.0) var crowd_back_step_speed: float = 2.0
## Circling speed (m/s, by level).
@export var crowd_circle_speed: Vector2 = Vector2(1.4, 2.4)
## The first crowd_wedge_places places, when further than this angle
## (degrees) off the target's facing, walk round to its front, this fast.
@export_range(0, 16) var crowd_wedge_places: int = 3
@export_range(0.0, 180.0) var crowd_wedge_half_angle: float = 60.0
@export_range(0.0, 10.0) var crowd_wedge_speed: float = 3.0
## Straight behind the target (sine of the angle under this) it keeps the
## way round it was going.
@export_range(0.0, 1.0) var crowd_wedge_deadband: float = 0.15
## The arena's rim this far (m) along its way round turns it back; one heading
## for the front then goes the long way round for this many frames.
@export_range(0.0, 10.0) var crowd_rim_look: float = 0.6
@export_range(1, 1200) var crowd_detour_frames: int = 150
## An enemy doesn't circle into a teammate closer than this.
@export_range(0.0, 10.0) var crowd_spacing: float = 1.8
## Waiting goes in legs (circle, stand and watch, guard, charge, taunt) of
## random length in this range (frames).
@export var crowd_leg_frames: Vector2i = Vector2i(50, 150)
## After a leg that wasn't watching: chance the next one is.
@export_range(0.0, 1.0) var crowd_watch_share: float = 0.35
## Chance a circling leg goes the other way round.
@export_range(0.0, 1.0) var crowd_reverse_chance: float = 0.25
## Waiting this long behind the front places earns a turn at the front...
@export_range(1, 1200) var crowd_turn_wait_frames: int = 300
## ...for this long (or one attack).
@export_range(1, 1200) var crowd_turn_frames: int = 180
## Pause after its attack before it wants another (weakest..strongest).
@export var crowd_rest_frames: Vector2 = Vector2(120, 30)
## Bosses without an attack token: hover between these distances (m) from the target.
@export_range(0.0, 30.0) var tokenless_min_distance: float = 3.5
@export_range(0.0, 30.0) var tokenless_max_distance: float = 6.0
## Without a token, share of waiting legs (bosses: decisions) spent guarding /
## charging ki / taunting (the rest circle or watch).
@export_range(0.0, 1.0) var tokenless_guard_share: float = 0.2
@export_range(0.0, 1.0) var tokenless_charge_share: float = 0.25
@export_range(0.0, 1.0) var tokenless_taunt_share: float = 0.05
## Enemies other than the target attacking this CPU within this range (m)
## are defended against too.
@export_range(0.0, 50.0) var side_threat_range: float = 8.0

@export_group("Co-op ally")
## A downed teammate (co-op) is a revive goal only within this distance (m).
@export var revive_max_distance: Vector2 = Vector2(12.0, 30.0)
## Extra frames (on top of the reaction delay) before a newly downed
## teammate becomes the goal: lower = higher revive priority.
@export var revive_delay_frames: Vector2 = Vector2(30, 0)
## An enemy within this distance (m) of the ally or the downed teammate that
## holds a melee token on either (or the grab lock / an attack on the ally)
## makes the revive unsafe: the ally fights instead.
@export_range(0.0, 30.0) var revive_safety_radius: float = 4.0
## The coast must stay clear this many frames before a revive starts (the
## revive itself is only coop.revive_frames long).
@export var revive_clear_frames: Vector2 = Vector2(15, 5)
## Threats are ignored once the teammate has bled out past this ratio (urgency): then it
## goes for the revive anyway. A ratio, so it follows the bleed-out that
## shortens with each down (coop.bleed_out_frames_by_down).
@export var revive_desperate_bleed_ratio: Vector2 = Vector2(0.75, 0.4)
## The ally walks in to this share of coop.revive_range before holding TAUNT.
@export_range(0.1, 1.0) var revive_stop_share: float = 0.6
## TAUNT is held this many frames past coop.revive_frames.
@export_range(0, 120) var revive_hold_tail_frames: int = 15
## Further than this (m) from the nearest standing teammate, with its target
## also that far from the teammate, the ally walks back instead of chasing.
@export_range(0.0, 50.0) var ally_leash_distance: float = 9.0
## Ally target score lost per meter between a candidate and the ally's
## nearest standing teammate (helps the partner, stays near the team).
@export_range(0.0, 10.0) var ally_partner_distance_weight: float = 0.15
## Friendly fire on: the ally steps out of a teammate's beam line when it is
## within this lateral distance (m) of it...
@export_range(0.0, 10.0) var ally_beam_clear_width: float = 1.5
## ...and this far (m) ahead of the teammate.
@export_range(0.0, 100.0) var ally_beam_clear_range: float = 30.0


@export_group("Boss verbs")
## Generic CPU behaviours boss profiles switch on (docs/story_generals_kits.md
## §5: no character-id branches in CpuBrain). Zero = off for roster fighters.
## Preferred minimum range (m): when closer than this, back off & strafe
## instead of walking into melee (zoner's range band).
@export_range(0.0, 20.0) var keep_range_min: float = 0.0
## Extra band above keep_range_min (m) where approach weight is reduced.
@export_range(0.0, 10.0) var keep_range_buffer: float = 2.5
## Approach weight multiplier inside the preferred range band.
@export_range(0.0, 1.0) var keep_range_approach_scale: float = 0.2
## Share of close-range retreats that backflip (when retreating_breath is set)
## vs back-strafing, and back-strafe chance inside keep_range_min.
@export_range(0.0, 1.0) var keep_range_backflip_share: float = 0.5
@export_range(0.0, 1.0) var keep_range_back_chance: float = 0.65
@export_range(0.0, 1.0) var keep_range_strafe: float = 0.65
## Furnace cooling threshold (weakest..strongest): pause heat moves once
## heat_ratio reaches this (>1.0 = never pauses, overheats freely; lower at
## high levels so sharp zoners cool before venting).
@export var cool_off_heat_ratio: Vector2 = Vector2(0.0, 0.0)
## Chance to answer a close opponent with neutral HEAVY (radial push-off).
@export var close_burst_chance: Vector2 = Vector2(0.0, 0.0)
## Chance to hold BLAST for a charged/lobbed projectile against a stationary
## (idle / guarding / charging) target at range, and extra hold frames past
## FighterTuning.charge_hold_frames.
@export var lob_stationary_chance: Vector2 = Vector2(0.0, 0.0)
@export_range(1, 30) var lob_hold_extra_frames: int = 8
## Chance to cancel a backflip into super2 (Retreating breath) when dodging.
@export var retreat_breath_chance: Vector2 = Vector2(0.0, 0.0)
## Neutral weight and max range (m) for `heavy_low` when it spawns a ground
## hazard line.
@export_range(0.0, 5.0) var ground_hazard_weight: float = 0.0
@export_range(1.0, 20.0) var ground_hazard_max_range: float = 7.0
## Horizontal stick magnitude used to pick HIGH (+x) vs LOW (-x) on sweeping
## beam ultimates.
@export_range(0.3, 1.0) var sweep_aim_stick: float = 0.8
## Walk-down pressure (Grappler): steady forward approach, never retreats in neutral.
@export var walk_down: bool = false
## Cap on consecutive light-string hits queued in _start_string (rounded;
## zero = uncapped).
@export var max_string_hits: Vector2 = Vector2(0.0, 0.0)
## Share of grabs that mix in `heavy_low` (low grab) instead of `throw` (high grab).
@export var low_grab_mix_share: Vector2 = Vector2(0.0, 0.0)
## Chance to punish a ducking / habitual-ducking opponent with `heavy_low` (low grab).
@export var duck_punish_low_grab: Vector2 = Vector2(0.0, 0.0)
## Opponent duck-heat threshold for treating them as a habitual ducker, and decay frames.
@export_range(0.5, 5.0) var duck_heat_threshold: float = 1.5
@export_range(10, 600) var duck_memory_frames: int = 240
## Chance to snatch an airborne opponent with `heavy_high` when it has `anti_air_grab`.
@export var anti_air_grab_chance: Vector2 = Vector2(0.0, 0.0)
## Chance to taunt after landing a big throw (`&"big_throw_landed"`).
@export var taunt_after_throw_chance: Vector2 = Vector2(0.0, 0.0)
## Chance (each think) of a Belt lasso when `Fighter.can_lasso()`, at targets
## from this far (m), and frames before the next one.
@export var lasso_chance: Vector2 = Vector2(0.0, 0.0)
@export_range(0.0, 10.0) var lasso_min_range: float = 2.8
@export_range(0, 1200) var lasso_cooldown_frames: int = 300
## Walk-through (Bulwark): never dodges, and doesn't stop to guard or dodge
## projectiles (its plates take them).
@export var walk_through: bool = false
## Chance to answer through the armour: HEAVY as soon as a plate absorbs a
## hit (the Shrug cancel into its heavy).
@export var shrug_answer_chance: Vector2 = Vector2(0.0, 0.0)
## Chance to answer a close, grounded opponent with `heavy_low` (a sweep /
## tail spin round it).
@export var close_sweep_chance: Vector2 = Vector2(0.0, 0.0)
## Feint (Clawer): chance, mid-string, to throw the feint (a BLAST move in
## the cancel list, MoveData.feint_sway) instead of the next hit when the
## target is seen guarding, dodging or in a counter stance.
@export var feint_chance: Vector2 = Vector2(0.0, 0.0)
## Pounce (Clawer): chance to leap in with `heavy_high` (a leap move) from at
## least `pounce_min_range` (m) out, inside its leap reach.
@export var pounce_chance: Vector2 = Vector2(0.0, 0.0)
@export_range(0.0, 10.0) var pounce_min_range: float = 3.0
## No guard (Clawer): strikes it can dodge are always dodged, and it never
## stands guarding while it waits (wary, after a blocked string, at your
## get-up, against a counter stance): it moves instead.
@export var no_guard: bool = false
## Shield (Warden; all need the shield on the arm, Fighter.shield_up): chance,
## out of its reach and inside the range (m), to walk in behind the raised
## shield for that many frames; and to bash out of a blocked hit's guard stun
## (a MoveData.guard_cancel heavy).
@export var shield_advance_chance: Vector2 = Vector2(0.0, 0.0)
@export_range(1.0, 20.0) var shield_advance_range: float = 7.0
@export_range(5, 180) var shield_advance_frames: int = 45
@export var guard_bash_chance: Vector2 = Vector2(0.0, 0.0)
## Chance to raise a ki-absorbing super2 (MoveData.absorbs_ki) at a ki shot
## seen in time, and (each think) at a target seen charging ki.
@export var ward_shot_chance: Vector2 = Vector2(0.0, 0.0)
@export var ward_charge_chance: Vector2 = Vector2(0.0, 0.0)
## Farthest target (m) at which a counter-stance ultimate (Judgement) starts.
@export_range(0.5, 20.0) var stance_ultimate_range: float = 4.0
## Chance (each think) to go and pick up its shield off the floor.
@export var fetch_shield_chance: Vector2 = Vector2(0.0, 0.0)
## Recharge when dry (Phantom): under `recharge_below_bars` ki bars (0 =
## never), chance to back off and charge instead of attacking.
@export_range(0.0, 5.0) var recharge_below_bars: float = 0.0
@export var recharge_chance: Vector2 = Vector2(0.0, 0.0)
## Pokes (Phantom): chance, out of jab reach, to throw a heavy_high /
## heavy_low that reaches the target from there (MoveData.strike_range).
@export var poke_chance: Vector2 = Vector2(0.0, 0.0)


## Skill (0..1) at each level, one entry per `level_names`; empty = evenly
## spaced. Some kits gain far more from sharp reactions than others, so each
## general has its own curve to stay an even match at every level.
@export var level_skills: PackedFloat32Array = PackedFloat32Array()


@export_group("Boss profiles")
## Play style of each story boss (SPEC_story §10.1): character id ->
## {CpuTuning property: value} laid over this tuning for a CPU driving that
## character (`for_character`), so a general plays its style at every
## level. Chances stay (weakest, strongest) Vector2s. Starting picks for
## `coop_sim story=` to tune.
@export var boss_profiles: Dictionary = {
	&"dragon_grappler": {
		"level_skills": PackedFloat32Array([0.0, 0.14, 0.28, 0.41, 0.56, 0.714, 0.86, 1.0]),
		"throw_chance": Vector2(0.45, 0.85), "back_throw_share": 0.35, "approach_strafe": 0.15,
		"aggression": Vector2(0.7, 0.92), "blast_chance": Vector2(0.0, 0.0),
		"close_guard_share": 0.05, "defend_chance": Vector2(0.15, 0.55),
		"counter_guard_chance": Vector2(0.2, 0.55),
		"special_chance": Vector2(0.35, 0.85), "rush_weight": 1.6, "beam_weight": 1.2,
		"walk_down": true,
		# Two hits, then a grab; sharp opponents break grabs, so the top levels
		# finish the string.
		"max_string_hits": Vector2(0.5, 5.0),
		"low_grab_mix_share": Vector2(0.25, 0.5),
		"duck_punish_low_grab": Vector2(0.45, 0.95),
		"anti_air_grab_chance": Vector2(0.35, 0.9),
		"taunt_after_throw_chance": Vector2(0.45, 0.85),
		"lasso_chance": Vector2(0.15, 0.4),
	},
	&"dragon_zoner": {
		"level_skills": PackedFloat32Array([0.0, 0.11, 0.22, 0.32, 0.5, 0.714, 0.84, 0.96]),
		"blast_chance": Vector2(0.45, 0.75), "beam_weight": 2.2, "rush_weight": 1.3,
		"special_chance": Vector2(0.1, 0.95), "charge_chance": Vector2(0.5, 0.8),
		"contest_blast_share": 0.85, "aggression": Vector2(0.2, 0.4),
		"tokenless_min_distance": 5.0, "tokenless_max_distance": 8.0,
		"keep_range_min": 5.0, "cool_off_heat_ratio": Vector2(1.05, 0.72),
		"close_burst_chance": Vector2(0.0, 0.95), "lob_stationary_chance": Vector2(0.3, 0.75),
		"retreat_breath_chance": Vector2(0.25, 0.75), "ground_hazard_weight": 0.75,
	},
	&"dragon_clawer": {
		"level_skills": PackedFloat32Array([0.0, 0.18, 0.35, 0.52, 0.62, 0.714, 0.8, 0.87]),
		# Always on you, dodges instead of guarding, feints a reacting target,
		# pounces from mid range, punishes whiffs at once.
		"mixup_chance": Vector2(0.15, 0.35), "punish_chance": Vector2(0.5, 0.98), "rush_weight": 1.2,
		"close_rush_share": 0.5, "close_guard_share": 0.0, "aggression": Vector2(0.7, 0.95),
		"walk_down": true, "dodge_preference": Vector2(0.75, 0.98), "smart_dodge_chance": Vector2(0.4, 0.9),
		"blast_chance": Vector2(0.0, 0.05), "charge_strike_share": 0.15, "throw_chance": Vector2(0.05, 0.25),
		"feint_chance": Vector2(0.2, 0.6), "pounce_chance": Vector2(0.2, 0.55),
		"no_guard": true, "wary_chance": Vector2(0.0, 0.0), "habit_guard_weight": 0.0,
		"tokenless_guard_share": 0.0,
	},
	&"dragon_warden": {
		"level_skills": PackedFloat32Array([0.0, 0.2, 0.4, 0.58, 0.65, 0.714, 0.78, 0.84]),
		# Walks in behind the shield, answers what you commit to, sends ki back,
		# bashes out of a block, goes and gets its shield.
		"counter_guard_chance": Vector2(0.2, 0.55), "defend_chance": Vector2(0.3, 0.95),
		"projectile_defend_chance": Vector2(0.4, 0.95),
		"close_guard_share": 0.6, "habit_counter_guard_weight": 2.0, "dodge_preference": Vector2(0.1, 0.2),
		"shield_advance_chance": Vector2(0.35, 0.6), "guard_bash_chance": Vector2(0.15, 0.6),
		"ward_shot_chance": Vector2(0.15, 0.5), "ward_charge_chance": Vector2(0.05, 0.2),
		"fetch_shield_chance": Vector2(0.6, 0.95), "blast_chance": Vector2(0.05, 0.12),
	},
	&"dragon_phantom": {
		"level_skills": PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.66, 0.714, 0.77, 0.82]),
		"teleport_chase_chance": Vector2(0.4, 0.95), "vanish_escape_chance": Vector2(0.2, 0.7),
		"vanish_respond_chance": Vector2(0.3, 0.95), "guard_vanish_chance": Vector2(0.15, 0.5),
		"teleport_flank_share": 0.6,
		# Runs its ki dry teleporting and veiling, then backs off to recharge
		# (rush it); lashes with the tail from mid range, blinks in to strike.
		"recharge_below_bars": 1.0, "recharge_chance": Vector2(0.3, 0.6),
		"poke_chance": Vector2(0.2, 0.45), "mixup_chance": Vector2(0.2, 0.45),
		"special_chance": Vector2(0.3, 0.75), "beam_weight": 1.3, "rush_weight": 1.3,
		"blast_chance": Vector2(0.0, 0.1), "throw_chance": Vector2(0.1, 0.35),
	},
	&"dragon_bulwark": {
		"level_skills": PackedFloat32Array([0.0, 0.14, 0.28, 0.42, 0.57, 0.714, 0.85, 0.975]),
		"charge_strike_share": 0.6, "guard_crush_charge_share": 0.8, "close_guard_share": 0.05,
		"wary_chance": Vector2(0.0, 0.3), "aggression": Vector2(0.65, 0.9),
		"dodge_preference": Vector2(0.0, 0.0), "smart_dodge_chance": Vector2(0.0, 0.0),
		"defend_chance": Vector2(0.1, 0.4), "approach_strafe": 0.1, "blast_chance": Vector2(0.0, 0.05),
		"special_chance": Vector2(0.35, 0.8), "rush_weight": 1.4, "beam_weight": 1.2,
		"walk_down": true, "walk_through": true,
		"shrug_answer_chance": Vector2(0.35, 0.9), "close_sweep_chance": Vector2(0.15, 0.4),
	},
	&"dragon_emperor": {
		# The greatsword: walks you down at the blade's length, mixes level cut,
		# reap and cleave, shoves you off when you hug him, thrusts and breathes
		# from afar. Never guards low or dodges much: his armour does it.
		"aggression": Vector2(0.6, 0.85), "mixup_chance": Vector2(0.35, 0.6), "charge_strike_share": 0.0,
		"guard_crush_charge_share": 0.0, "close_guard_share": 0.05, "defend_chance": Vector2(0.1, 0.4),
		"dodge_preference": Vector2(0.0, 0.1), "smart_dodge_chance": Vector2(0.0, 0.0), "walk_down": true,
		"approach_strafe": 0.2, "blast_chance": Vector2(0.15, 0.35), "throw_chance": Vector2(0.05, 0.15),
		"special_chance": Vector2(0.3, 0.75), "rush_weight": 1.3, "beam_weight": 1.1,
	},
	&"dragon_emperor_hand": {
		# The Dragon Hand: on you with full strings, dashes in, leaves the light
		# hits to Slip, dodges the rest instead of guarding.
		"aggression": Vector2(0.75, 0.95), "mixup_chance": Vector2(0.25, 0.45), "punish_chance": Vector2(0.5, 0.95),
		"close_guard_share": 0.0, "walk_down": true, "no_guard": true, "wary_chance": Vector2(0.0, 0.0),
		"habit_guard_weight": 0.0, "tokenless_guard_share": 0.0, "dodge_preference": Vector2(0.6, 0.95),
		"smart_dodge_chance": Vector2(0.3, 0.8), "blast_chance": Vector2(0.0, 0.05), "charge_strike_share": 0.3,
		"throw_chance": Vector2(0.1, 0.3), "special_chance": Vector2(0.35, 0.85), "rush_weight": 1.4,
	},
	&"dragon_emperor_gold": {
		# The Golden Emperor: walks at you, never defends, mixes every height,
		# bites whoever stays in front of him; Gold rush once he is half beaten.
		"aggression": Vector2(0.7, 0.95), "mixup_chance": Vector2(0.45, 0.7), "charge_strike_share": 0.0,
		"guard_crush_charge_share": 0.0, "close_guard_share": 0.0, "defend_chance": Vector2(0.0, 0.0), "no_guard": true,
		"habit_guard_weight": 0.0, "tokenless_guard_share": 0.0, "wary_chance": Vector2(0.0, 0.0),
		"dodge_preference": Vector2(0.0, 0.0), "smart_dodge_chance": Vector2(0.0, 0.0), "walk_down": true,
		"approach_strafe": 0.0, "blast_chance": Vector2(0.2, 0.4), "throw_chance": Vector2(0.15, 0.3),
		"special_chance": Vector2(0.35, 0.8), "rush_weight": 1.2, "beam_weight": 1.0, "ultimate_below_health": 0.5,
	},
}

## Profiles built so far (character id -> CpuTuning copy); not exported.
var _profiled: Dictionary = {}


## This tuning, or (a character with a boss profile) a cached private copy
## with its overrides laid over. Unknown property names are reported and
## skipped.
func for_character(id: StringName) -> CpuTuning:
	if not boss_profiles.has(id):
		return self
	if _profiled.has(id):
		return _profiled[id]
	var t: CpuTuning = duplicate()
	t.boss_profiles = {}
	var over: Dictionary = boss_profiles[id]
	for key: Variant in over:
		if not StringName(key) in t:
			push_error("CpuTuning.boss_profiles[%s]: %s is no CpuTuning property" % [id, key])
			continue
		t.set(StringName(key), over[key])
	_profiled[id] = t
	return t


func level_count() -> int:
	return maxi(level_names.size(), 1)


func clamp_level(level: int) -> int:
	return clampi(level if level >= 0 else default_level, 0, level_count() - 1)


## 0 (weakest) .. 1 (strongest) for a level index.
func level_skill(level: int) -> float:
	var n := level_count()
	if level_skills.size() == n:
		return clampf(level_skills[clamp_level(level)], 0.0, 1.0)
	return 0.0 if n <= 1 else clamp_level(level) / float(n - 1)


func level_name(level: int) -> String:
	var i := clamp_level(level)
	return level_names[i] if i < level_names.size() else "Level %d" % (i + 1)


func level_blurb(level: int) -> String:
	var i := clamp_level(level)
	return level_blurbs[i] if i < level_blurbs.size() else ""
