class_name AnimTuning
extends Resource
## Fighter body animation feel (presentation only, never read by the sim).
## Edit data/tuning/anim.tres. Spring frequencies in Hz, damping as a ratio
## (1 = critically damped, no overshoot; lower = overshoot and settle),
## angles in degrees, impulses in degrees/second, offsets in meters.

@export_group("Joint springs")
## Every joint chases its target pose with a damped spring (FighterVisual):
## state changes, stance, reactions.
@export var spring_hz: float = 7.5
@export var spring_damping: float = 0.65
## Attack active frames without a track, dodges: snappier, more overshoot.
@export var strike_spring_hz: float = 16.0
@export var strike_spring_damping: float = 0.5
## Following a keyframed move track (MoveTracks): stiff so the keys land on
## their frames; the overshoot is authored in the keys.
@export var track_spring_hz: float = 24.0
@export var track_spring_damping: float = 0.8
## Lying down, getting up, ducking: no overshoot through the floor.
@export var grounded_spring_damping: float = 1.0
## Spring integration step cap (s) and step count cap per rendered frame
## (past it the pose snaps to its target).
@export var max_substep: float = 1.0 / 240.0
@export var max_substeps: int = 24

@export_group("Idle")
## Breathing: chest rises/falls, shoulders lift, body bobs.
@export var breath_hz: float = 0.45
@export var breath_deg: float = 2.0
@export var breath_bob: float = 0.008
## Slow side-to-side weight shift.
@export var weight_shift_hz: float = 0.21
@export var weight_shift_deg: float = 2.5

@export_group("Results screen")
## Length (frames at 60 Hz) of the victory / defeat each fighter plays once
## on the results screen before holding its last pose (StateTracks).
@export var victory_frames: int = 120
@export var defeat_frames: int = 120

@export_group("Walk")
## Arms swing against the legs, the chest counter-twists, the body bobs
## twice per stride.
@export var walk_arm_swing_deg: float = 16.0
@export var walk_torso_twist_deg: float = 6.0
@export var walk_bob: float = 0.025
## Forward/back stride (hip swing) and cycles per second.
@export var walk_stride_deg: float = 25.0
@export var walk_cycle_hz: float = 2.2
## How fast the stride follows a change of walk direction and fades in/out
## when a walk starts/stops (1/s; higher = snappier).
@export var walk_blend_rate: float = 10.0
## Side step (strafing, stance kept toward the target): the leading leg
## steps out lifting its knee, the trailing leg closes in lifting its own;
## both hips spread at most side_step_spread_deg. Cycles per second.
@export var side_step_hz: float = 2.0
@export var side_step_spread_deg: float = 16.0
## Thigh raise of the stepping leg (the knee bends twice that).
@export var side_step_lift_deg: float = 28.0
## Lean into the step (the head stays level by side_step_head_keep of it),
## chest turned slightly toward the travel side.
@export var side_step_lean_deg: float = 7.0
@export var side_step_head_keep: float = 0.7
@export var side_step_twist_deg: float = 8.0
## Guard hands bob against the steps.
@export var side_step_arm_deg: float = 5.0
## The body dips while the feet are apart.
@export var side_step_bob: float = 0.03

@export_group("Turn in place")
## Turning without walking (free roam stick turns, a quick turn, locked-on
## facing catching up): small pivot steps instead of the walk stride. The
## step cycle advances with the angle turned (feet keep up with the body,
## no sliding), at most turn_step_max_hz cycles per second (two steps per
## cycle: the inside foot first).
@export var turn_step_cycle_deg: float = 120.0
@export var turn_step_max_hz: float = 3.2
## Yaw rate (deg/s) that plays the full turn; slower turns scale it down.
## Jumps above turn_snap_deg in one frame (round reset, teleport) are
## ignored. turn_rate_smoothing (1/s) filters the measured rate.
@export var turn_full_rate_deg: float = 160.0
@export var turn_snap_deg: float = 60.0
@export var turn_rate_smoothing: float = 14.0
## Stepping foot: thigh raise (the knee bends twice that, the boot kept
## flat) and how far it opens toward the new heading while lifted.
@export var turn_step_lift_deg: float = 22.0
@export var turn_step_yaw_deg: float = 22.0
## The body leads the turn: waist/chest and head turn toward it (on top of
## any walk), the body dips while a foot is up, the guard hands sway.
@export var turn_torso_lead_deg: float = 14.0
@export var turn_head_lead_deg: float = 16.0
@export var turn_bob: float = 0.02
@export var turn_arm_deg: float = 6.0
## A walk slower than this share of the character's walk speed shrinks its
## stride (and gives the rest to the turn steps), so creeping while
## turning doesn't play a full stride.
@export_range(0.05, 1.0) var walk_full_stride_speed_ratio: float = 0.5

@export_group("Feet")
## After every overlay, each leg's boot is held out of the floor by bending
## the knee and re-aiming the thigh (two-bone IK; the boot keeps its angle),
## whatever the pose, springs and reactions did (FighterVisual.ground_feet).
## Standing still (idle, guard, charge) a boot floating less than this (m,
## rig scale) is also pulled down onto the floor, so both feet plant.
@export var foot_plant_height: float = 0.05

@export_group("Rig")
## Share of a pose's torso twist (Y) given to the chest joint (the rest stays
## on the waist) when the pose doesn't set the chest: the two spring apart,
## so the hips lead and the chest follows through.
@export var chest_twist_share: float = 0.55
## Ankles not set by a pose flatten the boot against the floor (cancel hip +
## knee pitch), at most this far (a raised kick leg pulls the toes back).
@export var ankle_max_deg: float = 40.0
## Wrists trail the forearm (seconds of elbow angular velocity), the fist
## whipping through at the end of a strike.
@export var wrist_lag: float = 0.02
@export var wrist_lag_max_deg: float = 35.0

@export_group("Follow-through")
## The head trails the torso: seconds of torso angular velocity it lags by.
@export var head_lag: float = 0.03
@export var head_lag_max_deg: float = 15.0

@export_group("Hit reactions")
## Unblocked hit taken: the torso and head snap back, arms fling out, the
## chest twists away from the side hit (spring velocity kicks).
@export var hit_torso_impulse: float = 520.0
@export var hit_head_impulse: float = 760.0
@export var hit_arm_impulse: float = 420.0
@export var hit_twist_impulse: float = 380.0
@export var hit_heavy_scale: float = 1.6
## Blocked hit: the same kick, scaled down (guard rocked).
@export var hit_blocked_scale: float = 0.35
## Where the hit landed, from the hit point's height above the victim's
## feet (m, at body scale 1): above head height the head snaps back
## (hitstun), below low height a knee buckles (hitstun_low), between = a
## body blow folding the chest over (hitstun_body).
@export var hit_head_height: float = 1.4
@export var hit_low_height: float = 0.75
## Torso kick per zone, times hit_torso_impulse (negative = folds forward).
@export var hit_body_torso_scale: float = -0.8
@export var hit_low_torso_scale: float = 0.3
## A knocked-down fighter bouncing off the floor: the body and limbs flop.
@export var bounce_torso_impulse: float = 600.0
@export var bounce_limb_impulse: float = 700.0
