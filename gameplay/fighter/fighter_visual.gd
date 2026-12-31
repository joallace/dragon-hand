class_name FighterVisual
extends SmoothedVisual
## Humanoid posed in code: a rig of joint nodes rotated toward named POSES.
## The body is the low-poly model (FighterModel: one rigidly skinned mesh
## whose skeleton copies the rig every frame, toon shaded and outlined), or
## primitive meshes on the joints when the model is unavailable. A blob
## shadow sits under it. Strictly read-only on the Fighter (its parent):
## reads state/pose each frame and listens to its `event` signal for
## flashes. Never touches sim state. Follows the fighter with motion
## smoothing (SmoothedVisual).
##
## Animation: every joint (and the root offset) is a damped spring
## (PoseSprings, feel in Tuning.anim) chasing a target pose, so changes
## carry momentum, overshoot and settle instead of easing to a dead stop.
## Targets: a keyframed track on the move's own timeline for attacks that
## have one (MoveTracks), else the named POSES; idle breathing / weight
## shift are added to the target, turning in place (the body leading the
## turn; WalkGait's pivot steps, turn_overlay's light ones for a slight
## turn) and head follow-through on top.
## Hits taken kick the springs (hit reactions).
## The walk is WalkGait (presentation/fighter): the feet step where the drawn
## body travels (forward jog, backpedal, side skip; each character's
## GaitStyle), leg IK puts the ankles on its footfalls (_walk_legs) and its
## body overlay bobs, sways and swings the arms (_update_walk).
## Last, ground_feet holds each boot out of the floor with a two-bone leg IK
## (and plants both boots standing still), so poses, springs, overlays and
## reactions never sink a foot, whatever leg lengths they add up to.
##
## Rotation convention: limbs hang along -Y; +X rotation swings a limb
## forward (toward -Z = toward the opponent); the torso and head point up,
## so +X tilts them BACK; torso +Y turns the chest left. Angles in degrees.

## A walk footfall: foot `foot` (WalkGait.LEFT / RIGHT) came down
## (WalkGait.foot_down; MatchSfx plays the stage's footstep).
signal footstep(foot: int)

## Dragon tail bones (pelvis -> tail_1 -> ... -> tail_5; keep in sync with
## tools/blender/build_fighter.py TAIL_JOINTS / TAIL_POINTS). Non-dragon
## models simply carry no vertices on these bones.
const TAIL_JOINTS: Array[StringName] = [&"tail_1", &"tail_2", &"tail_3", &"tail_4", &"tail_5"]
const TAIL_PIVOTS: Array[Vector3] = [
	Vector3(0.0, -0.02, 0.12),
	Vector3(0.0, -0.14, 0.24),
	Vector3(0.0, -0.22, 0.20),
	Vector3(0.0, -0.24, 0.14),
	Vector3(0.0, -0.18, 0.16),
]

const JOINTS: Array[StringName] = [
	&"torso", &"chest", &"head", &"sh_l", &"el_l", &"wr_l", &"sh_r", &"el_r", &"wr_r",
	&"hip_l", &"kn_l", &"an_l", &"hip_r", &"kn_r", &"an_r", &"spin",
	&"tail_1", &"tail_2", &"tail_3", &"tail_4", &"tail_5",
]
## Rig layout (m): the chest pivots CHEST_AT above the waist (torso joint),
## the head and shoulders hang off the chest, wrists WRIST_AT below the
## elbow, ankles ANKLE_AT below the knee. At zero chest/wrist/ankle angles
## this is the old single-torso rig exactly (head 0.68, shoulders 0.58 up).
const CHEST_AT := Vector3(0, 0.30, 0)
const HEAD_AT := Vector3(0, 0.38, 0)
const SHOULDER_AT := Vector3(0.29, 0.28, 0)
const UPPER_ARM := 0.32
const WRIST_AT := Vector3(0, -0.22, 0)
const HIP_AT := Vector3(0.12, 0, 0)
const THIGH := 0.46
const ANKLE_AT := Vector3(0, -0.42, 0)
## Hip joints' height above the body's origin (the floor at rest): the leg
## length WalkGait's step lengths are measured in.
const HIP_HEIGHT := 0.95
## Sim ticks after a lunge's first before a still body means it stopped:
## the first tick's travel is drawn one tick late.
const LUNGE_SEEN_TICKS := 1
## The attack's lunge was seen stopping (latched; see _update_walk), and the
## last state frame looked at.
var _lunge_stopped := false
var _lunge_tick := -1
## Leg joints per leg ([0] = left): hip, knee, ankle.
const LEG_JOINTS: Array[Array] = [[&"hip_l", &"kn_l", &"an_l"], [&"hip_r", &"kn_r", &"an_r"]]
## Arm joints per arm ([0] = left): shoulder, elbow, wrist; the wrist to the
## palm (m), the sword arm while the other throws (_keep_sword_clear), and the
## holds with no hands on the victim (_grip_victim).
const ARM_JOINTS: Array[Array] = [[&"sh_l", &"el_l", &"wr_l"], [&"sh_r", &"el_r", &"wr_r"]]
const HAND_REACH := 0.06
const SWORD_ARM_CLEAR := {&"sh_r": Vector3(48, 0, 62), &"el_r": Vector3(24, 0, 0)}
const HANDLESS_HOLDS: Array[StringName] = [&"lasso", &"bite", &"cloak"]
## Spring channel of the body offset (POSES' "root").
const ROOT := &"root"
## States lying on / rising off the floor: no spring overshoot through it.
const GROUNDED_STATES: Array[StringName] = [&"knockdown", &"ko", &"downed", &"out", &"wakeup", &"revive"]
## Where a hit landed on the victim (Tuning.anim hit_head/low_height).
enum HitZone { HEAD, BODY, LOW }
## Hitstun pose per HitZone.
const HITSTUN_POSES: Array[StringName] = [&"hitstun", &"hitstun_body", &"hitstun_low"]
## States whose stance turns into the hurt idle ("idle_hurt", heavier
## breathing) on the fighter's last health bar (HudHealthBar.is_low_health).
const HURT_STATES: Array[StringName] = [&"idle", &"walk"]

## States that breathe and shift their weight (Tuning.anim idle).
const IDLE_STATES: Array[StringName] = [&"idle", &"walk", &"guard"]
## The dash's pose per Fighter.dash_phase (startup, travel, end lag).
const DASH_POSES: Array[StringName] = [&"dash_start", &"dash", &"dash_stop"]
## States that step when the body turns (turn_overlay).
const TURN_STATES: Array[StringName] = [&"idle", &"walk"]
## Standing still: ground_feet also pulls a slightly floating boot down.
const PLANTED_STATES: Array[StringName] = [&"idle", &"guard", &"charge", &"deflect", &"throw"]
## States where the head turns toward the aim target (in control; not
## reeling, lying, flipping or thrown).
const LOOK_STATES: Array[StringName] = [&"idle", &"walk", &"guard", &"charge", &"attack", &"dash"]
## ground_feet: IK passes per leg at most, and the boot height error (m)
## it stops at.
const GROUND_PASSES := 3
const GROUND_EPSILON := 0.0005
## The half of the Phantom's mask that breaks off (build_fighter.py tags it
## as the first armour piece), as a hidden-pieces mask.
const MASK_HALF := 1
## Charge strike glow: emission grows (and whitens) with the charge.
const CHARGE_GLOW_COLOR := Color(1.0, 0.7, 0.2)
const CHARGE_GLOW_FULL_COLOR := Color(1.0, 1.0, 0.85)
const CHARGE_GLOW_ENERGY := 1.6
## How far the belly sphere sits ahead of the torso, in belly radii.
const BELLY_FORWARD := 0.45
## Drawn speed (m/s) over which a shield guard counts as walking.
const SHIELD_STEP_MIN := 0.3
## The Warden's pieces on the model (build_fighter.py PIECE_*): its shield,
## then one crack per crack taken (the last breaks it).
const SHIELD_PIECE_BIT := 1
const SHIELD_CRACK_BITS: Array[int] = [2, 4]
## The Grappler's championship belt on the model (build_fighter.py
## PIECE_BELT), and where its fist holds it, in wrist space (m).
const BELT_PIECE_BIT := 1
const BELT_HAND_AT := Vector3(0.0, -0.08, 0.0)
## Eyes in head space, the shield's middle in forearm space (m).
const EYE_AT := Vector3(0.075, 0.24, -0.2)
const SHIELD_AT := Vector3(-0.2, -0.12, 0.0)
## The greatsword's grip in the right wrist's space (m), blade out along -z:
## in the palm of the hand turned by WEAPON_HAND_TURN.
const WEAPON_GRIP_AT := Vector3(-0.06, -0.14, 0.0)
## The drawn hand's turn about the forearm (deg) while it holds the weapon:
## palm inward, the fingers in a row along the grip and closing over it.
const WEAPON_HAND_TURN := 90.0
## Where its blade starts and ends along it (m from the grip, rig size:
## build_fighter.py build_greatsword).
const BLADE_SPAN := Vector2(0.24, 2.02)
## Ice block: size over the body (width, height share) and how clear it is.
const ICE_BLOCK_RADIUS := 0.62
const ICE_BLOCK_HEIGHT := 1.12
const ICE_BLOCK_ALPHA := 0.4
## Meta on meshes VfxManager.afterimage() must not copy (the blob shadow).
const NO_AFTERIMAGE := &"no_afterimage"

## The plain stand the other poses and tracks were authored over: what a pose
## that leaves out its body or legs means (complete_pose), and what a wind-up
## coils away from (StrikeMotion). Not the fighting stance (&"idle"), so
## restyling that never moves an attack's or taunt's feet.
const NEUTRAL := {
	&"torso": Vector3(-6, -12, 0), &"head": Vector3(4, 12, 0),
	&"sh_l": Vector3(45, 0, -10), &"el_l": Vector3(105, 0, 0),
	&"sh_r": Vector3(35, 0, 10), &"el_r": Vector3(115, 0, 0),
	&"hip_l": Vector3(15, 0, -5), &"kn_l": Vector3(-20, 0, 0),
	&"hip_r": Vector3(-12, 0, 5), &"kn_r": Vector3(-15, 0, 0),
	&"wr_l": Vector3.ZERO, &"wr_r": Vector3.ZERO, &"root": Vector3(0, -0.04, 0),
}
## The joints complete_pose fills from NEUTRAL.
const NEUTRAL_FILL: Array[StringName] = [&"torso", &"head", &"hip_l", &"kn_l", &"hip_r", &"kn_r", &"root"]

## Named poses: joint -> rotation (deg). "root" = body offset (m). Attacks
## are MoveTracks (KEY_POSES); these are states and the get-up strike.
## Missing arms fall back to &"idle"'s guard, the body and legs to NEUTRAL.
const POSES := {
	# Fighting stance, left side leading: the chest bladed away behind the
	# lead shoulder, the lead fist reaching out at eye level, the rear fist
	# cocked by the chin over a tucked elbow, the knees soft on staggered feet.
	&"idle": {
		&"torso": Vector3(-9, -32, 0), &"head": Vector3(5, 30, 0),
		&"sh_l": Vector3(58, 14, -6), &"el_l": Vector3(82, 0, 0),
		&"sh_r": Vector3(38, 14, 6), &"el_r": Vector3(132, 28, 0),
		&"hip_l": Vector3(18, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-14, 0, 6), &"kn_r": Vector3(-14, 0, 0),
		&"wr_l": Vector3.ZERO, &"wr_r": Vector3.ZERO,
		&"spin": Vector3.ZERO, &"root": Vector3(0, -0.055, 0),
		&"tail_1": Vector3.ZERO, &"tail_2": Vector3.ZERO, &"tail_3": Vector3.ZERO,
		&"tail_4": Vector3.ZERO, &"tail_5": Vector3.ZERO,
	},
	# The Emperor's stance (CharacterDef.stance): upright, the greatsword
	# resting on his right shoulder, the left hand loose.
	&"blade_idle": {
		&"torso": Vector3(-2, -16, 0), &"head": Vector3(2, 16, 0),
		&"sh_l": Vector3(12, 0, -16), &"el_l": Vector3(38, 0, 0),
		&"sh_r": Vector3(38, 0, 16), &"el_r": Vector3(112, 0, 0),
		&"hip_l": Vector3(15, 0, -5), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 5), &"kn_r": Vector3(-15, 0, 0),
		&"wr_l": Vector3.ZERO, &"wr_r": Vector3(6, 0, 0),
		&"spin": Vector3.ZERO, &"root": Vector3(0, -0.04, 0),
		&"tail_1": Vector3.ZERO, &"tail_2": Vector3.ZERO, &"tail_3": Vector3.ZERO,
		&"tail_4": Vector3.ZERO, &"tail_5": Vector3.ZERO,
	},
	# Hurt idle (last health bar): slumped forward over bent knees, leaning
	# onto the lead leg, the lead fist dropped to a tired low guard, the rear
	# forearm clutched over the ribs, the head lifted back up to keep the
	# opponent in sight.
	&"idle_hurt": {
		&"torso": Vector3(-22, -24, 7), &"head": Vector3(14, 24, -5),
		&"sh_l": Vector3(22, 0, -14), &"el_l": Vector3(80, 0, 0),
		&"sh_r": Vector3(12, 20, 14), &"el_r": Vector3(112, 48, 0),
		&"hip_l": Vector3(24, 0, -6), &"kn_l": Vector3(-34, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-28, 0, 0),
		&"wr_l": Vector3(0, 0, 15), &"wr_r": Vector3(-20, 0, 0),
		&"spin": Vector3.ZERO, &"root": Vector3(0, -0.07, 0),
	},
	# Get-up strike: pushes off the floor onto both hands, legs tucked...
	&"getup_kick_windup": {&"torso": Vector3(70, 0, 0), &"head": Vector3(-35, 0, 0),
		&"sh_l": Vector3(-40, 0, -15), &"el_l": Vector3(10, 0, 0),
		&"sh_r": Vector3(-40, 0, 15), &"el_r": Vector3(10, 0, 0),
		&"hip_l": Vector3(110, 0, -10), &"kn_l": Vector3(-140, 0, 0),
		&"hip_r": Vector3(110, 0, 10), &"kn_r": Vector3(-140, 0, 0), &"root": Vector3(0, -0.5, 0)},
	# ...then, hands planted, one leg swings out straight and low (capoeira
	# style) while the body spins a full circle (procedural, GETUP_SPIN_DEG).
	&"getup_kick": {&"torso": Vector3(75, 0, -10), &"head": Vector3(-40, 0, 10),
		&"sh_l": Vector3(-45, 0, -10), &"el_l": Vector3(5, 0, 0),
		&"sh_r": Vector3(-45, 0, 10), &"el_r": Vector3(5, 0, 0),
		&"hip_l": Vector3(100, 0, -15), &"kn_l": Vector3(-135, 0, 0),
		&"hip_r": Vector3(10, 0, 80), &"kn_r": Vector3(0, 0, 0), &"root": Vector3(0, -0.5, 0)},
	# Duck low poses (DUCK_POSES, picked by Fighter.duck_variant()), after
	# God Hand's three: a forward hunch behind raised forearms...
	&"duck": {&"torso": Vector3(-50, 0, 0), &"head": Vector3(35, 0, 0),
		&"sh_l": Vector3(110, 0, -15), &"el_l": Vector3(120, 0, 0),
		&"sh_r": Vector3(100, 0, 15), &"el_r": Vector3(125, 0, 0),
		&"hip_l": Vector3(110, 0, 0), &"kn_l": Vector3(-140, 0, 0),
		&"hip_r": Vector3(100, 0, 0), &"kn_r": Vector3(-140, 0, 0), &"root": Vector3(0, -0.666, 0),
		&"tail_1": Vector3(-38, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(32, 0, 0)},
	# ...a deep curl dropping the head and shoulders off to the left...
	&"duck_curl": {&"torso": Vector3(-55, 15, 25), &"head": Vector3(25, 0, 15),
		&"sh_l": Vector3(35, 0, -10), &"el_l": Vector3(135, 0, 0),
		&"sh_r": Vector3(95, 0, 25), &"el_r": Vector3(130, 0, 0),
		&"hip_l": Vector3(100, 0, -15), &"kn_l": Vector3(-145, 0, 0),
		&"hip_r": Vector3(115, 0, 10), &"kn_r": Vector3(-150, 0, 0), &"root": Vector3(0, -0.667, 0),
		&"tail_1": Vector3(-38, -22, 0), &"tail_2": Vector3(-18, -16, 0), &"tail_3": Vector3(-12, -12, 0),
		&"tail_4": Vector3(10, -8, 0), &"tail_5": Vector3(32, -6, 0)},
	# ...and a drop onto wide-spread knees.
	&"duck_wide": {&"torso": Vector3(-45, 0, 0), &"head": Vector3(28, 0, 0),
		&"sh_l": Vector3(40, 0, -30), &"el_l": Vector3(100, 0, 0),
		&"sh_r": Vector3(40, 0, 30), &"el_r": Vector3(100, 0, 0),
		&"hip_l": Vector3(85, 0, -35), &"kn_l": Vector3(-150, 0, 0),
		&"hip_r": Vector3(85, 0, 35), &"kn_r": Vector3(-150, 0, 0), &"root": Vector3(0, -0.608, 0),
		&"tail_1": Vector3(-38, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(32, 0, 0)},
	&"sway_l": {&"torso": Vector3(-5, 0, 30), &"head": Vector3(0, 0, 15), &"root": Vector3(0, -0.04, 0)},
	&"sway_r": {&"torso": Vector3(-5, 0, -30), &"head": Vector3(0, 0, -15), &"root": Vector3(0, -0.04, 0)},
	# Sway start (StateTracks): a low lunge off the line, the head ducked
	# under and over the lead leg (bent, taking the weight), the trailing
	# leg out wide, pushing off (both reach the floor alike; the ankles roll
	# the boots flat).
	&"sway_l_dip": {&"torso": Vector3(-14, 0, 40), &"head": Vector3(6, 0, 20),
		&"sh_l": Vector3(60, 0, -18), &"el_l": Vector3(120, 0, 0), &"sh_r": Vector3(55, 0, 22), &"el_r": Vector3(120, 0, 0),
		&"hip_l": Vector3(48, 0, -20), &"kn_l": Vector3(-76, 0, 0), &"an_l": Vector3(28, 0, 20),
		&"hip_r": Vector3(20, 0, 40), &"kn_r": Vector3(-40, 0, 0), &"an_r": Vector3(20, 0, -40),
		&"root": Vector3(0, -0.237, 0)},
	&"sway_r_dip": {&"torso": Vector3(-14, 0, -40), &"head": Vector3(6, 0, -20),
		&"sh_l": Vector3(55, 0, -22), &"el_l": Vector3(120, 0, 0), &"sh_r": Vector3(60, 0, 18), &"el_r": Vector3(120, 0, 0),
		&"hip_l": Vector3(20, 0, -40), &"kn_l": Vector3(-40, 0, 0), &"an_l": Vector3(20, 0, 40),
		&"hip_r": Vector3(48, 0, 20), &"kn_r": Vector3(-76, 0, 0), &"an_r": Vector3(28, 0, -20),
		&"root": Vector3(0, -0.237, 0)},
	# Backflip (StateTracks; DodgeFlight turns and lifts the body): sinks
	# into a crouch, the arms swung back behind the hips...
	&"backflip_load": {&"torso": Vector3(-26, 0, 0), &"head": Vector3(18, 0, 0),
		&"sh_l": Vector3(-65, 0, -12), &"el_l": Vector3(12, 0, 0), &"sh_r": Vector3(-65, 0, 12), &"el_r": Vector3(12, 0, 0),
		&"hip_l": Vector3(62, 0, -6), &"kn_l": Vector3(-98, 0, 0), &"hip_r": Vector3(58, 0, 6), &"kn_r": Vector3(-94, 0, 0),
		&"root": Vector3(0, -0.32, 0),
		&"tail_1": Vector3(-28, 0, 0), &"tail_2": Vector3(-16, 0, 0), &"tail_3": Vector3(-10, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(28, 0, 0)},
	# ...springs up off the toes, the arms thrown overhead, the chest and
	# head arching back into the turn...
	&"backflip_launch": {&"torso": Vector3(18, 0, 0), &"head": Vector3(22, 0, 0),
		&"sh_l": Vector3(165, 0, -12), &"el_l": Vector3(12, 0, 0), &"sh_r": Vector3(165, 0, 12), &"el_r": Vector3(12, 0, 0),
		&"hip_l": Vector3(-6, 0, -4), &"kn_l": Vector3(-10, 0, 0), &"hip_r": Vector3(-10, 0, 4), &"kn_r": Vector3(-8, 0, 0),
		&"an_l": Vector3(-20, 0, 0), &"an_r": Vector3(-20, 0, 0), &"root": Vector3(0, 0.067, 0),
		&"tail_1": Vector3(12, 0, 0), &"tail_2": Vector3(8, 0, 0), &"tail_3": Vector3(6, 0, 0),
		&"tail_4": Vector3(4, 0, 0), &"tail_5": Vector3(0, 0, 0)},
	# ...tucks tight, the knees pulled to the chest, the hands on the shins...
	&"backflip": {&"torso": Vector3(-28, 0, 0), &"head": Vector3(-6, 0, 0),
		&"sh_l": Vector3(40, 0, -18), &"el_l": Vector3(75, 0, 0), &"sh_r": Vector3(40, 0, 18), &"el_r": Vector3(75, 0, 0),
		&"hip_l": Vector3(128, 0, -10), &"kn_l": Vector3(-138, 0, 0), &"hip_r": Vector3(128, 0, 10),
		&"kn_r": Vector3(-138, 0, 0), &"an_l": Vector3(-18, 0, 0), &"an_r": Vector3(-18, 0, 0),
		&"tail_1": Vector3(-35, 0, 0), &"tail_2": Vector3(-28, 0, 0), &"tail_3": Vector3(-22, 0, 0),
		&"tail_4": Vector3(-12, 0, 0), &"tail_5": Vector3(0, 0, 0)},
	# ...opens out, the legs reaching for the floor (the boots on it at
	# touchdown), the arms out for balance...
	&"backflip_open": {&"torso": Vector3(-12, 0, 0), &"head": Vector3(12, 0, 0),
		&"sh_l": Vector3(85, 0, -40), &"el_l": Vector3(35, 0, 0), &"sh_r": Vector3(85, 0, 40), &"el_r": Vector3(35, 0, 0),
		&"hip_l": Vector3(45, 0, -7), &"kn_l": Vector3(-55, 0, 0), &"hip_r": Vector3(40, 0, 7), &"kn_r": Vector3(-50, 0, 0),
		&"root": Vector3(0, -0.137, 0),
		&"tail_1": Vector3(-22, 0, 0), &"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0),
		&"tail_4": Vector3(8, 0, 0), &"tail_5": Vector3(24, 0, 0)},
	# ...and lands deep, folded over the knees, the arms out in front.
	&"backflip_land": {&"torso": Vector3(-34, 0, 0), &"head": Vector3(24, 0, 0),
		&"sh_l": Vector3(62, 0, -38), &"el_l": Vector3(55, 0, 0), &"sh_r": Vector3(62, 0, 38), &"el_r": Vector3(55, 0, 0),
		&"hip_l": Vector3(72, 0, -8), &"kn_l": Vector3(-112, 0, 0), &"hip_r": Vector3(66, 0, 8), &"kn_r": Vector3(-106, 0, 0),
		&"root": Vector3(0, -0.395, 0),
		&"tail_1": Vector3(-32, 0, 0), &"tail_2": Vector3(-16, 0, 0), &"tail_3": Vector3(-10, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(30, 0, 0)},
	# Standing guards keep the idle stance's feet: blocking never shuffles them.
	&"guard": {&"torso": Vector3(-12, 0, 0), &"sh_l": Vector3(80, 0, -30), &"el_l": Vector3(115, 0, 0),
		&"sh_r": Vector3(80, 0, 30), &"el_r": Vector3(115, 0, 0), &"head": Vector3(4, 0, 0),
		&"hip_l": Vector3(18, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-14, 0, 6), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.055, 0)},
	&"guard_stun": {&"torso": Vector3(10, 0, 0), &"sh_l": Vector3(80, 0, -30), &"el_l": Vector3(115, 0, 0),
		&"sh_r": Vector3(80, 0, 30), &"el_r": Vector3(115, 0, 0),
		&"hip_l": Vector3(18, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-14, 0, 6), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.055, 0)},
	&"guard_break": {&"torso": Vector3(25, 0, 0), &"head": Vector3(20, 0, 0), &"sh_l": Vector3(30, 0, -85),
		&"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(30, 0, 85), &"el_r": Vector3(20, 0, 0)},
	&"charge": {&"torso": Vector3(6, 0, 0), &"head": Vector3(12, 0, 0), &"sh_l": Vector3(10, 0, -45),
		&"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(10, 0, 45), &"el_r": Vector3(30, 0, 0),
		&"hip_l": Vector3(0, 0, -15), &"hip_r": Vector3(0, 0, 15), &"root": Vector3(0, -0.047, 0)},
	# Ki charge start (StateTracks): gathering in before powering up.
	&"charge_gather": {&"torso": Vector3(-20, 0, 0), &"head": Vector3(-8, 0, 0),
		&"sh_l": Vector3(55, 0, 20), &"el_l": Vector3(130, 0, 0), &"sh_r": Vector3(55, 0, -20), &"el_r": Vector3(130, 0, 0),
		&"hip_l": Vector3(20, 0, -12), &"kn_l": Vector3(-35, 0, 0), &"hip_r": Vector3(10, 0, 12), &"kn_r": Vector3(-35, 0, 0),
		&"root": Vector3(0, -0.067, 0)},
	# Hitstun by where the hit landed (FighterVisual hit zone): the head snaps
	# back, a body blow folds the chest over, a low hit buckles a knee.
	&"hitstun": {&"torso": Vector3(18, 0, 0), &"head": Vector3(20, 0, 0), &"sh_l": Vector3(-15, 0, -40),
		&"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(-15, 0, 40), &"el_r": Vector3(30, 0, 0)},
	&"hitstun_body": {&"torso": Vector3(-32, 0, 0), &"head": Vector3(-6, 0, 0),
		&"sh_l": Vector3(35, 0, 10), &"el_l": Vector3(105, 0, 0), &"sh_r": Vector3(35, 0, -10), &"el_r": Vector3(105, 0, 0),
		&"hip_l": Vector3(25, 0, -5), &"kn_l": Vector3(-35, 0, 0), &"hip_r": Vector3(0, 0, 5), &"kn_r": Vector3(-30, 0, 0),
		&"root": Vector3(0, -0.072, 0.04)},
	&"hitstun_low": {&"torso": Vector3(-12, 0, -12), &"head": Vector3(10, 0, 8),
		&"sh_l": Vector3(20, 0, -45), &"el_l": Vector3(50, 0, 0), &"sh_r": Vector3(20, 0, 45), &"el_r": Vector3(50, 0, 0),
		&"hip_l": Vector3(55, 0, -8), &"kn_l": Vector3(-80, 0, 0), &"hip_r": Vector3(-10, 0, 8), &"kn_r": Vector3(-20, 0, 0),
		&"root": Vector3(0, -0.086, 0)},
	&"launched": {&"torso": Vector3(0, 0, 0), &"head": Vector3(15, 0, 0), &"hip_l": Vector3(30, 0, 0),
		&"hip_r": Vector3(15, 0, 0), &"sh_l": Vector3(60, 0, -60), &"sh_r": Vector3(60, 0, 60),
		&"spin": Vector3(40, 0, 0)},
	&"knockdown": {&"spin": Vector3(88, 0, 0), &"root": Vector3(0, -0.715, 0), &"torso": Vector3.ZERO,
		&"head": Vector3.ZERO, &"sh_l": Vector3(196, 0, -20),
		&"sh_r": Vector3(196, 0, 20), &"el_l": Vector3(0, 0, 0), &"el_r": Vector3(0, 0, 0),
		&"hip_l": Vector3(-7, 0, -10), &"hip_r": Vector3(-7, 0, 10), &"kn_l": Vector3(0, 0, 0), &"kn_r": Vector3(0, 0, 0),
		# Out at the right hip, flat on the floor, curling toward the feet.
		&"tail_1": Vector3(8, 121, -83), &"tail_2": Vector3(-18, 10, 8), &"tail_3": Vector3(-13, 10, 15),
		&"tail_4": Vector3(10, 11, 13), &"tail_5": Vector3(37, 12, 10)},
	&"wakeup": {&"torso": Vector3(-30, 0, 0), &"hip_l": Vector3(90, 0, 0), &"kn_l": Vector3(-90, 0, 0),
		&"hip_r": Vector3(-45, 0, 0), &"kn_r": Vector3(-45, 0, 0), &"root": Vector3(0, -0.435, 0),
		&"tail_1": Vector3(-34, 24, 0), &"tail_2": Vector3(-16, 18, 0), &"tail_3": Vector3(-10, 14, 0),
		&"tail_4": Vector3(10, 10, 0), &"tail_5": Vector3(28, 8, 0)},
	&"dash": {&"head": Vector3(20, 0, 0), &"torso": Vector3(-30, 0, 0), &"sh_l": Vector3(-45, 0, -10), &"sh_r": Vector3(-45, 0, 10),
		&"el_l": Vector3(30, 0, 0), &"el_r": Vector3(30, 0, 0)},
	# Dash startup (crouched push-off) and end lag (braking, leaning back).
	&"dash_start": {&"head": Vector3(12, 0, 0), &"torso": Vector3(-20, 0, 0), &"sh_l": Vector3(-20, 0, -15), &"sh_r": Vector3(-20, 0, 15),
		&"el_l": Vector3(45, 0, 0), &"el_r": Vector3(45, 0, 0), &"hip_l": Vector3(40, 0, 0),
		&"kn_l": Vector3(-60, 0, 0), &"hip_r": Vector3(-10, 0, 0), &"kn_r": Vector3(-30, 0, 0),
		&"root": Vector3(0, -0.134, 0)},
	&"dash_stop": {&"torso": Vector3(12, 0, 0), &"head": Vector3(-4, 0, 0), &"sh_l": Vector3(30, 0, -40),
		&"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(30, 0, 40), &"el_r": Vector3(20, 0, 0),
		&"hip_l": Vector3(-30, 0, 0), &"kn_l": Vector3(-20, 0, 0), &"hip_r": Vector3(35, 0, 0),
		&"kn_r": Vector3(-50, 0, 0), &"root": Vector3(0, -0.126, 0)},
	# Ki charge release lag: exhaling, arms dropping out of the charge.
	&"charge_end": {&"torso": Vector3(-10, 0, 0), &"head": Vector3(-8, 0, 0), &"sh_l": Vector3(5, 0, -20),
		&"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(5, 0, 20), &"el_r": Vector3(20, 0, 0),
		&"hip_l": Vector3(0, 0, -10), &"hip_r": Vector3(0, 0, 10), &"root": Vector3(0, -0.039, 0)},
	&"jump": {&"hip_l": Vector3(70, 0, 0), &"kn_l": Vector3(-100, 0, 0), &"hip_r": Vector3(40, 0, 0),
		&"kn_r": Vector3(-80, 0, 0)},
	&"vanish_wait": {&"head": Vector3(0, 40, 0), &"torso": Vector3(-5, 20, 0)},
	# --- guard poses (GUARD state; Fighter.GUARD_POSE_NAMES) -------------------
	&"guard_high": {&"torso": Vector3(-5, 0, 0), &"head": Vector3(10, 0, 0),
		&"sh_l": Vector3(150, 0, 18), &"el_l": Vector3(70, 0, 0),
		&"sh_r": Vector3(150, 0, -18), &"el_r": Vector3(70, 0, 0),
		&"hip_l": Vector3(18, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-14, 0, 6), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.055, 0)},
	&"guard_low": {&"torso": Vector3(-30, 0, 0), &"head": Vector3(18, 0, 0),
		&"sh_l": Vector3(35, 0, 12), &"el_l": Vector3(45, 0, 0),
		&"sh_r": Vector3(35, 0, -12), &"el_r": Vector3(45, 0, 0),
		&"hip_l": Vector3(75, 0, -8), &"kn_l": Vector3(-105, 0, 0),
		&"hip_r": Vector3(40, 0, 8), &"kn_r": Vector3(-95, 0, 0), &"root": Vector3(0, -0.257, 0),
		&"tail_1": Vector3(-24, 0, 0), &"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(28, 0, 0)},
	# Counter stance: leaning in, lead palm out to catch the hit.
	&"counter_guard": {&"torso": Vector3(-15, -20, 0), &"head": Vector3(10, 15, 0),
		&"sh_l": Vector3(95, 0, -10), &"el_l": Vector3(30, 0, 0),
		&"sh_r": Vector3(60, 0, 30), &"el_r": Vector3(120, 0, 0),
		&"hip_l": Vector3(35, 0, 0), &"kn_l": Vector3(-40, 0, 0), &"hip_r": Vector3(-20, 0, 0),
		&"root": Vector3(0, -0.113, 0)},
	# Ki deflect (StateTracks "deflect_l" / "_r", named for the swatting arm):
	# the forearm across the chest meeting the ball, then a backhand whipped
	# up and out, the chest opening after it, the other arm still guarding.
	&"deflect_catch_l": {&"torso": Vector3(-14, -24, 0), &"head": Vector3(4, 18, 0),
		&"sh_l": Vector3(70, -55, 10), &"el_l": Vector3(80, 0, 0), &"wr_l": Vector3(0, 0, 0),
		&"sh_r": Vector3(62, 0, 22), &"el_r": Vector3(125, 0, 0),
		&"hip_l": Vector3(18, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-14, 0, 6), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.055, 0)},
	&"deflect_swat_l": {&"torso": Vector3(2, 16, 0), &"head": Vector3(4, -6, 0),
		&"sh_l": Vector3(100, 0, -52), &"el_l": Vector3(14, 0, 0), &"wr_l": Vector3(-20, 0, 0),
		&"sh_r": Vector3(48, 0, 26), &"el_r": Vector3(125, 0, 0),
		&"hip_l": Vector3(18, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-14, 0, 6), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.055, 0)},
	&"deflect_catch_r": {&"torso": Vector3(-14, 24, 0), &"head": Vector3(4, -18, 0),
		&"sh_r": Vector3(70, 55, -10), &"el_r": Vector3(80, 0, 0), &"wr_r": Vector3(0, 0, 0),
		&"sh_l": Vector3(62, 0, -22), &"el_l": Vector3(125, 0, 0),
		&"hip_l": Vector3(18, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-14, 0, 6), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.055, 0)},
	&"deflect_swat_r": {&"torso": Vector3(2, -16, 0), &"head": Vector3(4, 6, 0),
		&"sh_r": Vector3(100, 0, 52), &"el_r": Vector3(14, 0, 0), &"wr_r": Vector3(-20, 0, 0),
		&"sh_l": Vector3(48, 0, -26), &"el_l": Vector3(125, 0, 0),
		&"hip_l": Vector3(18, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-14, 0, 6), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.055, 0)},
	# Pushed back off a guard / broken throw: rocked back, arms flung.
	&"recoil": {&"torso": Vector3(25, 0, 0), &"head": Vector3(12, 0, 0),
		&"sh_l": Vector3(-10, 0, -50), &"el_l": Vector3(40, 0, 0),
		&"sh_r": Vector3(-10, 0, 50), &"el_r": Vector3(40, 0, 0),
		&"hip_l": Vector3(25, 0, 0), &"kn_l": Vector3(-30, 0, 0), &"hip_r": Vector3(-25, 0, 0),
		&"root": Vector3(0, -0.073, 0)},
	# Boss phase turn: reared back roaring, arms flung wide.
	&"phase_turn": {&"torso": Vector3(22, 0, 0), &"head": Vector3(26, 0, 0),
		&"sh_l": Vector3(20, 0, -72), &"el_l": Vector3(45, 0, 0),
		&"sh_r": Vector3(20, 0, 72), &"el_r": Vector3(45, 0, 0),
		&"hip_l": Vector3(5, 0, -18), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 18), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.07, 0),
		&"tail_1": Vector3(-44, -16, 0), &"tail_2": Vector3(-20, 16, 0), &"tail_3": Vector3(-14, 18, 0),
		&"tail_4": Vector3(8, -14, 0), &"tail_5": Vector3(26, -18, 0)},
	# Furnace vent: hunched over coughing smoke, open to anything.
	&"vent": {&"torso": Vector3(-34, 0, 0), &"head": Vector3(-16, 0, 0),
		&"sh_l": Vector3(40, 0, 10), &"el_l": Vector3(70, 0, 0),
		&"sh_r": Vector3(40, 0, -10), &"el_r": Vector3(70, 0, 0),
		&"hip_l": Vector3(24, 0, -8), &"kn_l": Vector3(-36, 0, 0),
		&"hip_r": Vector3(18, 0, 8), &"kn_r": Vector3(-32, 0, 0), &"root": Vector3(0, -0.085, 0),
		&"tail_1": Vector3(-6, 12, 0), &"tail_2": Vector3(-10, 10, 0), &"tail_3": Vector3(-10, 12, 0),
		&"tail_4": Vector3(8, 10, 0), &"tail_5": Vector3(24, 8, 0)},
	# Warden: guarding behind the raised shield, whatever the height (in place
	# of the guard poses while the shield is on the arm).
	&"guard_shield": {&"torso": Vector3(-10, -18, 0), &"head": Vector3(8, 14, 0),
		&"sh_l": Vector3(48, 0, -4), &"el_l": Vector3(46, 57, 112),
		&"sh_r": Vector3(25, 0, 15), &"el_r": Vector3(110, 0, 0),
		&"hip_l": Vector3(18, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-14, 0, 6), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.055, 0)},
	# Caught in the ice: hunched, arms half up, one knee giving.
	&"frozen": {&"torso": Vector3(-14, 10, 4), &"head": Vector3(-4, -8, 6),
		&"sh_l": Vector3(38, 0, 8), &"el_l": Vector3(110, 0, 0),
		&"sh_r": Vector3(44, 0, -8), &"el_r": Vector3(100, 0, 0),
		&"hip_l": Vector3(24, 0, -8), &"kn_l": Vector3(-36, 0, 0),
		&"hip_r": Vector3(18, 0, 8), &"kn_r": Vector3(-32, 0, 0), &"root": Vector3(0, -0.085, 0)},
	# --- throws ----------------------------------------------------------------
	# THROW state: holding the victim (break window), then the toss.
	&"throw_hold": {&"torso": Vector3(-10, 0, 0), &"sh_l": Vector3(80, 0, 12), &"el_l": Vector3(50, 0, 0),
		&"sh_r": Vector3(80, 0, -12), &"el_r": Vector3(50, 0, 0),
		&"hip_l": Vector3(25, 0, 0), &"kn_l": Vector3(-30, 0, 0), &"hip_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.073, 0)},
	&"throw_toss": {&"torso": Vector3(25, -40, 0), &"head": Vector3(10, -10, 0),
		&"sh_l": Vector3(160, 0, -20), &"el_l": Vector3(10, 0, 0),
		&"sh_r": Vector3(160, 0, 20), &"el_r": Vector3(10, 0, 0),
		&"hip_l": Vector3(-20, 0, 0), &"hip_r": Vector3(25, 0, 0), &"root": Vector3(0, -0.04, 0)},
	# Along a ThrowPath (ThrowTracks): sunk under the load, pressed overhead,
	# flung forward, arched back over the bridge, folded over a slam, the
	# victim held upended off a hop and driven down, and hauled overhead.
	&"throw_dip": {&"torso": Vector3(-24, 0, 0), &"head": Vector3(16, 0, 0),
		&"sh_l": Vector3(58, 0, 8), &"el_l": Vector3(40, 0, 0), &"sh_r": Vector3(58, 0, -8), &"el_r": Vector3(40, 0, 0),
		&"hip_l": Vector3(52, 0, -12), &"kn_l": Vector3(-74, 0, 0),
		&"hip_r": Vector3(14, 0, 12), &"kn_r": Vector3(-62, 0, 0), &"root": Vector3(0, -0.2, 0)},
	&"throw_press": {&"torso": Vector3(14, 0, 0), &"head": Vector3(18, 0, 0),
		&"sh_l": Vector3(168, 0, -8), &"el_l": Vector3(14, 0, 0), &"sh_r": Vector3(168, 0, 8), &"el_r": Vector3(14, 0, 0),
		&"hip_l": Vector3(20, 0, -14), &"kn_l": Vector3(-22, 0, 0),
		&"hip_r": Vector3(-12, 0, 14), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"throw_fling": {&"torso": Vector3(-42, 10, 0), &"head": Vector3(32, 0, 0),
		&"sh_l": Vector3(108, 0, -10), &"el_l": Vector3(6, 0, 0), &"sh_r": Vector3(108, 0, 10), &"el_r": Vector3(6, 0, 0),
		&"hip_l": Vector3(54, 0, -8), &"kn_l": Vector3(-58, 0, 0),
		&"hip_r": Vector3(-30, 0, 8), &"kn_r": Vector3(-24, 0, 0), &"root": Vector3(0, -0.17, -0.06)},
	&"throw_bridge": {&"torso": Vector3(54, 0, 0), &"head": Vector3(38, 0, 0),
		&"sh_l": Vector3(184, 0, -10), &"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(184, 0, 10), &"el_r": Vector3(10, 0, 0),
		&"hip_l": Vector3(26, 0, -16), &"kn_l": Vector3(-68, 0, 0),
		&"hip_r": Vector3(18, 0, 16), &"kn_r": Vector3(-60, 0, 0), &"root": Vector3(0, -0.16, -0.12)},
	&"throw_slam": {&"torso": Vector3(-66, 0, 0), &"head": Vector3(40, 0, 0),
		&"sh_l": Vector3(74, 0, 4), &"el_l": Vector3(8, 0, 0), &"sh_r": Vector3(74, 0, -4), &"el_r": Vector3(8, 0, 0),
		&"hip_l": Vector3(66, 0, -14), &"kn_l": Vector3(-84, 0, 0),
		&"hip_r": Vector3(-6, 0, 14), &"kn_r": Vector3(-62, 0, 0), &"root": Vector3(0, -0.28, 0)},
	&"throw_upend": {&"torso": Vector3(8, 0, 0), &"head": Vector3(12, 0, 0),
		&"sh_l": Vector3(74, 0, 14), &"el_l": Vector3(62, 0, 0), &"sh_r": Vector3(74, 0, -14), &"el_r": Vector3(62, 0, 0),
		&"hip_l": Vector3(44, 0, -14), &"kn_l": Vector3(-70, 0, 0),
		&"hip_r": Vector3(30, 0, 14), &"kn_r": Vector3(-76, 0, 0), &"root": Vector3(0, 0.3, 0)},
	&"throw_drop": {&"torso": Vector3(-14, 0, 0), &"head": Vector3(14, 0, 0),
		&"sh_l": Vector3(56, 0, 14), &"el_l": Vector3(70, 0, 0), &"sh_r": Vector3(56, 0, -14), &"el_r": Vector3(70, 0, 0),
		&"hip_l": Vector3(78, 0, -30), &"kn_l": Vector3(-112, 0, 0),
		&"hip_r": Vector3(78, 0, 30), &"kn_r": Vector3(-112, 0, 0), &"root": Vector3(0, -0.42, 0.05)},
	&"throw_haul": {&"torso": Vector3(-8, 0, 0), &"head": Vector3(8, 0, 0),
		&"sh_l": Vector3(166, 0, -8), &"el_l": Vector3(16, 0, 0), &"sh_r": Vector3(166, 0, 8), &"el_r": Vector3(16, 0, 0),
		&"hip_l": Vector3(26, 0, -8), &"kn_l": Vector3(-34, 0, 0),
		&"hip_r": Vector3(-18, 0, 8), &"kn_r": Vector3(-24, 0, 0), &"root": Vector3(0, -0.075, 0)},
	# Belt lasso: braced on the taut belt, then hauling it in hand to chest.
	&"throw_lasso_taut": {&"torso": Vector3(6, 14, 0), &"head": Vector3(2, -10, 0),
		&"sh_l": Vector3(72, 0, 26), &"el_l": Vector3(38, 0, 0),
		&"sh_r": Vector3(92, 0, -6), &"el_r": Vector3(10, 0, 0),
		&"hip_l": Vector3(34, 0, -8), &"kn_l": Vector3(-40, 0, 0),
		&"hip_r": Vector3(-20, 0, 8), &"kn_r": Vector3(-24, 0, 0), &"root": Vector3(0, -0.1, 0)},
	&"throw_lasso_pull": {&"torso": Vector3(20, -20, 0), &"head": Vector3(-8, 16, 0),
		&"sh_l": Vector3(80, 0, 22), &"el_l": Vector3(30, 0, 0),
		&"sh_r": Vector3(22, 0, 10), &"el_r": Vector3(112, 0, 0),
		&"hip_l": Vector3(40, 0, -8), &"kn_l": Vector3(-44, 0, 0),
		&"hip_r": Vector3(-14, 0, 8), &"kn_r": Vector3(-34, 0, 0), &"root": Vector3(0, -0.11, 0.05)},
	# Iron grip hold poses (arm-lock, carry, giant swing, overhead powerbomb, title match).
	&"throw_armlock": {&"torso": Vector3(-16, -24, 0), &"head": Vector3(8, 18, 0),
		&"sh_l": Vector3(72, 0, 34), &"el_l": Vector3(95, 0, 0),
		&"sh_r": Vector3(86, 0, -28), &"el_r": Vector3(85, 0, 0),
		&"hip_l": Vector3(22, 0, -10), &"kn_l": Vector3(-32, 0, 0),
		&"hip_r": Vector3(-14, 0, 10), &"kn_r": Vector3(-22, 0, 0), &"root": Vector3(0, -0.075, 0)},
	&"throw_carry": {&"torso": Vector3(-24, 0, 0), &"head": Vector3(12, 0, 0),
		&"sh_l": Vector3(115, 0, 20), &"el_l": Vector3(65, 0, 0),
		&"sh_r": Vector3(115, 0, -20), &"el_r": Vector3(65, 0, 0),
		&"hip_l": Vector3(26, 0, -8), &"kn_l": Vector3(-34, 0, 0),
		&"hip_r": Vector3(-18, 0, 8), &"kn_r": Vector3(-24, 0, 0), &"root": Vector3(0, -0.075, 0)},
	&"throw_swing": {&"torso": Vector3(22, 0, 0), &"head": Vector3(10, 0, 0),
		&"sh_l": Vector3(92, 0, 14), &"el_l": Vector3(12, 0, 0),
		&"sh_r": Vector3(92, 0, -14), &"el_r": Vector3(12, 0, 0),
		&"hip_l": Vector3(14, 0, -18), &"kn_l": Vector3(-28, 0, 0),
		&"hip_r": Vector3(14, 0, 18), &"kn_r": Vector3(-28, 0, 0), &"root": Vector3(0, -0.075, 0)},
	&"throw_overhead": {&"torso": Vector3(16, 0, 0), &"head": Vector3(22, 0, 0),
		&"sh_l": Vector3(162, 0, -16), &"el_l": Vector3(18, 0, 0),
		&"sh_r": Vector3(162, 0, 16), &"el_r": Vector3(18, 0, 0),
		&"hip_l": Vector3(10, 0, -16), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(10, 0, 16), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0)},
	# Chest bite: hugging the victim into the maw.
	&"throw_bite": {&"torso": Vector3(-20, 0, 0), &"head": Vector3(26, 0, 0),
		&"sh_l": Vector3(74, 0, 6), &"el_l": Vector3(74, 0, 0),
		&"sh_r": Vector3(74, 0, -6), &"el_r": Vector3(74, 0, 0),
		&"hip_l": Vector3(26, 0, -8), &"kn_l": Vector3(-34, 0, 0),
		&"hip_r": Vector3(-18, 0, 8), &"kn_r": Vector3(-24, 0, 0), &"root": Vector3(0, -0.075, 0)},
	# Golden Emperor down on one knee, a fist on the floor, head hanging.
	&"gilded_kneel": {&"torso": Vector3(-40, 12, 0), &"head": Vector3(-20, 0, 0),
		&"sh_l": Vector3(70, 0, -10), &"el_l": Vector3(70, 0, 0),
		&"sh_r": Vector3(56, 0, 10), &"el_r": Vector3(8, 0, 0),
		&"hip_l": Vector3(84, 0, -8), &"kn_l": Vector3(-88, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-88, 0, 0), &"an_r": Vector3(-60, 0, 0),
		&"root": Vector3(0, -0.38, 0)},
	# The final boss's changes (BossChange). Sword to Dragon Hand: on one knee,
	# hanging on the sword; it over his head, point down; driven in; each fist
	# cracked in the other hand.
	&"change_blade_kneel": {&"torso": Vector3(-30, 10, 0), &"head": Vector3(-24, 0, 0),
		&"sh_l": Vector3(48, 0, -8), &"el_l": Vector3(48, 0, 0),
		&"sh_r": Vector3(118, 0, 4), &"el_r": Vector3(22, 0, 0),
		&"hip_l": Vector3(84, 0, -8), &"kn_l": Vector3(-88, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-88, 0, 0), &"an_r": Vector3(-60, 0, 0),
		&"root": Vector3(0, -0.38, 0)},
	&"change_blade_raise": {&"torso": Vector3(14, 0, 0), &"head": Vector3(10, 0, 0),
		&"sh_l": Vector3(158, 0, 24), &"el_l": Vector3(34, 0, 0), &"sh_r": Vector3(158, 0, -14), &"el_r": Vector3(26, 0, 0),
		&"hip_l": Vector3(16, 0, -10), &"kn_l": Vector3(-14, 0, 0), &"hip_r": Vector3(-16, 0, 10),
		&"kn_r": Vector3(-10, 0, 0), &"root": Vector3(0, -0.03, 0)},
	&"change_blade_drive": {&"torso": Vector3(-30, 0, 0), &"head": Vector3(10, 0, 0),
		&"sh_l": Vector3(112, 0, 30), &"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(118, 0, -8), &"el_r": Vector3(12, 0, 0),
		&"hip_l": Vector3(52, 0, -12), &"kn_l": Vector3(-62, 0, 0), &"hip_r": Vector3(-24, 0, 12),
		&"kn_r": Vector3(-26, 0, 0), &"root": Vector3(0, -0.17, -0.05)},
	&"change_knuckles_l": {&"torso": Vector3(-8, 14, 0), &"head": Vector3(-6, -6, 12),
		&"sh_l": Vector3(36, -48, -26), &"el_l": Vector3(82, 0, 0), &"sh_r": Vector3(30, 40, 24), &"el_r": Vector3(92, 0, 0),
		&"hip_l": Vector3(14, 0, -12), &"kn_l": Vector3(-18, 0, 0), &"hip_r": Vector3(-12, 0, 12),
		&"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"change_knuckles_r": {&"torso": Vector3(-8, -14, 0), &"head": Vector3(-6, 6, -12),
		&"sh_l": Vector3(30, -40, -24), &"el_l": Vector3(92, 0, 0), &"sh_r": Vector3(36, 48, 26), &"el_r": Vector3(82, 0, 0),
		&"hip_l": Vector3(14, 0, -12), &"kn_l": Vector3(-18, 0, 0), &"hip_r": Vector3(-12, 0, 12),
		&"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.04, 0)},
	# To the Golden Emperor: still kneeling, up a little to look at the gold;
	# fists crossed over the chest before the wave of fire; the crouch, the
	# leap, stretched head first; down on a knee and a fist.
	&"change_look": {&"torso": Vector3(-18, 0, 0), &"head": Vector3(10, 0, 0),
		&"sh_l": Vector3(64, 0, -10), &"el_l": Vector3(56, 0, 0), &"sh_r": Vector3(18, 0, 14), &"el_r": Vector3(16, 0, 0),
		&"hip_l": Vector3(84, 0, -8), &"kn_l": Vector3(-88, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-88, 0, 0), &"an_r": Vector3(-60, 0, 0),
		&"root": Vector3(0, -0.38, 0)},
	&"change_wave_load": {&"torso": Vector3(-34, 0, 0), &"head": Vector3(-22, 0, 0),
		&"sh_l": Vector3(66, 0, 34), &"el_l": Vector3(104, 0, 0), &"sh_r": Vector3(66, 0, -34), &"el_r": Vector3(104, 0, 0),
		&"hip_l": Vector3(48, 0, -16), &"kn_l": Vector3(-72, 0, 0), &"hip_r": Vector3(36, 0, 16),
		&"kn_r": Vector3(-72, 0, 0), &"root": Vector3(0, -0.2, 0)},
	&"change_leap_load": {&"torso": Vector3(-42, 0, 0), &"head": Vector3(36, 0, 0),
		&"sh_l": Vector3(-52, 0, -16), &"el_l": Vector3(16, 0, 0), &"sh_r": Vector3(-52, 0, 16), &"el_r": Vector3(16, 0, 0),
		&"hip_l": Vector3(78, 0, -10), &"kn_l": Vector3(-104, 0, 0), &"hip_r": Vector3(48, 0, 10),
		&"kn_r": Vector3(-104, 0, 0), &"root": Vector3(0, -0.33, 0)},
	&"change_leap": {&"torso": Vector3(8, 0, 0), &"head": Vector3(12, 0, 0),
		&"sh_l": Vector3(146, 0, -20), &"el_l": Vector3(18, 0, 0), &"sh_r": Vector3(146, 0, 20), &"el_r": Vector3(18, 0, 0),
		&"hip_l": Vector3(46, 0, -4), &"kn_l": Vector3(-70, 0, 0), &"hip_r": Vector3(-16, 0, 4), &"kn_r": Vector3(-24, 0, 0)},
	&"change_dive": {&"torso": Vector3(4, 0, 0), &"head": Vector3(18, 0, 0),
		&"sh_l": Vector3(172, 0, 6), &"el_l": Vector3(6, 0, 0), &"sh_r": Vector3(172, 0, -6), &"el_r": Vector3(6, 0, 0),
		&"hip_l": Vector3(-6, 0, -3), &"kn_l": Vector3(-14, 0, 0), &"hip_r": Vector3(-12, 0, 3), &"kn_r": Vector3(-22, 0, 0)},
	&"change_land": {&"torso": Vector3(-46, 10, 0), &"head": Vector3(26, 0, 0),
		&"sh_l": Vector3(-28, 0, -44), &"el_l": Vector3(24, 0, 0), &"sh_r": Vector3(62, 0, 6), &"el_r": Vector3(4, 0, 0),
		&"hip_l": Vector3(88, 0, -14), &"kn_l": Vector3(-92, 0, 0),
		&"hip_r": Vector3(-4, 0, 12), &"kn_r": Vector3(-90, 0, 0), &"an_r": Vector3(-60, 0, 0),
		&"root": Vector3(0, -0.39, 0)},
	# Held by a thrower: lifted, limp.
	&"thrown": {&"torso": Vector3(15, 0, 10), &"head": Vector3(30, 0, 0),
		&"sh_l": Vector3(10, 0, -25), &"el_l": Vector3(10, 0, 0),
		&"sh_r": Vector3(10, 0, 25), &"el_r": Vector3(15, 0, 0),
		&"hip_l": Vector3(10, 0, 0), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(-5, 0, 0), &"kn_r": Vector3(-10, 0, 0), &"root": Vector3(0, 0.15, 0)},
	# --- taunts (StateTracks: one track per character) --------------------------
	# Brawler (also any character without a taunt of its own): leaning back,
	# hand on hip, beckoning twice, then a knuckle crack and a neck roll.
	&"taunt": {&"torso": Vector3(10, -20, 0), &"head": Vector3(-10, 15, 0),
		&"sh_l": Vector3(15, 0, -40), &"el_l": Vector3(100, 0, 0),
		&"sh_r": Vector3(85, 0, 10), &"el_r": Vector3(35, 0, 0),
		&"hip_l": Vector3(5, 0, -10), &"hip_r": Vector3(-5, 0, 10)},
	&"taunt_beckon": {&"torso": Vector3(13, -20, 0), &"head": Vector3(-4, 15, 0),
		&"sh_l": Vector3(15, 0, -40), &"el_l": Vector3(100, 0, 0),
		&"sh_r": Vector3(75, 0, 5), &"el_r": Vector3(115, 0, 0),
		&"hip_l": Vector3(5, 0, -10), &"hip_r": Vector3(-5, 0, 10)},
	&"taunt_crack": {&"torso": Vector3(-8, 0, 0), &"head": Vector3(-12, 0, 0),
		&"sh_l": Vector3(65, 0, 25), &"el_l": Vector3(120, 0, 0),
		&"sh_r": Vector3(65, 0, -25), &"el_r": Vector3(120, 0, 0),
		&"hip_l": Vector3(15, 0, -5), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 5), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_crack_push": {&"torso": Vector3(-4, 0, 0), &"head": Vector3(-4, 0, 0),
		&"sh_l": Vector3(88, 0, 14), &"el_l": Vector3(35, 0, 0),
		&"sh_r": Vector3(88, 0, -14), &"el_r": Vector3(35, 0, 0),
		&"hip_l": Vector3(15, 0, -5), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 5), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_neck_roll": {&"torso": Vector3(-4, -10, -6), &"head": Vector3(6, 10, 28),
		&"sh_l": Vector3(40, 0, -15), &"el_l": Vector3(105, 0, 0),
		&"sh_r": Vector3(30, 0, 15), &"el_r": Vector3(110, 0, 0)},
	# Titan: arms crossed, chest out, looking down its nose; scoffs aside,
	# then draws a thumb across its throat.
	&"taunt_titan_cross": {&"torso": Vector3(10, 0, 0), &"head": Vector3(14, 0, 0),
		&"sh_l": Vector3(35, -55, -30), &"el_l": Vector3(85, 0, 0),
		&"sh_r": Vector3(38, 55, 30), &"el_r": Vector3(80, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_titan_scoff": {&"torso": Vector3(12, 15, 0), &"head": Vector3(18, -40, 6),
		&"sh_l": Vector3(35, -55, -30), &"el_l": Vector3(85, 0, 0),
		&"sh_r": Vector3(38, 55, 30), &"el_r": Vector3(80, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_titan_slit_load": {&"torso": Vector3(6, 15, 0), &"head": Vector3(10, 0, 0),
		&"sh_l": Vector3(20, 0, -25), &"el_l": Vector3(60, 0, 0),
		&"sh_r": Vector3(72, 45, 35), &"el_r": Vector3(112, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_titan_slit": {&"torso": Vector3(6, -25, 0), &"head": Vector3(16, 0, 0),
		&"sh_l": Vector3(20, 0, -25), &"el_l": Vector3(60, 0, 0),
		&"sh_r": Vector3(85, 0, 50), &"el_r": Vector3(15, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	# Bulk: belly slaps on a wide stance, chest pounding, a double-biceps roar.
	&"taunt_bulk_wide": {&"torso": Vector3(18, 0, 0), &"head": Vector3(10, 0, 0),
		&"sh_l": Vector3(25, 0, -65), &"el_l": Vector3(55, 0, 0),
		&"sh_r": Vector3(25, 0, 65), &"el_r": Vector3(55, 0, 0),
		&"hip_l": Vector3(8, 0, -14), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 14), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.052, 0)},
	&"taunt_bulk_slap": {&"torso": Vector3(10, 0, 0), &"head": Vector3(-6, 0, 0),
		&"sh_l": Vector3(35, 0, 8), &"el_l": Vector3(65, 0, 0),
		&"sh_r": Vector3(35, 0, -8), &"el_r": Vector3(65, 0, 0),
		&"hip_l": Vector3(14, 0, -14), &"kn_l": Vector3(-38, 0, 0),
		&"hip_r": Vector3(14, 0, 14), &"kn_r": Vector3(-38, 0, 0), &"root": Vector3(0, -0.078, 0)},
	&"taunt_bulk_pound_l": {&"torso": Vector3(14, 10, 0), &"head": Vector3(22, 0, 0),
		&"sh_l": Vector3(45, -55, 0), &"el_l": Vector3(120, 0, 0),
		&"sh_r": Vector3(-15, 0, 30), &"el_r": Vector3(100, 0, 0),
		&"hip_l": Vector3(8, 0, -14), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 14), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.052, 0)},
	&"taunt_bulk_pound_r": {&"torso": Vector3(14, -10, 0), &"head": Vector3(22, 0, 0),
		&"sh_l": Vector3(-15, 0, -30), &"el_l": Vector3(100, 0, 0),
		&"sh_r": Vector3(45, 55, 0), &"el_r": Vector3(120, 0, 0),
		&"hip_l": Vector3(8, 0, -14), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 14), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.052, 0)},
	&"taunt_bulk_roar": {&"torso": Vector3(22, 0, 0), &"head": Vector3(32, 0, 0),
		&"sh_l": Vector3(60, 0, -75), &"el_l": Vector3(105, 0, 0),
		&"sh_r": Vector3(60, 0, 75), &"el_r": Vector3(105, 0, 0),
		&"hip_l": Vector3(8, 0, -16), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 16), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.057, 0)},
	# Sprite: two quick hops, a hands-behind-the-head sway, a cheeky point.
	&"taunt_sprite_load": {&"torso": Vector3(-10, 0, 0), &"head": Vector3(6, 0, 0),
		&"sh_l": Vector3(-25, 0, -15), &"el_l": Vector3(40, 0, 0),
		&"sh_r": Vector3(-25, 0, 15), &"el_r": Vector3(40, 0, 0),
		&"hip_l": Vector3(35, 0, -5), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(30, 0, 5), &"kn_r": Vector3(-55, 0, 0), &"root": Vector3(0, -0.124, 0)},
	# Off the floor (TAUNT_AIRBORNE: no floor check).
	&"taunt_sprite_hop": {&"torso": Vector3(-4, 0, 0), &"head": Vector3(8, 0, 0),
		&"sh_l": Vector3(40, 0, -35), &"el_l": Vector3(70, 0, 0),
		&"sh_r": Vector3(40, 0, 35), &"el_r": Vector3(70, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-45, 0, 0),
		&"hip_r": Vector3(10, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, 0.14, 0)},
	&"taunt_sprite_lounge_l": {&"torso": Vector3(12, 0, 12), &"head": Vector3(6, 0, -10),
		&"sh_l": Vector3(160, 0, -35), &"el_l": Vector3(130, 0, 0),
		&"sh_r": Vector3(160, 0, 35), &"el_r": Vector3(130, 0, 0),
		&"hip_l": Vector3(0, 0, -6), &"kn_l": Vector3(0, 0, 0),
		&"hip_r": Vector3(25, 0, 10), &"kn_r": Vector3(-50, 0, 0), &"root": Vector3(0, -0.023, 0)},
	&"taunt_sprite_lounge_r": {&"torso": Vector3(12, 0, -12), &"head": Vector3(6, 0, 10),
		&"sh_l": Vector3(160, 0, -35), &"el_l": Vector3(130, 0, 0),
		&"sh_r": Vector3(160, 0, 35), &"el_r": Vector3(130, 0, 0),
		&"hip_l": Vector3(25, 0, -10), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(0, 0, 6), &"kn_r": Vector3(0, 0, 0), &"root": Vector3(0, -0.023, 0)},
	&"taunt_sprite_point": {&"torso": Vector3(2, 25, 0), &"head": Vector3(8, -20, 12),
		&"sh_l": Vector3(15, 0, -40), &"el_l": Vector3(100, 0, 0),
		&"sh_r": Vector3(90, 0, 0), &"el_r": Vector3(0, 0, 0)},
	# The story generals' (they also play them on their entrance). Grappler,
	# the showman: a hand cupped to the ear for the crowd, the belt slapped
	# twice, arms thrown wide.
	&"taunt_grappler_ear": {&"torso": Vector3(4, 25, 8), &"head": Vector3(6, 10, 12),
		&"sh_l": Vector3(25, 0, -55), &"el_l": Vector3(40, 0, 0),
		&"sh_r": Vector3(110, 0, 50), &"el_r": Vector3(135, 0, 0),
		&"hip_l": Vector3(8, 0, -14), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 14), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.052, 0)},
	&"taunt_grappler_belt_open": {&"torso": Vector3(8, 0, 0), &"head": Vector3(6, 0, 0),
		&"sh_l": Vector3(20, 0, -65), &"el_l": Vector3(60, 0, 0),
		&"sh_r": Vector3(20, 0, 65), &"el_r": Vector3(60, 0, 0),
		&"hip_l": Vector3(8, 0, -14), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 14), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.052, 0)},
	&"taunt_grappler_belt": {&"torso": Vector3(16, 0, 0), &"head": Vector3(-4, 0, 0),
		&"sh_l": Vector3(-14, -55, -22), &"el_l": Vector3(50, 0, 0),
		&"sh_r": Vector3(-14, 55, 22), &"el_r": Vector3(50, 0, 0),
		&"hip_l": Vector3(14, 0, -14), &"kn_l": Vector3(-38, 0, 0),
		&"hip_r": Vector3(14, 0, 14), &"kn_r": Vector3(-38, 0, 0), &"root": Vector3(0, -0.078, 0)},
	&"taunt_grappler_wide": {&"torso": Vector3(20, 0, 0), &"head": Vector3(26, 0, 0),
		&"sh_l": Vector3(20, 0, -105), &"el_l": Vector3(25, 0, 0),
		&"sh_r": Vector3(20, 0, 105), &"el_r": Vector3(25, 0, 0),
		&"hip_l": Vector3(8, 0, -16), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 16), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.057, 0)},
	# Zoner: a deep breath drawn in, huffed out at the opponent, then ash
	# flicked twice off its shoulder; hands clasped behind its back.
	&"taunt_zoner_inhale": {&"torso": Vector3(16, 0, 0), &"head": Vector3(30, 0, 0),
		&"sh_l": Vector3(-25, 0, -35), &"el_l": Vector3(35, 0, 0),
		&"sh_r": Vector3(-25, 0, 35), &"el_r": Vector3(35, 0, 0),
		&"hip_l": Vector3(15, 0, -7), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 7), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_zoner_huff": {&"torso": Vector3(-24, 0, 0), &"head": Vector3(12, 0, 0),
		&"sh_l": Vector3(-30, 0, -30), &"el_l": Vector3(15, 0, 0),
		&"sh_r": Vector3(-30, 0, 30), &"el_r": Vector3(15, 0, 0),
		&"hip_l": Vector3(15, 0, -7), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 7), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_zoner_dust": {&"torso": Vector3(6, -8, 0), &"head": Vector3(-4, 40, 0),
		&"sh_l": Vector3(-10, 0, -25), &"el_l": Vector3(30, 0, 0),
		&"sh_r": Vector3(40, 95, 45), &"el_r": Vector3(85, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_zoner_dust_flick": {&"torso": Vector3(6, -12, 0), &"head": Vector3(-2, 34, 0),
		&"sh_l": Vector3(-10, 0, -25), &"el_l": Vector3(30, 0, 0),
		&"sh_r": Vector3(45, 55, 50), &"el_r": Vector3(60, 0, 0), &"wr_r": Vector3(-30, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_zoner_proud": {&"torso": Vector3(10, 15, 0), &"head": Vector3(-4, -15, 0),
		&"sh_l": Vector3(-42, 30, -8), &"el_l": Vector3(15, 0, 0),
		&"sh_r": Vector3(-42, -30, 8), &"el_r": Vector3(15, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	# Clawer: drops into a prowl, hones its talons on each other, cocks its
	# head at the prey and levels a claw at it.
	&"taunt_clawer_prowl": {&"torso": Vector3(-28, 0, 0), &"head": Vector3(24, 0, 0),
		&"sh_l": Vector3(20, 0, -55), &"el_l": Vector3(55, 0, 0),
		&"sh_r": Vector3(20, 0, 55), &"el_r": Vector3(55, 0, 0),
		&"hip_l": Vector3(35, 0, -14), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(30, 0, 14), &"kn_r": Vector3(-55, 0, 0), &"root": Vector3(0, -0.124, 0)},
	&"taunt_clawer_hone_in": {&"torso": Vector3(-24, 10, 0), &"head": Vector3(16, -10, 0),
		&"sh_l": Vector3(75, -40, -10), &"el_l": Vector3(85, 0, 0),
		&"sh_r": Vector3(60, 45, 10), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(35, 0, -14), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(30, 0, 14), &"kn_r": Vector3(-55, 0, 0), &"root": Vector3(0, -0.124, 0)},
	&"taunt_clawer_hone_out": {&"torso": Vector3(-20, -10, 0), &"head": Vector3(16, 10, 0),
		&"sh_l": Vector3(60, 0, -45), &"el_l": Vector3(85, 0, 0),
		&"sh_r": Vector3(75, 0, 45), &"el_r": Vector3(80, 0, 0),
		&"hip_l": Vector3(35, 0, -14), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(30, 0, 14), &"kn_r": Vector3(-55, 0, 0), &"root": Vector3(0, -0.124, 0)},
	&"taunt_clawer_cock": {&"torso": Vector3(-24, 0, 0), &"head": Vector3(20, 0, 32),
		&"sh_l": Vector3(20, 0, -45), &"el_l": Vector3(75, 0, 0),
		&"sh_r": Vector3(20, 0, 45), &"el_r": Vector3(100, 0, 0),
		&"hip_l": Vector3(35, 0, -14), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(30, 0, 14), &"kn_r": Vector3(-55, 0, 0), &"root": Vector3(0, -0.124, 0)},
	&"taunt_clawer_point": {&"torso": Vector3(-26, 30, 0), &"head": Vector3(20, -30, -14),
		&"sh_l": Vector3(-35, 0, -50), &"el_l": Vector3(60, 0, 0),
		&"sh_r": Vector3(110, 0, 0), &"el_r": Vector3(8, 0, 0),
		&"hip_l": Vector3(35, 0, -14), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(30, 0, 14), &"kn_r": Vector3(-55, 0, 0), &"root": Vector3(0, -0.124, 0)},
	# Warden: a one-handed prayer bow, the shield knocked on twice, an open
	# palm held out from behind it: come no further.
	&"taunt_warden_pray": {&"torso": Vector3(-20, 0, 0), &"head": Vector3(-18, 0, 0),
		&"sh_l": Vector3(15, 0, -15), &"el_l": Vector3(35, 0, 0),
		&"sh_r": Vector3(35, 55, 18), &"el_r": Vector3(130, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_warden_knock_load": {&"torso": Vector3(4, -20, 0), &"head": Vector3(2, 20, 0),
		&"sh_l": Vector3(60, -30, -15), &"el_l": Vector3(85, 0, 0),
		&"sh_r": Vector3(45, 0, 55), &"el_r": Vector3(95, 0, 0),
		&"hip_l": Vector3(15, 0, -7), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 7), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_warden_knock": {&"torso": Vector3(-4, -10, 0), &"head": Vector3(4, 10, 0),
		&"sh_l": Vector3(54, -32, -15), &"el_l": Vector3(85, 0, 0),
		&"sh_r": Vector3(55, 60, 35), &"el_r": Vector3(55, 0, 0),
		&"hip_l": Vector3(15, 0, -7), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 7), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_warden_halt": {&"torso": Vector3(2, 28, 0), &"head": Vector3(4, -28, 0),
		&"sh_l": Vector3(8, 0, -28), &"el_l": Vector3(50, 0, 0),
		&"sh_r": Vector3(84, -18, 8), &"el_r": Vector3(4, 0, 0), &"wr_r": Vector3(65, 0, 0),
		&"hip_l": Vector3(15, 0, -7), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 7), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	# Phantom: hides behind its arms, throws them open, takes a stage bow,
	# then a finger to the mask, head tipped: hush.
	&"taunt_phantom_hide": {&"torso": Vector3(-14, 0, 0), &"head": Vector3(-14, 0, 0),
		&"sh_l": Vector3(85, -40, -5), &"el_l": Vector3(110, 0, 0),
		&"sh_r": Vector3(78, 40, 5), &"el_r": Vector3(110, 0, 0),
		&"hip_l": Vector3(25, 0, -6), &"kn_l": Vector3(-40, 0, 0),
		&"hip_r": Vector3(20, 0, 6), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.075, 0)},
	&"taunt_phantom_reveal": {&"torso": Vector3(10, 0, 0), &"head": Vector3(12, 0, 0),
		&"sh_l": Vector3(15, 0, -100), &"el_l": Vector3(12, 0, 0),
		&"sh_r": Vector3(15, 0, 100), &"el_r": Vector3(12, 0, 0),
		&"hip_l": Vector3(15, 0, -5), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 5), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_phantom_bow": {&"torso": Vector3(-52, 0, 0), &"head": Vector3(-14, 0, 0),
		&"sh_l": Vector3(-10, 0, -85), &"el_l": Vector3(10, 0, 0),
		&"sh_r": Vector3(35, 60, 15), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(15, 0, -5), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 5), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_phantom_hush": {&"torso": Vector3(4, 12, 0), &"head": Vector3(-2, -12, 24),
		&"sh_l": Vector3(-10, 0, -40), &"el_l": Vector3(50, 0, 0),
		&"sh_r": Vector3(55, 45, 25), &"el_r": Vector3(105, 0, 0),
		&"hip_l": Vector3(15, 0, -5), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 5), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	# Bulwark: a knee hauled up and stomped down with the club tail, a
	# fist thumped twice on the breastplate, then a knuckle rapped on the lowered helm:
	# hit me here.
	&"taunt_bulwark_lift": {&"torso": Vector3(12, 0, 5), &"head": Vector3(4, 0, -5),
		&"sh_l": Vector3(20, 0, -50), &"el_l": Vector3(70, 0, 0),
		&"sh_r": Vector3(20, 0, 50), &"el_r": Vector3(70, 0, 0),
		&"hip_l": Vector3(0, 0, -6), &"kn_l": Vector3(0, 0, 0),
		&"hip_r": Vector3(75, 0, 12), &"kn_r": Vector3(-80, 0, 0), &"root": Vector3(0, -0.023, 0),
		&"tail_1": Vector3(-34, 0, 0), &"tail_2": Vector3(-20, 0, 0), &"tail_3": Vector3(-14, 0, 0)},
	&"taunt_bulwark_stomp": {&"torso": Vector3(-14, 0, 0), &"head": Vector3(14, 0, 0),
		&"sh_l": Vector3(10, 0, -50), &"el_l": Vector3(50, 0, 0),
		&"sh_r": Vector3(10, 0, 50), &"el_r": Vector3(50, 0, 0),
		&"hip_l": Vector3(14, 0, -14), &"kn_l": Vector3(-38, 0, 0),
		&"hip_r": Vector3(14, 0, 14), &"kn_r": Vector3(-38, 0, 0), &"root": Vector3(0, -0.078, 0),
		&"tail_1": Vector3(12, 0, 0), &"tail_2": Vector3(8, 0, 0), &"tail_3": Vector3(6, 0, 0)},
	&"taunt_bulwark_thump_load": {&"torso": Vector3(8, -18, 0), &"head": Vector3(6, 18, 0),
		&"sh_l": Vector3(5, 0, -35), &"el_l": Vector3(45, 0, 0),
		&"sh_r": Vector3(20, 15, 75), &"el_r": Vector3(85, 0, 0),
		&"hip_l": Vector3(8, 0, -14), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 14), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.052, 0)},
	&"taunt_bulwark_thump": {&"torso": Vector3(12, 6, 0), &"head": Vector3(4, -6, 0),
		&"sh_l": Vector3(5, 0, -35), &"el_l": Vector3(45, 0, 0),
		&"sh_r": Vector3(25, 72, 45), &"el_r": Vector3(75, 0, 0),
		&"hip_l": Vector3(8, 0, -14), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 14), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.052, 0)},
	&"taunt_bulwark_helm_load": {&"torso": Vector3(-14, 10, 0), &"head": Vector3(-12, -10, 0),
		&"sh_l": Vector3(5, 0, -35), &"el_l": Vector3(45, 0, 0),
		&"sh_r": Vector3(115, 0, 55), &"el_r": Vector3(95, 0, 0),
		&"hip_l": Vector3(14, 0, -14), &"kn_l": Vector3(-38, 0, 0),
		&"hip_r": Vector3(14, 0, 14), &"kn_r": Vector3(-38, 0, 0), &"root": Vector3(0, -0.078, 0)},
	&"taunt_bulwark_helm": {&"torso": Vector3(-16, 10, 0), &"head": Vector3(-14, -10, -6),
		&"sh_l": Vector3(5, 0, -35), &"el_l": Vector3(45, 0, 0),
		&"sh_r": Vector3(115, 0, 45), &"el_r": Vector3(130, 0, 0),
		&"hip_l": Vector3(14, 0, -14), &"kn_l": Vector3(-38, 0, 0),
		&"hip_r": Vector3(14, 0, 14), &"kn_r": Vector3(-38, 0, 0), &"root": Vector3(0, -0.078, 0)},
	# Dragon Emperor, greatsword: the blade idle on his shoulder, he admires
	# the rings on his raised hand (turned to catch the light), flicks you
	# away with the back of it, chin up...
	&"taunt_emperor_rings": {&"torso": Vector3(6, -14, 0), &"head": Vector3(-6, 34, 8),
		&"sh_l": Vector3(62, 0, -34), &"el_l": Vector3(92, 0, 0), &"wr_l": Vector3(20, 0, 0),
		&"sh_r": Vector3(38, 0, 16), &"el_r": Vector3(112, 0, 0), &"wr_r": Vector3(6, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_emperor_rings_turn": {&"torso": Vector3(8, -10, 0), &"head": Vector3(-2, 30, -8),
		&"sh_l": Vector3(66, 0, -30), &"el_l": Vector3(98, 0, 0), &"wr_l": Vector3(0, -150, 0),
		&"sh_r": Vector3(38, 0, 16), &"el_r": Vector3(112, 0, 0), &"wr_r": Vector3(6, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_emperor_flick_load": {&"torso": Vector3(6, -22, 0), &"head": Vector3(4, 14, 0),
		&"sh_l": Vector3(66, -40, -10), &"el_l": Vector3(112, 0, 0), &"wr_l": Vector3(40, 0, 0),
		&"sh_r": Vector3(38, 0, 16), &"el_r": Vector3(112, 0, 0), &"wr_r": Vector3(6, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_emperor_flick": {&"torso": Vector3(10, -4, 0), &"head": Vector3(12, -26, 6),
		&"sh_l": Vector3(64, 0, -48), &"el_l": Vector3(22, 0, 0), &"wr_l": Vector3(-30, 0, 0),
		&"sh_r": Vector3(38, 0, 16), &"el_r": Vector3(112, 0, 0), &"wr_r": Vector3(6, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	# ...then lifts the greatsword off the shoulder in one hand and lets it
	# down until the point is on you, the other hand behind his back.
	&"taunt_emperor_level_load": {&"torso": Vector3(8, -24, 0), &"head": Vector3(2, 22, 0),
		&"sh_l": Vector3(-30, 24, -10), &"el_l": Vector3(20, 0, 0),
		&"sh_r": Vector3(76, 0, 14), &"el_r": Vector3(66, 0, 0), &"wr_r": Vector3(-36, 0, 0),
		&"hip_l": Vector3(15, 0, -7), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 7), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_emperor_level": {&"torso": Vector3(4, 30, 0), &"head": Vector3(8, -28, 0),
		&"sh_l": Vector3(-42, 30, -8), &"el_l": Vector3(15, 0, 0),
		&"sh_r": Vector3(80, -46, -30), &"el_r": Vector3(6, 0, 0), &"wr_r": Vector3(-108, 32, 0),
		&"hip_l": Vector3(15, 0, -7), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 7), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	# Dragon Hand: straightens his crown, puts one hand behind his back and
	# beckons with the other: it is all he needs.
	&"taunt_emperor_crown": {&"torso": Vector3(4, -8, 0), &"head": Vector3(-10, 8, -8),
		&"sh_l": Vector3(8, 0, -22), &"el_l": Vector3(40, 0, 0),
		&"sh_r": Vector3(144, -101, -49), &"el_r": Vector3(82, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_emperor_crown_set": {&"torso": Vector3(8, -8, 0), &"head": Vector3(8, 8, 6),
		&"sh_l": Vector3(8, 0, -22), &"el_l": Vector3(40, 0, 0),
		&"sh_r": Vector3(147, -61, -31), &"el_r": Vector3(66, 0, 0),
		&"hip_l": Vector3(4, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-4, 0, 6), &"kn_r": Vector3(-4, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"taunt_emperor_offer": {&"torso": Vector3(6, 34, 0), &"head": Vector3(6, -32, 0),
		&"sh_l": Vector3(-42, 30, -8), &"el_l": Vector3(15, 0, 0),
		&"sh_r": Vector3(72, 0, 8), &"el_r": Vector3(16, 0, 0), &"wr_r": Vector3(-10, 0, 0),
		&"hip_l": Vector3(15, 0, -7), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 7), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	&"taunt_emperor_beckon": {&"torso": Vector3(9, 34, 0), &"head": Vector3(12, -32, 5),
		&"sh_l": Vector3(-42, 30, -8), &"el_l": Vector3(15, 0, 0),
		&"sh_r": Vector3(66, 0, 8), &"el_r": Vector3(46, 0, 0), &"wr_r": Vector3(60, 0, 0),
		&"hip_l": Vector3(15, 0, -7), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-12, 0, 7), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.04, 0)},
	# Golden Emperor: arms spread to show himself off, a laugh rolling through
	# all of him; then he looms over you, and both arms scoop you to the maw.
	&"taunt_golden_laugh": {&"torso": Vector3(18, 0, 0), &"head": Vector3(26, 0, 0),
		&"sh_l": Vector3(24, 0, -66), &"el_l": Vector3(34, 0, 0),
		&"sh_r": Vector3(24, 0, 66), &"el_r": Vector3(34, 0, 0),
		&"hip_l": Vector3(5, 0, -18), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 18), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.07, 0.04)},
	&"taunt_golden_laugh_dip": {&"torso": Vector3(4, 0, 0), &"head": Vector3(12, 0, 0),
		&"sh_l": Vector3(18, 0, -52), &"el_l": Vector3(52, 0, 0),
		&"sh_r": Vector3(18, 0, 52), &"el_r": Vector3(52, 0, 0),
		&"hip_l": Vector3(12, 0, -18), &"kn_l": Vector3(-38, 0, 0),
		&"hip_r": Vector3(12, 0, 18), &"kn_r": Vector3(-38, 0, 0), &"root": Vector3(0, -0.1, 0.04)},
	&"taunt_golden_loom": {&"torso": Vector3(-34, 0, 0), &"head": Vector3(26, 0, 0),
		&"sh_l": Vector3(58, 0, -62), &"el_l": Vector3(30, 0, 0),
		&"sh_r": Vector3(58, 0, 62), &"el_r": Vector3(30, 0, 0),
		&"hip_l": Vector3(45, 0, -14), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-18, 0, 14), &"kn_r": Vector3(-28, 0, 0), &"root": Vector3(0, -0.16, -0.06)},
	&"taunt_golden_scoop": {&"torso": Vector3(-26, 0, 0), &"head": Vector3(22, 0, 10),
		&"sh_l": Vector3(38, -30, -36), &"el_l": Vector3(74, 0, 0),
		&"sh_r": Vector3(38, 30, 36), &"el_r": Vector3(74, 0, 0),
		&"hip_l": Vector3(45, 0, -14), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-18, 0, 14), &"kn_r": Vector3(-28, 0, 0), &"root": Vector3(0, -0.16, -0.06)},
	# --- results screen (StateTracks victory / defeat; preview only) ----------
	# Victory (Brawler, and any character without its own): head down,
	# gathering, then a fist thrust at the sky, pumped twice, held up.
	&"victory_gather": {&"torso": Vector3(-14, 0, 0), &"head": Vector3(-22, 0, 0),
		&"sh_l": Vector3(20, 0, -18), &"el_l": Vector3(100, 0, 0),
		&"sh_r": Vector3(20, 0, 18), &"el_r": Vector3(100, 0, 0),
		&"hip_l": Vector3(25, 0, -8), &"kn_l": Vector3(-40, 0, 0),
		&"hip_r": Vector3(20, 0, 8), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.075, 0)},
	&"victory_fist": {&"torso": Vector3(12, -10, 0), &"head": Vector3(22, 5, 0),
		&"sh_l": Vector3(15, 0, -25), &"el_l": Vector3(95, 0, 0),
		&"sh_r": Vector3(172, 0, 12), &"el_r": Vector3(10, 0, 0),
		&"hip_l": Vector3(8, 0, -8), &"kn_l": Vector3(-10, 0, 0),
		&"hip_r": Vector3(-6, 0, 8), &"kn_r": Vector3(-8, 0, 0), &"root": Vector3(0, -0.028, 0)},
	&"victory_pump": {&"torso": Vector3(2, -15, 0), &"head": Vector3(10, 5, 0),
		&"sh_l": Vector3(15, 0, -25), &"el_l": Vector3(95, 0, 0),
		&"sh_r": Vector3(95, 0, 45), &"el_r": Vector3(125, 0, 0),
		&"hip_l": Vector3(15, 0, -8), &"kn_l": Vector3(-22, 0, 0),
		&"hip_r": Vector3(0, 0, 8), &"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.041, 0)},
	# Titan: lifts a fist before its face and squeezes it, then folds its
	# arms (taunt_titan_cross) and looks down at the loser.
	&"victory_titan_fist": {&"torso": Vector3(8, 12, 0), &"head": Vector3(-6, -14, 0),
		&"sh_l": Vector3(10, 0, -15), &"el_l": Vector3(30, 0, 0),
		&"sh_r": Vector3(75, -12, 12), &"el_r": Vector3(110, 0, 0),
		&"hip_l": Vector3(6, 0, -10), &"kn_l": Vector3(-6, 0, 0),
		&"hip_r": Vector3(-4, 0, 10), &"kn_r": Vector3(-6, 0, 0), &"root": Vector3(0, -0.024, 0)},
	&"victory_titan_clench": {&"torso": Vector3(4, 14, 0), &"head": Vector3(-10, -16, 0),
		&"sh_l": Vector3(14, 0, -22), &"el_l": Vector3(40, 0, 0),
		&"sh_r": Vector3(68, -8, 16), &"el_r": Vector3(126, 0, 0),
		&"hip_l": Vector3(6, 0, -10), &"kn_l": Vector3(-6, 0, 0),
		&"hip_r": Vector3(-4, 0, 10), &"kn_r": Vector3(-6, 0, 0), &"root": Vector3(0, -0.024, 0)},
	# Bulk: both fists overhead, shaken, then the double-biceps roar
	# (taunt_bulk_roar).
	&"victory_bulk_raise": {&"torso": Vector3(18, 0, 0), &"head": Vector3(30, 0, 0),
		&"sh_l": Vector3(165, 0, -25), &"el_l": Vector3(25, 0, 0),
		&"sh_r": Vector3(165, 0, 25), &"el_r": Vector3(25, 0, 0),
		&"hip_l": Vector3(8, 0, -16), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(8, 0, 16), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.057, 0)},
	&"victory_bulk_shake": {&"torso": Vector3(12, 0, 0), &"head": Vector3(24, 0, 0),
		&"sh_l": Vector3(150, 0, -35), &"el_l": Vector3(50, 0, 0),
		&"sh_r": Vector3(150, 0, 35), &"el_r": Vector3(50, 0, 0),
		&"hip_l": Vector3(14, 0, -16), &"kn_l": Vector3(-38, 0, 0),
		&"hip_r": Vector3(14, 0, 16), &"kn_r": Vector3(-38, 0, 0), &"root": Vector3(0, -0.08, 0)},
	# Sprite: a hop with a pirouette (spin a full turn; every key after it
	# keeps the turn, so nothing unwinds), then a cheer: one arm up waving,
	# a hand on the hip, a heel kicked up.
	&"victory_sprite_spin_hop": {&"torso": Vector3(-4, 0, 0), &"head": Vector3(8, 0, 0),
		&"sh_l": Vector3(30, 0, 25), &"el_l": Vector3(130, 0, 0),
		&"sh_r": Vector3(30, 0, -25), &"el_r": Vector3(130, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-45, 0, 0),
		&"hip_r": Vector3(10, 0, 5), &"kn_r": Vector3(-40, 0, 0),
		&"spin": Vector3(0, 180, 0), &"root": Vector3(0, 0.14, 0)},
	&"victory_sprite_land": {&"torso": Vector3(-10, 0, 0), &"head": Vector3(6, 0, 0),
		&"sh_l": Vector3(-25, 0, -15), &"el_l": Vector3(40, 0, 0),
		&"sh_r": Vector3(-25, 0, 15), &"el_r": Vector3(40, 0, 0),
		&"hip_l": Vector3(35, 0, -5), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(30, 0, 5), &"kn_r": Vector3(-55, 0, 0),
		&"spin": Vector3(0, 360, 0), &"root": Vector3(0, -0.124, 0)},
	&"victory_sprite_cheer": {&"torso": Vector3(5, 10, 12), &"head": Vector3(10, -10, -8),
		&"sh_l": Vector3(-15, 0, -40), &"el_l": Vector3(95, 0, 0),
		&"sh_r": Vector3(170, 0, 20), &"el_r": Vector3(20, 0, 0),
		&"hip_l": Vector3(2, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-15, 0, 6), &"kn_r": Vector3(-80, 0, 0),
		&"spin": Vector3(0, 360, 0), &"root": Vector3(0, -0.023, 0)},
	&"victory_sprite_wave": {&"torso": Vector3(5, 10, 8), &"head": Vector3(10, -10, -4),
		&"sh_l": Vector3(-15, 0, -40), &"el_l": Vector3(95, 0, 0),
		&"sh_r": Vector3(165, 0, 45), &"el_r": Vector3(40, 0, 0),
		&"hip_l": Vector3(2, 0, -6), &"kn_l": Vector3(-4, 0, 0),
		&"hip_r": Vector3(-15, 0, 6), &"kn_r": Vector3(-80, 0, 0),
		&"spin": Vector3(0, 360, 0), &"root": Vector3(0, -0.023, 0)},
	# Defeat (everyone): rocked back, the knees give, falls forward onto the
	# hands, head hung; one fist pounds the floor.
	&"defeat_reel": {&"torso": Vector3(14, 0, 6), &"head": Vector3(22, 0, 10),
		&"sh_l": Vector3(-8, 0, -18), &"el_l": Vector3(15, 0, 0),
		&"sh_r": Vector3(-5, 0, 22), &"el_r": Vector3(20, 0, 0),
		&"hip_l": Vector3(20, 0, -6), &"kn_l": Vector3(-38, 0, 0),
		&"hip_r": Vector3(5, 0, 6), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.038, 0)},
	# The knees give: sunk forward onto the toes (explicit ankles), on the way
	# to the floor.
	&"defeat_buckle": {&"torso": Vector3(-4, 0, 4), &"head": Vector3(-20, 0, 6),
		&"sh_l": Vector3(5, 0, -14), &"el_l": Vector3(15, 0, 0),
		&"sh_r": Vector3(5, 0, 16), &"el_r": Vector3(18, 0, 0),
		&"hip_l": Vector3(40, 0, -6), &"kn_l": Vector3(-100, 0, 0), &"an_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(40, 0, 6), &"kn_r": Vector3(-100, 0, 0), &"an_r": Vector3(-20, 0, 0),
		&"root": Vector3(0, -0.19, 0)},
	# On the knees the toes point back (explicit ankles): the boots lie on
	# their tops instead of digging in.
	&"defeat_knees": {&"torso": Vector3(-12, 0, 0), &"head": Vector3(-35, 0, 0),
		&"sh_l": Vector3(8, 0, -8), &"el_l": Vector3(12, 0, 0),
		&"sh_r": Vector3(8, 0, 8), &"el_r": Vector3(12, 0, 0),
		&"hip_l": Vector3(12, 0, -6), &"kn_l": Vector3(-102, 0, 0), &"an_l": Vector3(-80, 0, 0),
		&"hip_r": Vector3(12, 0, 6), &"kn_r": Vector3(-102, 0, 0), &"an_r": Vector3(-80, 0, 0),
		&"root": Vector3(0, -0.381, 0),
		&"tail_1": Vector3(-30, 20, 0), &"tail_2": Vector3(-16, 18, 0), &"tail_3": Vector3(-12, 16, 0),
		&"tail_4": Vector3(10, 14, 0), &"tail_5": Vector3(32, 10, 0)},
	&"defeat_orz": {&"torso": Vector3(-72, 0, 0), &"head": Vector3(-42, 0, 0),
		&"sh_l": Vector3(72, 0, -8), &"el_l": Vector3(10, 0, 0),
		&"sh_r": Vector3(72, 0, 8), &"el_r": Vector3(10, 0, 0),
		&"hip_l": Vector3(10, 0, -6), &"kn_l": Vector3(-100, 0, 0), &"an_l": Vector3(-80, 0, 0),
		&"hip_r": Vector3(10, 0, 6), &"kn_r": Vector3(-100, 0, 0), &"an_r": Vector3(-80, 0, 0),
		&"root": Vector3(0, -0.378, 0),
		&"tail_1": Vector3(-30, 24, 0), &"tail_2": Vector3(-16, 20, 0), &"tail_3": Vector3(-12, 18, 0),
		&"tail_4": Vector3(10, 14, 0), &"tail_5": Vector3(32, 10, 0)},
	# The fist goes up over the head (shoulder past 180: the slam back to
	# defeat_orz arcs forward, not back through the body).
	&"defeat_pound_load": {&"torso": Vector3(-70, -10, 0), &"head": Vector3(-30, 0, 0),
		&"sh_l": Vector3(70, 0, -8), &"el_l": Vector3(10, 0, 0),
		&"sh_r": Vector3(205, 0, 25), &"el_r": Vector3(60, 0, 0),
		&"hip_l": Vector3(10, 0, -6), &"kn_l": Vector3(-100, 0, 0), &"an_l": Vector3(-80, 0, 0),
		&"hip_r": Vector3(10, 0, 6), &"kn_r": Vector3(-100, 0, 0), &"an_r": Vector3(-80, 0, 0),
		&"root": Vector3(0, -0.378, 0),
		&"tail_1": Vector3(-34, 18, 0), &"tail_2": Vector3(-16, 16, 0), &"tail_3": Vector3(-12, 14, 0),
		&"tail_4": Vector3(10, 12, 0), &"tail_5": Vector3(32, 10, 0)},
	# A story fighter getting up from its seat (the other crowd poses:
	# CrowdPoses): bent forward over the feet, pushing off the seat.
	&"sit_rise": {&"torso": Vector3(-38, 0, 0), &"head": Vector3(26, 0, 0),
		&"sh_l": Vector3(-18, 0, -14), &"el_l": Vector3(40, 0, 0),
		&"sh_r": Vector3(-18, 0, 14), &"el_r": Vector3(40, 0, 0),
		&"hip_l": Vector3(76, 0, -8), &"kn_l": Vector3(-88, 0, 0),
		&"hip_r": Vector3(76, 0, 8), &"kn_r": Vector3(-88, 0, 0), &"root": Vector3(0, -0.24, 0)},
}
## Taunt key poses off the floor (floor tests skip them).
const TAUNT_AIRBORNE: Array[StringName] = [&"taunt_sprite_hop"]
## Results-screen key poses (StateTracks victory / defeat) off the floor, and
## those on the knees (knees and hands on the floor, not the boots; held,
## only the head breathes).
const RESULT_AIRBORNE: Array[StringName] = [&"victory_sprite_spin_hop"]
const RESULT_KNEELING: Array[StringName] = [&"defeat_knees", &"defeat_orz", &"defeat_pound_load"]
## Duck low pose per Fighter.duck_variant() (Fighter.DUCK_VARIANTS long).
const DUCK_POSES: Array[StringName] = [&"duck", &"duck_curl", &"duck_wide"]
## A cut-short flight's carry (_carry_flight) under this is dropped (m).
const CARRY_REST := 1e-4
## Get-up strike (pose &"getup_kick"): body turns this much over the
## move's active frames, so the extended leg sweeps all around.
const GETUP_SPIN_DEG := -360.0
## Held (thrown) fighters dangle a little.
const THROWN_SWAY_HZ := 3.0
const THROWN_SWAY_DEG := 8.0

## A track played with preview_play_track passed one of its sound cues
## (StateTracks "sfx": Sfx name, pitch). The visual plays nothing itself:
## its screen decides (the results screen plays them).
signal preview_cue(sound: StringName, pitch: float)
## The drawn body touched down in the ring after its entry leap.
signal entry_landed

var _fighter: Fighter
## Look to build when there is no Fighter parent (tests and tools); set
## before adding the visual to the tree. Ignored under a Fighter (its def).
var preview_def: CharacterDef
## Preview (no Fighter) that animates by itself: idle breathing, a move
## played with preview_play, a ki charge with preview_set_charging (the
## lobby's lineup), a state track played then held with preview_play_track
## (the results screen's victory / defeat). Off = a still rig posed with
## snap_to_pose (tools).
var preview_live := false
## The floor is the visual's own y = 0 plane, at its own scale, instead of
## world y = 0: a preview standing tilted, scaled or off the ground (the
## story globe's miniatures). Off in matches.
var own_floor := false
## Body colour of a preview (alpha 0 = preview_def's own); set before
## adding the visual to the tree (body and aura take it when built).
var preview_tint := Color(0, 0, 0, 0)
## Preview of the clan's henchman (Fighter.henchman in a match): the body's
## CPU variant; set before adding the visual to the tree.
var preview_henchman := false
## Pose a preview stands in when it plays nothing (&"" = idle; the general
## waiting outside the ring).
var preview_stance := &""
## Height (m, world) of the seat under a preview whose stance is one of
## CrowdPoses.SEATED.
var preview_seat_height := 0.0
## How far (degrees, + = left) a preview turns to watch something: the head,
## with some of the torso when seated.
var preview_look := 0.0
## Where the entry leap starts (world; INF = none: it just appears), the
## pose held before it and whether the body has been in the air
## (begin_entry_leap).
var _entry_from := Vector3.INF
## Where the final boss goes into the stage's gold (world; INF = the stage has
## none): StorySpectators sets it, BossChange draws the way there and back.
var dive_spot := Vector3.INF
var _entry_stance := &""
var _entry_aloft := false
## Head turn it had there (preview_look), eased out by the takeoff; and
## whether this way in has begun being drawn.
var _entry_look := 0.0
var _entry_seen := false
var _preview_move: MoveData
var _preview_frame := 0.0
var _preview_charging := false
## StateTracks key played by preview_play_track (&"" = none), its clock
## (frames) and the tuning its length is read from (preview_def's).
var _preview_track := &""
var _preview_track_frame := 0.0
var _preview_tuning: FighterTuning
var _joints: Dictionary = {}  # StringName -> Node3D
## Joint angles (deg) and the root offset (m), sprung toward the target.
var _springs := PoseSprings.new()
## The current pose comes from a MoveTracks track (stiffer springs).
var _tracked := false
## Track clock: the attack's state frame at SmoothedVisual's blend point
## (f - 1 + fraction, so limbs stay in step with the drawn body); never
## runs backwards within a move, so it holds on frozen frames (hitstop,
## charge holds) instead of looping.
var _anim_frame := 0.0
var _anim_serial := -1
## StateTracks key being played (&"" when none).
var _state_key := &""
## MoveTracks track last sampled for the current move (its air variant off
## the floor: MoveTracks.track_for).
var _move_track := &""
## The completed idle pose (springs fall back to it), built once in _build.
var _rest: Dictionary = {}
## Where the last hit taken landed (HitZone): picks the hitstun pose.
var _hit_zone := HitZone.HEAD
## The way the last hit taken travelled (fighter space, unit, +x right, -z
## ahead; zero = unknown), for the hitstun pose.
var _blow := Vector3.ZERO
## Desyncs idle breathing between fighters (seconds).
var _idle_phase := 0.0
## Breath cycle (cycles, wraps at 1) and its current rate (Hz): idle
## breath_hz, easing to charge_breath_hz while charging ki. One cycle for
## the body and the ki aura, so they swell together.
var _breath_phase := 0.0
var _breath_hz := -1.0
## Drawn fall speed (m/s, down = +) on the last airborne frame, and the
## drawn height a frame ago (NAN = none): how hard a landing hits.
var _fall_speed := 0.0
var _last_y := NAN
var _last_tick := -1
var _last_land_scale := 0.0
## 0 = idle breath, 1 = the charge breath (eased like the rate): its depth
## and the weight shift fading out.
var _charge_mix := 0.0
## Last health bar this frame (HudHealthBar.fighter_low_health), and its
## breath eased in like _charge_mix (0 = normal, 1 = panting).
var _hurt := false
var _hurt_mix := 0.0
var _body: Node3D
## Aegis (Warden): Judgement's two eye glows and the ward's glow on the shield.
var _eye_glows: Array[MeshInstance3D] = []
var _ward_glow: MeshInstance3D
## Belt lasso (Grappler): the belt off its waist.
var _belt_lash: BeltLash
## CharacterDef.weapon_path (the Emperor's greatsword): in the right hand, or
## standing in the floor once thrown (_update_weapon).
var _weapon: Node3D
## Its glow, glint and trail (the Emperor's sword form).
var _blade_trail: BladeTrail
## Model this body was built from (_take_form).
var _built_model := ""
## Slip: a ring per slip left (built the first time the form has the skill).
var _slip_rings: Array[MeshInstance3D] = []
## Block of ice round a frozen fighter (built the first time it freezes).
var _ice_block: MeshInstance3D
## Glowing material: the model's toon material or the primitives' body colour.
var _mat: Material
## Armour pieces currently hidden on the model (FighterModel.set_hidden_pieces).
var _plate_mask: int = 0
## Rig nodes in creation order (parents first): the model's bones.
var _rig: Array[Node3D] = []
var _skeleton: Skeleton3D
var _shadow: MeshInstance3D
## Per fighter (its fade); the shader and mesh are shared.
var _shadow_mat: ShaderMaterial
var _shadow_fade := -1.0
static var _shadow_mesh: PlaneMesh
var _aura: KiAura
var _heat_glow: MeshInstance3D
## Rend (Clawer): one glow per hand, brighter with frenzy.
var _talon_glows: Array[MeshInstance3D] = []
## Phantom: the glint on the real one's mask (an illusion has none).
var _mask_glint: MeshInstance3D
var _flash_left: float = 0.0
var _time: float = 0.0
## Seconds this fighter has been KO'd (co-op enemy fade-out).
var _ko_time: float = 0.0
var _fade: float = 0.0
## The walk cycle, and the drawn transform it measured last frame (the
## body's travel and turn since then drive it; _walk_seen = there is one).
var _gait := WalkGait.new()
## A thrower's hands on the victim (0..1), and whose body they are on.
var _grip := 0.0
var _grip_on: FighterVisual
## The character's walk and its dash run (GaitStyle.as_dash), and the
## speeds each is at full stride (m/s; _setup_gait).
var _walk_style := GaitStyle.new()
var _dash_style := GaitStyle.new()
var _walk_speed := 0.0
var _dash_speed := 0.0
## Grounded attacks hold the feet on the ground and step (WalkGait STRIKE);
## off, the move's track alone poses them (before/after comparisons, tests).
var strike_steps := true
var _walk_from := Transform3D()
var _walk_seen := false
## Turn in place (turn_overlay): drawn yaw last frame (rad, NAN = none
## yet), filtered yaw rate (rad/s, + = turning left), step phase (cycles)
## and fade (0..1).
var _last_yaw: float = NAN
var _turn_rate: float = 0.0
var _turn_cycles: float = 0.0
var _turn_amount: float = 0.0
## Turn direction (-1 right .. +1 left), blended like the fade so a
## reversal swings the lead across and fades the steps out instead of
## popping to the other side.
var _turn_dir: float = 0.0
## Boot support points per leg (FighterModel.support_points; [0] = left,
## [1] = right), in the ankle bone's space. Empty = not looked up yet.
var _sole_points: Array[PackedVector3Array] = []
## Head look-at (deg): x = yaw (+ = left), y = pitch (+ = up), eased toward
## look_want of the aim target.
var _look := Vector2.ZERO
## Hitstop shake: armed by a hit taken, running while the fighter's hitstop
## lasts. _shake_total = the freeze's length (frames), _shake_dir = the
## shake axis in fighter space (away from the blow), _shake_offset = the
## offset drawn this frame.
var _shake_on := false
var _shake_total := 0
var _shake_scale := 1.0
var _shake_dir := Vector3.BACK
var _shake_offset := Vector3.ZERO
## A dodge track's flight (_apply_flight, DodgeFlight) this frame: the
## drawn body's offset from the sim's (world, m: the flight's own, plus what
## a flight cut short left, easing off) and the hips' lift (m, body scale
## in); where the dodge's travel began (world).
var _flight_offset := Vector3.ZERO
var _flight_own := Vector3.ZERO
var _flight_carry := Vector3.ZERO
var _flight_lift := 0.0
var _flight_from := Vector3.ZERO
## The body's turn over the hips (deg) and the root's height (m, before body
## scale) when the track started: a get-up roll rises out of them
## (DodgeFlight.lean_share).
var _flight_lean := 0.0
var _flight_root := 0.0
## _state_track_pose started its track over this frame (a new dodge, or the
## same one again).
var _state_track_restarted := false
## True when the loaded body model has tail geometry (dragon generals).
var _has_tail := false
## Tail travelling S-wave clock (cycles, wraps at 1), smoothed frequency (Hz),
## wiggle blend weight (0 during authored tail attacks / grounded, 1 free),
## smoothed state pitch lift (deg) and inertial yaw lag (deg).
var _tail_phase := 0.0
var _tail_hz := -1.0
var _tail_wiggle_weight := 1.0
var _tail_lift := 0.0
var _tail_inertia := 0.0
## Support points per tail bone (FighterModel.hull_points), in each tail
## bone's rest space, and each bone's near-pivot radius (m) so its parent
## keeps the child's pivot that far above the floor.
var _tail_points: Array[PackedVector3Array] = []
var _tail_pivot_radii: PackedFloat32Array = PackedFloat32Array()
## Unit direction each tail bone runs in, in its rest space.
var _tail_axes: PackedVector3Array = PackedVector3Array()


func _ready() -> void:
	_fighter = get_parent() as Fighter
	if not _gait.foot_down.is_connected(footstep.emit):
		_gait.foot_down.connect(footstep.emit)
	_build()
	if _fighter:
		_fighter.event.connect(_on_event)


## The fighter took a form with another body (the final boss's last): a new
## visual in this one's place. Until he is under the gold the old one is still
## drawn. A rollback or a restart in place swaps back the same way.
func _take_form() -> bool:
	if model_path_for(_fighter.def, _fighter.henchman) == _built_model or (_change() == BossChange.Kind.GOLD \
			and _fighter.state_frame() < BossChange.bury_frame()):
		return false
	var f := _fighter
	var v := FighterVisual.new()
	v.dive_spot = dive_spot
	f.remove_child(self)
	queue_free()
	v.name = "Visual"
	f.add_child(v)
	v.snap()
	v._process(0.0)  # posed, and the sword where it stands, on this very frame
	return true


## The final boss's change being drawn (BossChange).
func _change() -> BossChange.Kind:
	return BossChange.kind_of(_fighter)


func _change_frame() -> float:
	return BossChange.frame_of(_fighter, Engine.get_physics_interpolation_fraction())


## Where he goes into the gold (BossChange): under his own feet without any.
func change_spot() -> Vector3:
	return dive_spot if dive_spot.is_finite() else home_transform().origin + Vector3.DOWN


## Where the sim has this fighter, smoothed (not where a leap draws it).
func home_transform() -> Transform3D:
	return super.transform_at(Engine.get_physics_interpolation_fraction())


func _process(delta: float) -> void:
	super(delta)
	if _fighter == null:
		if preview_live and _body != null:
			_preview_process(delta)
		return
	if _take_form():
		return
	_time += delta
	_body.visible = not _fighter.is_vanished() and not BossChange.is_buried(_change(), _change_frame()) \
			and not BossChange.hides(_fighter)
	_hurt =HudHealthBar.fighter_low_health(_fighter)
	_advance_breath(delta, _fighter.current_state_name() == &"charge" or _fighter.is_gaining_ki(),
			_hurt and _fighter.current_state_name() in HURT_STATES)
	_track_fall()
	var a := Tuning.anim
	var pose := _with_idle_motion(complete_pose(_target_pose()))
	var st := _fighter.current_state_name()
	var hz := a.spring_hz
	var zeta := a.spring_damping
	if _tracked:
		hz = a.track_spring_hz
		zeta = a.track_spring_damping
	elif _fighter.current_pose() == &"duck" and st == &"dodge" \
			and _fighter.state_frame() <= _fighter.tuning.duck_chain_from_frame:
		hz = a.duck_drop_spring_hz
		zeta = a.duck_drop_spring_damping
	elif st in GROUNDED_STATES or _fighter.current_pose() == &"duck":
		zeta = a.grounded_spring_damping
	elif _fighter.attack_phase() == 1 or st == &"dodge":
		hz = a.strike_spring_hz
		zeta = a.strike_spring_damping
	# Let go head down over a thrower's back: on round to lying, not back the
	# way it came.
	if st != &"thrown" and _springs.value(&"spin").x < -180.0:
		_springs.shift(&"spin", Vector3(360.0, 0.0, 0.0))
	_springs.step(pose, _rest, delta, hz, zeta, a.max_substep, a.max_substeps)
	for j in JOINTS:
		(_joints[j] as Node3D).rotation_degrees = _springs.value(j)
	_body.position = _springs.value(ROOT) * _body.scale.y
	_apply_head_lag()
	_apply_wrist_lag()
	_update_walk(delta)
	_update_turn(delta)
	_apply_procedural(delta)
	_update_look(delta)
	_walk_legs()
	if st not in GROUNDED_STATES:
		ground_feet(st in PLANTED_STATES and _gait.weight <= 0.0 and _turn_amount <= 0.0,
				_is_rolling_up())
	_grip_victim(delta)
	var tail_authored := (st == &"attack" and ((_tracked and MoveTracks.uses_tail(_move_track)) \
			or (not _tracked and pose_uses_tail(pose)))) or st in GROUNDED_STATES
	var dash_p := _fighter.dash_phase()
	_update_tail(delta, tail_authored, st == &"attack",
			st == &"charge" or _fighter.is_gaining_ki(), dash_p == 0 or dash_p == 1,
			_gait.weight * (1.0 - _gait.turn_share), _turn_rate, st in GROUNDED_STATES)
	_ground_tail()
	_update_hitstop_shake()
	sync_skeleton()
	_update_shadow()
	_update_flash(delta)
	_aura.update(delta, _fighter.is_gaining_ki(), _fighter.ki >= _fighter.ki_max(), _body.visible, breath())
	_update_ko_fade(delta)


## This fighter comes in from `from` (world, outside the ring) while it is
## ENTERING: drawn there first, in `stance` (&"" = idle), then leaping to
## where the sim has it (EntryLeap). StorySpectators calls it on the spawn.
func begin_entry_leap(from: Vector3, stance: StringName, look := 0.0) -> void:
	_entry_from = from
	_entry_stance = stance
	_entry_look = look
	_entry_aloft = false
	_entry_seen = false


## The stance held at its spot, the head still turned (`k` 1..0).
func _entry_stance_pose(k: float) -> Dictionary:
	var pose := complete_pose(MoveTracks.pose_of(_entry_stance if _entry_stance != &"" else &"idle"))
	pose[&"head"] = (pose.get(&"head", _rest[&"head"]) as Vector3) + Vector3(0, _entry_look * k, 0)
	return pose


## At rest in `pose` (completed) at once.
func _reset_springs(pose: Dictionary) -> void:
	for j in JOINTS:
		_springs.reset(j, pose.get(j, _rest[j]))
	_springs.reset(ROOT, pose.get(ROOT, _rest[ROOT]))


## Drawn on the entry leap's path (not where the sim is) right now.
func is_entry_leaping() -> bool:
	return _entry_from.is_finite() and _fighter != null and _fighter.is_entering()


func _entry_progress(fraction: float) -> float:
	return _fighter.entry_progress(fraction - 1.0 if SmoothedVisual.enabled else 0.0)


## SmoothedVisual.transform_at, on the leap's path while entering by it.
func transform_at(fraction: float) -> Transform3D:
	var t := super(fraction)
	if is_entry_leaping():
		t.origin = EntryLeap.position_at(_entry_from, t.origin, _entry_progress(fraction), _fighter.boss)
	elif _change() == BossChange.Kind.GOLD:
		t = BossChange.body_transform(t, change_spot(), BossChange.frame_of(_fighter, fraction),
				BossChange.drawn_height(_fighter))
	return t


## Pose of the way in: the stance, a crouch, the leap; then a general's
## taunt while its entrance lasts. Empty = nothing special.
func _entry_pose() -> Dictionary:
	var f := _fighter
	if _entry_aloft and not f.is_entering():
		_entry_land()  # a slow frame went past the touchdown
	if not f.is_entering():
		_entry_seen = false
	if not f.is_entering() or (not _entry_from.is_finite() and not f.boss):
		return {}
	var p := _entry_progress(Engine.get_physics_interpolation_fraction())
	if _entry_from.is_finite():
		var up := EntryLeap.in_air(p, f.boss)
		if _entry_aloft and not up:
			_entry_land()
		_entry_aloft = up
		if up:
			return POSES[&"jump"]
		var off := EntryLeap.takeoff(f.boss)
		# It stood like that until now: no easing in from another pose. Done
		# as the way in is first drawn, so also when a restart in place replays it.
		if not _entry_seen and p <= off:
			_reset_springs(_entry_stance_pose(1.0))
		_entry_seen = true
		if p <= off:
			if p > off - Tuning.anim.entry_leap_crouch:
				return POSES[&"dash_start"]
			return _entry_stance_pose(1.0 - p / maxf(off, 0.001))
	if not f.boss:
		return {}
	var from := EntryLeap.touchdown(true)
	var key := StateTracks.key_for(&"taunt", &"", Fighter.DodgeKind.DODGE, f.def.id if f.def != null else &"")
	var u := clampf(inverse_lerp(from, Tuning.anim.general_taunt_end, p), 0.0, 1.0)
	if u >= 1.0:
		return {}
	_tracked = true
	return StateTracks.sample(key, u * StateTracks.frames_of(key, f.tuning), f.tuning, stance_pose())


func _entry_land() -> void:
	_entry_aloft = false
	_land_kick(Tuning.anim.land_full_speed)
	entry_landed.emit()


func _target_pose() -> Dictionary:
	var f := _fighter
	_tracked = false
	var entry := _entry_pose()
	if not entry.is_empty():
		_state_key = &""
		_anim_serial = -1
		return entry
	var change := _change()
	if change != BossChange.Kind.NONE:
		_state_key = &""
		_anim_serial = -1
		_tracked = true
		return BossChange.pose(change, _change_frame(), BossChange.gold_yaw(home_transform(), change_spot()), stance_pose())
	if f.in_change_grace():
		_state_key = &""
		_anim_serial = -1
		return stance_pose()
	var m0 := f.current_move()
	var pose_key := f.current_pose() if m0 != null else &""
	if not _has_tail:
		pose_key = MoveTracks.TAILLESS.get(pose_key, pose_key)
	_tracked = m0 != null and MoveTracks.has_track(pose_key)
	if _tracked:
		_state_key = &""
		return _track_pose(m0, pose_key)
	_anim_serial = -1
	if f.is_kneeling():
		_state_key = &""
		return POSES[&"gilded_kneel"]
	var path := f.throw_path()
	if ThrowTracks.has(path):
		_state_key = &""
		_tracked = true
		return _keep_sword_clear(ThrowTracks.sample(path, f.throw_pose_u(), stance_pose()), f.throw_pose_u())
	if f.current_state_name() == &"thrown":
		_state_key = &""
		_tracked = true
		return _carried_pose(f.thrown_sample())
	var id := f.current_pose()
	var skey := StateTracks.key_for(f.current_state_name(), id, f.dodge_kind(),
		f.def.id if f.def != null else &"")
	if skey != &"":
		_tracked = true
		return _state_track_pose(skey)
	_state_key = &""
	if f.attack_phase() == 0:
		var windup := StringName(String(id) + "_windup")
		if POSES.has(windup):
			id = windup
		else:
			return stance_pose()
	elif f.attack_phase() == 2 and f.current_move() != null:
		# Ease back to stance during the second half of recovery.
		var m := f.current_move()
		if f.state_frame() > m.startup + m.active + m.recovery / 2:
			return stance_pose()
	var pose_id := pose_id_for(id, f.current_state_name(), f.state_frame(), f.tuning, f.duck_variant(),
			f.hold_kind(), f.is_holding(), f.hold_stage())
	if pose_id == &"hitstun":
		return _reel_pose(POSES[HITSTUN_POSES[_hit_zone]])
	elif pose_id == &"idle" and _hurt and f.current_state_name() in HURT_STATES:
		pose_id = &"idle_hurt"
	elif pose_id in Fighter.GUARD_POSE_NAMES and f.shield_up():
		pose_id = &"guard_shield"
	if pose_id == &"idle":
		return stance_pose()
	if pose_id == &"throw_hold":
		return _keep_sword_clear((POSES[pose_id] as Dictionary).duplicate(), 0.0)
	return POSES.get(pose_id, POSES[&"idle"])


## Sword in hand (the final boss), a throw is the free hand's: the sword arm
## is held out to the side, clear of the victim and the floor, until it eases
## back in the recovery (`u` 1..2).
func _keep_sword_clear(pose: Dictionary, u: float) -> Dictionary:
	if not _sword_in_hand():
		return pose
	var w := 1.0 - smoothstep(1.4, 2.0, u)
	for j: StringName in SWORD_ARM_CLEAR:
		pose[j] = (pose.get(j, Vector3.ZERO) as Vector3).lerp(SWORD_ARM_CLEAR[j], w)
	return pose


func _sword_in_hand() -> bool:
	return _weapon != null and _weapon.get_parent() != self and _weapon.visible


## Limp in a thrower's hands, the body turned over the hips as its ThrowPath
## has it (`at`: ThrowPath.sample), down to lying on the floor.
func _carried_pose(at: Vector3) -> Dictionary:
	var pose := (POSES[&"thrown"] as Dictionary).duplicate()
	pose[&"spin"] = Vector3(at.z, 0.0, 0.0)
	var upright := 1.0 - minf(absf(at.z) / 90.0, 1.0)
	pose[&"root"] = (pose[&"root"] as Vector3) * upright + Vector3(0.0, minf(at.y, 0.0), 0.0)
	return pose


## The character's own standing pose (CharacterDef.stance), else idle.
func stance_pose() -> Dictionary:
	var d: CharacterDef = _fighter.def if _fighter != null else preview_def
	return POSES[d.stance] if d != null and d.stance != &"" else POSES[&"idle"]


## Hitstun pose `pose`, thrown the way the blow travelled.
func _reel_pose(pose: Dictionary) -> Dictionary:
	if _blow == Vector3.ZERO:
		return pose
	var a := Tuning.anim
	var out := pose.duplicate()
	# Knocked to its right (+x): turned (-Y) and tipped over (-Z) that way.
	out[&"torso"] = (pose[&"torso"] as Vector3) + Vector3(_blow.y * a.blow_torso_pitch_deg,
			-_blow.x * a.blow_torso_yaw_deg, -_blow.x * a.blow_roll_deg)
	out[&"head"] = (pose[&"head"] as Vector3) + Vector3(_blow.y * a.blow_head_pitch_deg,
			-_blow.x * a.blow_head_yaw_deg, -_blow.x * a.blow_roll_deg)
	return out


## Whether the visual is drawing the hurt idle stance (last health bar,
## idling or walking).
func is_hurt_idle() -> bool:
	return _hurt and _fighter != null and _fighter.current_state_name() in HURT_STATES


## Target of a state with a StateTracks track, on the same kind of smoothed
## clock as the moves; it restarts on a new track or when the state starts
## over (sway into sway: the frame drops back).
func _state_track_pose(key: StringName) -> Dictionary:
	var f := float(_fighter.state_frame())
	var at := f - 1.0 + Engine.get_physics_interpolation_fraction() if SmoothedVisual.enabled else f
	_state_track_restarted = key != _state_key or at < _anim_frame - 1.0
	if _state_track_restarted:
		_state_key = key
		_anim_frame = at
		# As drawn last frame, not the springs': a roll rewound by a rollback
		# has them upright already while the body still rises.
		_flight_lean = (_joints[&"spin"] as Node3D).rotation_degrees.x
		_flight_root = (_body.position.y - _flight_lift) / _body.scale.y
	_anim_frame = clampf(maxf(_anim_frame, at), f - 1.0, f)
	var pose := StateTracks.sample(key, _state_track_frame(), _fighter.tuning, stance_pose())
	if _is_get_up_roll():
		_ease_from_lying(pose, DodgeFlight.lean_share(StateTracks.flight_of(key), _anim_frame))
	return pose


func _is_get_up_roll() -> bool:
	return _fighter.current_state_name() == &"dodge" and _fighter.dodge_kind() == Fighter.DodgeKind.ROLL


## A get-up roll's limbs leave the lying pose with the body (`lean`: the
## share still in it), not in a frame; its turn and height are _apply_flight's.
func _ease_from_lying(pose: Dictionary, lean: float) -> void:
	if lean <= 0.0:
		return
	var lying := complete_pose(POSES[&"knockdown"])
	# As far as it lay: a Phantom's illusion rolls from standing.
	lean *= clampf(_flight_lean / (lying[&"spin"] as Vector3).x, 0.0, 1.0)
	for j in JOINTS:
		if j != &"spin" and lying.has(j) and pose.has(j):
			pose[j] = (pose[j] as Vector3).lerp(lying[j], lean)


## Where the state track is drawn, in its own frames: the smoothed state
## frame, except an air tech's, stretched over its fall (it lasts until it
## lands; the length is worked out anew each frame, so a rollback is fine).
func _state_track_frame() -> float:
	if _state_key != StateTracks.AIR_FLIP:
		return _anim_frame
	var fall := maxi(_fighter.state_frame() + _fighter.frames_to_land(), 1)
	return _anim_frame / float(fall) * StateTracks.frames_of(_state_key, _fighter.tuning)


## Target of a tracked move: its track sampled at the smoothed frame.
func _track_pose(m: MoveData, pose_key: StringName = &"") -> Dictionary:
	var f := float(_fighter.state_frame())
	var at := f - 1.0 + Engine.get_physics_interpolation_fraction() if SmoothedVisual.enabled else f
	var serial := _fighter.current_move_serial()
	if serial != _anim_serial:
		_anim_serial = serial
		_anim_frame = at
	# Clamped to the current tick so a frame moved back (rollback) is followed.
	_anim_frame = clampf(maxf(_anim_frame, at), f - 1.0, f)
	# Off the floor, a move with an air variant plays that (checked per frame:
	# landing during recovery blends into the grounded track through the springs).
	var key := pose_key if pose_key != &"" else m.pose
	_move_track = MoveTracks.track_for(key, _fighter.is_airborne())
	var frame := _anim_frame
	var extra := _fighter.recovery_extra()
	var hit_end := float(m.startup + m.active)
	if extra > 0 and m.recovery > 0 and frame > hit_end:
		# Feral whiff: the recovery is drawn stretched over its extra frames.
		frame = hit_end + (frame - hit_end) * float(m.recovery) / float(m.recovery + extra)
	var u := MoveTracks.timeline_u(m, frame)
	if m.is_charge_strike():
		u = StrikeMotion.charge_u(_move_track, u, MoveTracks.timeline_u(m, m.charge_frame))
	var pose := MoveTracks.sample(_move_track, u, stance_pose())
	StrikeMotion.follow_through(_move_track, u, pose, _fighter.move_connected(), m.is_heavy)
	return pose


## Idle life added to the target: breathing (chest, shoulders, a small bob)
## and a slow weight shift with the head kept level.
func _with_idle_motion(pose: Dictionary) -> Dictionary:
	var st := _fighter.current_state_name()
	if st != &"charge" and st not in IDLE_STATES:
		return pose
	var a := Tuning.anim
	var shift := lerpf(1.0, a.hurt_weight_shift_scale, _hurt_mix) * (1.0 - _charge_mix)
	return _add_idle_motion(pose, true, _charge_depth(), shift, st == &"idle")


## Breath depth for the current charge / hurt mix (1 idle .. the hurt pant's
## hurt_breath_scale .. charge_breath_scale).
func _charge_depth() -> float:
	var a := Tuning.anim
	return lerpf(lerpf(1.0, a.hurt_breath_scale, _hurt_mix), a.charge_breath_scale, _charge_mix)


## Where the drawn mouth is (world): Tuning.vfx.breath_mouth_offset in the
## head joint's space (a fire breath starts here: BeamVisual).
func mouth_position() -> Vector3:
	var head := _joints.get(&"head") as Node3D
	if head == null:
		return global_position
	return head.global_transform * Tuning.vfx.breath_mouth_offset


## Breath now, -1..1 (+ = in-breath: chest up, aura swelling).
func breath() -> float:
	return sin(_breath_phase * TAU)


## Advance the breath cycle `delta` s, its rate easing toward the charge
## breath while `charging`, else toward the hurt pant while `hurt` (a rate
## change never jumps the cycle).
func _advance_breath(delta: float, charging: bool, hurt := false) -> void:
	var a := Tuning.anim
	var blend := 1.0 - exp(-a.charge_breath_blend * delta)
	_charge_mix = lerpf(_charge_mix, 1.0 if charging else 0.0, blend)
	_hurt_mix = lerpf(_hurt_mix, 1.0 if hurt and not charging else 0.0, blend)
	var want := a.charge_breath_hz if charging else (a.hurt_breath_hz if hurt else a.breath_hz)
	_breath_hz = want if _breath_hz < 0.0 else lerpf(_breath_hz, want, blend)
	_breath_phase = fmod(_breath_phase + _breath_hz * delta, 1.0)


## Idle life on `pose`: the breath (scaled by `depth`) and the weight shift
## (scaled by `shift`); `body` false = only the head (kneeling on its hands).
## `rock` = standing in the fighting stance: the rock between the feet too.
func _add_idle_motion(pose: Dictionary, body := true, depth := 1.0, shift := 1.0, rock := false) -> Dictionary:
	var a := Tuning.anim
	var t := _time + _idle_phase
	var b := breath() * depth
	var w := sin(t * TAU * a.weight_shift_hz) * shift
	var out := pose.duplicate()
	var idle: Dictionary = POSES[&"idle"]
	if not body:
		# Resting on its knees and hands: they stay on the floor, only the
		# head breathes.
		out[&"head"] = (pose.get(&"head", idle[&"head"]) as Vector3) + Vector3(b * a.breath_deg, 0, w * a.weight_shift_deg)
		return out
	out[&"torso"] = (pose.get(&"torso", idle[&"torso"]) as Vector3) + Vector3(b * a.breath_deg, 0, w * a.weight_shift_deg)
	out[&"head"] = (pose.get(&"head", idle[&"head"]) as Vector3) - Vector3(b * a.breath_deg, 0, w * a.weight_shift_deg)
	out[&"sh_l"] = (pose.get(&"sh_l", idle[&"sh_l"]) as Vector3) - Vector3(0, 0, b * a.breath_deg)
	out[&"sh_r"] = (pose.get(&"sh_r", idle[&"sh_r"]) as Vector3) + Vector3(0, 0, b * a.breath_deg)
	out[ROOT] = (pose.get(ROOT, idle[ROOT]) as Vector3) + Vector3(0, b * a.breath_bob, 0)
	if rock:
		_add_stance_rock(out, t, shift)
	return out


## The fighting stance never stands dead still (Tuning.anim stance_*): the
## weight rocks between the lead and rear foot, sinking into the knees at
## each end, and the fists drift behind it, the rear one later and less so
## the arms never move as a pair. The legs swing against the rock to leave
## the boots where they are (ground_feet does the height).
func _add_stance_rock(out: Dictionary, t: float, amount: float) -> void:
	var a := Tuning.anim
	var phase := t * TAU * a.stance_rock_hz
	var fore := sin(phase) * amount  # + = onto the lead foot (-Z)
	out[ROOT] = (out[ROOT] as Vector3) - Vector3(0, fore * fore * a.stance_dip, fore * a.stance_rock)
	var swing := rad_to_deg(fore * a.stance_rock / HIP_HEIGHT)
	for leg in LEG_JOINTS:
		out[leg[0]] = (out.get(leg[0], _rest[leg[0]]) as Vector3) - Vector3(swing, 0, 0)
		out[leg[2]] = (out.get(leg[2], _rest[leg[2]]) as Vector3) + Vector3(swing, 0, 0)
	var lead := sin(phase - a.stance_lead_lag * TAU) * amount * a.stance_hand_deg
	var rear := sin(phase - a.stance_rear_lag * TAU) * amount * a.stance_hand_deg * a.stance_rear_share
	out[&"sh_l"] = (out[&"sh_l"] as Vector3) + Vector3(lead, 0, 0)
	out[&"el_l"] = (out.get(&"el_l", _rest[&"el_l"]) as Vector3) - Vector3(lead * a.stance_elbow_share, 0, 0)
	out[&"sh_r"] = (out[&"sh_r"] as Vector3) + Vector3(rear, 0, 0)
	out[&"el_r"] = (out.get(&"el_r", _rest[&"el_r"]) as Vector3) - Vector3(rear * a.stance_elbow_share, 0, 0)


## Follow-through: the head trails the torso's turn (counter-rotates by the
## torso's sprung angular velocity), then catches up.
func _apply_head_lag() -> void:
	var a := Tuning.anim
	var lag := _springs.velocity(&"torso") * a.head_lag
	var m := a.head_lag_max_deg
	var head: Node3D = _joints[&"head"]
	head.rotation_degrees -= Vector3(clampf(lag.x, -m, m), clampf(lag.y, -m, m), clampf(lag.z, -m, m))


## `pose` with the joints it leaves out filled in: the body and legs from
## NEUTRAL (missing arms stay out: the caller's base, the idle guard), and
## (Tuning.anim "Rig") the chest takes chest_twist_share of the torso twist
## (the waist keeps the rest), each ankle flattens its boot against the floor. Poses and tracks
## are written for the waist+chest as one torso; setting &"chest" or an
## ankle explicitly opts out. Every pose goes through this (the visual,
## tests and tools), so they all see the same body.
static func complete_pose(pose: Dictionary) -> Dictionary:
	var a := Tuning.anim
	var out := pose.duplicate()
	for j in NEUTRAL_FILL:
		if not out.has(j):
			out[j] = NEUTRAL[j]
	if not pose.has(&"chest"):
		var t: Vector3 = out[&"torso"]
		# Only the twist: the chest pivot sits on the waist's vertical axis, so
		# splitting Y keeps the shoulders where the pose put them; splitting
		# pitch/roll would curve the spine instead.
		out[&"torso"] = Vector3(t.x, t.y * (1.0 - a.chest_twist_share), t.z)
		out[&"chest"] = Vector3(0, t.y * a.chest_twist_share, 0)
	for sfx in ["_l", "_r"]:
		var an := StringName("an" + sfx)
		if pose.has(an):
			continue
		var hip: Vector3 = out[StringName("hip" + sfx)]
		var kn: Vector3 = out[StringName("kn" + sfx)]
		out[an] = Vector3(clampf(-(hip.x + kn.x), -a.ankle_max_deg, a.ankle_max_deg), 0, 0)
	return out


## Every joint + root at rest (the completed idle pose): what a channel
## missing from a target falls back to.
static func rest_pose() -> Dictionary:
	return complete_pose(POSES[&"idle"])


## SmoothedVisual.snap, and nothing carried from a dodge before it.
func snap() -> void:
	super()
	_flight_own = Vector3.ZERO
	_flight_carry = Vector3.ZERO
	_flight_offset = Vector3.ZERO


## Snap straight to `pose` (completed; no springs, no overlays): tests and
## tools that measure or render a pose. `flight`: a dodge track's turn and
## lift on top (StateTracks.flight; its travel isn't drawn).
func snap_to_pose(pose: Dictionary, flight := Vector3.ZERO) -> void:
	var full := complete_pose(pose)
	var rest := rest_pose()
	for j in JOINTS:
		(_joints[j] as Node3D).rotation_degrees = full.get(j, rest[j])
	# Scaled like _process does, so a character's body_scale snaps true.
	_body.position = (full.get(ROOT, rest[ROOT]) as Vector3) * _body.scale.y
	_set_flight(flight)
	sync_skeleton()


## Draw the body as the rig stands. A hand on the weapon turns round its
## grip; only the drawn hand: the wrist joint, which carries the weapon and
## the poses, stays.
func sync_skeleton() -> void:
	if _skeleton == null:
		return
	FighterModel.sync_pose(_skeleton, _rig)
	if is_weapon_gripped():
		var wrist := _joints[&"wr_r"] as Node3D
		_skeleton.set_bone_pose_rotation(_skeleton.find_bone(&"wr_r"),
			wrist.quaternion * Quaternion(Vector3.UP, deg_to_rad(WEAPON_HAND_TURN)))


## Spring toward `pose` for `delta` seconds and show it, as _process does for
## a fighter (head and wrist lag included; no other state overlays):
## tools without a Fighter (tools/anim_viewer) play tracks through this.
## `tracked` = the stiffer track springs (attacks, state tracks); `flight`:
## a dodge track's turn and lift on top (StateTracks.flight; the body stays
## where it is, its travel isn't drawn).
func drive_pose(pose: Dictionary, delta: float, tracked := true, flight := Vector3.ZERO) -> void:
	var a := Tuning.anim
	var hz := a.track_spring_hz if tracked else a.spring_hz
	var zeta := a.track_spring_damping if tracked else a.spring_damping
	_springs.step(complete_pose(pose), _rest, delta, hz, zeta, a.max_substep, a.max_substeps)
	for j in JOINTS:
		(_joints[j] as Node3D).rotation_degrees = _springs.value(j)
	_body.position = _springs.value(ROOT) * _body.scale.y
	_apply_head_lag()
	_apply_wrist_lag()
	_set_flight(flight)
	ground_feet(false)  # no Fighter: it may be an air pose, only lift
	var tail_authored := pose_uses_tail(pose)
	_update_tail(delta, tail_authored, tracked, false, false, 0.0, 0.0, false)
	_ground_tail()
	sync_skeleton()


## Tools and tests without a Fighter: one frame of the walk going `velocity`
## (fighter space, m/s: x = right, y = forward) and turning `turn_rate`
## (rad/s, + = left) on the idle pose, the body held in place (the floor
## runs under it, a treadmill). Zero velocity stops: the feet settle into
## the stance, then the walk fades. `dash_phase` (Fighter.dash_phase): a
## dash going `velocity` instead, on its own pose (0 startup, 1 travel: the
## run; 2 end lag: the skid).
func drive_walk(velocity: Vector2, delta: float, turn_rate := 0.0, dash_phase := -1) -> void:
	var a := Tuning.anim
	# Turning (rad/s, + = left): as much turn as _update_turn would measure,
	# so a turn in place plays the gait's pivot steps.
	_turn_amount = clampf(absf(turn_rate) / deg_to_rad(a.turn_full_rate_deg), 0.0, 1.0)
	var target := _rest
	if dash_phase >= 0:
		target = complete_pose(POSES[DASH_POSES[dash_phase]])
	_springs.step(target, _rest, delta, a.spring_hz, a.spring_damping, a.max_substep, a.max_substeps)
	for j in JOINTS:
		(_joints[j] as Node3D).rotation_degrees = _springs.value(j)
	_body.position = _springs.value(ROOT) * _body.scale.y
	_run(dash_phase >= 0)
	if own_floor:
		_update_shadow()  # it travels (a floor of its own, not a treadmill)
	_drive_gait(velocity * delta, turn_rate * delta, delta,
		velocity != Vector2.ZERO and dash_phase != 2, dash_phase < 0, dash_phase == 2, dash_phase >= 0)
	_walk_legs()
	ground_feet(false)
	var walk_share := _gait.weight * (1.0 - _gait.turn_share)
	_update_tail(delta, false, false, false, dash_phase == 0 or dash_phase == 1, walk_share, turn_rate, false)
	_ground_tail()
	sync_skeleton()


## True when this visual's model has dragon tail geometry.
func has_tail() -> bool:
	return _has_tail


## Current procedural tail wiggle weight (0 = authored tail / grounded, 1 = free).
func tail_wiggle_weight() -> float:
	return _tail_wiggle_weight


## True when `pose` explicitly poses any tail bone (non-zero rotation).
static func pose_uses_tail(pose: Dictionary) -> bool:
	for j in TAIL_JOINTS:
		if pose.has(j) and not (pose[j] as Vector3).is_zero_approx():
			return true
	return false


## Dragon tail procedural motion (Tuning.anim "Tail"): travelling S-wave
## wiggle, state lift/droop, inertial yaw follow-through from turns and torso
## twists, and child-segment whip lag. Smoothly fades wiggle to 0 during
## authored tail attacks (`tail_authored`) and grounded states so authored
## keyframes stay exact while transitions never pop.
func _update_tail(delta: float, tail_authored: bool, attacking: bool, charging: bool,
		dashing: bool, walk_amount: float, turn_rate: float, grounded: bool) -> void:
	if not _has_tail:
		return
	var a := Tuning.anim
	var blend := 1.0 - exp(-a.tail_wiggle_blend_rate * maxf(delta, 0.0))
	var want_w := 0.0 if (tail_authored or grounded) else (a.tail_attack_wiggle_scale if attacking else 1.0)
	_tail_wiggle_weight = lerpf(_tail_wiggle_weight, want_w, blend)
	var move_mix := clampf(walk_amount + (1.0 if dashing else 0.0), 0.0, 1.0)
	var charge_mix := 1.0 if charging else _charge_mix
	var want_hz := lerpf(a.tail_wiggle_hz, a.tail_hurt_wiggle_hz, _hurt_mix)
	want_hz = lerpf(want_hz, a.tail_walk_wiggle_hz, move_mix)
	want_hz = lerpf(want_hz, a.tail_charge_wiggle_hz, charge_mix)
	_tail_hz = want_hz if _tail_hz < 0.0 else lerpf(_tail_hz, want_hz, blend)
	_tail_phase = fmod(_tail_phase + _tail_hz * maxf(delta, 0.0), 1.0)
	var amp := lerpf(1.0, a.tail_hurt_amp_scale, _hurt_mix)
	amp = lerpf(amp, a.tail_walk_amp_scale, move_mix)
	amp = lerpf(amp, a.tail_charge_amp_scale, charge_mix)
	var want_lift := 0.0
	if not tail_authored and not grounded:
		if dashing:
			want_lift += a.tail_dash_lift_deg
		want_lift += a.tail_charge_lift_deg * charge_mix
		want_lift += a.tail_hurt_droop_deg * _hurt_mix
	_tail_lift = lerpf(_tail_lift, want_lift, blend)
	var full_turn := maxf(deg_to_rad(a.turn_full_rate_deg), 0.01)
	var turn_lag := clampf(-turn_rate / full_turn, -1.5, 1.5) * a.tail_turn_lag_deg
	var twist_vel := _springs.velocity(&"torso").y + _springs.velocity(&"spin").y
	var twist_lag := clampf(-twist_vel * a.tail_torso_lag, -a.tail_whip_lag_max_deg, a.tail_whip_lag_max_deg)
	var want_inertia := 0.0 if (tail_authored or grounded) else (turn_lag + twist_lag)
	_tail_inertia = lerpf(_tail_inertia, want_inertia, blend)
	var count := TAIL_JOINTS.size()
	var denom := float(maxi(count - 1, 1))
	for i in count:
		var frac := float(i) / denom
		var gain := lerpf(a.tail_base_gain, 1.0, frac)
		var phase := _tail_phase * TAU - float(i) * a.tail_wave_lag_rad
		var wiggle := Vector3(
			sin(phase * 2.0 + PI * 0.5) * a.tail_wiggle_pitch_deg,
			sin(phase) * a.tail_wiggle_yaw_deg,
			cos(phase) * a.tail_wiggle_roll_deg,
		) * (amp * gain * _tail_wiggle_weight)
		var lift_share := 1.0 - 0.65 * frac
		var inertia_share := 0.25 + 0.15 * frac
		var n: Node3D = _joints[TAIL_JOINTS[i]]
		n.rotation_degrees += wiggle + Vector3(_tail_lift * lift_share, _tail_inertia * inertia_share, 0.0)
	_apply_tail_lag(tail_authored)


## Each distal tail bone trails its parent bone's angular velocity (like
## _apply_wrist_lag), adding whip follow-through to strikes and reactions.
func _apply_tail_lag(tail_authored: bool) -> void:
	var a := Tuning.anim
	var scale := a.tail_attack_whip_scale if tail_authored else 1.0
	var m := a.tail_whip_lag_max_deg
	for i in range(1, TAIL_JOINTS.size()):
		var lag := _springs.velocity(TAIL_JOINTS[i - 1]) * a.tail_whip_lag * scale
		var n: Node3D = _joints[TAIL_JOINTS[i]]
		n.rotation_degrees -= Vector3(clampf(lag.x, -m, m), clampf(lag.y, -m, m), clampf(lag.z, -m, m))


## Tail floor clearance: lifts any tail segment that dips below world y = 0
## (plus tail_floor_clearance) around the shortest axis toward UP, so dynamic
## crouches, walk bobs, wiggles and knockdowns drape cleanly over the floor
## instead of clipping through it.
func _ground_tail() -> void:
	if not _has_tail or _skeleton == null:
		return
	_ensure_tail_points()
	var floor_y := _floor_y() + Tuning.anim.tail_floor_clearance
	var parent_xf := _pelvis()
	for i in TAIL_JOINTS.size():
		var bone: Node3D = _joints[TAIL_JOINTS[i]]
		var pts := _tail_points[i]
		if pts.is_empty():
			parent_xf = parent_xf * bone.transform
			continue
		# Skip vertices around the pivot (joint-seal sphere, the segment's thick
		# root ring): not far enough along the bone for turning it to lift them,
		# and trying stands the whole tail up (through a body lying down).
		var min_lever := 0.08
		var along := _tail_axes[i]
		var child_pad := _tail_pivot_radii[i + 1] if i + 1 < TAIL_JOINTS.size() else 0.0
		var child_pivot := TAIL_PIVOTS[i + 1] if i + 1 < TAIL_JOINTS.size() else Vector3.ZERO
		for pass_i in 3:
			var tb := parent_xf * bone.transform
			var low_y := INF
			var low_p := Vector3.ZERO
			var pad := 0.0
			for p in pts:
				if p.dot(along) < min_lever:
					continue
				var wp := tb * p
				if wp.y < low_y:
					low_y = wp.y
					low_p = wp
					pad = 0.0
			if child_pad > 0.0:
				var cp := tb * child_pivot
				if cp.y - child_pad < low_y:
					low_y = cp.y - child_pad
					low_p = cp
					pad = child_pad
			if low_y >= floor_y - GROUND_EPSILON:
				break
			var r := low_p - tb.origin
			var r_len := r.length()
			if r_len < min_lever:
				break
			var axis := r.cross(Vector3.UP)
			if axis.length_squared() < 1e-6:
				axis = parent_xf.basis * Vector3.LEFT
			axis = axis.normalized()
			var want_y := clampf((floor_y + pad) - tb.origin.y, -r_len, r_len * 0.95)
			var a0 := asin(clampf(r.y / r_len, -1.0, 1.0))
			var a1 := asin(clampf(want_y / r_len, -1.0, 1.0))
			var theta := clampf(a1 - a0, 0.0, PI * 0.65)
			if theta <= 1e-5:
				break
			var local_axis := (parent_xf.basis.inverse() * axis).normalized()
			bone.basis = (Basis(local_axis, theta) * bone.basis).orthonormalized()
		parent_xf = parent_xf * bone.transform


## Extreme points per tail bone, looked up once (needs the model).
func _ensure_tail_points() -> void:
	if not _tail_points.is_empty() or _skeleton == null:
		return
	_tail_pivot_radii.clear()
	_tail_axes.clear()
	for j in TAIL_JOINTS:
		var pts := FighterModel.hull_points(_skeleton, _skeleton.find_bone(j))
		_tail_points.append(pts)
		var rad := 0.0
		var has_far := false
		for p in pts:
			var d := p.length()
			if d >= 0.12:
				has_far = true
			else:
				rad = maxf(rad, d)
		if not has_far:
			for p in pts:
				rad = maxf(rad, p.length())
		_tail_pivot_radii.append(rad)
		var next := _tail_axes.size() + 1
		var to_end := Vector3.ZERO
		if next < TAIL_PIVOTS.size():
			to_end = TAIL_PIVOTS[next]
		else:  # the tip: toward the middle of its vertices
			for p in pts:
				to_end += p
		_tail_axes.append(to_end.normalized())


## Kicks a spring impulse down the tail chain (base gentler, tip livelier).
func _kick_tail(dv: Vector3) -> void:
	if not _has_tail:
		return
	var denom := float(maxi(TAIL_JOINTS.size() - 1, 1))
	for i in TAIL_JOINTS.size():
		var w := lerpf(0.6, 1.0, float(i) / denom)
		_springs.kick(TAIL_JOINTS[i], dv * w)


## Wrists trail the forearm's swing, then catch up (a snap at the end).
func _apply_wrist_lag() -> void:
	var a := Tuning.anim
	var m := a.wrist_lag_max_deg
	for sfx in ["_l", "_r"]:
		var lag := _springs.velocity(StringName("el" + sfx)) * a.wrist_lag
		var wr: Node3D = _joints[StringName("wr" + sfx)]
		wr.rotation_degrees -= Vector3(clampf(lag.x, -m, m), clampf(lag.y, -m, m), clampf(lag.z, -m, m))


## Maps a non-attack current_pose() to a POSES key (states sharing a name
## with a move pose, or with phases of their own).
static func pose_id_for(id: StringName, state_name: StringName, frame: int, tuning: FighterTuning,
		duck_variant := 0, p_hold_kind: StringName = &"", p_holding: bool = false,
		p_hold_stage: int = 0) -> StringName:
	match state_name:
		&"dodge":
			if id != &"duck":
				return id
			# Low until the duck can chain (GH: low +2..+10), then rise.
			if tuning != null and frame > tuning.duck_chain_from_frame:
				return &"idle"
			return DUCK_POSES[duck_variant % DUCK_POSES.size()]
		&"walk", &"teleport":
			return &"idle"  # teleporting fighters are hidden anyway
		&"entering":
			return &"idle"  # appears via the reappear effect
		&"downed", &"out":
			return &"knockdown"  # lying on the floor
		&"revive":
			return &"charge"  # crouched over the downed teammate, powering up
		&"dash":
			# Fighter.dash_phase() from the state frame: startup / travel / end lag.
			if tuning == null:
				return &"dash"
			return DASH_POSES[Fighter.dash_phase_for(tuning, frame)]
		&"throw":
			# Holding the victim through a hold or break window, then the toss.
			if p_holding:
				match p_hold_kind:
					&"armlock":
						return &"throw_armlock"
					&"bite":
						return &"throw_bite"
					&"carry":
						return &"throw_carry"
					&"swing":
						return &"throw_swing"
					&"lasso":
						return &"throw_lasso_pull"
					&"powerbomb", &"cloak":
						return &"throw_overhead"
					&"title_match":
						return &"throw_overhead" if p_hold_stage != 1 else &"throw_carry"
			var hold := tuning.throw_break_frames if tuning != null else 0
			if p_hold_kind == &"lasso" and frame < hold:
				return &"throw_lasso_taut"
			return &"throw_hold" if frame < hold else &"throw_toss"
	return id


## Co-op: a KO'd enemy (KO is final, the director removes it after
## Tuning.coop.enemy_fade_frames) stays solid for ko_fade_delay_ratio of that
## time, then fades out. Downable teammates go DOWNED instead and never fade.
func _update_ko_fade(delta: float) -> void:
	var cfg := _fighter.director.config if _fighter.director != null else null
	var fading := cfg != null and cfg.mode == MatchConfig.Mode.COOP and _fighter.is_ko() \
			and not _fighter.downable
	_ko_time = _ko_time + delta if fading else 0.0
	var total := Tuning.coop.enemy_fade_frames / float(Tuning.match_rules.tick_rate)
	var delay := total * Tuning.vfx.ko_fade_delay_ratio
	var a := clampf((_ko_time - delay) / maxf(total - delay, 0.001), 0.0, 1.0) if fading else 0.0
	if is_equal_approx(a, _fade):
		return
	_fade = a
	var drawn := _body.find_children("*", "MeshInstance3D", true, false)
	if _weapon != null and _weapon.get_parent() == self:  # (thrown: not on the body)
		drawn.append_array(_weapon.find_children("*", "MeshInstance3D", true, false))
	for node in drawn:
		(node as GeometryInstance3D).transparency = a


## 0 = solid .. 1 = fully faded (co-op KO fade).
func fade_amount() -> float:
	return _fade


## The walk (WalkGait) this frame, from the drawn body's travel and turn
## since the last one: the cycle advances, then its body overlay (bob, sway,
## pelvis turn, lean, arm swing) goes on the joints. The legs follow after
## every other overlay (_walk_legs).
func _update_walk(delta: float) -> void:
	var a := Tuning.anim
	var g := global_transform
	var moved := Vector2.ZERO
	var turned := 0.0
	if _walk_seen:
		var b := _walk_from.basis.orthonormalized()
		var d := g.origin - _walk_from.origin
		moved = Vector2(d.dot(b.x), -d.dot(b.z))
		turned = wrapf(_yaw_of(g.basis) - _yaw_of(b), -PI, PI)
		# walk_snap_distance per sim tick the frame spans: a slow frame (a
		# weak web device) covers several ticks of walking.
		var ticks := maxf(1.0, delta * Tuning.match_rules.tick_rate)
		if moved.length() > a.walk_snap_distance * ticks or absf(turned) > deg_to_rad(a.turn_snap_deg):
			_gait.reset()  # a snap (round reset, teleport), not a step
			moved = Vector2.ZERO
			turned = 0.0
	_walk_from = g
	_walk_seen = true
	if is_entry_leaping() or _change() == BossChange.Kind.GOLD:
		_gait.reset()  # carried by the leap, no steps
		return
	var st := _fighter.current_state_name()
	# Dashing, the gait runs (startup and travel) and skids (end lag).
	var dash := _fighter.dash_phase()
	# So does a thrower running with its victim (Mountain carry).
	var hauling := _fighter.is_holding() and _fighter.throw_path() == ThrowPath.CARRY
	_run(dash >= 0 or hauling)
	# A grounded attack holds the track's feet on the ground (WalkGait
	# STRIKE), told how long its lunge still carries the body. Not for a move
	# that turns the whole body on the spin joint (spinning kicks).
	var m := _fighter.current_move()
	var strike := strike_steps and st == &"attack" and m != null and not _fighter.is_airborne() \
			and not MoveTracks.spins(m.pose)
	# The lunge still ahead (m, forward), from the move's lunge frames, so a
	# step goes where the lunge ends even before the body starts moving;
	# none once a started lunge has stopped (it reached its target).
	var lunge_ahead := 0.0
	_gait.lunge_speed = 0.0
	_gait.lunge_wait = 0.0
	if strike and m.lunge_frames > 0 and m.lunge_speed > 0.0:
		var at := _anim_frame if _tracked else float(_fighter.state_frame())
		# The lunge stopped (at the target, or a hit connected): a sim tick
		# past its first (whose travel is drawn a tick late) that moved the
		# body nowhere, outside hitstop. Hitstop and world freezes don't
		# tick the state frame; latched for the attack so the smoothed frames
		# between ticks can't undo it.
		var sf := _fighter.state_frame()
		if sf <= m.lunge_start:
			_lunge_stopped = false
		elif sf != _lunge_tick and sf > m.lunge_start + LUNGE_SEEN_TICKS \
				and _fighter.hitstop_left() == 0 and moved.is_zero_approx():
			_lunge_stopped = true
		_lunge_tick = sf
		var end := float(m.lunge_start + m.lunge_frames)
		var frames := end - maxf(at, float(m.lunge_start))
		# (In hitstop the hit has landed: the lunge is over, no step for it.)
		if not _lunge_stopped and _fighter.hitstop_left() == 0:
			# The window drives the body at lunge_speed; after it, ground
			# friction brakes it to a stop (Fighter._apply_motion).
			var rate := Tuning.match_rules.tick_rate
			var fric := _fighter.tuning.ground_friction
			var v := m.lunge_speed
			if frames <= 0.0:
				# The slide left after it: none if the lunge stopped dead at its target.
				v = minf(maxf(v - fric * (at - end) / rate, 0.0), _fighter.walk_direction().length())
			_gait.lunge_speed = v
			_gait.lunge_wait = maxf(float(m.lunge_start) - at, 0.0) / rate
			lunge_ahead = maxf(frames, 0.0) * m.lunge_speed / rate + _braking_distance(v, fric, 1.0 / rate)
			# The target stops the lunge; a slide already under way (it
			# missed) runs its course, past it too.
			if frames > 0.0:
				lunge_ahead = minf(lunge_ahead, _lunge_room(m))
	# (Behind its shield the Warden walks while guarding.)
	# (The final boss walks away from his sword as he changes.)
	var stepping := ((st == &"guard" and _fighter.shield_up()) or st == &"phase_turn") \
			and moved.length() > SHIELD_STEP_MIN * delta
	stepping = stepping or hauling
	_drive_gait(moved, turned, delta, st == &"walk" or stepping or dash == 0 or dash == 1, st == &"idle", dash == 2,
		dash >= 0, strike, lunge_ahead)


## How far a body sliding at `v` (m/s) goes as `fric` (m/s^2) brakes it
## to a stop, in ticks of `dt` (s): each tick slows it, then moves it.
static func _braking_distance(v: float, fric: float, dt: float) -> float:
	if v <= 0.0 or fric <= 0.0 or dt <= 0.0:
		return 0.0
	var dv := fric * dt
	var n := floorf(v / dv)
	return dt * (n * v - dv * n * (n + 1.0) / 2.0)


## How far a ground lunge of `m` can still go (m) before it stops at its
## target: the lunge runs straight ahead until the hitbox center comes
## within the target's body radius + lunge_stop_reach (Fighter.
## _lunge_arrived); INF if that never happens on this line (no target, a
## radial move, a target off to the side or behind: the full lunge runs).
func _lunge_room(m: MoveData) -> float:
	var f := _fighter
	var at := f.aim_target()
	if at == null or at == f or m.radial or at.is_vanished():
		return INF
	# The hitbox offset is fighter space (+z forward; forward is -basis.z).
	var b := f.global_transform.basis.orthonormalized()
	var fwd := -b.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var off := b.x * m.hitbox_offset.x - b.z * m.hitbox_offset.z
	var d := at.global_position - (f.global_position + off)
	d.y = 0.0
	var r := at.tuning.body_radius + f.tuning.lunge_stop_reach
	if d.length() <= r:
		return 0.0
	# Smallest s >= 0 with |d - fwd * s| <= r.
	var along := d.dot(fwd)
	var disc := along * along - d.length_squared() + r * r
	if disc < 0.0 or along < 0.0:
		return INF
	return maxf(along - sqrt(disc), 0.0)


## The gait walks (the character's GaitStyle at its walk speed) or, `dash`,
## runs (GaitStyle.as_dash at its dash speed).
func _run(dash: bool) -> void:
	_gait.set_style(_dash_style if dash else _walk_style, _dash_speed if dash else _walk_speed)


## Heading (rad, + = turned left) of a fighter's basis.
static func _yaw_of(b: Basis) -> float:
	return atan2(b.z.x, b.z.z)


## One frame of the walk (WalkGait.advance; the pose's own ankles are where
## it starts from and settles onto), then its body overlay on the joints.
func _drive_gait(moved: Vector2, turned: float, delta: float, walking: bool, settle: bool,
		skid := false, dashing := false, strike := false, lunge_ahead := 0.0) -> void:
	var pelvis := _pelvis()
	var ground_from_body := _ground_frame().affine_inverse() * _body.global_transform
	# The pose's hips' height (a deep crouch lets the strike's feet follow).
	# Each hip joint and the leg's length: how far the strike's feet reach.
	var hips := 0.0
	for i in 2:
		var hip := ground_from_body * pelvis * (_joints[LEG_JOINTS[i][0]] as Node3D).transform.origin
		_gait.hip_at[i] = hip
		hips += hip.y * 0.5
	_gait.track_hip = hips
	_gait.leg_full = (_joints[LEG_JOINTS[0][1]] as Node3D).position.length() \
			+ (_joints[LEG_JOINTS[0][2]] as Node3D).position.length()
	# A dash runs (or skids), never pivots: a turn just before it doesn't
	# hold its push-off in pivot steps.
	_gait.advance(moved, turned, delta, walking, settle, 0.0 if dashing else _turn_amount,
			ground_from_body * _ankle(0, pelvis).origin, ground_from_body * _ankle(1, pelvis).origin, skid,
			strike, lunge_ahead)
	var w := _gait.weight
	if w <= 0.0:
		return
	var over := _gait.body_overlay()
	for j: StringName in over:
		var d := (over[j] as Vector3) * w
		if j == ROOT:
			_body.position += d * _body.scale.y
		else:
			(_joints[j] as Node3D).rotation_degrees += d


## The walk's feet on the legs, after every overlay (ground_feet still runs
## after it): leg IK puts each ankle on its WalkGait footfall, the boot at
## its angle and the knee over the toes, blended with the pose by the walk's
## weight. Not while the body flips (spin X/Z).
func _walk_legs() -> void:
	var w := _gait.weight
	if w <= 0.0:
		return
	var spin: Node3D = _joints[&"spin"]
	if not (is_zero_approx(spin.rotation.x) and is_zero_approx(spin.rotation.z)):
		return
	var pelvis := _pelvis()
	var body_from_ground := _body.global_transform.affine_inverse() * _ground_frame()
	var strike := _gait.mode() == WalkGait.Mode.STRIKE
	for i in 2:
		var cur := _ankle(i, pelvis)
		# Striking, the track's own ankle held on the ground (and stepping).
		var f := _gait.strike_foot(i, cur, body_from_ground) if strike else _gait.foot(i, body_from_ground)
		_reach_leg(i, pelvis, cur.origin.lerp(f.origin, w), cur.basis.orthonormalized().slerp(f.basis, w), w)


## WalkGait's ground space: the drawn fighter's frame on the floor (world
## y = 0) under it.
func _ground_frame() -> Transform3D:
	var g := global_transform
	if own_floor:
		return g
	return Transform3D(g.basis.orthonormalized(), Vector3(g.origin.x, 0.0, g.origin.z))


## Height of the floor under the drawn body, in body space (world y = 0, or
## the visual's own plane with own_floor).
func _floor_y() -> float:
	if own_floor:
		return -_body.position.y / _body.scale.y
	var g := _body.global_transform
	return (g.affine_inverse() * Vector3(g.origin.x, 0.0, g.origin.z)).y


## The pelvis (the hips' parent) in body space, as the joints stand now.
func _pelvis() -> Transform3D:
	var torso: Node3D = _joints[&"torso"]
	return _body.global_transform.affine_inverse() * (torso.get_parent() as Node3D).global_transform


## Leg `i`'s ankle (0 = left) in body space, as the joints stand now.
func _ankle(i: int, pelvis: Transform3D) -> Transform3D:
	var leg: Array = LEG_JOINTS[i]
	return pelvis * (_joints[leg[0]] as Node3D).transform * (_joints[leg[1]] as Node3D).transform \
			* (_joints[leg[2]] as Node3D).transform


## The walk's state (tests and tools read it).
func gait() -> WalkGait:
	return _gait


static func _add(d: Dictionary, key: StringName, v: Vector3) -> void:
	d[key] = (d.get(key, Vector3.ZERO) as Vector3) + v


## Turning in place (Tuning.anim "Turn in place"): the drawn body's yaw
## rate this frame (filtered), the fade, the step phase (advancing with the
## angle turned), then turn_overlay on the joints. Only standing states
## (TURN_STATES) step; past Tuning.anim.turn_gait_enter the gait's pivot
## steps (WalkGait TURN: planted feet stepping after the body) take the feet
## over, and the walk's stride does as it fades in (a walking turn only
## leans into it).
func _update_turn(delta: float) -> void:
	var a := Tuning.anim
	var fwd := global_transform.basis.z
	var yaw := atan2(fwd.x, fwd.z)
	var step := 0.0 if is_nan(_last_yaw) else wrapf(yaw - _last_yaw, -PI, PI)
	_last_yaw = yaw
	if absf(step) > deg_to_rad(a.turn_snap_deg):
		step = 0.0  # a snap (round reset, teleport), not a turn
	# Walking or standing (not guarding: rooted, and its facing tracks a
	# circling opponent, no steps wanted there).
	var standing := _fighter.current_state_name() in TURN_STATES
	var rate := step / delta if delta > 0.0 and standing else 0.0
	_turn_rate = lerpf(_turn_rate, rate, 1.0 - exp(-a.turn_rate_smoothing * delta))
	var want := clampf(absf(_turn_rate) / deg_to_rad(a.turn_full_rate_deg), 0.0, 1.0) if standing else 0.0
	_turn_amount = lerpf(_turn_amount, want, 1.0 - exp(-a.walk_blend_rate * delta))
	if _turn_amount < 0.01:
		_turn_amount = 0.0
		_turn_cycles = 0.0
		return
	_turn_cycles = turn_phase_step(_turn_cycles, absf(step), delta)
	_turn_dir = lerpf(_turn_dir, signf(_turn_rate), 1.0 - exp(-a.walk_blend_rate * delta))
	# Locked on, a walk's yaw is the strafe circling the target: no lead
	# then (the chest and head stay on the target). Free roam leans in.
	# The gait's pivot steps (WalkGait TURN) take the feet over from the
	# light steps here; only its stride drops the lead (blended, no pop).
	var walk := _gait.weight
	var stride := walk * (1.0 - _gait.turn_share)
	var lead := _turn_amount * (1.0 if _fighter.is_free_roaming() else 1.0 - stride)
	var over := turn_overlay(_turn_cycles, _turn_dir, _turn_amount * (1.0 - walk), lead)
	for j: StringName in over:
		if j == ROOT:
			_body.position += (over[j] as Vector3) * _body.scale.y
		else:
			(_joints[j] as Node3D).rotation_degrees += over[j] as Vector3


## Step phase after turning `turned` rad over `delta` s from `cycles`: one
## cycle per turn_step_cycle_deg, at most turn_step_max_hz. Not turning, a
## step under way still finishes (no freezing with a foot up).
static func turn_phase_step(cycles: float, turned: float, delta: float) -> float:
	var a := Tuning.anim
	var cap := a.turn_step_max_hz * delta
	var adv := minf(turned / deg_to_rad(a.turn_step_cycle_deg), cap)
	var into_step := fmod(cycles, 0.5)
	if adv <= 0.0 and into_step > 0.0:
		adv = minf(cap, 0.5 - into_step)
	return fmod(cycles + adv, 1.0)


## Turning in place at step phase `cycles` toward `dir` (+1 = turning
## left, -1 = right; in between scales everything down, a blended reversal): joint -> rotation delta (deg) and ROOT -> body offset
## (m, before body scale), added on top of the sprung pose. `steps` scales
## the feet: over the first half of a cycle the inside foot (the one on the
## turn's side) lifts and opens toward the new heading, over the second the
## outside foot follows, the body dipping while a foot is up. `lead` scales
## the waist, chest and head turning into the turn ahead of the feet.
static func turn_overlay(cycles: float, dir: float, steps := 1.0, lead := 1.0) -> Dictionary:
	var a := Tuning.anim
	var out := {}
	if dir == 0.0:
		return out
	if lead > 0.0:
		_add(out, &"torso", Vector3(0, dir * a.turn_torso_lead_deg, 0) * lead)
		_add(out, &"head", Vector3(0, dir * a.turn_head_lead_deg, 0) * lead)
	if steps > 0.0:
		var sn := sin(cycles * TAU)
		var inside := &"_l" if dir > 0.0 else &"_r"
		steps *= absf(dir)
		for sfx: StringName in [&"_l", &"_r"]:
			var up := maxf(sn, 0.0) if sfx == inside else maxf(-sn, 0.0)
			var lift := up * a.turn_step_lift_deg
			_add(out, StringName("hip" + sfx), Vector3(lift, dir * up * a.turn_step_yaw_deg, 0) * steps)
			_add(out, StringName("kn" + sfx), Vector3(-2.0 * lift, 0, 0) * steps)
			# Boot kept flat as the knee lifts (as complete_pose does).
			_add(out, StringName("an" + sfx), Vector3(lift, 0, 0) * steps)
		_add(out, &"sh_l", Vector3(sn * a.turn_arm_deg, 0, 0) * steps)
		_add(out, &"sh_r", Vector3(-sn * a.turn_arm_deg, 0, 0) * steps)
		_add(out, ROOT, Vector3(0, -absf(sn) * a.turn_bob, 0) * steps)
	return out


## Foot grounding (Tuning.anim "Feet"), on the joints as they are now
## (after springs and overlays): a boot below the floor is lifted onto it
## by a two-bone IK on its leg (the knee bends, the thigh re-aims, the boot
## keeps its angle); with `plant`, a boot floating less than
## foot_plant_height is lowered onto it too. The floor is world y = 0 under
## the drawn body, so a jumping or launched fighter's feet are left alone.
## No-op without a model or while the body spins (flips, the get-up
## strike) unless `tilted` (a get-up dodge coming off its back); lying
## states don't call it (their legs lie on the floor).
func ground_feet(plant: bool, tilted := false) -> void:
	if _skeleton == null:
		return
	_ensure_soles()
	var spin: Node3D = _joints[&"spin"]
	# Flips (spin X/Z) tip the legs over; a Y spin (the get-up strike's
	# sweep) leaves the floor contact as it is.
	if not tilted and not (is_zero_approx(spin.rotation.x) and is_zero_approx(spin.rotation.z)):
		return
	var floor_y := _floor_y()
	var pelvis := _pelvis()
	for i in 2:
		# A pass is exact for a hinge knee; a knee with twist/roll (or a
		# straight leg, where the reach clamps) lands close, so refine.
		for pass_i in GROUND_PASSES:
			if not _ground_leg(i, pelvis, floor_y, plant):
				break


## Whether a get-up dodge is still on the floor: any tilt left is the lying
## pose easing off, not a flip.
func _is_rolling_up() -> bool:
	return _is_get_up_roll() and _flight_lift <= 0.0


## Lowest point (body space) of leg `i`'s boot with its ankle at `ankle`.
func _sole_low(i: int, ankle: Transform3D) -> float:
	var low := INF
	for p in _sole_points[i]:
		low = minf(low, (ankle * p).y)
	return low


## Boot support points per leg, looked up once (needs the model).
func _ensure_soles() -> void:
	if not _sole_points.is_empty() or _skeleton == null:
		return
	for sfx in ["_l", "_r"]:
		_sole_points.append(FighterModel.support_points(_skeleton, _skeleton.find_bone("an" + sfx)))


## One IK pass on leg `i` (ground_feet); false when the boot needed none.
func _ground_leg(i: int, pelvis: Transform3D, floor_y: float, plant: bool) -> bool:
	if _sole_points[i].is_empty():
		return false
	var ta := _ankle(i, pelvis)
	var gap := _sole_low(i, ta) - floor_y
	if gap >= 0.0 and (not plant or gap > Tuning.anim.foot_plant_height):
		return false
	if absf(gap) < GROUND_EPSILON:
		return false
	_reach_leg(i, pelvis, ta.origin - Vector3(0, gap, 0), ta.basis)  # the boot keeps its angle
	return true


## Two-bone IK on leg `i` (body space): the knee bends so the ankle reaches
## `target` (as far as the leg reaches), the thigh re-aims at it and, by
## `knee_turn` (0..1), rolls about the hip-ankle line until the knee bends
## toward the boot's toes; the boot ends at `boot`.
func _reach_leg(i: int, pelvis: Transform3D, target: Vector3, boot: Basis, knee_turn := 0.0) -> void:
	var leg: Array = LEG_JOINTS[i]
	var hip: Node3D = _joints[leg[0]]
	var kn: Node3D = _joints[leg[1]]
	var an: Node3D = _joints[leg[2]]
	var th := pelvis * hip.transform
	var tk := th * kn.transform
	var ta := tk * an.transform
	var h := th.origin
	var l1 := tk.origin.distance_to(h)
	var l2 := ta.origin.distance_to(tk.origin)
	var lo := absf(l1 - l2) + 1e-3
	var hi := l1 + l2 - 1e-3
	var b0 := PI - knee_angle(l1, l2, clampf(ta.origin.distance_to(h), lo, hi))
	var b1 := PI - knee_angle(l1, l2, clampf(target.distance_to(h), lo, hi))
	# Knees bend with -X (shin back); a knee bent the other way keeps its sense.
	kn.rotation.x += -(b1 - b0) if kn.rotation.x <= 0.0 else b1 - b0
	tk = th * kn.transform
	var from := ((tk * an.transform).origin - h).normalized()
	var to := (target - h).normalized()
	if from.dot(to) < 0.999999:
		th.basis = Basis(Quaternion(from, to)) * th.basis
	if knee_turn > 0.0:
		# The knee hinges about the thigh's X: square it to the plane of the
		# hip-ankle line and the toes.
		var hinge := th.basis.x
		hinge -= to * hinge.dot(to)
		var want := to.cross(boot * Vector3.FORWARD)
		if hinge.length_squared() > 1e-6 and want.length_squared() > 1e-6:
			th.basis = Basis(to, hinge.signed_angle_to(want, to) * knee_turn) * th.basis
	hip.basis = (pelvis.basis.inverse() * th.basis).orthonormalized()
	tk = th * kn.transform
	an.basis = (tk.basis.inverse() * boot).orthonormalized()


## Inner knee angle (rad) of a leg with thigh `l1` and shin `l2` whose hip
## and ankle are `d` apart (PI = straight).
static func knee_angle(l1: float, l2: float, d: float) -> float:
	return acos(clampf((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0))


## A thrower's hands on its victim: two-bone IK on both arms after every
## other overlay, onto the victim's waist (its ankles in a Giant swing), eased
## in at the grab and trailing after it once it is let go. The belt, the maw
## and a cloaked drag hold it without hands.
func _grip_victim(delta: float) -> void:
	var a := Tuning.anim
	var f := _fighter
	var victim: Fighter = null
	if f.director != null and f.hold_kind() not in HANDLESS_HOLDS:
		var slot := f.grabbed_victim_slot()
		victim = f.director.fighter_for_slot(slot) if slot >= 0 else null
	if victim != null:
		_grip_on = SmoothedVisual.of(victim) as FighterVisual
	_grip = move_toward(_grip, 1.0 if victim != null else 0.0,
			delta / (a.grip_in_time if victim != null else a.grip_out_time))
	if f.current_state_name() != &"throw":
		_grip = 0.0
	if _grip <= 0.0 or not is_instance_valid(_grip_on):
		return
	var ankles := f.throw_path() == ThrowPath.SWING
	var side := global_basis.x.normalized()  # each hand keeps its side, whichever way up it is
	for i in 1 if _sword_in_hand() else 2:  # the left hand alone
		var at: Vector3
		if ankles:  # (it faces the thrower: its right is on the left hand's side)
			at = (_grip_on._joints[LEG_JOINTS[1 - i][2]] as Node3D).global_position
		else:
			at = (_grip_on._joints[&"torso"] as Node3D).to_global(Vector3(0.0, a.grip_at.y, 0.0)) \
					+ side * ((-1.0 if i == 0 else 1.0) * a.grip_at.x * _grip_on._body.scale.x)
		_reach_arm(ARM_JOINTS[i], at, _grip)


## Two-bone IK: arm `arm` (shoulder, elbow, wrist) turned and bent by `w`
## (0..1) so the hand reaches `at` (world), as far as it goes.
func _reach_arm(arm: Array, at: Vector3, w: float) -> void:
	var sh: Node3D = _joints[arm[0]]
	var el: Node3D = _joints[arm[1]]
	var wr: Node3D = _joints[arm[2]]
	var to := (sh.get_parent() as Node3D).to_local(at) - sh.position
	if to.length_squared() < 1e-6:
		return
	var l1 := el.position.length()
	var l2 := wr.position.length() + HAND_REACH
	var d := clampf(to.length(), absf(l1 - l2) + 1e-3, l1 + l2 - 1e-3)
	el.rotation = el.rotation.lerp(Vector3(PI - knee_angle(l1, l2, d), 0.0, 0.0), w)
	var hand := sh.basis * (el.position + el.basis * (wr.position.normalized() * l2))
	var turn := Quaternion(hand.normalized(), to.normalized())
	sh.basis = (Basis(Quaternion.IDENTITY.slerp(turn, w)) * sh.basis).orthonormalized()


## Overlays that aren't static poses: a dodge's flight (backflip spin/arc,
## the drawn travel), charge shake, taunt wave, thrown sway (the walk is
## _update_walk).
func _apply_procedural(delta: float) -> void:
	var f := _fighter
	var own_was := _flight_own
	var flying := false
	_flight_own = Vector3.ZERO
	_flight_lift = 0.0
	match f.current_state_name():
		&"dodge":
			if StateTracks.flight_of(_state_key) != &"":
				_apply_flight(StateTracks.flight_of(_state_key))
				flying = true
		&"attack":
			var m := f.current_move()
			if m != null and m.pose == &"getup_kick" and f.attack_phase() == 1:
				var p := clampf((f.state_frame() - m.startup) / float(maxi(m.active, 1)), 0.0, 1.0)
				var spin: Node3D = _joints[&"spin"]
				spin.rotation_degrees.y = GETUP_SPIN_DEG * p
		&"charge":
			_body.position.x += sin(_time * 60.0) * 0.01
		&"thrown":
			var s := sin(_time * TAU * THROWN_SWAY_HZ) * THROWN_SWAY_DEG
			_add_rot(&"hip_l", s)
			_add_rot(&"hip_r", -s)
			_add_rot(&"head", s * 0.5)
	_carry_flight(own_was, flying and not _state_track_restarted, delta)


## The drawn travel: the flight's own offset this frame, plus what a flight
## cut short left (a counter off a perfect dodge, a hit, a dodge chained
## early, a rollback moving it: the offset `own_was` it had would otherwise
## drop at once), easing off at Tuning.anim.flight_carry_rate so the body
## slides onto the sim's instead of jumping there. `continued`: the same
## flight as last frame.
func _carry_flight(own_was: Vector3, continued: bool, delta: float) -> void:
	_flight_carry *= exp(-Tuning.anim.flight_carry_rate * delta)
	if not continued:
		_flight_carry += own_was - _flight_own
	if _flight_carry.length_squared() < CARRY_REST * CARRY_REST:
		_flight_carry = Vector3.ZERO
	_flight_offset = _flight_own + _flight_carry
	if _flight_offset != Vector3.ZERO:
		_body.position += global_transform.affine_inverse().basis * _flight_offset


## The dodge track's flight `kind` (DodgeFlight) on the track's smoothed
## frame: the body turns over the hips and rises, and its travel
## (_flight_own) is drawn DodgeFlight.drawn_scale of the way the sim has
## carried it since the dodge began (held back in a backflip's crouch,
## easing into a sway's stop; never ahead: where the sim's travel ends they
## meet, and a travel cut short by a wall is drawn short).
func _apply_flight(kind: StringName) -> void:
	var t := _fighter.tuning
	var at := _state_track_frame()
	var fl := DodgeFlight.sample(kind, at, t)
	var sim := DodgeFlight.sim_share(kind, at, t)
	if _state_track_restarted:
		# First seen now (frame 0, or later after a rollback): back to where
		# the sim's travel began.
		_flight_from = global_position - DodgeFlight.sim_travel(kind, t, global_transform.basis) * sim
	var travelled := global_position - _flight_from
	travelled.y = 0.0
	_flight_own = travelled * (DodgeFlight.drawn_scale(fl.z, sim) - 1.0)
	var lean := DodgeFlight.lean_share(kind, at) if _is_get_up_roll() else 0.0
	if lean > 0.0:
		fl.x += _flight_lean * lean
		_body.position.y = lerpf(_body.position.y, _flight_root * _body.scale.y, lean)
	_set_flight(fl)
	if lean > 0.0:
		_lift_boots()


## Raise the body until its lowest boot is on the floor: rising off its back
## it is tipped over, and the leg IK alone would fold the legs under it.
func _lift_boots() -> void:
	if _skeleton == null:
		return
	_ensure_soles()
	var pelvis := _pelvis()
	var low := INF
	for i in 2:
		low = minf(low, _sole_low(i, _ankle(i, pelvis)))
	if low < INF:
		_body.position.y += maxf(_floor_y() - low, 0.0) * _body.scale.y


## Turn the body `flight.x` degrees back over the hips and lift it
## `flight.y` m (times its height scale): a DodgeFlight sample's turn and
## lift (its travel is _apply_flight's).
func _set_flight(flight: Vector3) -> void:
	if flight.x != 0.0:
		# Wrapped: a turn done is 0, so the foot IK (ground_feet) runs again.
		(_joints[&"spin"] as Node3D).rotation_degrees.x = wrapf(flight.x, -180.0, 180.0)
	_flight_lift = flight.y * _body.scale.y
	_body.position.y += _flight_lift


## Head look-at (Tuning.anim "Look at"): in LOOK_STATES the head turns
## toward the aim target's head (the soft target in free roam), the chest
## taking look_chest_share of the sideways turn; eased in and out, added on
## top of the posed joints.
func _update_look(delta: float) -> void:
	var a := Tuning.anim
	var head: Node3D = _joints[&"head"]
	var want := Vector2.ZERO
	var t := _fighter.aim_target()
	if t != null and t != _fighter and not t.is_vanished() and _fighter.current_state_name() in LOOK_STATES:
		var inv := global_transform.affine_inverse()
		want = look_want(inv * look_point(t) - inv * head.global_position)
	_look = _look.lerp(want, 1.0 - exp(-a.look_rate * delta))
	if _look.length_squared() < 1e-6:
		_look = Vector2.ZERO
		return
	# Turned about the body's own up (not the chest's local Y, which a lean
	# tips over: that would roll the head), pitched about the head's side.
	# Worked in the unscaled rig (body space, where poses live), so a
	# character's body_scale doesn't shear the joints.
	var chest: Node3D = _joints[&"chest"]
	var chest_yaw := deg_to_rad(_look.x * a.look_chest_share)
	chest.basis = Basis(_rig_parent(chest).inverse() * Vector3.UP, chest_yaw) * chest.basis
	var to_parent := _rig_parent(head).inverse()
	head.basis = Basis(to_parent * Vector3.UP, deg_to_rad(_look.x) - chest_yaw) * head.basis
	head.basis = Basis(head.basis.x.normalized(), deg_to_rad(_look.y)) * head.basis


## Rotation of `n`'s parent joint in body space (the rig before body_scale:
## its joints only rotate).
func _rig_parent(n: Node3D) -> Basis:
	var b := Basis()
	var p := n.get_parent() as Node3D
	while p != null and p != _body:
		b = p.basis * b
		p = p.get_parent() as Node3D
	return b.orthonormalized()


## Where a fighter looking at `t` aims its eyes: `t`'s drawn head joint,
## or a head height over its feet without a visual.
static func look_point(t: Fighter) -> Vector3:
	var v := t.get_node_or_null(^"Visual") as FighterVisual
	if v != null and v._joints.has(&"head"):
		return (v._joints[&"head"] as Node3D).global_position
	return t.global_position + Vector3.UP * t.tuning.body_height


## Head turn (deg; x = yaw, + = left, y = pitch, + = up) to look along `d`,
## a direction in fighter space (forward = -Z): clamped to
## look_max_yaw_deg / look_max_pitch_deg, zero past look_release_deg
## around (a target behind) or for no horizontal direction.
static func look_want(d: Vector3) -> Vector2:
	var a := Tuning.anim
	var flat := Vector2(d.x, d.z).length()
	if flat < 1e-4:
		return Vector2.ZERO
	var yaw := rad_to_deg(atan2(-d.x, -d.z))
	if absf(yaw) > a.look_release_deg:
		return Vector2.ZERO
	var pitch := rad_to_deg(atan2(d.y, flat))
	return Vector2(clampf(yaw, -a.look_max_yaw_deg, a.look_max_yaw_deg),
		clampf(pitch, -a.look_max_pitch_deg, a.look_max_pitch_deg))


## Look-at turn drawn this frame (deg; x = yaw, + = left, y = pitch, + = up).
func look_angles() -> Vector2:
	return _look


## Hitstop shake (Tuning.anim "Hitstop shake"): armed by a hit taken, it
## runs while this fighter's hitstop lasts (sim state, so a hit undone by a
## rollback stops shaking) and ends with it.
func _update_hitstop_shake() -> void:
	_shake_offset = Vector3.ZERO
	if not _shake_on:
		return
	var left := _fighter.hitstop_left()
	if left <= 0:
		_shake_on = false
		return
	_shake_total = maxi(_shake_total, left)
	_shake_offset = _shake_dir * hitstop_shake(left, _shake_total) * _shake_scale
	_body.position += _shake_offset


## Shake offset (m, along the shake axis) on the frozen tick with `left` of
## `total` frames to go: a full swing away from the blow first, then the
## other side every tick (per sim tick, not per drawn frame: the same at
## any refresh rate or hitch), fading out with the frames left.
static func hitstop_shake(left: int, total: int) -> float:
	var fade := clampf(float(left) / float(maxi(total, 1)), 0.0, 1.0)
	var side := 1.0 if (total - left) % 2 == 0 else -1.0
	return Tuning.anim.hitstop_shake_amplitude * fade * side


## Hitstop shake offset drawn this frame (fighter space, m).
func hitstop_shake_offset() -> Vector3:
	return _shake_offset


func _add_rot(j: StringName, deg_x: float) -> void:
	var n: Node3D = _joints[j]
	n.rotation_degrees.x += deg_x


func _update_flash(delta: float) -> void:
	if _flash_left > 0.0:
		# The glow of this frame first: a slow frame still shows it, and it
		# never goes under zero (that drew the body black).
		var a := Tuning.anim
		_set_glow(Color.WHITE, a.hit_flash_glow * clampf(_flash_left / a.hit_flash_time, 0.0, 1.0))
		_flash_left -= delta
	elif _fighter.is_charging_strike():
		var r := _fighter.charge_ratio()
		_set_glow(CHARGE_GLOW_COLOR.lerp(CHARGE_GLOW_FULL_COLOR, r), CHARGE_GLOW_ENERGY * r)
	else:
		# Not on an illusion: a glow while it forms would tell it from the real one.
		var invuln := _fighter.is_invulnerable() and _fighter.current_state_name() != &"ko" \
				and not _fighter.is_illusion() \
				and not (_fighter.is_entering() and (_fighter.boss or _entry_from.is_finite())) \
				and not (_fighter.director != null and _fighter.director.scene_boss() != null)  # own colours for the show
		if invuln:
			_set_glow(Color(0.6, 0.8, 1.0), 0.4)
		elif _fighter.is_frozen():
			_set_glow(Tuning.vfx.ice_color, Tuning.vfx.frozen_glow)
		elif _fighter.frost() > 0:
			# Chilled (Warden's frost): paler and bluer as the gauge fills.
			_set_glow(Tuning.vfx.ice_color, Tuning.vfx.frost_glow * _fighter.frost_ratio())
		elif _fighter.has_skill(&"furnace") and _fighter.heat_ratio() > 0.45:
			var hr := clampf((_fighter.heat_ratio() - 0.45) / 0.55, 0.0, 1.0)
			_set_glow(Tuning.vfx.fire_color.lerp(Tuning.vfx.fire_hot, hr), hr * 0.85)
		elif _fighter.has_skill(&"iron_grip") and _fighter.current_move() != null \
				and _fighter.current_move().pose == &"title_match" and _fighter.attack_phase() == 0:
			var pulse := 0.55 + 0.45 * sin(_time * 22.0)
			_set_glow(Color(1.0, 0.78, 0.25), 0.9 * pulse)
		elif _fighter.has_skill(&"iron_grip") and _fighter.boss_phase_index() >= 1:
			_set_glow(Color(0.95, 0.45, 0.15), 0.22)
		elif _fighter.has_skill(&"plates") and _fighter.shrug_window() > 0:
			# Shrug: a plate just took the hit, the answer is coming.
			_set_glow(Color(1.0, 0.85, 0.55), 0.55)
		elif _fighter.is_stripped():
			_set_glow(Color(0.9, 0.25, 0.15), 0.2)
		elif _fighter.is_gilded():
			# Molten: hotter the nearer he is to his knee, cooling on it.
			var gr := _fighter.gild_ratio()
			var heat := 0.08 if _fighter.is_kneeling() else lerpf(0.16, 0.6, gr) * (1.0 + 0.2 * gr * sin(_time * 9.0))
			_set_glow(Tuning.vfx.fire_color.lerp(Tuning.vfx.fire_hot, gr), heat)
		elif _fighter.has_skill(&"rend") and _fighter.frenzy_ratio() > 0.5:
			# Frenzy past half (Flay is open): the body runs hot too.
			var fr := (_fighter.frenzy_ratio() - 0.5) / 0.5
			_set_glow(Tuning.vfx.frenzy_color.lerp(Tuning.vfx.frenzy_hot, fr), Tuning.vfx.frenzy_body_glow * fr)
		else:
			_set_glow(Color(0.6, 0.8, 1.0), 0.0)
	_update_heat_glow()
	_update_talon_glows()
	_update_plates()
	_update_shield()
	_update_belt()
	_update_ice_block()
	_update_mask()
	_update_weapon()
	if _blade_trail != null:
		if _fighter.boss_phase > 0:
			_blade_trail.clear()
		else:
			_blade_trail.refresh(blade_line(), delta)
	_update_slip_rings()


## Aegis (Warden): the shield and its cracks on the model, Judgement's eyes and
## the ward's glow (all read from the sim).
func _update_shield() -> void:
	if not _fighter.has_skill(&"aegis"):
		return
	var v := Tuning.vfx
	if _mat is ShaderMaterial:
		var mask := 0
		if not _fighter.shield_up():
			mask = SHIELD_PIECE_BIT
		for i in SHIELD_CRACK_BITS.size():
			if mask != 0 or _fighter.shield_cracks() <= i:
				mask |= SHIELD_CRACK_BITS[i]
		if mask != _plate_mask:
			_plate_mask = mask
			FighterModel.set_hidden_pieces(_mat, mask)
	var judging := _body.visible and _fighter.in_counter_stance() and _fighter.current_state_name() == &"attack"
	var pulse := 1.0 + 0.2 * sin(_time * 18.0)
	for g in _eye_glows:
		g.visible = judging
		g.scale = Vector3.ONE * v.judgement_eye_size * pulse
	if _ward_glow != null:
		_ward_glow.visible = _body.visible and _fighter.is_warding()
		var full := float(_fighter.ward_stored()) / float(maxi(Tuning.boss.ward_max_stored, 1))
		_ward_glow.scale = Vector3.ONE * lerpf(v.ward_glow_size.x, v.ward_glow_size.y, full) * pulse


## Belt lasso (Grappler): the belt is off the waist while BeltLash draws it
## (built the first time it comes off).
func _update_belt() -> void:
	if not _fighter.has_skill(&"iron_grip") or not (_mat is ShaderMaterial):
		return
	var out := _body.visible and BeltLash.is_out(_fighter)
	if out and _belt_lash == null:
		_belt_lash = BeltLash.new()
		_belt_lash.set_meta(NO_AFTERIMAGE, true)
		add_child(_belt_lash)
		_belt_lash.setup(_fighter, _mat)
	if _belt_lash != null:
		_belt_lash.visible = out
		if out:
			var wrist := _joints[&"wr_r"] as Node3D
			_belt_lash.refresh(wrist.global_transform * BELT_HAND_AT, global_basis)
	var mask := BELT_PIECE_BIT if out else 0
	if mask != _plate_mask:
		_plate_mask = mask
		FighterModel.set_hidden_pieces(_mat, mask)


func _update_ice_block() -> void:
	var frozen := _fighter.is_frozen() and _body.visible
	if _ice_block == null:
		if not frozen:
			return
		var mesh := CylinderMesh.new()
		mesh.radial_segments = 6
		mesh.rings = 0
		var h := _fighter.tuning.body_height * ICE_BLOCK_HEIGHT
		mesh.height = h
		mesh.top_radius = ICE_BLOCK_RADIUS * 0.75 * _body.scale.x
		mesh.bottom_radius = ICE_BLOCK_RADIUS * _body.scale.x
		_ice_block = MeshInstance3D.new()
		_ice_block.name = "IceBlock"
		_ice_block.mesh = mesh
		_ice_block.position.y = h * 0.5
		_ice_block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ice_block.material_override = FxMaterials.make(FxMaterials.Kind.TRANSLUCENT,
				Color(Tuning.vfx.ice_color.lightened(0.35), ICE_BLOCK_ALPHA))
		_ice_block.set_meta(NO_AFTERIMAGE, true)
		add_child(_ice_block)
	_ice_block.visible = frozen


## Talon glow tell for the Rend skill: bigger and hotter with frenzy
## (read-only).
func _update_talon_glows() -> void:
	if _talon_glows.is_empty() or _fighter == null:
		return
	var r := _fighter.frenzy_ratio()
	var active := _body.visible and r > 0.0 and not _fighter.is_ko()
	var v := Tuning.vfx
	var pulse := 1.0 + 0.18 * sin(_time * (10.0 + 14.0 * r))
	var s := lerpf(v.frenzy_talon_size.x, v.frenzy_talon_size.y, r) * pulse
	var col := v.frenzy_color.lerp(v.frenzy_hot, r)
	col.a = clampf(0.35 + r * 0.6, 0.0, 0.95)
	for g in _talon_glows:
		g.visible = active
		if active:
			g.scale = Vector3(s, s, 1.0)
			FxMaterials.param(g, &"fx_color", col)


## Phantom: half its mask is gone once Unmasked, and what's left (the whole
## mask before) glints now and then, on the real one only.
func _update_mask() -> void:
	if _fighter == null or not _fighter.has_skill(&"veil"):
		return
	var mask := MASK_HALF if _fighter.is_unmasked() else 0
	if mask != _plate_mask and _mat is ShaderMaterial:
		_plate_mask = mask
		FighterModel.set_hidden_pieces(_mat, mask)
	if _mask_glint == null:
		return
	var v := Tuning.vfx
	var u := fmod(_time, v.mask_glint_period) / v.mask_glint_time
	_mask_glint.visible = _body.visible and not _fighter.is_ko() and u < 1.0
	if _mask_glint.visible:
		var s := v.mask_glint_size * sin(u * PI)
		_mask_glint.scale = Vector3(s, s, 1.0)


## Plate (Bulwark): broken pieces are hidden on the model (sim state read).
func _update_plates() -> void:
	if _fighter == null or not _fighter.has_skill(&"plates") or not (_mat is ShaderMaterial):
		return
	var mask := 0
	for piece in 3:
		if _fighter.plate_points(piece) <= 0:
			mask |= 1 << piece
	if mask != _plate_mask:
		_plate_mask = mask
		FighterModel.set_hidden_pieces(_mat, mask)


## Throat / gorget glow tell for the Furnace skill: grows brighter and larger
## with heat so the player sees the vent coming (read-only).
func _update_heat_glow() -> void:
	if _heat_glow == null or _fighter == null:
		return
	var r := _fighter.heat_ratio()
	var active := _body.visible and r > 0.02 and not _fighter.is_ko()
	_heat_glow.visible = active
	if not active:
		return
	var pulse := 1.0 + 0.14 * sin(_time * (8.0 + 10.0 * r))
	var s := lerpf(0.18, 0.62, r) * pulse
	_heat_glow.scale = Vector3(s, s, 1.0)
	var col := Tuning.vfx.fire_color.lerp(Tuning.vfx.fire_hot, r)
	col.a = clampf(r * 1.15, 0.0, 0.95)
	FxMaterials.param(_heat_glow, &"fx_color", col)


func _set_glow(color: Color, energy: float) -> void:
	if _mat is ShaderMaterial:
		FighterModel.set_glow(_mat, color, energy)
	elif _mat is StandardMaterial3D:
		var m := _mat as StandardMaterial3D
		m.emission = color
		m.emission_energy_multiplier = energy


## Blob shadow: on the floor under the drawn body, smaller and fainter as
## the fighter rises (a dodge's flight too: its travel and lift).
func _update_shadow() -> void:
	var v := Tuning.vfx
	if _fighter != null and _fighter.is_illusion():
		_shadow.visible = false  # the tell: a hollow copy casts none
		return
	var spot: Variant = _fighter.reappear_spot() if _fighter != null else null
	if spot != null:
		# Shadow first: it is already where the Phantom will be.
		_shadow.visible = true
		_shadow.global_position = Vector3((spot as Vector3).x, v.blob_shadow_lift, (spot as Vector3).z)
		var sr := v.blob_shadow_radius * maxf(_body.scale.x, _body.scale.z)
		_shadow.scale = Vector3(sr, 1.0, sr)
		_shadow_fade = 0.0
		_shadow_mat.set_shader_parameter(&"fade", 0.0)
		return
	if own_floor:
		var own_r := v.blob_shadow_radius * maxf(_body.scale.x, _body.scale.z)
		_shadow.visible = _body.visible
		_shadow.global_transform = global_transform * Transform3D(
				Basis.from_scale(Vector3(own_r, 1.0, own_r)), Vector3(0, v.blob_shadow_lift, 0))
		return
	var at := global_position + _flight_offset
	var height := maxf(at.y, 0.0) + _flight_lift
	var k := 1.0 / (1.0 + height * v.blob_shadow_height_falloff)
	_shadow.visible = _body.visible
	_shadow.global_position = Vector3(at.x, v.blob_shadow_lift, at.z)
	var r := v.blob_shadow_radius * maxf(_body.scale.x, _body.scale.z) * k
	_shadow.scale = Vector3(r, 1.0, r)
	# The shader writes ALPHA, so GeometryInstance3D.transparency wouldn't apply.
	var fade := maxf(1.0 - k, _fade)
	if not is_equal_approx(fade, _shadow_fade):
		_shadow_fade = fade
		_shadow_mat.set_shader_parameter(&"fade", fade)


func _on_event(kind: StringName, data: Dictionary) -> void:
	match kind:
		&"hit":
			if data.get("slot", -1) != _fighter.slot:
				return
			var blocked: bool = data.get("blocked", false)
			if not blocked:
				_flash_left = Tuning.anim.hit_flash_time
			_arm_shake(_blow_from(data), blocked)
			_hit_reaction(data.get("position", _fighter.global_position), data.get("heavy", false), blocked,
					_blow_way(data))
		&"ground_bounce":
			if data.get("slot", -1) == _fighter.slot:
				_bounce_reaction()
		&"land":
			if data.get("slot", -1) == _fighter.slot and not data.get("body", false):
				_land_reaction()
		&"dodge_land":
			# A backflip's (or a back roll's) drawn hop touched down.
			if data.get("slot", -1) == _fighter.slot \
					and not (_fighter.director != null and _fighter.director.resimulating):
				_land_kick(DodgeFlight.backflip_fall_speed(_fighter.tuning) * _body.scale.y)


## Fall speed while airborne, measured on the sim's ticks (not the drawn
## frames: with motion smoothing off the height steps once a tick, so a
## per-frame speed would read 0 or several times too fast on a fast
## display). The last airborne tick's is how hard the landing hits.
func _track_fall() -> void:
	var tick := _fighter.director.tick if _fighter.director != null else 0
	if tick == _last_tick:
		return
	var y := _fighter.global_position.y
	if _fighter.is_airborne() and not is_nan(_last_y) and tick > _last_tick:
		var rate := float(Tuning.match_rules.tick_rate) / float(tick - _last_tick)
		_fall_speed = maxf((_last_y - y) * rate, 0.0)
	_last_y = y
	_last_tick = tick


## How hard a landing from `fall_speed` (m/s) squashes, land_min_scale..1.
static func land_scale(fall_speed: float) -> float:
	var a := Tuning.anim
	return clampf(fall_speed / maxf(a.land_full_speed, 0.01), a.land_min_scale, 1.0)


## Scale of the last landing squash (tests; 0 = none yet).
func last_land_scale() -> float:
	return _last_land_scale


## Came down on its feet: the body dips and springs back, harder the
## faster it fell (Tuning.anim "Landing"). A resim re-emits the landing:
## kick once (springs accumulate).
func _land_reaction() -> void:
	if _fighter.director != null and _fighter.director.resimulating:
		return
	_land_kick(_fall_speed)
	_fall_speed = 0.0


## The landing's spring kicks (Tuning.anim "Landing"), scaled by
## land_scale(`fall_speed`).
func _land_kick(fall_speed: float) -> void:
	var a := Tuning.anim
	var k := land_scale(fall_speed)
	_last_land_scale = k
	_springs.kick(ROOT, Vector3(0, -a.land_dip_speed, 0) * k)
	_springs.kick(&"torso", Vector3(-a.land_torso_impulse, 0, 0) * k)
	_springs.kick(&"head", Vector3(a.land_head_impulse, 0, 0) * k)
	_springs.kick(&"sh_l", Vector3(-a.land_arm_impulse, 0, -a.land_arm_impulse * 0.5) * k)
	_springs.kick(&"sh_r", Vector3(-a.land_arm_impulse, 0, a.land_arm_impulse * 0.5) * k)
	_kick_tail(Vector3(a.tail_land_impulse, 0, 0) * k)


## Where a hit came from: the attacker (a hit point can sit past the
## victim's centre when the hitbox reaches through it), else the hit point.
func _blow_from(data: Dictionary) -> Vector3:
	var slot: int = data.get("attacker_slot", -1)
	if _fighter.director != null and slot >= 0:
		for f: Fighter in _fighter.director.fighters:
			if f.slot == slot and f != _fighter:
				return f.global_position
	return data.get("position", _fighter.global_position)


## The way a hit travelled in this fighter's space (StrikeMotion.blow_of the
## attacker's strike); zero if it isn't known (no attacker, a projectile).
func _blow_way(data: Dictionary) -> Vector3:
	var pose: StringName = data.get("pose", &"")
	var slot: int = data.get("attacker_slot", -1)
	if pose == &"" or slot < 0 or _fighter.director == null:
		return Vector3.ZERO
	for f: Fighter in _fighter.director.fighters:
		if f.slot == slot and f != _fighter:
			var way := StrikeMotion.blow_of(pose)
			var b := f.global_transform.basis.orthonormalized()
			return _fighter.global_transform.basis.orthonormalized().inverse() \
					* (b * Vector3(way.x, way.y, -way.z))
	return Vector3.ZERO


## Hit taken: shake along the line away from the blow (`at`; straight back
## for a blow from the front) while the hitstop it brings lasts. A rollback
## resim re-emits the hit: a shake already running keeps its swing count (no
## restart mid-swing) but takes the resim's direction and size (the hit may
## have changed); a hit first found in the resim (mispredicted) starts one.
func _arm_shake(at: Vector3, blocked: bool) -> void:
	var local := _fighter.global_transform.affine_inverse() * at
	var away := -Vector3(local.x, 0, local.z)
	_shake_dir = away.normalized() if away.length_squared() > 1e-6 else Vector3.BACK
	_shake_scale = Tuning.anim.hitstop_shake_blocked_scale if blocked else 1.0
	if _shake_on and _fighter.director != null and _fighter.director.resimulating:
		return
	_shake_on = true
	_shake_total = 0


## Hit taken: kick the springs so the body snaps away from the blow and
## settles into the hitstun pose (a blocked hit just rocks the guard).
func _hit_reaction(at: Vector3, heavy: bool, blocked: bool, blow := Vector3.ZERO) -> void:
	var a := Tuning.anim
	var local := _fighter.global_transform.affine_inverse() * at
	var height := local.y / maxf(_body.scale.y, 0.01)
	# The zone is set even in a rollback resim: a hit first found there (a
	# mispredicted remote attack) must still pick its hitstun pose.
	if not blocked:
		_blow = blow
		_hit_zone = HitZone.HEAD
		if height < a.hit_low_height:
			_hit_zone = HitZone.LOW
		elif height < a.hit_head_height:
			_hit_zone = HitZone.BODY
	# A resim re-emits the hit: kick once (springs accumulate).
	if _fighter.director != null and _fighter.director.resimulating:
		return
	var k := (a.hit_heavy_scale if heavy else 1.0) * (a.hit_blocked_scale if blocked else 1.0)
	var torso_scale := 1.0
	if not blocked and _hit_zone == HitZone.LOW:
		torso_scale = a.hit_low_torso_scale
	elif not blocked and _hit_zone == HitZone.BODY:
		torso_scale = a.hit_body_torso_scale
	# The chest turns the way the blow travels (to the right, +x: -Y); not
	# known, away from the side it landed on.
	var side := blow.x if blow != Vector3.ZERO else signf(local.x)
	_springs.kick(&"torso", Vector3(a.hit_torso_impulse * torso_scale, -side * a.hit_twist_impulse, 0) * k)
	_springs.kick(&"head", Vector3(a.hit_head_impulse, -side * a.hit_twist_impulse, 0) * k)
	_springs.kick(&"sh_l", Vector3(-a.hit_arm_impulse, 0, -a.hit_arm_impulse) * k)
	_springs.kick(&"sh_r", Vector3(-a.hit_arm_impulse, 0, a.hit_arm_impulse) * k)
	_kick_tail(Vector3(-a.tail_hit_impulse * 0.5, -side * a.tail_hit_impulse, 0) * k)


## Knocked down and bouncing off the floor: the body and limbs flop.
func _bounce_reaction() -> void:
	if _fighter.director != null and _fighter.director.resimulating:
		return
	var a := Tuning.anim
	_springs.kick(&"torso", Vector3(-a.bounce_torso_impulse, 0, 0))
	_springs.kick(&"head", Vector3(a.bounce_torso_impulse, 0, 0))
	for j in [&"sh_l", &"sh_r", &"hip_l", &"hip_r"]:
		_springs.kick(j, Vector3(a.bounce_limb_impulse, 0, 0))
	for j in [&"kn_l", &"kn_r"]:
		_springs.kick(j, Vector3(-a.bounce_limb_impulse, 0, 0))
	_kick_tail(Vector3(-a.tail_bounce_impulse, a.tail_bounce_impulse * 0.4, 0))


# --- preview (no Fighter) -----------------------------------------------------

## Play `m` once on its MoveTracks track (or its static pose), then idle.
func preview_play(m: MoveData) -> void:
	_preview_move = m
	_preview_frame = 0.0
	_preview_track = &""


## Play StateTracks track `key` once (StateTracks.result_key: a victory or
## defeat), then hold its last key, breathing, until another preview_play /
## preview_play_track. Unknown keys are ignored.
func preview_play_track(key: StringName) -> void:
	if not StateTracks.TRACKS.has(key):
		return
	_preview_move = null
	_preview_track = key
	_preview_track_frame = 0.0
	# Per play: preview_def may have changed since the last one.
	_preview_tuning = preview_def.build_tuning(Tuning.fighter) if preview_def != null else Tuning.fighter


## Hold `stance` (&"" = idle) from now on, in place of any move or track;
## `at_once` without easing into it.
func preview_hold(stance: StringName, at_once := false) -> void:
	preview_play(null)
	preview_stance = stance
	if at_once:
		_gait.reset()
		_reset_springs(_watching(_stance_pose()))


## The pose a preview stands (or sits) in.
func _stance_pose() -> Dictionary:
	return complete_pose(MoveTracks.pose_of(preview_stance if preview_stance != &"" else &"idle"))


## `pose` (this frame's own copy) of a preview turned to what it watches
## (preview_look) and, as far as it is seated, on its real seat.
func _watching(pose: Dictionary) -> Dictionary:
	var idle: Dictionary = POSES[&"idle"]
	var turn := 0.0  # the torso's share
	if _is_on_seat():
		var a := Tuning.anim
		var k := CrowdPoses.seated_share(pose)
		turn = a.sit_look_torso_share
		# The seat doesn't grow with the body.
		var root := preview_seat_height / _body.scale.y + a.sit_hip_height - HIP_HEIGHT
		pose[ROOT] += Vector3(0, (root - CrowdPoses.SEAT_ROOT) * k, 0)
	if preview_look != 0.0:
		pose[&"torso"] = (pose.get(&"torso", idle[&"torso"]) as Vector3) + Vector3(0, preview_look * turn, 0)
		pose[&"head"] = (pose.get(&"head", idle[&"head"]) as Vector3) + Vector3(0, preview_look * (1.0 - turn), 0)
	return pose


## A preview waiting on a seat (it may be up from it for a moment, in a track).
func _is_on_seat() -> bool:
	return preview_stance in CrowdPoses.SEATED


## The track preview_play_track started (&"" = none), playing or held.
func preview_track() -> StringName:
	return _preview_track


## Hold the ki charge pose with the aura burning (until set off again).
func preview_set_charging(on: bool) -> void:
	_preview_charging = on


## A move, or a track not yet on its held last key, is playing.
func preview_is_playing() -> bool:
	return _preview_move != null or (_preview_track != &""
			and _preview_track_frame < StateTracks.frames_of(_preview_track, _preview_tuning))


## preview_cue for each of the playing track's cues in [from, to) (frames of
## a track `length` long): each fires once, in order, the first at frame 0.
func _emit_cues(from: float, to: float, length: int) -> void:
	for c: Array in StateTracks.cues_of(_preview_track):
		var f: float = c[0] * length
		if f >= from and f < to:
			preview_cue.emit(c[1], c[2] if c.size() > 2 else 1.0)


## One preview frame of `delta` seconds for an owner that poses it itself, at
## its own rate (set_process(false); StorySpectators).
func preview_step(delta: float) -> void:
	_preview_process(delta)


## _process without a Fighter: the same springs, toward the preview's target.
func _preview_process(delta: float) -> void:
	_time += delta
	var a := Tuning.anim
	var idle := stance_pose()
	var m := _preview_move
	_advance_breath(delta, _preview_charging and m == null and _preview_track == &"")
	# Frames of move / track this frame: real time, but no more than the
	# match's physics catches up in one frame, so a hitch (the first frames
	# compile shaders) never skips half an animation.
	var step := minf(delta * Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame)
	if m != null:
		_preview_frame += step
		if _preview_frame >= m.startup + m.active + m.recovery:
			_preview_move = null
			m = null
	var pose: Dictionary
	_tracked = m != null and MoveTracks.has_track(m.pose)
	if _tracked:
		pose = MoveTracks.sample(m.pose, MoveTracks.timeline_u(m, _preview_frame), idle)
	elif m != null:
		pose = complete_pose(POSES.get(m.pose, idle))
	elif _preview_track != &"":
		# Played on the track springs, then held on the last key, breathing.
		var length := StateTracks.frames_of(_preview_track, _preview_tuning)
		var was := _preview_track_frame
		_preview_track_frame = minf(was + step, length)
		if _preview_track_frame > was:
			_emit_cues(was, _preview_track_frame, length)
		pose = StateTracks.sample(_preview_track, _preview_track_frame, _preview_tuning, idle)
		_tracked = _preview_track_frame < length
		if not _tracked:
			var held: StringName = (StateTracks.TRACKS[_preview_track]["keys"] as Array)[-1][1]
			pose = _add_idle_motion(pose, held not in RESULT_KNEELING and held not in CrowdPoses.SEATED)
	elif _preview_charging:
		pose = _add_idle_motion(complete_pose(POSES[&"charge"]), true, _charge_depth(), 1.0 - _charge_mix)
	else:
		pose = _add_idle_motion(_stance_pose(), not _is_on_seat(), 1.0, 1.0, preview_stance == &"")
	var seated := 0.0
	if _is_on_seat():
		seated = CrowdPoses.seated_share(pose)
	if _is_on_seat() or preview_look != 0.0:
		pose = _watching(pose)
	var hz := a.track_spring_hz if _tracked else a.spring_hz
	var zeta := a.track_spring_damping if _tracked else a.spring_damping
	_springs.step(pose, _rest, delta, hz, zeta, a.max_substep, a.max_substeps)
	for j in JOINTS:
		(_joints[j] as Node3D).rotation_degrees = _springs.value(j)
	_body.position = _springs.value(ROOT) * _body.scale.y
	_apply_head_lag()
	_apply_wrist_lag()
	if m == null and _preview_track != &"":
		_set_flight(StateTracks.flight(_preview_track, _preview_track_frame, _preview_tuning))
		# A track sinks to its knees (the defeat): boots stay out of the floor
		# on the way down, as in a match (only lifted: a hop leaves them).
		ground_feet(seated >= 1.0)
	elif m == null and (_is_on_seat() or (preview_stance == &"" and not _preview_charging)):
		ground_feet(true)
	var preview_tail_authored := (m != null and _tracked and MoveTracks.uses_tail(m.pose)) or pose_uses_tail(pose)
	var preview_charging := _preview_charging and m == null and _preview_track == &""
	_update_tail(delta, preview_tail_authored, m != null, preview_charging, false, 0.0, 0.0, false)
	_ground_tail()
	sync_skeleton()
	_update_shadow()
	_aura.update(delta, _preview_charging and m == null and _preview_track == &"", true, _body.visible, breath())


# --- construction -------------------------------------------------------------

func _build() -> void:
	var tint := Color.WHITE
	if _fighter:
		tint = _fighter.tint()
	elif preview_tint.a > 0.0:
		tint = preview_tint
	elif preview_def != null:
		tint = preview_def.color
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	# Spin pivots around the hips so backflips/knockdowns rotate the whole body.
	_build_rig()
	var d: CharacterDef = _fighter.def if _fighter else preview_def
	var clan := _fighter.henchman if _fighter else preview_henchman
	var path := model_path_for(d, clan)
	_built_model = path
	if FighterModel.available(path):
		# A henchman's only gold is the clan's: collar, leash, emblem.
		var metallic := clan or (d != null and d.metallic_gold)
		_mat = FighterModel.make_material(tint, d.palette if d != null else {}, metallic)
		var extra := {}
		if d != null and d.belly_radius > 0.0:
			extra[&"belly"] = _belly_transform(d.belly_radius)
		_skeleton = FighterModel.create(path, _rig, extra, _mat)
		_has_tail = FighterModel.has_part(path, TAIL_JOINTS[0])
	# A later form's body is merged (and cached) now, not mid-fight.
	for id: StringName in (d.phase_defs if d != null else ([] as Array[StringName])):
		var later := model_path_for(CharacterRegistry.load_def(id))
		if later != path and FighterModel.available(later):
			var warmed := FighterModel.create(later, _rig, {}, _mat)
			if warmed != null:
				warmed.free()
	if _skeleton != null:
		_body.add_child(_skeleton)
	else:
		_build_primitives(tint, d)
	if d != null:
		_body.scale = d.body_scale
	_setup_gait(d)
	_build_shadow()
	_aura = KiAura.new()
	add_child(_aura)
	_aura.setup(tint, _body.scale)
	_aura.visible = false
	if d != null and d.has_skill(&"furnace") and _joints.has(&"chest"):
		_heat_glow = FxMaterials.sprite(FxMaterials.Shape.FLARE, Tuning.vfx.fire_color)
		_heat_glow.name = "HeatGlow"
		_heat_glow.position = Vector3(0.0, 0.31, -0.15)
		_heat_glow.set_meta(NO_AFTERIMAGE, true)
		_heat_glow.visible = false
		FxMaterials.param(_heat_glow, &"fx_spin", 1.8)
		FxMaterials.param(_heat_glow, &"fx_progress", 0.35)
		(_joints[&"chest"] as Node3D).add_child(_heat_glow)
	if d != null and d.has_skill(&"veil"):
		if _fighter != null and _fighter.is_illusion():
			for mi: Node in _body.find_children("*", "GeometryInstance3D", true, false):
				(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			_mask_glint = FxMaterials.sprite(FxMaterials.Shape.FLARE, Tuning.vfx.mask_glint_color)
			_mask_glint.name = "MaskGlint"
			_mask_glint.position = Vector3(-0.06, 0.14, -0.30)
			_mask_glint.set_meta(NO_AFTERIMAGE, true)
			_mask_glint.visible = false
			FxMaterials.param(_mask_glint, &"fx_spin", 1.2)
			FxMaterials.param(_mask_glint, &"fx_progress", 0.35)
			(_joints[&"head"] as Node3D).add_child(_mask_glint)
	if d != null and d.has_skill(&"rend"):
		for wr: StringName in [&"wr_l", &"wr_r"]:
			if not _joints.has(wr):
				continue
			var g := FxMaterials.sprite(FxMaterials.Shape.FLARE, Tuning.vfx.frenzy_color)
			g.name = "TalonGlow_" + String(wr)
			g.position = MoveTracks.FIST_OFFSET
			g.set_meta(NO_AFTERIMAGE, true)
			g.visible = false
			FxMaterials.param(g, &"fx_spin", 2.4)
			FxMaterials.param(g, &"fx_progress", 0.35)
			(_joints[wr] as Node3D).add_child(g)
			_talon_glows.append(g)
	if d != null and d.has_skill(&"aegis"):
		for side: float in [-1.0, 1.0]:
			_eye_glows.append(_add_glow(&"head", Vector3(EYE_AT.x * side, EYE_AT.y, EYE_AT.z), "EyeGlow"))
		_ward_glow = _add_glow(&"el_l", SHIELD_AT, "WardGlow")
	_build_weapon(tint, d)

	_rest = rest_pose()
	var rest := _rest
	for j in JOINTS:
		_springs.reset(j, rest[j])
	_springs.reset(ROOT, rest[ROOT])
	_idle_phase = randf() / maxf(Tuning.anim.breath_hz, 0.01)
	_breath_phase = randf()
	_tail_phase = randf()


## Slip (the Emperor's Dragon Hand): how many light hits he can still sway out of.
func _update_slip_rings() -> void:
	var on := _fighter.has_skill(&"slip")
	var v := Tuning.vfx
	if on and _slip_rings.is_empty():
		for i in Tuning.boss.slip_rings:
			var g := FxMaterials.sprite(FxMaterials.Shape.RING, v.slip_ring_color)
			g.name = "SlipRing%d" % i
			g.set_meta(NO_AFTERIMAGE, true)
			var a := deg_to_rad((float(i) - float(Tuning.boss.slip_rings - 1) * 0.5) * v.slip_ring_step_deg)
			g.position = Vector3(sin(a) * v.slip_ring_arc, v.slip_ring_height, -cos(a) * v.slip_ring_arc)
			g.scale = Vector3.ONE * v.slip_ring_size
			FxMaterials.param(g, &"fx_progress", 0.35)
			(_joints[&"torso"] as Node3D).add_child(g)
			_slip_rings.append(g)
	var lit := _fighter.slips_left()
	if _change() == BossChange.Kind.BLADE:  # one after the other as he cracks his knuckles
		lit = mini(lit, ceili((_change_frame() - Tuning.boss.blade_knuckle_frame) / Tuning.anim.change_ring_frames))
	for i in _slip_rings.size():
		_slip_rings[i].visible = on and _body.visible and not _fighter.is_ko() and i < lit


## The character's weapon in its right hand (none without a weapon_path).
func _build_weapon(tint: Color, d: CharacterDef) -> void:
	if d == null or d.weapon_path == "" or not ResourceLoader.exists(d.weapon_path) or not _joints.has(&"wr_r"):
		return
	if _fighter == null and not d.has_skill(&"heavy_blade"):
		return  # a preview of a later form: the sword is long gone
	if _fighter != null and not _fighter.base_def().phase_defs.is_empty():
		d = _fighter.base_def()  # one sword, whatever the form
		tint = d.color
	_weapon = (load(d.weapon_path) as PackedScene).instantiate() as Node3D
	_weapon.name = "Weapon"
	var mat := FighterModel.make_material(tint, d.palette, d.metallic_gold)
	for mi: Node in _weapon.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat
	(_joints[&"wr_r"] as Node3D).add_child(_weapon)
	_hold_weapon()
	if _fighter != null:
		_blade_trail = BladeTrail.new()
		_blade_trail.setup(_fighter, mat)
		# (Beside the weapon, not in it: _update_weapon's afterimage flags.)
		(_joints[&"wr_r"] as Node3D).add_child(_blade_trail)


## True while the right hand is closed on the weapon: in the form that wields
## it, and in the change after it until he lets go of the planted blade.
func is_weapon_gripped() -> bool:
	if _weapon == null:
		return false
	if _fighter == null or _fighter.boss_phase == 0:
		return true
	return _change() == BossChange.Kind.BLADE and _change_frame() < Tuning.boss.blade_release_frame


func _hold_weapon() -> void:
	_weapon.transform = Transform3D(Basis.from_euler(Vector3(-PI / 2.0, 0.0, 0.0)), WEAPON_GRIP_AT)


## The drawn blade, guard to point (world), in the hand or not; [] without one.
func blade_line() -> PackedVector3Array:
	if _weapon == null:
		return []
	var t := _weapon.global_transform
	return [t * (Vector3.UP * BLADE_SPAN.x), t * (Vector3.UP * BLADE_SPAN.y)]


## The weapon follows the form the sim is in (so a rollback or a restart in
## place puts it back in the hand): held in the first, then standing where he
## drove it into the floor, point down.
func _update_weapon() -> void:
	if _weapon == null:
		return
	var hand := _joints[&"wr_r"] as Node3D
	var left := _fighter.boss_phase > 0
	var home: Node = self if left else hand
	if _weapon.get_parent() != home:
		_weapon.reparent(home, false)
		_weapon.top_level = left
		for mi: Node in _weapon.find_children("*", "MeshInstance3D", true, false):
			if left:  # a teleport leaves no ghost of it
				mi.set_meta(NO_AFTERIMAGE, true)
			else:
				mi.remove_meta(NO_AFTERIMAGE)
		if not left:
			_hold_weapon()
	if left:
		var v := Tuning.vfx
		var stood := Transform3D(Basis.from_euler(Vector3(PI + deg_to_rad(v.blade_stand_lean_deg), 0.0, 0.0)),
				_fighter.planted_blade_position() + Vector3.UP * v.blade_stand_height)
		if _change() == BossChange.Kind.BLADE:
			var held := hand.global_transform * Transform3D(Basis.from_euler(Vector3(-PI / 2.0, 0.0, 0.0)), WEAPON_GRIP_AT)
			stood = BossChange.sword_transform(held, stood, global_basis, v.blade_length, _change_frame())
		_weapon.global_transform = Transform3D(stood.basis.scaled(_fighter.base_def().body_scale), stood.origin)


## A hidden icy flare on `joint` (the Warden's tells).
func _add_glow(joint: StringName, at: Vector3, glow_name: String) -> MeshInstance3D:
	var g := FxMaterials.sprite(FxMaterials.Shape.FLARE, Tuning.vfx.ice_flare_color)
	g.name = glow_name
	g.position = at
	g.set_meta(NO_AFTERIMAGE, true)
	g.visible = false
	FxMaterials.param(g, &"fx_spin", 1.6)
	FxMaterials.param(g, &"fx_progress", 0.35)
	(_joints[joint] as Node3D).add_child(g, true)
	return g


## The walk for this character: its GaitStyle, walk speed (a Fighter's is
## read again every frame), body and boots.
func _setup_gait(d: CharacterDef) -> void:
	var base := Tuning.anim.gait
	var style := d.build_gait(base) if d != null else base
	var t := Tuning.fighter
	if _fighter != null and _fighter.tuning != null:
		t = _fighter.tuning
	elif d != null:
		t = d.build_tuning(Tuning.fighter)
	_walk_style = style
	_dash_style = style.as_dash(Tuning.anim)
	_walk_speed = t.walk_speed
	_dash_speed = t.dash_speed
	_gait.setup(style, _walk_speed, _body.scale, HIP_HEIGHT * _body.scale.y)
	_ensure_soles()
	if not _sole_points.is_empty():
		_gait.set_boot(_sole_points[0])


## The body model a character wears: its own when it loads, else the shared
## one; for a `clan_henchman`, that body's CPU variant if it has one (looked up
## first: the curtain loads only the variant for the horde).
static func model_path_for(d: CharacterDef, clan_henchman: bool = false) -> String:
	var shared := Tuning.vfx.fighter_model_path
	for own: String in [d.model_path if d != null else "", shared]:
		if own.is_empty():
			continue
		if clan_henchman and FighterModel.available(FighterModel.cpu_variant_path(own)):
			return FighterModel.cpu_variant_path(own)
		if FighterModel.available(own):
			return own
	return shared


## Joint nodes (no meshes): spin pivots around the hips so backflips and
## knockdowns rotate the whole body.
func _build_rig() -> void:
	var spin := _joint(&"spin", _body, Vector3(0, HIP_HEIGHT, 0))
	var hips := _node(&"hips", spin, Vector3(0, -HIP_HEIGHT, 0))
	var pelvis := _node(&"pelvis", hips, Vector3(0, HIP_HEIGHT, 0))
	var torso := _joint(&"torso", pelvis, Vector3.ZERO)
	var chest := _joint(&"chest", torso, CHEST_AT)
	_joint(&"head", chest, HEAD_AT)
	for side in [-1.0, 1.0]:
		var sfx := "_l" if side < 0.0 else "_r"
		var sh := _joint(StringName("sh" + sfx), chest, Vector3(SHOULDER_AT.x * side, SHOULDER_AT.y, 0))
		var el := _joint(StringName("el" + sfx), sh, Vector3(0, -UPPER_ARM, 0))
		_joint(StringName("wr" + sfx), el, WRIST_AT)
	for side in [-1.0, 1.0]:
		var sfx := "_l" if side < 0.0 else "_r"
		var hip := _joint(StringName("hip" + sfx), pelvis, Vector3(HIP_AT.x * side, 0, 0))
		var kn := _joint(StringName("kn" + sfx), hip, Vector3(0, -THIGH, 0))
		_joint(StringName("an" + sfx), kn, ANKLE_AT)
	var tail_parent: Node3D = pelvis
	for i in TAIL_JOINTS.size():
		tail_parent = _joint(TAIL_JOINTS[i], tail_parent, TAIL_PIVOTS[i])


func _belly_transform(radius: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * radius), Vector3(0, 0.2, -radius * BELLY_FORWARD))


## Placeholder body (no model): primitives on the rig's joints.
func _build_primitives(tint: Color, d: CharacterDef) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.6
	# Glow (hit flash, charge, invulnerable) is emission energy only: toggling
	# emission_enabled would swap the shader and recompile it (FxMaterials).
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 0.0
	_mat = mat
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.93, 0.78, 0.65)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = tint.darkened(0.55)
	var torso: Node3D = _joints[&"torso"]
	_capsule(torso, Vector3(0, 0.18, 0), 0.2, 0.4, mat)
	_capsule(_joints[&"chest"], Vector3(0, 0.15, 0), 0.22, 0.45, mat)
	_sphere(_joints[&"head"], Vector3(0, 0.15, 0), 0.15, skin)
	if d != null and d.belly_radius > 0.0:
		_sphere(torso, Vector3(0, 0.2, -d.belly_radius * BELLY_FORWARD), d.belly_radius, mat)
	for sfx in ["_l", "_r"]:
		_capsule(_joints[StringName("sh" + sfx)], Vector3(0, -0.16, 0), 0.07, 0.34, mat)
		var el: Node3D = _joints[StringName("el" + sfx)]
		_capsule(el, Vector3(0, -0.12, 0), 0.06, 0.26, skin)
		_box(_joints[StringName("wr" + sfx)], Vector3(0, -0.10, 0), Vector3(0.13, 0.13, 0.13), dark)
		_capsule(_joints[StringName("hip" + sfx)], Vector3(0, -0.23, 0), 0.09, 0.48, dark)
		var kn: Node3D = _joints[StringName("kn" + sfx)]
		_capsule(kn, Vector3(0, -0.21, 0), 0.075, 0.44, dark)
		_box(_joints[StringName("an" + sfx)], Vector3(0, -0.04, -0.06), Vector3(0.12, 0.08, 0.24), mat)


func _build_shadow() -> void:
	var v := Tuning.vfx
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = preload("res://presentation/fighter/blob_shadow.gdshader")
	_shadow_mat.set_shader_parameter(&"opacity", v.blob_shadow_opacity)
	if _shadow_mesh == null:
		_shadow_mesh = PlaneMesh.new()
		_shadow_mesh.size = Vector2(2.0, 2.0)  # unit radius; scaled per frame
	_shadow = MeshInstance3D.new()
	_shadow.name = "BlobShadow"
	_shadow.mesh = _shadow_mesh
	_shadow.material_override = _shadow_mat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	_shadow.set_meta(NO_AFTERIMAGE, true)
	add_child(_shadow)


func _joint(id: StringName, parent: Node3D, at: Vector3) -> Node3D:
	var n := _node(id, parent, at)
	_joints[id] = n
	return n


func _node(id: StringName, parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = String(id)
	n.position = at
	parent.add_child(n)
	_rig.append(n)
	return n


func _capsule(parent: Node3D, at: Vector3, radius: float, height: float, mat: Material) -> void:
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	_mesh(parent, at, cm, mat)


func _sphere(parent: Node3D, at: Vector3, radius: float, mat: Material) -> void:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	_mesh(parent, at, sm, mat)


func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_mesh(parent, at, bm, mat)


func _mesh(parent: Node3D, at: Vector3, m: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
