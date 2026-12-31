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
## Standing in the fighting stance, the weight rocks between the feet:
## stance_rock (m) each way at stance_rock_hz, the body sinking stance_dip
## (m) into the knees at each end. The lead fist drifts stance_hand_deg
## behind it, the rear one stance_rear_share of that; each lags the rock by
## its own share of a cycle, so the arms never move as a pair. The elbow
## gives back stance_elbow_share of the shoulder's swing.
@export var stance_rock_hz: float = 0.8
@export var stance_rock: float = 0.022
@export var stance_dip: float = 0.014
@export var stance_hand_deg: float = 5.0
@export var stance_rear_share: float = 0.5
@export var stance_elbow_share: float = 1.4
@export var stance_lead_lag: float = 0.12
@export var stance_rear_lag: float = 0.4
## Charging ki the breath heaves: faster (the rate eases between the two at
## charge_breath_blend /s, the cycle never jumps), deeper by
## charge_breath_scale, no weight shift. The ki aura swells on each
## in-breath (VfxTuning aura_pulse_*).
@export var charge_breath_hz: float = 1.4
@export var charge_breath_scale: float = 2.5
@export var charge_breath_blend: float = 4.0
## Hurt idle: on its last health bar (HudHealthBar.is_low_health) an
## idling / walking fighter slumps into FighterVisual's "idle_hurt" pose
## and pants: the breath eases (at charge_breath_blend /s, the cycle never
## jumps) to hurt_breath_hz, hurt_breath_scale deeper, the weight shift
## scaled by hurt_weight_shift_scale. Charging ki still takes over.
@export var hurt_breath_hz: float = 0.95
@export var hurt_breath_scale: float = 1.8
@export var hurt_weight_shift_scale: float = 0.5

@export_group("Landing")
## Coming down on its feet from the air, the body dips and springs back
## (spring velocity kicks, the knees bending through the foot IK): the root
## drops at land_dip_speed (m/s), the torso folds forward and the head
## counters so the eyes stay up, the arms swing down (deg/s). Scaled by the
## drawn fall speed over land_full_speed (m/s), at least land_min_scale.
@export var land_dip_speed: float = 9.0
@export var land_torso_impulse: float = 700.0
@export var land_head_impulse: float = 450.0
@export var land_arm_impulse: float = 500.0
@export var land_full_speed: float = 7.0
@export_range(0.0, 1.0) var land_min_scale: float = 0.35

@export_group("Dodges")
## How the drawn body moves through a dodge (DodgeFlight; the poses are
## its StateTracks track). The sim carries a dodging fighter at one speed
## (FighterTuning backflip_* / sway_*); the drawn body travels its own way
## and meets it where the sim's travel ends.
## Backflip: crouched until backflip_takeoff_frame (the drawn body holds
## its ground), the hips driving back over the last backflip_push_frames;
## then in the air until the sim's travel ends (FighterTuning
## backflip_move_frames: touchdown), the hips rising backflip_height (m,
## times the body's height scale) on a gravity arc that peaks
## backflip_apex_share of the way (past half: a quick hard drop). The body
## turns over the hips, upside down backflip_spin_half of the way, slow off
## the floor and fastest tucked, backflip_spin_ease the curve's power (1 =
## one speed throughout), easing to a stop at touchdown; the drawn travel
## slides on backflip_skid_frames after it. The landing kicks the springs
## like a jump's (Landing), from the arc's fall speed. An air tech
## flips on the same turn and lift curves, over its whole fall.
@export var backflip_takeoff_frame: float = 7.0
@export var backflip_push_frames: float = 3.5
@export var backflip_height: float = 0.8
@export_range(0.05, 0.95) var backflip_apex_share: float = 0.55
@export_range(0.05, 0.95) var backflip_spin_half: float = 0.5
@export_range(1.0, 4.0) var backflip_spin_ease: float = 1.6
@export var backflip_skid_frames: float = 2.0
## Sways: the drawn body goes off at the sim's speed (full at once) and,
## sway_skid_frames before the sim's travel stops dead, eases into the stop,
## at rest that long after it. Neither dodge draws the body ahead of the
## sim, so one stopped short (the ring's edge, a body) is drawn short.
@export var sway_skid_frames: float = 3.0
## A get-up roll to the side is the same sway; the body rises off its back
## into the lunge over its first sway_rise_frames.
@export var sway_rise_frames: float = 6.0
## A dodge cut short (a counter off a perfect dodge, a hit, a rollback
## moving it) leaves the drawn body off the sim's: it eases onto it at this
## rate (1/s) instead of jumping there in one frame.
@export var flight_carry_rate: float = 16.0
## Duck: the drop into the crouch, until FighterTuning duck_chain_from_frame,
## springs at duck_drop_spring_hz / duck_drop_spring_damping (readable drop
## over ~4-5 frames with a slight weight settle, slightly snappier than the
## rise back up on grounded springs: spring_hz, damping 1).
@export var duck_drop_spring_hz: float = 8.5
@export_range(0.1, 1.0) var duck_drop_spring_damping: float = 0.85

@export_group("Results screen")
## Length (frames at 60 Hz) of the victory / defeat each fighter plays once
## on the results screen before holding its last pose (StateTracks).
@export var victory_frames: int = 120
@export var defeat_frames: int = 120

@export_group("Walk")
## The walk cycle (WalkGait): how each character steps is its GaitStyle,
## this one (the Brawler's) with the character's CharacterDef.gait
## overrides on top. The feet step where the drawn body actually travels,
## so every speed, stick tilt and body keeps its feet planted.
@export var gait: GaitStyle = GaitStyle.new()
## How fast the walk turns its lean and heel-toe roll toward a
## new direction of travel (1/s; higher = snappier).
@export var walk_blend_rate: float = 10.0
## How fast the stride axis itself (where the steps are laid out) turns
## toward the travel (1/s). Quicker than walk_blend_rate: an axis lagging a
## turn lays every landing spot off the path, and circling quickly the feet
## sweep round after spots that keep moving.
@export var walk_axis_rate: float = 40.0
## Walking round a curve (circling the opponent, W A S D in turn): the
## travel's heading is smoothed at walk_curve_rate (1/s) and the footfalls
## are laid along the curve it bends, at most walk_curve_max_deg ahead, so
## they land under the body, not on a wider circle outside it.
@export var walk_curve_rate: float = 8.0
@export var walk_curve_max_deg: float = 90.0
## A walk turning this much per cycle (deg) keeps its full stance: the side
## walk's narrow crossover stance is for a straight strafe only, circling
## would otherwise bunch the feet together.
@export var walk_turn_stance_deg: float = 90.0
## How fast the walk fades in at a walk's start and out at its end (1/s).
## The feet start from where they stand and settle back into the stance
## before it fades, so this only hides the boots turning to and from their
## walk angles: quick, but no one-frame pop of the legs.
@export var walk_fade_rate: float = 30.0
## Stopping in IDLE: a planted foot further than this (m) from its spot in
## the stance steps into it before the walk fades.
@export var walk_settle_distance: float = 0.08
## How fast a foot in the air re-aims when its landing spot moves (a turn,
## a change of speed; 1/s): higher follows at once but can jerk the foot,
## lower lands it off its spot.
@export var walk_aim_rate: float = 20.0
## A swing commits to its landing spot as it comes down only while its aim
## is within this many leg lengths of the spot the gait wants now; a turn
## moving the spot further keeps re-aiming it to the end (otherwise it lands
## off to the side of the new direction and the legs splay).
@export var walk_aim_slack: float = 0.1
## A planted foot further than this many leg lengths from its spot under the
## hips (the body turned away from it mid-stance) lifts off at once, a catch
## step, instead of staying down for its whole stance and stretching the leg.
## Steady walks never reach it (tests/walk_gait_test: no early lift-off).
@export var walk_max_reach: float = 0.5
## Walking while turning (free roam's stick held diagonally, circling a
## target): a step lands turned (and placed) ahead for the turn, by at most
## walk_turn_lead_max_deg, and steps shorten so the body turns at most
## walk_stance_turn_max_deg over one planted boot (the knees follow the
## boots: without these they wound up to 65 deg out and 54 in).
@export_range(0.0, 90.0) var walk_turn_lead_max_deg: float = 45.0
@export_range(10.0, 90.0) var walk_stance_turn_max_deg: float = 26.0
## The crossing foot passes behind the other instead of in front once the
## walk goes backward by more than this share of its direction (1 = straight
## back), in front again under the exit share.
@export_range(0.0, 1.0) var walk_cross_back_enter: float = 0.15
@export_range(0.0, 1.0) var walk_cross_back_exit: float = 0.05
## How fast the steps' length follows a walk speeding up (1/s): well over
## walk_speed_smoothing, so the first step is a full one.
@export var walk_pace_rate: float = 30.0
## Walking again with both feet in the air (quick taps): the first one lands
## within this share of a cycle.
@export_range(0.02, 0.5) var walk_resume_land_share: float = 0.16
## Feet out of step (a walk resuming mid-swing), the right foot's cycle runs at most
## walk_rhythm_max_rate faster or slower than the left's, closing
## walk_rhythm_gain times the gap (share of a cycle) per cycle walked.
@export var walk_rhythm_gain: float = 4.0
@export var walk_rhythm_max_rate: float = 0.5
## Smoothing of the measured walking speed (1/s), and the share of the
## character's walk speed under which the walk fades out (stopped, pushing
## against a wall).
@export var walk_speed_smoothing: float = 12.0
@export_range(0.0, 0.5) var walk_min_speed_ratio: float = 0.06
## A drawn move longer than this per sim tick the frame spans (m) is a snap
## (round reset, teleport), not a step.
@export var walk_snap_distance: float = 0.75
## Travel turning more than this (deg) off the walk's axis reverses the walk
## (each foot plays its step backward); a smaller turn swings the axis round,
## so a right-angle change of direction never reverses it.
@export_range(90.0, 180.0) var walk_reverse_deg: float = 107.0
## Shortest settle step (stopping), as a share of a full-speed swing's time.
@export_range(0.1, 1.0) var walk_settle_min_share: float = 0.35
## Side steps: the crossing boot passes at least this far ahead of the
## other (rig units, heel to toe).
@export var side_step_gap: float = 0.05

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
## Pivot steps (WalkGait TURN): standing or creeping, a turn this strong
## (the turn amount, 0..1, less the walk's stride share) takes the legs
## over: the feet plant and step after the body; under turn_gait_exit the
## feet settle back into the stance (or the walk takes over). Below
## turn_gait_enter turn_overlay's light steps above stand in.
@export_range(0.0, 1.0) var turn_gait_enter: float = 0.15
@export_range(0.0, 1.0) var turn_gait_exit: float = 0.05
## A planted foot steps once it is turned this far off its stance angle
## (deg), or this many leg lengths off its spot (drift while turning).
@export var turn_gait_step_deg: float = 30.0
@export var turn_gait_step_legs: float = 0.12
## A turn step's swing, as a share of the character's full-speed walk swing
## (GaitStyle), and its lift, as a share of the walk's (GaitStyle.lift).
@export_range(0.2, 2.0) var turn_gait_swing_share: float = 0.9
@export_range(0.1, 2.0) var turn_gait_lift: float = 0.7
## A turn step lands ahead of the turn (and drift) by what the body does over
## this many swings (at most turn_gait_step_deg / step_legs), so the next
## step waits for the body to pass it.
@export var turn_gait_lead: float = 1.5
## The lead stays under this share of a step (turn_gait_step_deg / legs), so
## a foot just landed is never a whole step off its stance when the turn
## stops.
@export_range(0.0, 1.0) var turn_gait_max_lead: float = 0.6
## A turn step goes to the inside foot (the turn's side) once it is this
## share of a step behind, even if the other is further behind.
@export_range(0.0, 1.0) var turn_gait_inside_lag: float = 0.75
## A turn ending with a boot turned more than this (deg) off its stance
## angle steps it straight (the stop's settle step).
@export var turn_settle_yaw_deg: float = 12.0
## Creeping while turning (slower than this share of the character's walk
## speed) hands the legs over to the turn steps in proportion; walking
## straight keeps the walk at any speed (its steps just get shorter).
@export_range(0.05, 1.0) var walk_full_stride_speed_ratio: float = 0.5

@export_group("Dash run")
## The dash (startup and travel) runs: WalkGait at the character's dash
## speed with its walk GaitStyle turned into a run (GaitStyle.as_dash):
## steps dash_step_scale times its walk step at any speed (so the cadence
## follows the speed: a push-off and a couple of bounding strides), each
## foot planted dash_duty of a cycle (a flight phase between), the swing
## lift_scale times as high, the bob bounce_scale times; the dash pose
## already leans and sweeps the arms back, so the run adds dash_lean_deg of
## lean and arm_swing_scale of its arm swing.
@export var dash_step_scale: float = 1.2
@export_range(0.1, 0.9) var dash_duty: float = 0.3
@export var dash_lift_scale: float = 1.8
@export var dash_bounce_scale: float = 1.5
@export var dash_lean_deg: float = 0.0
@export_range(0.0, 1.0) var dash_arm_swing_scale: float = 0.35
## End lag (WalkGait SKID): the feet step into the braking stance (the
## dash_stop pose's own ankles) and skid, planted feet sliding on with
## this share of the body's travel (0 = stuck, 1 = gliding with the body).
@export_range(0.0, 1.0) var dash_skid_slide: float = 0.7

@export_group("Strike steps")
## Grounded attacks (WalkGait STRIKE): the move's track poses the feet, but
## a boot on the floor stays where it is on the ground while the lunge (or
## the attack's turn to its target) carries the body over it. While the
## move lunges, a foot steps as soon as it is (or will be, by the lunge's
## end) this many leg lengths off where the track puts it, so one step
## covers the lunge; otherwise only once it is strike_hold_legs off (or
## strike_step_deg of yaw): the track's own small drifts are held through
## (play-test 2026-12-10: re-stepping for each read as flicker) and settle
## in IDLE.
@export_range(0.02, 1.0) var strike_step_legs: float = 0.15
@export_range(0.02, 1.0) var strike_hold_legs: float = 0.3
@export_range(1.0, 90.0) var strike_step_deg: float = 30.0
## One strike step's swing (s) for a whole walk step's way (GaitStyle
## step_legs); a shorter way is quicker, but never under
## strike_min_swing_time (s). A foot that lands stays down at least
## strike_min_plant_time (s) before it steps again (even if dragged
## meanwhile: a flick reads worse than a short skid).
@export var strike_swing_time: float = 0.18
@export var strike_min_swing_time: float = 0.11
@export var strike_min_plant_time: float = 0.08
## Its lift, as a share of the walk's (GaitStyle.lift), and the share of
## the swing at each end the boot only rises / sets down, not moving along
## the ground (a quick step-in doesn't scuff the floor).
@export_range(0.1, 2.0) var strike_lift: float = 1.2
@export_range(0.0, 0.45) var strike_lift_first: float = 0.15
## The other foot may lift once a swing is this far along (0..1; under 1
## both feet are up a moment). 1 = one foot at a time (a foot about to be
## dragged still goes).
@export_range(0.0, 1.0) var strike_overlap: float = 1.0
## A step lands where the track's spot will be when the move's lunge ends
## (the body ends over it), at most this many leg lengths ahead of it now.
@export var strike_max_stride_legs: float = 1.6
## And no further than this share of the way the body goes, at its speed now,
## until the foot is down (it brakes meanwhile, or the next hit of a string
## stops it short of the lunge's end), plus, for the front foot, this many
## leg lengths.
@export_range(0.0, 1.0) var strike_travel_share: float = 0.7
@export_range(0.0, 1.0) var strike_lead_legs: float = 0.2
## A boot on the floor further than this many leg lengths off its spot is
## dragged along (a skid: the lunge outran the steps).
@export var strike_max_reach_legs: float = 0.6
## No boot, on the floor or stepping, is further from its hip than the leg
## stretched to this share of its length (or than the track's own pose has
## it): left behind by a fast lunge, the leg trailed out straight past its
## length (play-test 2026-12-25). What a foot comes into the attack with
## past that eases in at strike_reach_rate (1/s).
@export_range(0.8, 1.0) var strike_reach_share: float = 1.0
## The same halfway through a step (the knee folds as the foot comes through).
@export_range(0.7, 1.0) var strike_swing_reach_share: float = 0.92
@export var strike_reach_rate: float = 15.0
## A boot this long (s) from the end of its leg, at the body's speed, pushes
## off without waiting for the other foot's step to land.
@export var strike_push_off_time: float = 0.05
## While the body travels, a boot left behind may trail this many leg
## lengths past its reach: the straight leg draws it up off the floor (the
## toe-off) instead of dragging it flat.
@export_range(0.0, 0.5) var strike_toe_off_legs: float = 0.2
## In a lunge the rear boot pushes off and trails on its toes, the heel up
## at most this far (deg), instead of floating flat over the floor.
@export_range(0.0, 80.0) var strike_toe_drag_deg: float = 50.0
## How fast a step under way re-aims when the lunge ends elsewhere than it
## promised (1/s).
@export var strike_aim_rate: float = 25.0
## The track lifting a foot more than this (m) over the floor (a kick, a
## knee) takes it over: it follows the track, any offset easing out at
## strike_free_rate (1/s).
@export var strike_free_height: float = 0.06
@export var strike_free_rate: float = 20.0
## The pose's hips lower than this many leg lengths over the floor (a deep
## crouch: a sweep, a duck kick) take the feet over the same way: the legs
## go where the track folds them, under the body, sliding in with a low
## lunge (held to the floor, a boot left behind put the leg flat out of the
## back and its catch-up step swung through the crouched body: play-test
## 2026-12-13). (Measured: sweeps 0.37, duck kicks 0.27, other attacks
## 0.9.)
@export_range(0.0, 1.5) var strike_free_hip_legs: float = 0.6
## A foot on the floor due to step whose offset is mostly the track's own
## doing (its spot carried along the floor since the foot was set down: a
## sweep, a low kick skimming the floor), the rest of it (the lunge's
## travel, the track's yaw) at most this share of the track's part, is
## taken over the same way instead (stepping after the track made it step
## over and over: flicker, play-test 2026-12-12), until the track's foot
## has moved under strike_sweep_still_legs_per_s (leg lengths per second)
## for strike_sweep_hold_time (s). (Measured: attacks' own drifts leave a
## rest of 0.76+, sweeps 0.5 or less.)
@export_range(0.0, 2.0) var strike_sweep_rest_share: float = 0.6
@export var strike_sweep_still_legs_per_s: float = 0.5
@export var strike_sweep_hold_time: float = 0.1

@export_group("Strikes")
## Wind-ups (StrikeMotion): a held load pose starts this share short of it
## (toward idle), winds on this share past it (at most windup_coil_max_deg a
## joint), the fists starting windup_stagger of the hold after the waist;
## windup_ease the curve (under 1 = quick at first, never still).
@export_range(0.0, 1.0) var windup_unwound: float = 0.45
@export_range(0.0, 1.0) var windup_coil: float = 0.2
@export var windup_coil_max_deg: float = 14.0
@export_range(0.0, 0.9) var windup_stagger: float = 0.35
@export_range(0.1, 2.0) var windup_ease: float = 0.8
## A load pose with its hips lower than this (m) keeps its kicking leg folded.
@export var windup_crouch_depth: float = 0.4
## Let go, the waist's curve is the track's times strike_lead_ease, the
## fist's times strike_last_ease (all arrive on the contact frame).
@export_range(0.2, 1.0) var strike_lead_ease: float = 0.6
@export_range(1.0, 3.0) var strike_last_ease: float = 1.3
## A strike that connected: held this much on its contact pose instead of
## following through, and springing back this share of the way to its load
## (at most hit_rebound_max_deg a joint).
@export_range(0.0, 1.0) var hit_stop_share: float = 0.85
@export_range(0.0, 0.5) var hit_rebound: float = 0.12
@export var hit_rebound_max_deg: float = 7.0
## One that hit nothing: the limb lingers out (whiff_linger), the body turns
## on by whiff_over_turn of the swing's own turn (at most
## whiff_over_max_deg), leans in and stumbles forward (m), the other arm
## thrown out for balance; light strikes by whiff_light_scale of it.
@export_range(0.0, 1.0) var whiff_linger: float = 0.6
@export_range(0.0, 1.0) var whiff_over_turn: float = 0.35
@export var whiff_over_max_deg: float = 24.0
@export var whiff_lean_deg: float = 16.0
@export_range(0.0, 1.0) var whiff_head_level: float = 0.6
@export var whiff_stumble: float = 0.12
@export var whiff_dip: float = 0.05
@export var whiff_arm_deg: float = 40.0
@export_range(0.0, 1.0) var whiff_light_scale: float = 0.5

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

@export_group("Look at")
## The head turns toward the fighter's aim target (Fighter.aim_target(): the
## soft target in free roam, else the locked target) while it is in control
## (FighterVisual.LOOK_STATES). Eased in and out at look_rate (1/s).
@export var look_rate: float = 8.0
## Most the head (with the chest's share) turns sideways / tilts up or down.
@export var look_max_yaw_deg: float = 70.0
@export var look_max_pitch_deg: float = 25.0
## Farther around than this (a target behind), the head lets go and faces
## ahead again instead of straining at the limit.
@export var look_release_deg: float = 120.0
## Part of the sideways turn the chest takes, the head the rest.
@export_range(0.0, 1.0) var look_chest_share: float = 0.3

@export_group("Hitstop shake")
## A fighter hit with hitstop shakes while frozen (the attacker holds
## still): the drawn body jumps away from the blow, then to the other side
## on every frozen tick, the amplitude (m) fading to nothing by the end of
## the freeze. A blocked hit shakes by hitstop_shake_blocked_scale of it.
@export var hitstop_shake_amplitude: float = 0.04
@export var hitstop_shake_blocked_scale: float = 0.5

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
## Which way the blow travelled (StrikeMotion.BLOWS) turns, rolls and tips
## the hitstun pose, so a jab, a cross, a hook and an uppercut each leave
## their own reel (deg, for a blow straight across / straight up).
@export var blow_torso_yaw_deg: float = 30.0
@export var blow_head_yaw_deg: float = 42.0
@export var blow_roll_deg: float = 14.0
@export var blow_torso_pitch_deg: float = 14.0
@export var blow_head_pitch_deg: float = 26.0
## White flash of a body taking a clean hit: how long (s) and its glow at
## first. Short: it covers the recoil while it lasts.
@export var hit_flash_time: float = 0.05
@export var hit_flash_glow: float = 1.2
## A knocked-down fighter bouncing off the floor: the body and limbs flop.
@export var bounce_torso_impulse: float = 600.0
@export var bounce_limb_impulse: float = 700.0

@export_group("Tail")
## Dragon generals' 5-bone tail (FighterVisual.TAIL_JOINTS): a travelling
## S-wave wiggle (phase-lagged from base to tip) plus inertial follow-through
## from turns, torso twists and hits. Authored tail attacks (MoveTracks.uses_tail)
## fade the wiggle out so keyframes hit their exact targets.
@export var tail_wiggle_hz: float = 0.55
@export var tail_walk_wiggle_hz: float = 1.35
@export var tail_charge_wiggle_hz: float = 1.75
@export var tail_hurt_wiggle_hz: float = 0.32
## Peak wiggle angles (deg) at the tip; scaled from tail_base_gain at tail_1
## up to 1.0 at tail_5, with tail_wave_lag_rad phase delay per segment.
@export var tail_wiggle_yaw_deg: float = 14.0
@export var tail_wiggle_pitch_deg: float = 4.0
@export var tail_wiggle_roll_deg: float = 5.0
@export var tail_wave_lag_rad: float = 0.9
@export_range(0.0, 1.0) var tail_base_gain: float = 0.45
## Amplitude multipliers by state.
@export var tail_walk_amp_scale: float = 1.25
@export var tail_charge_amp_scale: float = 1.3
@export var tail_hurt_amp_scale: float = 0.55
## Residual wiggle during attacks that do NOT author tail keyframes (authored
## tail attacks fade wiggle to 0).
@export_range(0.0, 1.0) var tail_attack_wiggle_scale: float = 0.3
## Pitch adjustments (deg, -X lifts the tail) for dashing, charging and hurt.
@export var tail_dash_lift_deg: float = -12.0
@export var tail_charge_lift_deg: float = -8.0
@export var tail_hurt_droop_deg: float = 5.0
## Blend rate (1/s) for tail wiggle weight, frequency and state lift.
@export var tail_wiggle_blend_rate: float = 14.0
## Inertial follow-through: yaw lag (deg, spread across the chain) at full
## turn rate, torso twist lag (s of torso Y angular velocity), and child
## whip lag (s of parent tail bone angular velocity, like wrist_lag).
@export var tail_turn_lag_deg: float = 22.0
@export var tail_torso_lag: float = 0.035
@export var tail_whip_lag: float = 0.022
@export var tail_whip_lag_max_deg: float = 22.0
## Scale on child whip lag during authored tail attacks (adds tip snap while
## keeping the contact frame accurate).
@export_range(0.0, 1.0) var tail_attack_whip_scale: float = 0.45
## Spring impulses (deg/s) kicked into the tail on hits, landings and bounces.
@export var tail_hit_impulse: float = 480.0
@export var tail_land_impulse: float = 360.0
@export var tail_bounce_impulse: float = 540.0
## Minimum height (m, body space) kept under tail vertices by _ground_tail.
@export var tail_floor_clearance: float = 0.02

@export_group("Ringside leap")
## A story enemy's leap into the ring (EntryLeap), as shares of its ENTERING
## state: off the ground, landed; height of the arc (m).
@export_range(0.0, 1.0) var entry_leap_takeoff: float = 0.25
@export_range(0.0, 1.0) var entry_leap_touchdown: float = 0.85
@export_range(0.0, 10.0) var entry_leap_height: float = 1.5
## Share of the state it crouches for before taking off.
@export_range(0.0, 1.0) var entry_leap_crouch: float = 0.08
## The general's: it stands its ground first, then leaps high and taunts
## until general_taunt_end.
@export_range(0.0, 1.0) var general_leap_takeoff: float = 0.3
@export_range(0.0, 1.0) var general_leap_touchdown: float = 0.46
@export_range(0.0, 10.0) var general_leap_height: float = 2.6
@export_range(0.0, 1.0) var general_taunt_end: float = 0.95

@export_group("Final boss's changes")
## His leap into the mountain of gold and back (BossChange; when: the beats in
## Tuning.boss): height of each arc (m), and frames he goes on under the gold
## before nothing of him is left.
@export_range(0.0, 40.0) var change_leap_height: float = 9.0
@export_range(0.0, 40.0) var change_return_height: float = 12.0
@export_range(1.0, 60.0) var change_bury_frames: float = 9.0
## How far he turns to look at the gold: chest, then head on top (deg).
@export var change_look_yaw: Vector2 = Vector2(38.0, 62.0)
## Frames between two slip rings lighting up as he cracks his knuckles.
@export_range(1, 60) var change_ring_frames: int = 11

@export_group("Ringside crowd")
## Pose updates per second of a fighter waiting outside the ring (each one
## costs about a fighter's animation; web).
@export_range(1.0, 60.0) var spectator_hz: float = 12.0
## The same while it moves (claps, cheers): fast arms need more.
@export_range(1.0, 60.0) var spectator_busy_hz: float = 24.0
## Seconds between the small things one does by itself (leaning in, a clap),
## at random (shortest, longest).
@export var spectator_fidget_gap: Vector2 = Vector2(3.0, 9.0)
## How far one standing turns its head after the nearest player (deg; seated:
## sit_look_max_deg), and how fast it follows (share of the way per second).
@export_range(0.0, 90.0) var spectator_look_deg: float = 55.0
@export_range(0.0, 30.0) var spectator_look_rate: float = 4.0
## Reactions: seconds until the last one starts (they don't move as one),
## seconds between two of a kind, share of the crowd joining a small one (a
## big one takes everybody).
@export_range(0.0, 2.0) var spectator_react_delay: float = 0.35
@export_range(0.0, 10.0) var spectator_react_gap: float = 2.5
@export_range(0.0, 1.0) var spectator_react_share: float = 0.65
## Track lengths (frames): leaning in, clapping, a cheer, on their feet, a groan.
@export_range(1, 600) var crowd_watch_frames: int = 170
@export_range(1, 600) var crowd_clap_frames: int = 110
@export_range(1, 600) var crowd_cheer_frames: int = 95
@export_range(1, 600) var crowd_roar_frames: int = 170
@export_range(1, 600) var crowd_groan_frames: int = 120
## A seated wave's turn to stand: up to this many seconds until each gets
## up, how long getting up takes, how far (m) it slides off the chair.
@export_range(0.0, 10.0) var spectator_rise_stagger: float = 1.2
@export_range(0.05, 3.0) var spectator_rise_time: float = 0.45
@export_range(0.0, 1.0) var spectator_rise_step: float = 0.25
## Their walk to the rope (m/s) and how fast they turn (degrees/s).
@export_range(0.1, 10.0) var spectator_walk_speed: float = 2.4
@export_range(1.0, 1440.0) var spectator_turn_speed: float = 300.0
## Height (m, before body_scale) of the hip joints over what is sat on.
@export_range(0.0, 0.5) var sit_hip_height: float = 0.12
## Furthest a seated one turns to watch the ring (degrees) and the torso's
## share of it.
@export_range(0.0, 120.0) var sit_look_max_deg: float = 80.0
@export_range(0.0, 1.0) var sit_look_torso_share: float = 0.35
## Picking chairs: metres of distance a chair turned right away from the
## ring counts for.
@export_range(0.0, 50.0) var spectator_chair_facing_cost: float = 9.0
## One this close (m) to the line from a camera to what it frames isn't
## drawn in that view.
@export_range(0.0, 5.0) var spectator_clear_view: float = 1.1

@export_group("Throws")
## A thrower's hands go to the victim's body over this long (s) and trail
## after it this long once it is let go.
@export_range(0.01, 1.0) var grip_in_time: float = 0.07
@export_range(0.01, 1.0) var grip_out_time: float = 0.13
## Where they hold it, in its own body (m from the waist, before body_scale):
## to either side, and up its back.
@export var grip_at: Vector2 = Vector2(0.2, 0.12)
