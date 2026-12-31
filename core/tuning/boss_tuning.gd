class_name BossTuning
extends Resource
## Story generals' exclusive skills and phase rules (docs/story_generals_kits.md
## §5). Edit data/tuning/boss.tres. Shared across every boss kit; each general
## switches pieces on via CharacterDef.skills.

@export_group("Phases")
## Fixed transition frames when a general hits its mid-fight turn (50 % HP):
## unhittable and unable to act while the mid-fight orb pops and the second
## half kicks in (SPEC_story §10.1, story_generals_kits.md §2).
@export_range(1, 300) var boss_phase_transition_frames: int = 54

@export_group("Weight of gold (Emperor, sword)")
## A whiffed MoveData.whiff_punish swing buries the greatsword in the floor:
## this many more frames of recovery, open to anything.
@export_range(0, 180) var blade_stuck_frames: int = 45
## Stands his ground: the clean plain blow that makes this many in one beating
## doesn't move him, he answers it with his close_light (the pommel, and the
## cut that follows it). A cut dodged (or a
## heavy stuck in the floor) buys stand_ground_dodge_bonus hits more; stand_ground_forget_frames
## without a hit start the count over.
@export_range(1, 30) var stand_ground_hits: int = 5
@export_range(0, 30) var stand_ground_dodge_bonus: int = 4
## (Dodged: the right way, within this much of the blade's reach, m.)
@export_range(0.0, 3.0) var stand_ground_dodge_margin: float = 0.6
@export_range(1, 600) var stand_ground_forget_frames: int = 90
## Where he drives the greatsword into the floor for good (his first change):
## this far to his right and ahead of him (m), kept inside the ring by the
## margin.
@export var blade_plant_offset: Vector2 = Vector2(0.75, 1.25)
@export_range(0.0, 5.0) var blade_ring_margin: float = 1.0
## The cue to dodge a cut only some dodges beat (MoveData.dodge_answers): the
## glint and the sound come this many frames before it lands.
@export_range(4, 40) var blade_tell_lead_frames: int = 14
## Swung weapons (MoveData.swing_deg): the most a swing turns between two
## places it is tested at (deg), so a fast one leaves no gaps.
@export_range(1.0, 45.0) var swing_step_deg: float = 12.0

@export_group("First change (Emperor, sword to Dragon Hand)")
## The scene, in frames of the phase turn: down on one knee over the sword, up
## and the sword over his head, driven into the floor (_plant_frame: the
## shockwave), let go; past it at blade_walk_speed (m/s) for blade_walk_frames;
## knuckles cracked while the slip rings light up. Everyone else is held and
## can't be hurt meanwhile (MatchDirector.in_scene). (The generals' own turn is
## boss_phase_transition_frames.)
@export_range(1, 600) var blade_change_frames: int = 168
@export var blade_rise_frame: int = 30
@export var blade_raise_frame: int = 54
@export var blade_plant_frame: int = 64
@export var blade_release_frame: int = 90
@export var blade_walk_frames: int = 34
@export var blade_walk_speed: float = 2.9
@export var blade_knuckle_frame: int = 126
## Who stands within reach (m) of the planted sword slides back at this speed.
@export var blade_shove_reach: float = 5.0
@export var blade_shove_speed: float = 13.0
@export var scene_shove_frames: int = 34
## After either scene he stands, still untouchable, this long (frames): the
## players have control back and time to fetch the health orb he dropped.
@export_range(0, 300) var change_grace_frames: int = 75

@export_group("Last change (Emperor to Golden Emperor)")
## The scene, in frames of the phase turn: on one knee, a look at the mountain
## of gold (_look), up (_rise), the wave of fire that throws everyone back
## (_wave), the leap (_leap) into the gold (_dive), its tremor (_rumble), the
## eruption (_burst), his landing in the ring (_land) and the roar.
@export_range(1, 600) var golden_transition_frames: int = 400
@export var golden_look_frame: int = 34
@export var golden_rise_frame: int = 84
@export var golden_wave_frame: int = 104
@export var golden_leap_frame: int = 158
@export var golden_dive_frame: int = 206
@export var golden_rumble_frame: int = 236
@export var golden_burst_frame: int = 270
@export var golden_land_frame: int = 318
## Everyone in the ring slides back at this speed (m/s), unhurt.
@export var golden_wave_speed: float = 22.0

@export_group("Slip (Emperor, Dragon Hand)")
## Rings on his knuckles: each light hit he sways out of spends one; at 0 he
## is winded (open) for slip_winded_frames and gets them all back.
@export_range(1, 10) var slip_rings: int = 3
@export_range(1, 300) var slip_winded_frames: int = 90
## Frames without slipping before one ring comes back.
@export_range(1, 1200) var slip_refill_frames: int = 240
## The Golden Emperor, Gilded: damage that drops him to one knee, frames he
## stays there, and what he takes there.
@export_range(1.0, 2000.0) var gilded_stagger_damage: float = 260.0
## Added to that stagger by each blow of his ducked perfectly.
@export_range(0.0, 2000.0) var gilded_duck_stagger: float = 65.0
@export_range(1, 600) var gilded_kneel_frames: int = 170
@export_range(1.0, 3.0) var gilded_kneel_damage_mult: float = 1.5
## Where the chest bite holds its victim (hold_kind `bite`): m ahead of him, m up.
@export var bite_hold_at: Vector2 = Vector2(1.0, 1.3)

@export_group("Playable (Balanced)")
## Max health multiplier applied to playable generals when Boss stats is set
## to Balanced (MatchConfig.boss_stats = false); actual story/co-op wave
## bosses (Fighter.boss) always keep their full boss stats.
@export_range(0.25, 1.0) var balanced_health_scale: float = 0.72
## Outgoing damage multiplier for playable generals in Balanced mode (melee,
## throws, projectiles, beams and hazards).
@export_range(0.25, 1.0) var balanced_damage_scale: float = 0.88
## Armor hits removed from a playable general's own boss-armored moves in
## Balanced mode (floored at 0: 1-hit blanket boss armour drops off; Bulwark
## keeps 1 hit like Bulk). Only applies to moves up to
## `balanced_armor_apply_max` hits so universal charged smashes keep full armour.
@export_range(0, 4) var balanced_armor_reduction: int = 1
@export_range(0, 4) var balanced_armor_apply_max: int = 2
## Added to knockback_taken_mult (capped at 1.0) for playable generals in
## Balanced mode, bringing their knockback resistance into the main roster's
## band.
@export_range(0.0, 0.5) var balanced_knockback_bonus: float = 0.12

@export_group("Furnace (Zoner)")
## Heat cap in phase 0 (before the turn). Reaching it forces a vent once the
## current move ends.
@export_range(10, 500) var heat_max: int = 100
## Heat cap in phase 1 (Stoked): more breaths before overheating, paid for by
## a longer vent.
@export_range(10, 500) var stoked_heat_max: int = 140
## Ticks after the last heat gain before heat starts cooling.
@export_range(0, 300) var heat_cool_delay_frames: int = 36
## Cool 1 point of heat every N ticks while idle/moving.
@export_range(1, 60) var heat_cool_per_frames: int = 6
## Vent duration in phase 0 (frames, ~1.5 s): coughing smoke, open to anything.
@export_range(10, 300) var vent_frames: int = 90
## Vent duration in phase 1 (Stoked, ~2.0 s).
@export_range(10, 300) var stoked_vent_frames: int = 120
## Extra damage multiplier while venting (open punish window).
@export_range(1.0, 3.0) var vent_damage_mult: float = 1.35

@export_group("Burning Ground (Hazard)")
## Lifetime of a full fire patch (lobbed fireball, ground breath, low furnace),
## in frames (~4 s).
@export_range(15, 1200) var fire_patch_lifetime_frames: int = 240
## Lifetime of a small fire patch (Stoked ember), in frames (~2.25 s).
@export_range(15, 1200) var fire_patch_small_lifetime_frames: int = 135
## Multiplier on fire patch lifetimes in phase 1 (Stoked).
@export_range(1.0, 3.0) var stoked_hazard_lifetime_mult: float = 1.45
## Horizontal radius of a full / small fire patch (m).
@export_range(0.2, 5.0) var fire_patch_radius: float = 1.1
@export_range(0.2, 5.0) var fire_patch_small_radius: float = 0.7
## Vertical height band of a fire patch (m): jumping clears it cleanly.
@export_range(0.1, 2.0) var fire_patch_height: float = 0.55
## Ticks between burn ticks for a fighter standing inside a fire patch.
@export_range(1, 120) var fire_patch_hit_interval_frames: int = 24
## Maximum live fire patches in the arena at once; the oldest expires first.
@export_range(1, 60) var fire_patch_max_alive: int = 14
## Inset (m) from the arena edge when clamping a spawned hazard's center.
@export_range(0.0, 5.0) var hazard_arena_margin: float = 0.5
## Ground breath: number of fire patches laid in a line, start distance and
## spacing (m).
@export_range(1, 12) var ground_breath_patch_count: int = 4
@export_range(0.3, 5.0) var ground_breath_patch_start: float = 1.1
@export_range(0.5, 5.0) var ground_breath_patch_step: float = 1.35

@export_group("Zoner Moves")
## Ballistic arc limits (frames) and default range (m, no aim target) for a
## lobbed fireball (MoveData.projectile_gravity > 0).
@export_range(5, 120) var lob_min_flight_frames: int = 22
@export_range(5, 180) var lob_max_flight_frames: int = 44
@export_range(1.0, 20.0) var lob_default_range: float = 7.0
## Earliest backflip frame where a fighter with `&"retreating_breath"` can
## cancel into super2 (Fire breath).
@export_range(1, 40) var retreat_breath_from_frame: int = 14
## Dragon's furnace (ultimate) sweep heights (m): HIGH clears even Bulk's 1.20 m
## duck while still hitting standing Sprite (1.45 m); LOW hits grounded and is
## jumpable.
@export_range(0.5, 2.5) var furnace_high_y: float = 1.72
@export_range(0.1, 1.0) var furnace_low_y: float = 0.35
## Max victim feet Y (m) that the low furnace sweep hits (jumper clears above).
@export_range(0.2, 1.5) var furnace_low_max_y: float = 0.75
## Ticks between fire patches laid by the low Dragon's furnace sweep, minimum
## grown length (m) before patches drop, and distance along the beam (m).
@export_range(1, 60) var furnace_patch_interval_frames: int = 10
@export_range(0.5, 5.0) var furnace_patch_min_travel: float = 1.5
@export_range(1.0, 15.0) var furnace_patch_distance: float = 4.5

@export_group("Iron Grip (Grappler)")
## Extra grab armour hits gained in phase 1 (Heel turn: 1 -> 2 hits).
@export_range(0, 4) var heel_turn_grab_armor_bonus: int = 1
## Maximum chained follow-up grabs after a landed throw in phase 1 (Heel turn).
@export_range(0, 4) var heel_turn_max_chains: int = 1
## Damage ratio dealt by the first throw of a Heel turn chain before re-opening
## the second break window.
@export_range(0.1, 1.5) var heel_turn_chain_first_damage_ratio: float = 0.65
## Mountain carry (super1): forward carry speed (m/s) and wall margin (m) where
## the carry slams early.
@export_range(2.0, 30.0) var mountain_carry_speed: float = 12.5
@export_range(0.0, 3.0) var mountain_carry_wall_margin: float = 0.4
## Giant swing (super2): spin speed (deg/frame), held victim orbit radius (m),
## bystander radial sweep radius (m), and sweep re-hit interval (frames).
@export_range(3.0, 45.0) var giant_swing_deg_per_frame: float = 15.0
@export_range(0.6, 3.0) var giant_swing_hold_radius: float = 1.35
@export_range(1.0, 5.0) var giant_swing_sweep_radius: float = 2.4
@export_range(4, 60) var giant_swing_sweep_interval: int = 16
## Title match (ultimate): frames per stage (0 = suplex, 1 = slam, 2 = piledriver),
## face-button mashes in a stage needed to break out before the next slam, and
## stage 0 / stage 1 hit damages (stage 2 uses MoveData.damage).
@export_range(10, 90) var title_match_stage_frames: int = 34
@export_range(1, 20) var title_match_mash_escape: int = 5
@export_range(5.0, 200.0) var title_match_suplex_damage: float = 28.0
@export_range(5.0, 200.0) var title_match_slam_damage: float = 34.0
## Belt lasso (Heel turn): frames both fighters take to recover once the
## victim is reeled in (the same for both: the follow-up is a guess).
@export_range(1, 40) var lasso_release_frames: int = 10

@export_group("Plate (Bulwark)")
## Points of each armour piece (helm = HIGH hits, breastplate = MID, greaves =
## LOW). A hit at a plated height wears that piece; at 0 it breaks off and the
## breaking hit lands in full.
@export_range(10, 1000) var plate_points: int = 100
## Plate points scale for a playable Bulwark in Balanced stats mode.
@export_range(0.1, 1.0) var balanced_plate_points_scale: float = 0.6
## Share of a strike's damage that gets through a holding plate.
@export_range(0.0, 1.0) var plate_damage_ratio: float = 0.3
## Share of a ki blast's / beam's damage that gets through a holding plate
## (walks through fire: projectiles only chip).
@export_range(0.0, 1.0) var plate_ki_damage_ratio: float = 0.15
## Plate wear per absorbed hit: light strikes, heavies (supers included),
## a fully charged smash (scaled down by its charge), and projectiles.
@export_range(0, 200) var plate_wear_light: int = 10
@export_range(0, 200) var plate_wear_heavy: int = 28
@export_range(0, 300) var plate_wear_charge: int = 60
@export_range(0, 100) var plate_wear_ki: int = 4
## Push (m/s) a beam gives the Bulwark when its plate absorbs it: pushed back,
## it keeps walking.
@export_range(0.0, 20.0) var plate_beam_push: float = 3.0
## Shrug: frames after a plate absorbs a hit in which HEAVY cancels whatever
## the Bulwark is doing into its heavy (Hammer fist).
@export_range(0, 60) var shrug_cancel_frames: int = 16
## Stripped (phase 1): walk speed multiplier, and attack startup / recovery
## speed (1.25 = a quarter faster; active frames keep their length).
@export_range(1.0, 2.0) var stripped_walk_speed_mult: float = 1.3
@export_range(1.0, 2.0) var stripped_attack_speed: float = 1.25
## Where each piece's effects (hit sparks, break) show, share of body height.
@export_range(0.0, 1.2) var plate_fx_height_helm: float = 0.92
@export_range(0.0, 1.2) var plate_fx_height_breast: float = 0.6
@export_range(0.0, 1.2) var plate_fx_height_greaves: float = 0.2

@export_group("Shockwaves (Bulwark)")
## Expanding floor rings (Avalanche stomps, Quake rise, Fortress fall): start
## radius (m), growth (m/s), band width (only the edge hits, m), height band
## (feet above it clear the ring: jump it), lifetime (frames).
@export_range(0.1, 5.0) var ring_start_radius: float = 0.8
@export_range(1.0, 30.0) var ring_growth: float = 8.5
@export_range(0.1, 3.0) var ring_width: float = 0.7
@export_range(0.1, 2.0) var ring_height: float = 0.45
@export_range(10, 300) var ring_lifetime_frames: int = 54
## Avalanche (super1): the last stomp's ring is bigger and lives longer by
## this factor.
@export_range(1.0, 3.0) var avalanche_last_ring_scale: float = 1.4
## Quake rise (get-up stomp) ring lifetime factor (a short ring round it).
@export_range(0.1, 1.0) var quake_ring_scale: float = 0.5
## Fault line (super2): the floor crack's radius (m), speed (m/s), range (m)
## and start distance in front of the Bulwark (m).
@export_range(0.2, 3.0) var crack_radius: float = 0.6
@export_range(2.0, 40.0) var crack_speed: float = 15.0
@export_range(2.0, 30.0) var crack_range: float = 11.0
@export_range(0.0, 3.0) var crack_start: float = 1.0
## Fortress fall (ultimate): the farthest it lands from where it jumped (m);
## it lands where its target stood at take-off (apex: MoveData.leap_height).
@export_range(2.0, 30.0) var fortress_fall_max_range: float = 12.0

@export_group("Rend (Clawer)")
## Frenzy: +1 per clean hit it lands (Flay adds MoveData.frenzy_on_hit), up
## to this cap; a perfect dodge on it or a knockdown resets it to 0.
@export_range(1, 20) var frenzy_max: int = 6
## Frenzy cools when it stops landing: after this many frames without a
## clean hit, one point every `frenzy_cool_per_frames` (not while Feral).
@export_range(0, 600) var frenzy_cool_delay_frames: int = 75
@export_range(1, 300) var frenzy_cool_per_frames: int = 30
## Attack startups run this much faster per frenzy point (0.07 = 7 %; at
## the cap of 6, startups take ~70 % as long). Active frames, recoveries,
## spawns, leaps, dash-throughs and throws keep their timing.
@export_range(0.0, 0.2) var frenzy_startup_speed_per_point: float = 0.07
## Thin skin: a perfect dodge (any direction) on one of its strikes leaves
## it reeling this long (God Hand's open stance).
@export_range(0, 120) var rend_perfect_dodge_stagger_frames: int = 44
## Feral (phase 1): a whiffed `MoveData.whiff_punish` move (Pounce,
## Cross-up) recovers this many times as long.
@export_range(1.0, 4.0) var feral_whiff_recovery_mult: float = 2.0

@export_group("Aegis (Warden)")
## The raised shield covers this far to each side of the front (deg; 60 =
## a 120-degree front). Past it the guard fails: sides and back are open.
@export_range(10.0, 90.0) var shield_half_angle_deg: float = 60.0
## Guarding behind the shield it can walk (share of its walk speed) but turns
## slowly (share of its turn speed), so a flanker gets round it.
@export_range(0.0, 1.0) var shield_walk_mult: float = 0.55
@export_range(0.0, 1.0) var shield_turn_mult: float = 0.25
## Cracks that break the shield (which brings on the turn), the charge a
## smash needs to crack it (a smash at the wrong height needs only
## FighterTuning.charge_break_ratio), and the frames between two cracks (one
## super = one crack).
@export_range(1, 10) var shield_cracks_to_break: int = 3
@export_range(0.0, 1.0) var shield_crack_charge_ratio: float = 0.95
@export_range(0, 300) var shield_crack_cooldown_frames: int = 75
## Earliest guard stun frame the Shield bash (MoveData.guard_cancel) comes
## out of. With its startup it beats a push-off's recoil in reach: a string
## into the shield is punished.
@export_range(0, 30) var shield_bash_from_frame: int = 4
## Shield throw (super1): how far past the target it flies (m), its longest
## reach (m), frames out, sideways bow of the way out (m), flight height (m),
## return speed (m/s), and how long it chases the warden before it drops.
@export_range(0.0, 8.0) var shield_throw_past: float = 2.5
@export_range(2.0, 20.0) var shield_throw_range: float = 10.0
@export_range(5, 120) var shield_throw_out_frames: int = 32
@export_range(0.0, 6.0) var shield_throw_curve: float = 1.2
@export_range(0.2, 2.5) var shield_throw_height: float = 1.05
@export_range(2.0, 40.0) var shield_return_speed: float = 14.0
@export_range(30, 900) var shield_return_max_frames: int = 240
## A guard faces where the shield comes from: this far (m) behind it along
## its flight.
@export_range(0.0, 5.0) var shield_throw_origin_back: float = 1.5
## Distances (m) at which the returning shield is caught and a dropped one is
## picked up, and how fast a dropped one falls (m/s).
@export_range(0.2, 4.0) var shield_catch_radius: float = 0.9
@export_range(0.2, 4.0) var shield_pickup_radius: float = 1.1
@export_range(1.0, 30.0) var shield_drop_speed: float = 6.0
## Absorbing ward (super2): what a ki blast / a beam stores, the most it
## holds, and the released beam's extra damage per stored thing past the first.
@export_range(1, 10) var ward_blast_value: int = 1
@export_range(1, 10) var ward_beam_value: int = 2
@export_range(1, 20) var ward_max_stored: int = 4
@export_range(0.0, 2.0) var ward_power_per_stored: float = 0.4
## Judgement (ultimate): recoil of whoever struck the stance (frames), the
## warden's invulnerable frames as it answers, and the size (lifetime factor)
## of the frost ring that ends an untouched stance.
@export_range(0, 120) var judgement_recoil_frames: int = 44
@export_range(0, 120) var judgement_invuln_frames: int = 24
@export_range(0.1, 3.0) var judgement_ring_scale: float = 0.6
## Unbound (phase 1): light string startup / recovery speed, frames added to
## the counter guard window, and where the shield is driven in (m to its left).
@export_range(1.0, 2.0) var unbound_attack_speed: float = 1.2
@export_range(0, 20) var unbound_counter_window_bonus: int = 3
@export_range(0.0, 4.0) var unbound_plant_offset: float = 1.1

@export_group("Frost (Warden)")
## Frost gauge of a fighter hit by the `frost` skill's moves
## (MoveData.frost_on_hit): at the cap the next flinch freezes it.
@export_range(10, 1000) var frost_max: int = 100
## Frost taken by striking the raised shield, and the share a guarded frost
## hit gives (guarding never freezes: it stops one point short).
@export_range(0, 200) var frost_on_shield: int = 20
@export_range(0.0, 1.0) var frost_guard_ratio: float = 0.4
## Thaw: after this many frames without new frost, a point every
## `frost_thaw_per_frames`; charging ki melts `frost_charge_thaw` a frame at once.
@export_range(0, 600) var frost_thaw_delay_frames: int = 90
@export_range(1, 60) var frost_thaw_per_frames: int = 4
@export_range(0, 20) var frost_charge_thaw: int = 2
## Walk speed lost at a full gauge (share).
@export_range(0.0, 0.9) var frost_walk_slow: float = 0.3
## Frozen: frames held, frames each mashed button takes off, frames after
## the freeze ends in which no frost sticks (no freeze loops), and the damage of
## the hit that shatters the ice.
@export_range(1, 300) var frozen_frames: int = 80
@export_range(0, 60) var frozen_mash_frames: int = 6
@export_range(0, 1200) var frozen_immune_frames: int = 300
@export_range(1.0, 3.0) var frozen_damage_mult: float = 1.2

@export_group("Veil (Phantom)")
## Veil: a clean hit about to land makes it vanish instead, for this many ki
## bars; then no veil for `veil_cooldown_frames`.
@export_range(0.0, 5.0) var veil_cost_bars: float = 1.5
@export_range(0, 900) var veil_cooldown_frames: int = 240
## Unmasked (phase 1): cheaper veils, but every reappearance takes this many
## frames longer (its shadow is on the floor meanwhile).
@export_range(0.0, 5.0) var unmasked_veil_cost_bars: float = 0.75
@export_range(0, 60) var unmasked_reappear_extra_frames: int = 8
## Illusions: left behind by each teleport while Unmasked, most alive at
## once per phantom (the oldest goes first), lifetime (frames), and frames
## after appearing in which nothing pops them (the swing that was already
## out doesn't).
@export_range(0, 6) var unmasked_illusions: int = 2
@export_range(0, 8) var illusion_max: int = 4
@export_range(10, 1200) var illusion_lifetime_frames: int = 180
@export_range(0, 60) var illusion_solid_frames: int = 10
## Ki bars the phantom gets back when someone pops one.
@export_range(0.0, 2.0) var illusion_pop_ki_bars: float = 0.25
## The second illusion of a teleport stands this far round the target (deg),
## on the side it isn't heading for; with nobody to stand around, this far
## to the side (m).
@export_range(0.0, 180.0) var illusion_fan_deg: float = 100.0
@export_range(0.5, 5.0) var illusion_side_distance: float = 2.0
## Cloak drag (throw): how far it carries you (m) and how high you come out
## (m), and frames of the drag you are both gone for (the rest you hang in
## the air, about to be dropped).
@export_range(0.0, 10.0) var cloak_drag_distance: float = 4.0
@export_range(0.5, 6.0) var cloak_drop_height: float = 2.8
@export_range(1, 60) var cloak_hidden_frames: int = 16
