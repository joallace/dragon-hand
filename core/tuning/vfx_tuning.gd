class_name VfxTuning
extends Resource
## Visual effects (presentation only). Edit data/tuning/vfx.tres.
## Durations in seconds, sizes in meters.

@export_group("Hit sparks")
@export var hit_color: Color = Color(1.0, 0.8, 0.3)
@export var heavy_hit_color: Color = Color(1.0, 0.45, 0.1)
@export var blocked_color: Color = Color(0.35, 0.7, 1.0)
## Blocked hit taken with a ki guard (drains ki).
@export var ki_guard_color: Color = Color(0.4, 1.0, 0.95)
## Diameter (m) of a hit's flash sphere; the other parts scale from it.
@export var hit_flash_size: float = 0.7
@export var heavy_flash_size: float = 1.4
@export var hit_duration: float = 0.18
@export var heavy_duration: float = 0.28
## Debris chunks flying out of a hit: count, speed (m/s), width and length
## (m) at launch (they shrink as they fly), lifetime as a multiple of the
## hit duration (random in this range).
@export var spark_count_light: int = 6
@export var spark_count_heavy: int = 12
@export var spark_speed: float = 4.5
@export var spark_size: float = 0.09
@export var spark_length: float = 0.4
@export var spark_life: Vector2 = Vector2(1.2, 2.0)
## Burst shading: how directly a face must look at the camera to go
## white-hot (0..1; above 1 never). Debris uses spark_core.
@export var burst_core: float = 0.62
@export var spark_core: float = 0.9
## Opacity of the flash sphere (its white core is opaque).
@export var hit_flash_alpha: float = 0.85
## White-hot inner flash: size and life multiples of the flash.
@export var hit_core_scale: float = 0.45
@export var hit_core_life: float = 0.6
## Heavy hits: flat shock ring around the impact (size and life multiples).
@export var hit_ring_scale: float = 2.0
@export var hit_ring_life: float = 1.0
## Shock rings (heavy hits, bounces, KO...) are tori this flat (height / width).
@export var ring_squash: float = 0.5
## Hit bursts are drawn this many m toward the camera (same size on
## screen): out of the victim's body, still behind anyone in front of it.
@export var hit_pull: float = 0.6
## A victim hit again within this many seconds (beam / rush multi-hits)
## gets a smaller burst (hit_repeat_scale), not the whole one again.
@export var hit_repeat_window: float = 0.12
@export var hit_repeat_scale: float = 0.6
## Used when a hit event has no position: fighter origin + this height.
@export var fallback_hit_height: float = 1.2
## Clean hits of a fighter with its own look (CharacterDef.hit_fx) wear its
## body colour (a versus pick, the enemy colour...), this far toward white.
@export_range(0.0, 1.0) var own_hit_lighten: float = 0.5
@export_range(0.0, 1.0) var own_heavy_lighten: float = 0.15
## Clean hits of a CharacterDef.hit_fx &"shock" fighter (Bulk):
## flash size against the shared one, the heavies' flat ring (in flash sizes)
## and how much longer than the flash it lasts, share of the usual debris.
@export var shock_flash_scale: float = 0.85
@export var shock_ring_scale: float = 3.2
@export var shock_ring_life: float = 1.5
@export var shock_spark_share: float = 0.5
## Clean hits of a &"star" fighter (Sprite): a small flash and a few glints
## popping out of it (count light / heavy, size m, how far they fly m, and
## how much longer than the flash they last).
@export var star_flash_scale: float = 0.6
@export var star_count_light: int = 3
@export var star_count_heavy: int = 6
@export var star_size: float = 0.4
@export var star_spread: float = 0.8
@export var star_life: float = 1.6
## Clean hits of a &"slash" fighter (Titan): a small flash and one long cut
## across the target (length m light / heavy, width m, its slant from level in
## degrees at most, and how much longer than the flash it lasts); heavies
## cross it with a second, shorter one.
@export var slash_flash_scale: float = 0.6
@export var slash_length_light: float = 1.5
@export var slash_length_heavy: float = 3.0
@export var slash_width: float = 0.3
@export var slash_slant_deg: float = 50.0
@export var slash_life: float = 1.5
@export var slash_cross_share: float = 0.6

@export_group("Dust")
## Dust puffs kicked up by ground rings, landings and dodges.
@export var dust_color: Color = Color(0.96, 0.92, 0.84, 0.9)
@export var dust_puff_count: int = 7
## Puff size (m) at spawn (random in this range), grown by dust_grow.
@export var dust_puff_size: Vector2 = Vector2(0.35, 0.6)
@export var dust_grow: float = 1.8
@export var dust_duration: float = 0.5
## Distance (m) a ring's puffs travel outward, as a multiple of the ring size.
@export var dust_spread: float = 0.45
## Puffs at the feet when a dodge starts on the ground.
@export var dodge_dust_count: int = 3
@export var dodge_dust_size: float = 0.35
## Puffs along the body when a fighter falls flat (knocked down, KO'd,
## downed): spread over fall_dust_length (m along its facing, centred on
## it: the body lies pivoted at the hips), thrown sideways by
## fall_dust_spread (m). Lengths and puff sizes are before body_scale
## (length by its height, size and spread by its width); the count grows
## with the length.
@export var fall_dust_count: int = 6
@export var fall_dust_size: Vector2 = Vector2(0.4, 0.55)
@export var fall_dust_length: float = 1.5
@export var fall_dust_spread: float = 0.5

@export_group("Perfect dodge")
@export var afterimage_color: Color = Color(0.5, 0.9, 1.0, 0.5)
@export var afterimage_duration: float = 0.45
@export var afterimage_max_meshes: int = 24
@export var dodge_tint_color: Color = Color(0.4, 0.85, 1.0, 0.28)
@export var dodge_tint_duration: float = 0.35

@export_group("Teleport / vanish")
@export var teleport_color: Color = Color(0.85, 0.95, 1.0)
@export var teleport_flash_size: float = 1.4
@export var teleport_duration: float = 0.22
@export var vanish_ring_size: float = 2.2
## Zip streaks flying off a vanish / reappear: count, length (m), speed (m/s).
@export var teleport_streaks: int = 7
@export var teleport_streak_length: float = 1.1
@export var teleport_streak_speed: float = 9.0

@export_group("Guard break / KO / ultimate")
@export var guard_break_color: Color = Color(1.0, 0.6, 0.1)
@export var guard_break_size: float = 2.0
@export var guard_break_duration: float = 0.4
@export var ko_color: Color = Color(1.0, 0.6, 0.25)
@export var ko_size: float = 3.0
@export var ko_duration: float = 0.5
@export var ultimate_color: Color = Color(1.0, 0.9, 0.3)
@export var ultimate_size: float = 4.0
@export var ultimate_duration: float = 0.6
@export var ultimate_tint_color: Color = Color(1.0, 0.85, 0.3, 0.3)
@export var ultimate_tint_duration: float = 0.5

@export_group("Guard reactions / throws / taunt")
## Push-off: the guard repels the attacker (spark + ring at the defender).
@export var push_off_color: Color = Color(0.75, 0.95, 1.0)
@export var push_off_size: float = 1.6
@export var push_off_duration: float = 0.3
## Counter stance catching a hit.
@export var counter_color: Color = Color(1.0, 0.95, 0.5)
@export var counter_size: float = 1.8
@export var counter_duration: float = 0.3
@export var counter_tint_color: Color = Color(1.0, 0.95, 0.5, 0.25)
@export var counter_tint_duration: float = 0.3
## Throw break: both fighters knocked apart.
@export var throw_break_color: Color = Color(1.0, 1.0, 1.0)
@export var throw_break_size: float = 1.5
@export var throw_break_duration: float = 0.25
## Grab connecting.
@export var throw_color: Color = Color(1.0, 0.75, 0.4)
@export var throw_size: float = 0.9
@export var throw_duration: float = 0.2
## Dust ring where a fighter bounces off the floor (height above the feet).
@export var ground_bounce_color: Color = Color(0.85, 0.75, 0.6, 0.8)
@export var ground_bounce_size: float = 2.6
@export var ground_bounce_duration: float = 0.35
@export var ground_bounce_height: float = 0.1
## Small ki burst when a taunt finishes and pays out ki.
@export var taunt_ki_color: Color = Color(0.45, 0.95, 1.0, 0.7)
@export var taunt_ki_size: float = 1.6
@export var taunt_ki_duration: float = 0.4

@export_group("Co-op")
## Enemy appearing at the ring edge (reappear-style flash + ring).
@export var entry_color: Color = Color(1.0, 0.45, 0.35)
@export var entry_size: float = 1.6
@export var entry_duration: float = 0.35
## The story general landing in the ring after its leap.
@export var general_land_color: Color = Color(1.0, 0.72, 0.3)
@export var general_land_size: float = 3.6
@export var general_land_duration: float = 0.5
## Downed / revived bursts on the fighter.
@export var downed_color: Color = Color(1.0, 0.55, 0.2, 0.8)
@export var downed_size: float = 1.4
@export var downed_duration: float = 0.35
@export var revive_color: Color = Color(0.4, 1.0, 0.5, 0.8)
@export var revive_size: float = 2.0
@export var revive_duration: float = 0.45
## A third party breaking a throw / vanish battle.
@export var lock_broken_color: Color = Color(1.0, 1.0, 1.0)
@export var lock_broken_size: float = 1.5
@export var lock_broken_duration: float = 0.3
## KO'd co-op enemies stay solid for this fraction of Tuning.coop.enemy_fade_frames,
## then fade out over the rest.
@export_range(0.0, 1.0) var ko_fade_delay_ratio: float = 0.4

@export_group("Ki blasts")
## Ki energy (blasts, beams) = caster colour lightened by this.
@export var energy_lighten: float = 0.1
## Core / ragged shell radius as multiples of the blast's hitbox radius.
@export var blast_core_scale: float = 0.75
@export var blast_shell_scale: float = 1.35
## Comet tail behind the blast: length and width as multiples of the hitbox radius.
@export var blast_tail_length: float = 6.0
@export var blast_tail_width: float = 2.2
## Spinning glint over the blast (size multiple of the hitbox radius, rad/s).
@export var blast_flare_scale: float = 3.2
@export var blast_flare_spin: float = 7.0
## Shell flame: vertex wobble (m), noise frequency (1/m), stream speed (m/s).
@export var energy_wobble: float = 0.08
@export var energy_freq: float = 3.0
@export var energy_flow_speed: float = 6.0
## Fire ki (CharacterDef.ki_fx &"fire" / &"fire_breath": the dragon
## generals' blasts, beams and beam supers). The flame's body colour,
## `fire_tint_mix` of the way toward the caster's own; its yellow-white heart
## and deep red edge; how fast the flame noise rises (m/s); the comet tail and
## glints over a fire blast / beam.
@export var fire_color: Color = Color(1.0, 0.45, 0.08)
@export_range(0.0, 1.0) var fire_tint_mix: float = 0.2
@export var fire_hot: Color = Color(1.0, 0.94, 0.55)
@export var fire_edge: Color = Color(0.85, 0.2, 0.04)
@export var fire_rise: float = 2.5
@export var fire_tail_color: Color = Color(1.0, 0.55, 0.12, 0.85)
@export var fire_flare_color: Color = Color(1.0, 0.9, 0.5, 0.9)
## Ice ki (CharacterDef.ki_fx &"ice", the Warden): body colour, white heart,
## deep blue edge, noise rise (m/s, slow: it drifts), tail and glints; also
## what frost looks like on a chilled fighter.
@export var ice_color: Color = Color(0.42, 0.8, 1.0)
@export var ice_hot: Color = Color(0.93, 0.99, 1.0)
@export var ice_edge: Color = Color(0.1, 0.35, 0.85)
@export var ice_rise: float = 0.6
@export var ice_tail_color: Color = Color(0.6, 0.88, 1.0, 0.85)
@export var ice_flare_color: Color = Color(0.85, 0.97, 1.0, 0.9)
## Chill on a fighter: glow energy at a full gauge, and frozen solid.
@export_range(0.0, 2.0) var frost_glow: float = 0.55
@export_range(0.0, 3.0) var frozen_glow: float = 1.1
## Judgement: size (m) of each glowing eye. Absorbing ward: size (m) of the
## glow on the shield, empty and full.
@export var judgement_eye_size: float = 0.3
@export var ward_glow_size: Vector2 = Vector2(0.9, 1.9)
## The greatsword's tells (BladeTrail): the blade glows in the colour of the
## dodge that beats the cut, up to blade_glow at the cue to dodge, when a glint
## (size m, frames, turns; at this share of the blade) flares on it.
@export var blade_swing_color: Color = Color(1.0, 0.32, 0.12)
@export var blade_sway_color: Color = Color(0.3, 0.75, 1.0)
@export_range(0.0, 3.0) var blade_glow: float = 0.9
@export var blade_glint_size: float = 1.7
@export var blade_glint_frames: int = 12
@export var blade_glint_spin: float = 2.0
@export_range(0.0, 1.0) var blade_glint_at: float = 0.25
## The arc a cut leaves: seconds it hangs, frames before the hit it starts,
## where along the blade it begins, the height it turns round (share of his),
## and points drawn between two frames.
@export var blade_trail_seconds: float = 0.2
@export var blade_trail_lead_frames: int = 4
@export_range(0.0, 1.0) var blade_trail_from: float = 0.15
@export_range(0.0, 1.0) var blade_trail_hub: float = 0.6
@export_range(1, 16) var blade_trail_steps: int = 6
## The Emperor's greatsword, standing point down in the floor: its grip's
## height (m), how far it leans (deg), and grip to point (m, its model times
## his size).
@export var blade_stand_height: float = 2.3
@export var blade_stand_lean_deg: float = 7.0
@export var blade_length: float = 3.03
## The sword going in: ring size (m) and stone chips.
@export var blade_plant_size: float = 7.0
@export var blade_plant_chips: int = 16
@export var blade_chip_color: Color = Color(0.86, 0.83, 0.78)
## The wave of fire that throws everyone back: its rings' size (m), how long
## they take (s), and the tongues of flame riding the first.
@export var fire_wave_size: float = 34.0
@export var fire_wave_duration: float = 0.75
@export var fire_wave_tongues: int = 26
@export var fire_wave_tongue_size: float = 2.4
## Coins thrown up where he goes into the gold and comes out of it: how many,
## size (m), speed (m/s), gravity (m/s2) and life (s).
@export var hoard_coins_dive: int = 34
@export var hoard_coins_rumble: int = 14
@export var hoard_coins_burst: int = 70
@export var hoard_coin_size: float = 0.42
@export var hoard_coin_speed: float = 15.0
@export var hoard_coin_gravity: float = 22.0
@export var hoard_coin_life: float = 1.5
@export var hoard_color: Color = Color(1.0, 0.78, 0.22)
## The glow under the gold before it erupts, and the eruption's flash (m).
@export var hoard_glow_size: float = 9.0
@export var hoard_burst_size: float = 15.0
@export var hoard_land_size: float = 13.0
## Slip (the Emperor's Dragon Hand): one gold ring round the front of his
## waist per slip left; size, arc radius and height over the waist (m, body
## scale on top), and the angle between two (deg).
@export var slip_ring_color: Color = Color(1.0, 0.8, 0.25, 0.95)
@export var slip_ring_size: float = 0.3
@export var slip_ring_arc: float = 0.55
@export var slip_ring_height: float = 0.12
@export var slip_ring_step_deg: float = 42.0
## Thrown shield spin (turns/s) and trail flare size (m).
@export var shield_spin_turns: float = 2.5
@export var shield_flare_size: float = 1.1
## Belt lasso (Grappler, BeltLash): strap width and thickness and the end
## plate's size (m); twirl overhead: radius and rise (m), turns/s; the loop
## round a caught victim (radius, m); sag of the thrown strap (m).
@export var lasso_strap_width: float = 0.13
@export var lasso_strap_thickness: float = 0.03
@export var lasso_plate_size: float = 0.26
@export var lasso_twirl_radius: float = 0.95
@export var lasso_twirl_lift: float = 0.2
@export var lasso_twirl_turns: float = 4.0
@export var lasso_loop_radius: float = 0.4
@export var lasso_sag: float = 0.08
## Frames before it leaves the waist, frames the throw takes to fly out
## (ending on the first active frame), and the share of a miss's recovery
## before it is back on.
@export var lasso_unbuckle_frames: int = 3
@export var lasso_throw_frames: int = 4
@export_range(0.05, 1.0) var lasso_return_share: float = 0.6
## Rend (Clawer): talon glow from a little frenzy to the cap (the tell: bright
## talons = dodge, don't guard), its size range (m) on each hand, and the
## body glow it adds at the cap.
@export var frenzy_color: Color = Color(0.75, 1.0, 0.3)
@export var frenzy_hot: Color = Color(1.0, 0.35, 0.15)
@export var frenzy_talon_size: Vector2 = Vector2(0.12, 0.42)
@export_range(0.0, 2.0) var frenzy_body_glow: float = 0.55
## Phantom: a glint crosses the real one's mask every `mask_glint_period` s,
## for `mask_glint_time` s, up to `mask_glint_size` m. Illusions don't have it.
@export var mask_glint_color: Color = Color(1.0, 0.92, 0.6, 0.95)
@export_range(0.2, 10.0) var mask_glint_period: float = 1.4
@export_range(0.05, 2.0) var mask_glint_time: float = 0.4
@export_range(0.0, 2.0) var mask_glint_size: float = 0.42
## Smoke and sparks of a Phantom going, and of an illusion popping.
@export var veil_color: Color = Color(0.62, 0.42, 0.85)
## Fire's shell flames lick farther out than ki's (multiple of the shell size).
@export var fire_shell_grow: float = 1.15
## Fire breath (&"fire_breath"): the beam is drawn from the drawn mouth
## (this point in the head joint's space, the dragon body's snout tip), and
## its flame widens from `breath_start_width` of the beam's width at the
## mouth to the full width over the first `breath_widen_length` m.
@export var breath_mouth_offset: Vector3 = Vector3(0.0, 0.14, -0.34)
@export_range(0.05, 1.0) var breath_start_width: float = 0.3
@export var breath_widen_length: float = 3.0
## A breath's hot core is thinner than a beam's (multiple of beam_core_scale):
## mostly flame.
@export_range(0.1, 1.0) var breath_core_scale: float = 0.6
## Muzzle flash where a blast leaves the hand (size m, duration s).
@export var muzzle_size: float = 0.9
@export var muzzle_duration: float = 0.18
## When a blast ends (hit, blocked, clashed, out of range) its visual
## dissipates instead of vanishing: over this many seconds the core breaks
## up and shrinks, the shell swells by this fraction and fades, the tail
## pulls in and the glint flares out.
@export var blast_fade_time: float = 0.25
@export var energy_fade_swell: float = 0.8
## Core shrink by the end of the fade (fraction of its size).
@export var energy_fade_shrink: float = 0.6
## The fading blast keeps this fraction of its flight speed, easing to a stop.
@export var blast_fade_drift: float = 0.15

@export_group("Beams")
## Core / outer flame radius as multiples of the beam radius.
@export var beam_core_scale: float = 0.55
@export var beam_shell_scale: float = 1.05
## Head ball radius as a multiple of the beam radius.
@export var beam_head_scale: float = 1.2
## Glints at the hands and the head (size multiple of the beam radius, rad/s).
@export var beam_flare_scale: float = 5.0
@export var beam_flare_spin: float = 5.0
## Beam flame stream speed (m/s) and wobble (multiple of the beam radius).
@export var beam_flow_speed: float = 14.0
@export var beam_wobble: float = 0.3
## Seconds a beam takes to dissipate when it ends (same look as a blast's
## fade: energy_fade_*); the break-up sweeps from the hands to the head over
## the first beam_fade_sweep of it.
@export var beam_fade_time: float = 0.45
@export_range(0.0, 1.0) var beam_fade_sweep: float = 0.5
## Beam segments across their length while fading: flame swell and core
## thinning (fractions; a long tube swelling like a blast's ball reads as
## two flat bands, so it stays small).
@export var beam_fade_swell: float = 0.25
@export_range(0.0, 1.0) var beam_fade_thin: float = 0.85
## The fading beam is cut into about this many pieces along its length (the
## sweep steps from piece to piece).
@export var beam_fade_pieces: int = 10

@export_group("Ki aura")
## Flame shell around a charging fighter (m, before body_scale): height,
## widest radius (at aura_waist of the height) and radius at the feet.
@export var aura_height: float = 2.5
@export var aura_radius: float = 0.78
@export var aura_base_radius: float = 0.55
@export_range(0.0, 1.0) var aura_waist: float = 0.32
## Aura tint = fighter colour lightened by this; alpha of the shell.
@export var aura_lighten: float = 0.08
@export var aura_alpha: float = 0.9
## Seconds to flare up when the charge starts and to die down after it.
@export var aura_ramp_in: float = 0.12
@export var aura_ramp_out: float = 0.25
## Overshoot of the flare-up (power peaks at 1 + this, then settles).
@export var aura_burst: float = 0.35
## Ki motes rising around the body, and the swirl ring on the ground (m).
@export var aura_mote_count: int = 22
@export var aura_swirl_size: float = 2.4
@export var aura_swirl_spin: float = 1.6
## Ring of dust at the feet when the charge flares up.
@export var aura_ignite_ring: float = 2.6
## The aura breathes with the fighter (AnimTuning charge_breath_*): on the
## in-breath the flames grow by aura_pulse_size of their size and burn
## aura_pulse_power brighter, on the out-breath as much smaller and dimmer.
@export var aura_pulse_size: float = 0.08
@export var aura_pulse_power: float = 0.18

@export_group("Pickups (story coins and health orbs)")
@export var pickup_coin_color: Color = Color(1.0, 0.78, 0.18)
## Coin radius / thickness (m); the coin spins about its upright axis.
@export var pickup_coin_radius: float = 0.2
@export var pickup_coin_thickness: float = 0.05
## Coin size per gold above one: scale = 1 + (value - 1) * this, capped.
@export var pickup_coin_value_scale: float = 0.04
@export var pickup_coin_max_scale: float = 1.8
## Spin speed (turns per second) and glow (emission energy for orbs;
## coins use gold_coin_glow on top of the metallic Gold material).
@export var pickup_spin_turns: float = 1.2
@export var pickup_glow: float = 0.6
@export var pickup_coin_glow: float = 0.06
@export var pickup_orb_color: Color = Color(0.35, 1.0, 0.55)
@export var pickup_orb_radius: float = 0.24
## Orb pulse: scale amplitude and speed (Hz).
@export var pickup_orb_pulse: float = 0.15
@export var pickup_orb_pulse_hz: float = 2.0
## Blink rate (Hz) in the last Tuning.story.pickup_blink_frames.
@export var pickup_blink_hz: float = 8.0

@export_group("Effect pools")
## Pooled effect sprites VfxManager creates at match start (grows on
## demand; a heavy hit takes 2 + spark_count_heavy, a shockwave 1 + dust_puff_count).
@export var fx_pool_prefill: int = 48

@export_group("Material warm-up")
## Frames FxMaterials.warm_up() draws every effect material at match start
## (compiles shaders/pipelines then instead of on the first hit).
@export var material_warmup_frames: int = 3
## Radius (m) of the warm-up meshes: sub-pixel, so they never show.
@export var material_warmup_radius: float = 0.001
## Size (m) of their custom AABB, so frustum culling never skips them.
@export var material_warmup_cull_size: float = 10000.0

@export_group("Fighter look")
## Low-poly model (tools/blender/build_fighter.py); empty or missing = the
## primitive placeholder body.
@export var fighter_model_path: String = "res://assets/models/fighter_brawler.glb"
## Fixed palette slots (FighterModel.Slot); PRIMARY comes from the fighter's
## colour and PRIMARY_DARK is that darkened by primary_dark_amount.
@export var primary_dark_amount: float = 0.45
@export var skin_color: Color = Color(0.93, 0.74, 0.58)
@export var cloth_color: Color = Color(0.16, 0.17, 0.24)
@export var trim_color: Color = Color(0.95, 0.93, 0.86)
@export var hair_color: Color = Color(0.09, 0.07, 0.1)
@export var gold_color: Color = Color(0.95, 0.72, 0.2)
@export var sole_color: Color = Color(0.22, 0.2, 0.2)

@export_group("Gold material")
## Metallic Gold material (story coins and the dragon generals' gold regalia;
## gold_common.gdshaderinc): deep bronze shadows, lustrous gold midtones,
## champagne highlights and crisp specular glints.
@export var gold_shadow_color: Color = Color(0.36, 0.19, 0.03)
@export var gold_highlight_color: Color = Color(1.0, 0.96, 0.76)
## Synthetic metallic environment reflection intensity (keeps gold gleaming
## even in night stages or portraits while preserving dark bronze troughs).
@export var gold_env_strength: float = 0.52
## Grazing-angle champagne-gold Fresnel reflection strength and sharpness.
@export var gold_fresnel_strength: float = 0.42
@export var gold_fresnel_power: float = 3.0
## Direct light metallic base ramp weight and deep bronze shadow floor.
@export var gold_direct_strength: float = 0.42
@export var gold_shade_floor: float = 0.22
## Broad metallic luster sheen lobe (strength and exponent).
@export var gold_sheen_strength: float = 0.48
@export var gold_sheen_power: float = 16.0
## Crisp stylized white-gold specular glint (strength and exponent).
@export var gold_spec_strength: float = 1.15
@export var gold_spec_power: float = 64.0
## Subtle local diagonal brushed-metal sheen across flat low-poly plates.
@export var gold_sheen_band_strength: float = 0.34

@export_group("Fighter look")
## Toon light: N.L above threshold = lit, below = shade_floor of the light;
## softness = half width of the step.
@export var toon_threshold: float = 0.15
@export var toon_softness: float = 0.03
@export var toon_shade_floor: float = 0.35
## Rim light added on silhouettes (fraction of the albedo).
@export var toon_rim_strength: float = 0.35
@export var toon_rim_power: float = 3.0
## Inverted-hull outline (m, before body_scale; 0 = off).
@export var outline_width: float = 0.014
@export var outline_color: Color = Color(0.05, 0.04, 0.08)
## Blob shadow under each fighter: radius (m) on the ground, opacity, and
## how it shrinks/fades with height (scale = 1 / (1 + height * falloff)).
@export var blob_shadow_radius: float = 0.55
@export var blob_shadow_opacity: float = 0.45
@export var blob_shadow_height_falloff: float = 0.35
## Lift above the floor (m) against z-fighting.
@export var blob_shadow_lift: float = 0.02
