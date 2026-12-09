class_name GaitStyle
extends Resource
## How a character walks (presentation only, never read by the sim): the
## walk cycle WalkGait plays on FighterVisual. Defaults are the Brawler's
## (Tuning.anim.gait); a character overrides single properties through
## CharacterDef.gait (the `gait` key of a tools/generate_moves.gd profile).
##
## Step lengths are in leg lengths (FighterVisual.HIP_HEIGHT x body height),
## so a value means the same stride shape on any body; the cadence follows
## from the character's walk speed: cycles per second = speed / (2 x step).
## Lengths marked "rig units" are meters before body_scale; angles in degrees.

@export_group("Steps")
## One forward step (half a cycle) at full walk speed, in leg lengths.
@export var step_legs: float = 1.05
## Backpedal steps, times the forward step (shorter = quicker).
@export var back_step_scale: float = 0.8
## One sideways step at full walk speed, in leg lengths. Sideways the feet
## alternate like walking forward (a crossover step): the lead foot steps
## out, the trailing one crosses over in front of it, then the lead foot
## uncrosses out again.
@export var side_step_legs: float = 1.0
## Below full speed a step shrinks with (speed / walk speed)^this (0 = same
## step at any speed, 1 = same cadence), but not under min_step_ratio of
## the full step.
@export var slow_step_exp: float = 0.5
@export var min_step_ratio: float = 0.3
## Share of a cycle each foot is planted at full speed (under 0.5 both feet
## leave the floor between steps: a jog), walking back and sideways; a slow
## walk (speed -> 0) blends toward slow_duty (both feet down a while).
@export_range(0.1, 0.9) var duty: float = 0.38
@export_range(0.1, 0.9) var back_duty: float = 0.45
@export_range(0.1, 0.9) var side_duty: float = 0.34
@export_range(0.1, 0.9) var slow_duty: float = 0.6
## Feet apart while walking (centers, rig units), how far behind the hips
## the strides are centered (rig units; push-off reaches further back than
## the landing reaches forward), and the toes turned out.
@export var stance_width: float = 0.34
## Feet apart sideways while walking sideways (centers, rig units): narrower
## than stance_width, so the crossing foot lands past the other one. The
## crossing (trailing) foot also walks a boot length + side_step_gap ahead
## of the other, so the boots pass without touching.
@export var side_stance_width: float = 0.16
## Share of that stagger the crossing foot walks ahead of the stance; the
## other foot takes the rest behind it. Toward half and under, a foot set far
## back tips its shin over the boot (the trouser cuff into the floor).
@export_range(0.0, 1.0) var side_cross_ahead: float = 0.7
@export var stance_back: float = 0.04
@export var toe_out_deg: float = 6.0

@export_group("Feet")
## Swing foot height at full speed (rig units; shorter steps lift less),
## times back_lift_scale backpedaling and side_lift_scale side-stepping.
@export var lift: float = 0.13
@export var back_lift_scale: float = 0.6
@export var side_lift_scale: float = 0.7
## Walking forward the boot lands heel first, toes up heel_strike_deg, and
## pushes off from its toes, heel up toe_off_deg (backpedaling the reverse:
## toes first, heel last). heel_roll / toe_roll = share of the stance spent
## rolling off the heel / onto the toes.
@export var heel_strike_deg: float = 15.0
@export var toe_off_deg: float = 28.0
@export_range(0.0, 0.5) var heel_roll: float = 0.3
@export_range(0.0, 0.5) var toe_roll: float = 0.35

@export_group("Body")
## Hips lowered while walking at full speed (rig units), side-stepping.
@export var crouch: float = 0.08
@export var side_crouch: float = 0.1
## Body bob per step (rig units, up and down from the crouch). sharpness
## over 1 keeps the body up longer and drops it hard at each footfall
## (heavy steps); low_at = when in a foot's stance the body is lowest
## (0 = as the foot lands, 1 = with the foot under the body).
@export var bounce: float = 0.028
@export var bounce_sharpness: float = 1.0
@export_range(0.0, 1.0) var bounce_low_at: float = 1.0
## Weight over the planted foot: the hips shift sideways (rig units) and the
## torso rolls toward it (waddle). Forward and back walks only.
@export var sway: float = 0.015
@export var roll_deg: float = 2.0
## The pelvis turns with the legs (the hip of the leading leg forward), the
## chest twists back against it.
@export var hip_yaw_deg: float = 9.0
@export var twist_deg: float = 8.0
## Walking sideways the pelvis turns toward the crossing foot as it crosses
## over and back as the legs open (the chest stays on the target).
@export var side_hip_yaw_deg: float = 16.0
## Lean into the walk at full speed: forward, back when backpedaling, into
## the side step.
@export var lean_deg: float = 9.0
@export var back_lean_deg: float = 4.0
@export var side_lean_deg: float = 6.0
## Share of the torso's lean, roll and twist the head takes back (eyes on
## the target).
@export_range(0.0, 1.0) var head_keep: float = 0.75

@export_group("Arms")
## Shoulders swing against the legs, elbows pump with them.
@export var arm_swing_deg: float = 14.0
@export var elbow_pump_deg: float = 10.0
## Arm carriage while walking: elbows out (shoulder roll), guard lowered
## (shoulder pitch), guard raised backpedaling.
@export var arm_out_deg: float = 0.0
@export var arm_drop_deg: float = 0.0
@export var back_guard_deg: float = 12.0
@export var back_guard_elbow_deg: float = 6.0
## Guard hands bob against the side steps.
@export var side_arm_deg: float = 6.0


## This walk turned into the character's dash run (Tuning.anim "Dash run"):
## a copy with longer steps at any speed, a short duty (flight phase),
## higher swings and bob, and the lean and arm swing the dash pose leaves.
func as_dash(a: AnimTuning) -> GaitStyle:
	var g: GaitStyle = duplicate()
	g.step_legs = step_legs * a.dash_step_scale
	g.slow_step_exp = 0.0
	g.min_step_ratio = 1.0
	g.duty = a.dash_duty
	g.slow_duty = a.dash_duty
	g.lift = lift * a.dash_lift_scale
	g.bounce = bounce * a.dash_bounce_scale
	g.lean_deg = a.dash_lean_deg
	g.arm_swing_deg = arm_swing_deg * a.dash_arm_swing_scale
	g.elbow_pump_deg = elbow_pump_deg * a.dash_arm_swing_scale
	return g
