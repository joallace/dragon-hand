class_name CameraTuning
extends Resource
## Lock-on fighter camera (presentation only). Edit data/tuning/camera.tres.
## Distances in meters, damping values are exponential rates (1/s, higher =
## snappier), durations in seconds.

@export_group("Lens")
@export_range(20.0, 120.0) var fov_split: float = 66.0
@export_range(20.0, 120.0) var fov_single: float = 58.0
@export var near: float = 0.05
@export var far: float = 500.0

@export_group("Framing")
## Distance from the fighter = base + separation * per_meter, clamped.
@export var base_distance: float = 4.0
@export var distance_per_meter: float = 0.16
@export var min_distance: float = 3.8
@export var max_distance: float = 9.0
@export var base_height: float = 1.9
@export var height_per_meter: float = 0.06
@export var max_height: float = 3.4
## Horizontal orbit angle (degrees to the fighter's right) off the
## opponent->fighter line: wider in close melee (BT3 / God Hand style) so
## both fighters and their strikes read cleanly side by side, easing toward
## over-the-shoulder at long range.
@export_range(0.0, 80.0) var side_angle_close_deg: float = 50.0
@export_range(0.0, 80.0) var side_angle_far_deg: float = 22.0
## Separations (m) where side_angle blends from close to far.
@export var side_angle_close_sep: float = 1.5
@export var side_angle_far_sep: float = 8.0
## Height of the look-at point above the ground.
@export var look_height: float = 1.05
## Where the camera looks between fighter (0) and opponent (1).
@export_range(0.0, 1.0) var look_bias: float = 0.48
## Look point never further than this from the fighter.
@export var max_look_ahead: float = 7.0
## An opponent taller than this (m; the Golden Emperor, not the generals) is
## framed whole: per meter over it, the camera backs off and looks higher.
@export var tall_from: float = 2.9
@export var tall_distance_per_meter: float = 1.8
@export var tall_look_per_meter: float = 0.8

@export_group("Free roam")
## Free roam (Fighter.is_free_roaming, toggled by holding TARGET): God Hand
## follow camera (docs/god_hand_reference.md "Camera": ~4 m behind, looking
## just ahead of the fighter, who sits off-centre). Swung out to the fighter's
## right so an enemy standing right in front shows beside them instead of
## behind their back. Behind the facing; position/look smoothing are shared
## with the lock-on framing.
@export var free_roam_distance: float = 4.0
@export var free_roam_height: float = 2.2
## Look point: this far ahead of the fighter, at this height.
@export var free_roam_look_ahead: float = 2.0
@export var free_roam_look_height: float = 1.15
## Horizontal orbit angle (degrees to the fighter's right) behind the facing.
@export_range(0.0, 70.0) var free_roam_side_angle_deg: float = 35.0
## Yaw damping while free roaming: the view swings round after a turning
## fighter (steady lag = turn speed / this; GH's camera trails the turn).
@export var free_roam_yaw_damping: float = 9.0
## With a soft target (Fighter.soft_target), the yaw leans this fraction of
## the way from "behind the facing" to "behind me, toward it" (0 = pure
## facing), so the enemy being hit stays framed.
@export_range(0.0, 1.0) var free_roam_soft_target_yaw_weight: float = 0.3

@export_group("Smoothing")
@export var position_damping: float = 9.0
@export var look_damping: float = 12.0
@export var yaw_damping: float = 7.0
## Caps yaw speed so a cross-up / teleport swings round instead of popping.
@export var max_yaw_speed_deg: float = 600.0

@export_group("Limits")
## Camera stays within arena_radius + this margin (horizontal).
@export var radius_margin: float = 7.0
@export var min_camera_height: float = 0.5

@export_group("Shake (trauma based)")
@export var shake_max_offset: float = 0.3
@export var shake_max_roll_deg: float = 2.5
@export var shake_frequency: float = 24.0
## Trauma lost per second.
@export var trauma_decay: float = 1.8
@export var trauma_hit_light: float = 0.22
@export var trauma_hit_heavy: float = 0.5
## A charge strike's clean hit grows from its move's shake toward this at
## full charge (BT3: smash shake 5 for 0.3 s, full smash 7). A move's own
## MoveData.shake replaces the light / heavy default.
@export var trauma_hit_full_charge: float = 0.6
@export var trauma_hit_blocked: float = 0.1
@export var trauma_guard_break: float = 0.55
@export var trauma_push_off: float = 0.25
@export var trauma_counter_guard: float = 0.3
@export var trauma_throw_break: float = 0.25
@export var trauma_ground_bounce: float = 0.4
@export var trauma_ko: float = 0.85
@export var trauma_ultimate: float = 0.3
@export var trauma_general_land: float = 0.55
## The view of the fighter NOT directly involved gets this fraction.
@export_range(0.0, 1.0) var shake_other_view_scale: float = 0.6

@export_group("Zoom punch")
## FOV delta (degrees, negative = zoom in) on the dodger's perfect dodge.
@export var perfect_dodge_fov_punch: float = -9.0
@export var heavy_hit_fov_punch: float = 2.5
## FOV delta on the countering fighter's view when a counter stance catches a hit.
@export var counter_guard_fov_punch: float = -6.0
@export var fov_recover_damping: float = 5.0

@export_group("Ultimate cinematic")
## Both cameras sweep around the fighter starting the ultimate, then blend back.
@export var ultimate_duration: float = 1.8
## Sweep angle around the user, starting from behind them.
@export var ultimate_orbit_deg: float = 150.0
@export var ultimate_distance: float = 3.4
@export var ultimate_height: float = 1.5
@export var ultimate_look_height: float = 1.2
## Fraction of the duration spent blending in (and again out).
@export_range(0.05, 0.5) var ultimate_blend: float = 0.2

@export_group("General's entrance")
## Every camera goes to the story general while it makes its entrance
## (CoopRun.in_entrance): in front of it, swinging from -orbit/2 to +orbit/2
## around its facing, then back. Shares of the entrance.
@export var entrance_distance: float = 4.2
@export var entrance_height: float = 0.9
@export var entrance_look_height: float = 1.35
@export var entrance_orbit_deg: float = 50.0
@export_range(0.01, 0.5) var entrance_blend_in: float = 0.1
@export_range(0.01, 0.5) var entrance_blend_out: float = 0.12

@export_group("Final boss's changes")
## Every camera goes to him while he takes his next form (BossChange.shot; when:
## the beats in Tuning.boss). Distances in his body heights: whole body, upper
## body, and the ring with everyone thrown back.
@export var change_wide: float = 1.9
@export var change_close: float = 1.5
@export var change_wave: float = 3.0
## The wave of fire is seen from this far off his facing (deg).
@export var change_wave_yaw: float = 52.0
## Frames it stays on the gold once it erupts; and a fighter this close (m) to
## the line from the camera to him isn't drawn.
@export var change_burst_hold: float = 20.0
@export_range(0.0, 5.0) var change_clear_view: float = 1.5
## Swings around him (deg off his facing, + = his right), from..to: the sword
## going in, the Dragon Hand after it, and his landing in gold.
@export var change_blade_yaw: Vector2 = Vector2(-30.0, -10.0)
@export var change_hand_yaw: Vector2 = Vector2(-46.0, -26.0)
@export var change_land_yaw: Vector2 = Vector2(-26.0, 4.0)
## Where it waits before the mountain of gold (m short of where he went in, m
## above it), and how far it creeps closer while nothing moves.
@export var change_gold_back: float = 21.0
@export var change_gold_up: float = 4.0
@export var change_gold_creep: float = 3.0
## Frames of its way back to the fight at the end.
@export var change_blend_out_frames: float = 26.0
@export var trauma_blade_planted: float = 0.7
@export var trauma_fire_wave: float = 0.9
@export var trauma_hoard_dive: float = 0.4
@export var trauma_hoard_rumble: float = 0.55
@export var trauma_hoard_burst: float = 0.9
@export var trauma_hoard_land: float = 1.0
