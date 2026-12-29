class_name MoveTracks
extends RefCounted
## Keyframed attack animation (presentation only): per move pose, a list of
## keys on the move's own timeline, so the same track fits any MoveData
## using that pose (string hit, rush hit, charge strike) at its frame data.
##
## Timeline `u`: 0..1 = startup, 1..2 = active, 2..3 = recovery, each phase
## scaled to its frame count (MoveTracks.timeline_u). A key is
## [u, pose, ease]: `pose` names KEY_POSES or FighterVisual.POSES, `ease` is
## the curve INTO that key from the previous one (Godot's ease(): >1 slow
## start/fast end, <1 fast start/slow end, <0 in-out). Before the first key
## the first pose holds; after the last, the last.
##
## Authoring rules (anticipation -> snap -> overshoot -> hold -> settle):
## - the strike arrives at u = 1.0 (first active frame) with EASE_IN, so the
##   limb accelerates into contact instead of decelerating into it;
## - "*_hit" poses put the fist/foot on the move's hitbox center (checked by
##   tests/move_tracks_test against data/moves; CONTACTS);
## - the opposite hand comes back to guard, the head stays on the target
##   (counter-rotates the torso twist), the back leg drives the hip.
## Joint conventions as FighterVisual: torso/head +X tilt BACK, limbs +X
## swing forward, torso +Y turns the chest left (right shoulder forward).
## A shoulder raised sideways (|Z| ~ 90) hinges its elbow horizontally
## (hooks); with the arm forward (X ~ 90) the elbow bends upward.

const EASE_IN := 2.6
const EASE_OUT := 0.4
## A strike thrown on the way in (the jab's step-in): the arm is seen going
## out over most of the startup, still speeding up into the contact.
const EASE_REACH := 1.6
const EASE_IN_OUT := -2.0
const LINEAR := 1.0

## Authored key poses; KEY_POSES adds the claw slashes' (CLAW_SWINGS).
const BASE_KEY_POSES := {
	# --- jab: lead (left) straight --------------------------------------------
	&"jab_load": {&"torso": Vector3(-10, 16, 0), &"head": Vector3(4, -10, 0),
		&"sh_l": Vector3(18, 0, -14), &"el_l": Vector3(128, 0, 0),
		&"sh_r": Vector3(52, 0, -6), &"el_r": Vector3(122, 0, 0),
		&"hip_l": Vector3(28, 0, -5), &"kn_l": Vector3(-46, 0, 0),
		&"hip_r": Vector3(-10, 0, 5), &"kn_r": Vector3(-34, 0, 0), &"root": Vector3(0, -0.092, 0.02)},
	&"jab_hit": {&"torso": Vector3(-10, -30, 0), &"head": Vector3(6, 26, 0),
		&"sh_l": Vector3(95, 0, -25), &"el_l": Vector3(5, 0, 0),
		&"sh_r": Vector3(55, 0, -8), &"el_r": Vector3(125, 0, 0),
		&"hip_l": Vector3(24, 0, -5), &"kn_l": Vector3(-26, 0, 0),
		&"hip_r": Vector3(-20, 0, 5), &"kn_r": Vector3(-8, 0, 0), &"root": Vector3(0, -0.063, -0.07)},
	&"jab_over": {&"torso": Vector3(-12, -36, 0), &"head": Vector3(7, 30, 0),
		&"sh_l": Vector3(97, 0, -28), &"el_l": Vector3(0, 0, 0),
		&"sh_r": Vector3(55, 0, -8), &"el_r": Vector3(125, 0, 0),
		&"hip_l": Vector3(24, 0, -5), &"kn_l": Vector3(-26, 0, 0),
		&"hip_r": Vector3(-20, 0, 5), &"kn_r": Vector3(-8, 0, 0), &"root": Vector3(0, -0.063, -0.09)},
	&"jab_back": {&"torso": Vector3(-8, -18, 0), &"head": Vector3(3, 18, 0),
		&"sh_l": Vector3(70, 0, -10), &"el_l": Vector3(95, 0, 0),
		&"sh_r": Vector3(50, 0, -8), &"el_r": Vector3(122, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-24, 0, 0),
		&"hip_r": Vector3(-16, 0, 5), &"kn_r": Vector3(-12, 0, 0), &"root": Vector3(0, -0.05, -0.04)},
	# --- jab2: rear (right) cross, hip and back heel turn through -------------
	&"jab2_load": {&"torso": Vector3(-8, -30, 0), &"head": Vector3(2, 28, 0),
		&"sh_l": Vector3(64, 0, -12), &"el_l": Vector3(100, 0, 0),
		&"sh_r": Vector3(18, 0, 16), &"el_r": Vector3(128, 0, 0),
		&"hip_l": Vector3(28, 0, -5), &"kn_l": Vector3(-48, 0, 0),
		&"hip_r": Vector3(-6, 0, 5), &"kn_r": Vector3(-42, 0, 0), &"root": Vector3(0, -0.1, 0.03)},
	&"jab2_hit": {&"torso": Vector3(-10, 32, 0), &"head": Vector3(6, -28, 0),
		&"sh_r": Vector3(97, 0, 28), &"el_r": Vector3(5, 0, 0),
		&"sh_l": Vector3(55, 0, 8), &"el_l": Vector3(125, 0, 0),
		&"hip_l": Vector3(28, 0, -5), &"kn_l": Vector3(-32, 0, 0),
		&"hip_r": Vector3(-14, 20, 5), &"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.078, -0.05)},
	&"jab2_over": {&"torso": Vector3(-12, 40, 0), &"head": Vector3(7, -34, 0),
		&"sh_r": Vector3(99, 0, 32), &"el_r": Vector3(0, 0, 0),
		&"sh_l": Vector3(55, 0, 8), &"el_l": Vector3(125, 0, 0),
		&"hip_l": Vector3(28, 0, -5), &"kn_l": Vector3(-32, 0, 0),
		&"hip_r": Vector3(-14, 25, 5), &"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.078, -0.07)},
	&"jab2_back": {&"torso": Vector3(-8, 15, 0), &"head": Vector3(3, -12, 0),
		&"sh_r": Vector3(70, 0, 10), &"el_r": Vector3(95, 0, 0),
		&"sh_l": Vector3(50, 0, 0), &"el_l": Vector3(122, 0, 0),
		&"hip_l": Vector3(22, 0, -5), &"kn_l": Vector3(-26, 0, 0),
		&"hip_r": Vector3(-14, 10, 5), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.057, -0.03)},
	# --- hook: right, elbow out level, whole body turns through ---------------
	&"hook_load": {&"torso": Vector3(-8, -44, 0), &"head": Vector3(2, 36, 0),
		&"sh_l": Vector3(58, 0, 0), &"el_l": Vector3(115, 0, 0),
		&"sh_r": Vector3(-5, -30, 80), &"el_r": Vector3(92, 0, 0),
		&"hip_l": Vector3(32, 0, -5), &"kn_l": Vector3(-54, 0, 0),
		&"hip_r": Vector3(-2, 0, 5), &"kn_r": Vector3(-50, 0, 0), &"root": Vector3(0, -0.12, 0.04)},
	&"hook_hit": {&"torso": Vector3(-8, 45, 0), &"head": Vector3(6, -36, 0),
		&"sh_r": Vector3(6, 22, 85), &"el_r": Vector3(60, 0, 0),
		&"sh_l": Vector3(55, 0, 8), &"el_l": Vector3(125, 0, 0),
		&"hip_l": Vector3(26, 0, -5), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(-12, 25, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.071, -0.06)},
	&"hook_over": {&"torso": Vector3(-9, 56, 0), &"head": Vector3(7, -42, 0),
		&"sh_r": Vector3(6, 28, 85), &"el_r": Vector3(56, 0, 0),
		&"sh_l": Vector3(55, 0, 8), &"el_l": Vector3(125, 0, 0),
		&"hip_l": Vector3(26, 0, -5), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(-12, 30, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.071, -0.07)},
	&"hook_back": {&"torso": Vector3(-8, 18, 0), &"head": Vector3(3, -12, 0),
		&"sh_r": Vector3(50, 0, 20), &"el_r": Vector3(110, 0, 0),
		&"sh_l": Vector3(50, 0, 0), &"el_l": Vector3(122, 0, 0),
		&"hip_l": Vector3(22, 0, -5), &"kn_l": Vector3(-26, 0, 0),
		&"hip_r": Vector3(-14, 10, 5), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.057, -0.03)},
	# --- kick: right front kick, chambered knee, leaning back for balance -----
	&"kick_load": {&"torso": Vector3(10, -8, 0), &"head": Vector3(-8, 8, 0),
		&"sh_l": Vector3(35, 0, -30), &"el_l": Vector3(80, 0, 0),
		&"sh_r": Vector3(10, 0, 25), &"el_r": Vector3(70, 0, 0),
		&"hip_r": Vector3(100, 0, 0), &"kn_r": Vector3(-120, 0, 0),
		&"hip_l": Vector3(-4, 0, -4), &"kn_l": Vector3(-18, 0, 0), &"root": Vector3(0, -0.055, 0.0)},
	&"kick_hit": {&"torso": Vector3(14, -8, 0), &"head": Vector3(-12, 8, 0),
		&"sh_l": Vector3(35, 0, -30), &"el_l": Vector3(70, 0, 0),
		&"sh_r": Vector3(-15, 0, 25), &"el_r": Vector3(60, 0, 0),
		&"hip_r": Vector3(93, 0, -1), &"kn_r": Vector3(-5, 0, 0),
		&"hip_l": Vector3(-6, 0, -4), &"kn_l": Vector3(-14, 0, 0), &"root": Vector3(0, -0.051, -0.05)},
	&"kick_over": {&"torso": Vector3(18, -10, 0), &"head": Vector3(-15, 10, 0),
		&"sh_l": Vector3(40, 0, -35), &"el_l": Vector3(65, 0, 0),
		&"sh_r": Vector3(-20, 0, 30), &"el_r": Vector3(55, 0, 0),
		&"hip_r": Vector3(97, 0, -1), &"kn_r": Vector3(0, 0, 0),
		&"hip_l": Vector3(-6, 0, -4), &"kn_l": Vector3(-14, 0, 0), &"root": Vector3(0, -0.051, -0.06)},
	&"kick_back": {&"torso": Vector3(8, -8, 0), &"head": Vector3(-6, 8, 0),
		&"sh_l": Vector3(40, 0, -20), &"el_l": Vector3(95, 0, 0),
		&"sh_r": Vector3(25, 0, 15), &"el_r": Vector3(100, 0, 0),
		&"hip_r": Vector3(85, 0, 0), &"kn_r": Vector3(-105, 0, 0),
		&"hip_l": Vector3(-4, 0, -4), &"kn_l": Vector3(-18, 0, 0), &"root": Vector3(0, -0.055, -0.02)},
	# --- heavy: rear power punch to the body, lead hand measures, deep lunge ---
	&"heavy_load": {&"torso": Vector3(-26, -58, 0), &"head": Vector3(18, 46, 0),
		&"sh_l": Vector3(72, 0, -8), &"el_l": Vector3(70, 0, 0),
		&"sh_r": Vector3(-40, 0, 28), &"el_r": Vector3(95, 0, 0),
		&"hip_l": Vector3(50, 0, -6), &"kn_l": Vector3(-84, 0, 0),
		&"hip_r": Vector3(12, 0, 6), &"kn_r": Vector3(-80, 0, 0), &"root": Vector3(0, -0.207, 0.08)},
	&"heavy_hit": {&"torso": Vector3(-16, 40, 0), &"head": Vector3(10, -32, 0),
		&"sh_r": Vector3(44, 0, 42), &"el_r": Vector3(86, 0, 0),
		&"sh_l": Vector3(30, 0, -15), &"el_l": Vector3(115, 0, 0),
		&"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0),
		&"hip_r": Vector3(-35, 20, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, -0.08)},
	&"heavy_over": {&"torso": Vector3(-24, 60, 0), &"head": Vector3(15, -46, 0),
		&"sh_r": Vector3(44, 0, 40), &"el_r": Vector3(58, 0, 0),
		&"sh_l": Vector3(25, 0, -15), &"el_l": Vector3(118, 0, 0),
		&"hip_l": Vector3(50, 0, -5), &"kn_l": Vector3(-58, 0, 0),
		&"hip_r": Vector3(-37, 24, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.192, -0.1)},
	&"heavy_back": {&"torso": Vector3(-8, 15, 0), &"head": Vector3(4, -12, 0),
		&"sh_r": Vector3(45, 0, 20), &"el_r": Vector3(100, 0, 0),
		&"sh_l": Vector3(50, 0, -10), &"el_l": Vector3(115, 0, 0),
		&"hip_l": Vector3(30, 0, -5), &"kn_l": Vector3(-40, 0, 0),
		&"hip_r": Vector3(-20, 8, 5), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.091, -0.03)},
	# --- finisher: lunging overhand right (string ender, counter, rush finish) ---
	&"finisher_load": {&"torso": Vector3(16, -52, -6), &"head": Vector3(-12, 42, 4),
		&"sh_l": Vector3(88, 0, -12), &"el_l": Vector3(22, 0, 0),
		&"sh_r": Vector3(150, 0, 30), &"el_r": Vector3(118, 0, 0),
		&"hip_l": Vector3(30, 0, -5), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(0, 0, 6), &"kn_r": Vector3(-44, 0, 0), &"root": Vector3(0, -0.085, 0.13)},
	&"finisher_hit": {&"torso": Vector3(-14, 38, 0), &"head": Vector3(10, -30, 0),
		&"sh_l": Vector3(25, 0, -20), &"el_l": Vector3(115, 0, 0), &"sh_r": Vector3(103, 0, 18),
		&"el_r": Vector3(5, 0, 0), &"hip_l": Vector3(50, 0, -5), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(-40, 20, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.195, -0.04)},
	&"finisher_over": {&"torso": Vector3(-28, 56, 0), &"head": Vector3(20, -44, 0),
		&"sh_l": Vector3(25, 0, -20), &"el_l": Vector3(115, 0, 0), &"sh_r": Vector3(92, 0, 24),
		&"el_r": Vector3(5, 0, 0), &"hip_l": Vector3(50, 0, -5), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(-40, 20, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.195, -0.06)},
	&"finisher_back": {&"torso": Vector3(-10, 15, 0), &"head": Vector3(5, -10, 0),
		&"sh_l": Vector3(45, 0, -10), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(50, 0, 15),
		&"el_r": Vector3(100, 0, 0), &"hip_l": Vector3(30, 0, -5), &"kn_l": Vector3(-40, 0, 0),
		&"hip_r": Vector3(-20, 8, 5), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.091, -0.05)},
	# --- kick_mid: roundhouse; leg raised sideways so the knee hinges level ---
	&"kick_mid_load": {&"torso": Vector3(10, -15, -12), &"head": Vector3(-8, 12, 10),
		&"sh_l": Vector3(50, 0, -20), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(20, 0, 30),
		&"el_r": Vector3(90, 0, 0), &"hip_l": Vector3(-4, -25, -4), &"kn_l": Vector3(-18, 0, 0),
		&"hip_r": Vector3(0, 30, 85), &"kn_r": Vector3(-120, 0, 0), &"root": Vector3(0, -0.055, 0.0)},
	&"kick_mid_hit": {&"an_r": Vector3(30, 0, 0), &"torso": Vector3(18, 30, -20), &"head": Vector3(-14, -25, 15),
		&"sh_l": Vector3(60, 0, -15), &"el_l": Vector3(120, 0, 0), &"sh_r": Vector3(-25, 0, 35),
		&"el_r": Vector3(40, 0, 0), &"hip_l": Vector3(-6, -35, -4), &"kn_l": Vector3(-12, 0, 0),
		&"hip_r": Vector3(-84, 93, 90), &"kn_r": Vector3(-37, 0, 0), &"root": Vector3(0, -0.046, -0.04)},
	&"kick_mid_over": {&"an_r": Vector3(30, 0, 0), &"torso": Vector3(20, 40, -22), &"head": Vector3(-15, -32, 16),
		&"sh_l": Vector3(60, 0, -15), &"el_l": Vector3(120, 0, 0), &"sh_r": Vector3(-25, 0, 35),
		&"el_r": Vector3(40, 0, 0), &"hip_l": Vector3(-6, -35, -4), &"kn_l": Vector3(-12, 0, 0),
		&"hip_r": Vector3(-34, 106, 90), &"kn_r": Vector3(-43, 0, 0), &"root": Vector3(0, -0.046, -0.04)},
	&"kick_mid_back": {&"torso": Vector3(10, 10, -10), &"head": Vector3(-6, -5, 8),
		&"sh_l": Vector3(50, 0, -15), &"el_l": Vector3(115, 0, 0), &"sh_r": Vector3(25, 0, 20),
		&"el_r": Vector3(100, 0, 0), &"hip_l": Vector3(-4, -15, -4), &"kn_l": Vector3(-18, 0, 0),
		&"hip_r": Vector3(0, 40, 80), &"kn_r": Vector3(-115, 0, 0), &"root": Vector3(0, -0.055, -0.02)},
	# --- charge_kick: spinning back kick (the whole body turns on `spin`) ---
	&"charge_kick_load": {&"spin": Vector3(0, -100, 0), &"torso": Vector3(-15, 0, 0),
		&"head": Vector3(5, 70, 0), &"sh_l": Vector3(40, 0, -30), &"el_l": Vector3(100, 0, 0),
		&"sh_r": Vector3(40, 0, 30), &"el_r": Vector3(100, 0, 0), &"hip_l": Vector3(10, 0, -4),
		&"kn_l": Vector3(-30, 0, 0), &"hip_r": Vector3(70, 0, 0), &"kn_r": Vector3(-125, 0, 0),
		&"root": Vector3(0, -0.055, 0.0)},
	&"charge_kick_hit": {&"an_r": Vector3(0, 0, 0), &"spin": Vector3(0, -180, 0), &"torso": Vector3(-35, 0, 0),
		&"head": Vector3(20, 60, 0), &"sh_l": Vector3(20, 0, -30), &"el_l": Vector3(90, 0, 0),
		&"sh_r": Vector3(40, 0, 40), &"el_r": Vector3(90, 0, 0), &"hip_l": Vector3(-10, 0, -4),
		&"kn_l": Vector3(-15, 0, 0), &"hip_r": Vector3(-107, 0, -13), &"kn_r": Vector3(-5, 0, 0),
		&"root": Vector3(0, -0.07, 0.0)},
	&"charge_kick_over": {&"an_r": Vector3(0, 0, 0), &"spin": Vector3(0, -180, 0), &"torso": Vector3(-40, 0, 0),
		&"head": Vector3(20, 60, 0), &"sh_l": Vector3(20, 0, -30), &"el_l": Vector3(90, 0, 0),
		&"sh_r": Vector3(40, 0, 40), &"el_r": Vector3(90, 0, 0), &"hip_l": Vector3(-10, 0, -4),
		&"kn_l": Vector3(-15, 0, 0), &"hip_r": Vector3(-106, 0, -13), &"kn_r": Vector3(-5, 0, 0),
		&"root": Vector3(0, -0.07, 0.0)},
	&"charge_kick_back": {&"spin": Vector3(0, -90, 0), &"torso": Vector3(-10, 0, 0),
		&"head": Vector3(5, 50, 0), &"sh_l": Vector3(40, 0, -20), &"el_l": Vector3(105, 0, 0),
		&"sh_r": Vector3(40, 0, 20), &"el_r": Vector3(105, 0, 0), &"hip_l": Vector3(5, 0, -4),
		&"kn_l": Vector3(-25, 0, 0), &"hip_r": Vector3(60, 0, 0), &"kn_r": Vector3(-110, 0, 0),
		&"root": Vector3(0, -0.05, 0.0)},
	# --- smash_right: wide back-fist out to the right ---
	&"smash_right_load": {&"torso": Vector3(-6, 40, 0), &"head": Vector3(4, -30, 0),
		&"sh_l": Vector3(55, 0, 0), &"el_l": Vector3(115, 0, 0), &"sh_r": Vector3(80, 0, -40),
		&"el_r": Vector3(125, 0, 0), &"kn_l": Vector3(-30, 0, 0), &"kn_r": Vector3(-30, 0, 0),
		&"root": Vector3(0, -0.05, 0.0)},
	&"smash_right_hit": {&"torso": Vector3(-10, 12, 0), &"head": Vector3(6, -8, 0),
		&"sh_l": Vector3(40, 0, -20), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(85, 0, 11),
		&"el_r": Vector3(10, 0, 0), &"hip_l": Vector3(-10, 0, -5), &"kn_l": Vector3(-10, 0, 0),
		&"hip_r": Vector3(20, 0, 15), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.05, -0.03)},
	&"smash_right_over": {&"torso": Vector3(-11, -6, 0), &"head": Vector3(7, 6, 0),
		&"sh_l": Vector3(40, 0, -20), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(85, 0, 55),
		&"el_r": Vector3(15, 0, 0), &"hip_l": Vector3(-10, 0, -5), &"kn_l": Vector3(-10, 0, 0),
		&"hip_r": Vector3(20, 0, 15), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.05, -0.03)},
	&"smash_right_back": {&"torso": Vector3(-6, -15, 0), &"head": Vector3(4, 12, 0),
		&"sh_l": Vector3(45, 0, -10), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(55, 0, 20),
		&"el_r": Vector3(100, 0, 0), &"hip_l": Vector3(-8, 0, -5), &"kn_l": Vector3(-15, 0, 0),
		&"hip_r": Vector3(10, 0, 10), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.033, -0.02)},
	# --- smash_left: mirror of smash_right ---
	&"smash_left_load": {&"torso": Vector3(-6, -40, 0), &"head": Vector3(4, 30, 0),
		&"sh_l": Vector3(80, 0, 40), &"el_l": Vector3(125, 0, 0), &"sh_r": Vector3(55, 0, 0),
		&"el_r": Vector3(115, 0, 0), &"kn_l": Vector3(-30, 0, 0), &"kn_r": Vector3(-30, 0, 0),
		&"root": Vector3(0, -0.05, 0.0)},
	&"smash_left_hit": {&"torso": Vector3(-10, -12, 0), &"head": Vector3(6, 8, 0),
		&"sh_l": Vector3(85, 0, -11), &"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(40, 0, 20),
		&"el_r": Vector3(110, 0, 0), &"hip_l": Vector3(20, 0, -15), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(-10, 0, 5), &"kn_r": Vector3(-10, 0, 0), &"root": Vector3(0, -0.05, -0.03)},
	&"smash_left_over": {&"torso": Vector3(-11, 6, 0), &"head": Vector3(7, -6, 0),
		&"sh_l": Vector3(85, 0, -55), &"el_l": Vector3(15, 0, 0), &"sh_r": Vector3(40, 0, 20),
		&"el_r": Vector3(110, 0, 0), &"hip_l": Vector3(20, 0, -15), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(-10, 0, 5), &"kn_r": Vector3(-10, 0, 0), &"root": Vector3(0, -0.05, -0.03)},
	&"smash_left_back": {&"torso": Vector3(-6, 15, 0), &"head": Vector3(4, -12, 0),
		&"sh_l": Vector3(55, 0, -20), &"el_l": Vector3(100, 0, 0), &"sh_r": Vector3(45, 0, 10),
		&"el_r": Vector3(110, 0, 0), &"hip_l": Vector3(10, 0, -10), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(-8, 0, 5), &"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.033, -0.02)},
	# --- hammer: two-fisted overhead, rising onto the toes first ---
	&"hammer_load": {&"torso": Vector3(18, 0, 0), &"head": Vector3(-12, 0, 0), &"sh_l": Vector3(185, 0, 10),
		&"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(185, 0, -10), &"el_r": Vector3(30, 0, 0),
		&"hip_l": Vector3(5, 0, -5), &"kn_l": Vector3(-8, 0, 0), &"hip_r": Vector3(-5, 0, 5),
		&"kn_r": Vector3(-8, 0, 0), &"root": Vector3(0, -0.025, 0.03)},
	&"hammer_hit": {&"torso": Vector3(-40, 0, 0), &"head": Vector3(30, 0, 0), &"sh_l": Vector3(90, 0, 25),
		&"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(90, 0, -25), &"el_r": Vector3(60, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06)},
	&"hammer_over": {&"torso": Vector3(-46, 0, 0), &"head": Vector3(30, 0, 0), &"sh_l": Vector3(45, 0, 15),
		&"el_l": Vector3(25, 0, 0), &"sh_r": Vector3(45, 0, -15), &"el_r": Vector3(25, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.07)},
	&"hammer_back": {&"torso": Vector3(-15, 0, 0), &"head": Vector3(10, 0, 0), &"sh_l": Vector3(50, 0, -10),
		&"el_l": Vector3(100, 0, 0), &"sh_r": Vector3(50, 0, 10), &"el_r": Vector3(100, 0, 0),
		&"hip_l": Vector3(30, 0, -5), &"kn_l": Vector3(-35, 0, 0), &"hip_r": Vector3(-15, 0, 5),
		&"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.086, -0.03)},
	# --- air_hammer: the air smash (Fighter._try_air_smash), on the
	# target's back over its head: knees tucked, both fists raised high
	# behind the head, then the chest jack-knifes over them and the body
	# drops into the swing, fists driven down onto the head and shoulders
	# just past the feet; it unfolds back into the fall's tuck ---
	&"air_hammer_load": {&"torso": Vector3(22, 0, 0), &"head": Vector3(-14, 0, 0), &"sh_l": Vector3(195, 0, 12),
		&"el_l": Vector3(45, 0, 0), &"sh_r": Vector3(195, 0, -12), &"el_r": Vector3(45, 0, 0),
		&"hip_l": Vector3(85, 0, -8), &"kn_l": Vector3(-115, 0, 0), &"hip_r": Vector3(60, 0, 8),
		&"kn_r": Vector3(-100, 0, 0), &"root": Vector3(0, 0.12, 0.05)},
	&"air_hammer_hit": {&"torso": Vector3(-70, 0, 0), &"head": Vector3(50, 0, 0), &"sh_l": Vector3(60, 0, 24),
		&"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(60, 0, -24), &"el_r": Vector3(10, 0, 0),
		&"hip_l": Vector3(20, 0, -8), &"kn_l": Vector3(-115, 0, 0), &"hip_r": Vector3(5, 0, 8),
		&"kn_r": Vector3(-105, 0, 0), &"root": Vector3(0, -0.42, 0.1)},
	&"air_hammer_over": {&"torso": Vector3(-70, 0, 0), &"head": Vector3(48, 0, 0), &"sh_l": Vector3(20, 0, 22),
		&"el_l": Vector3(15, 0, 0), &"sh_r": Vector3(20, 0, -22), &"el_r": Vector3(15, 0, 0),
		&"hip_l": Vector3(20, 0, -8), &"kn_l": Vector3(-115, 0, 0), &"hip_r": Vector3(5, 0, 8),
		&"kn_r": Vector3(-105, 0, 0), &"root": Vector3(0, -0.32, 0.12)},
	&"air_hammer_back": {&"torso": Vector3(-20, 0, 0), &"head": Vector3(14, 0, 0), &"sh_l": Vector3(45, 0, -15),
		&"el_l": Vector3(90, 0, 0), &"sh_r": Vector3(45, 0, 15), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(70, 0, -5), &"kn_l": Vector3(-105, 0, 0), &"hip_r": Vector3(45, 0, 5),
		&"kn_r": Vector3(-85, 0, 0), &"root": Vector3(0, -0.05, 0.05)},
	# --- uppercut: from a deep crouch, rising through it ---
	&"uppercut_load": {&"torso": Vector3(-22, -30, 0), &"head": Vector3(15, 25, 0),
		&"sh_l": Vector3(60, 0, -10), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(5, 0, 10),
		&"el_r": Vector3(115, 0, 0), &"hip_l": Vector3(40, 0, -5), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(15, 0, 5), &"kn_r": Vector3(-55, 0, 0), &"root": Vector3(0, -0.136, 0.02)},
	&"uppercut_hit": {&"torso": Vector3(-4, 20, 0), &"head": Vector3(2, -18, 0), &"sh_l": Vector3(30, 0, -25),
		&"el_l": Vector3(100, 0, 0), &"sh_r": Vector3(93, 0, 6), &"el_r": Vector3(33, 0, 0),
		&"hip_l": Vector3(10, 0, -5), &"kn_l": Vector3(-10, 0, 0), &"hip_r": Vector3(-15, 15, 5),
		&"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.03, -0.1)},
	&"uppercut_over": {&"torso": Vector3(2, 28, 0), &"head": Vector3(-2, -24, 0),
		&"sh_l": Vector3(30, 0, -25), &"el_l": Vector3(100, 0, 0), &"sh_r": Vector3(150, 0, 10),
		&"el_r": Vector3(50, 0, 0), &"hip_l": Vector3(10, 0, -5), &"kn_l": Vector3(-10, 0, 0),
		&"hip_r": Vector3(-15, 15, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.03, -0.1)},
	&"uppercut_back": {&"torso": Vector3(-4, 10, 0), &"head": Vector3(4, -8, 0), &"sh_l": Vector3(45, 0, -10),
		&"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(80, 0, 15), &"el_r": Vector3(110, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-25, 0, 0), &"hip_r": Vector3(-12, 5, 5),
		&"kn_r": Vector3(-15, 0, 0), &"root": Vector3(0, -0.052, -0.03)},
	# --- kick_low: crouching sweep, lead hand down for balance ---
	&"kick_low_load": {&"torso": Vector3(-35, 15, 0), &"head": Vector3(30, -10, 0),
		&"sh_l": Vector3(60, 0, -20), &"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(50, 0, 20),
		&"el_r": Vector3(90, 0, 0), &"hip_l": Vector3(100, 0, -5), &"kn_l": Vector3(-130, 0, 0),
		&"hip_r": Vector3(95, 0, 10), &"kn_r": Vector3(-130, 0, 0), &"root": Vector3(0, -0.602, 0.0)},
	&"kick_low_hit": {&"torso": Vector3(-30, -20, 0), &"head": Vector3(25, 15, 0),
		&"sh_l": Vector3(70, 0, -25), &"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(40, 0, 35),
		&"el_r": Vector3(80, 0, 0), &"hip_l": Vector3(100, 0, -5), &"kn_l": Vector3(-135, 0, 0),
		&"hip_r": Vector3(92, 0, -1), &"kn_r": Vector3(-2, 0, 0), &"root": Vector3(0, -0.642, -0.03)},
	&"kick_low_over": {&"torso": Vector3(-30, -28, 0), &"head": Vector3(25, 20, 0),
		&"sh_l": Vector3(70, 0, -25), &"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(40, 0, 35),
		&"el_r": Vector3(80, 0, 0), &"hip_l": Vector3(100, 0, -5), &"kn_l": Vector3(-135, 0, 0),
		&"hip_r": Vector3(85, 0, -1), &"kn_r": Vector3(0, 0, 0), &"root": Vector3(0, -0.642, -0.03)},
	&"kick_low_back": {&"torso": Vector3(-25, 0, 0), &"head": Vector3(20, 0, 0), &"sh_l": Vector3(60, 0, -20),
		&"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(50, 0, 20), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(100, 0, -5), &"kn_l": Vector3(-130, 0, 0), &"hip_r": Vector3(95, 0, 10),
		&"kn_r": Vector3(-130, 0, 0), &"root": Vector3(0, -0.602, 0.0)},
	# --- dash_punch: running lunge punch (also the rush) ---
	&"dash_punch_load": {&"torso": Vector3(-25, -25, 0), &"head": Vector3(18, 20, 0),
		&"sh_l": Vector3(60, 0, -10), &"el_l": Vector3(100, 0, 0), &"sh_r": Vector3(-30, 0, 20),
		&"el_r": Vector3(100, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.17, 0.0)},
	&"dash_punch_hit": {&"torso": Vector3(-22, 30, 0), &"head": Vector3(16, -26, 0),
		&"sh_l": Vector3(-20, 0, -20), &"el_l": Vector3(80, 0, 0), &"sh_r": Vector3(113, 0, 15),
		&"el_r": Vector3(5, 0, 0), &"hip_l": Vector3(50, 0, -5), &"kn_l": Vector3(-55, 0, 0),
		&"hip_r": Vector3(-45, 15, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.19, -0.02)},
	&"dash_punch_over": {&"torso": Vector3(-25, 37, 0), &"head": Vector3(18, -31, 0),
		&"sh_l": Vector3(-20, 0, -20), &"el_l": Vector3(80, 0, 0), &"sh_r": Vector3(113, 0, 15),
		&"el_r": Vector3(5, 0, 0), &"hip_l": Vector3(50, 0, -5), &"kn_l": Vector3(-55, 0, 0),
		&"hip_r": Vector3(-45, 15, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.19, -0.02)},
	&"dash_punch_back": {&"torso": Vector3(-15, 10, 0), &"head": Vector3(10, -8, 0),
		&"sh_l": Vector3(40, 0, -10), &"el_l": Vector3(105, 0, 0), &"sh_r": Vector3(55, 0, 15),
		&"el_r": Vector3(100, 0, 0), &"hip_l": Vector3(30, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-20, 5, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.086, -0.05)},
	# --- air_dash_punch: the rush started mid-jump, which dives straight at
	# the target (Fighter._dive_velocity). Balled up with the fist cocked by
	# the ear, then stretched out head-first behind the fist driven
	# down-forward, the off arm swept back and both legs trailing ---
	&"air_dash_punch_load": {&"torso": Vector3(10, -30, 0), &"head": Vector3(-8, 25, 0),
		&"sh_l": Vector3(70, 0, -15), &"el_l": Vector3(40, 0, 0), &"sh_r": Vector3(-40, 0, 25),
		&"el_r": Vector3(115, 0, 0), &"hip_l": Vector3(100, 0, -5), &"kn_l": Vector3(-130, 0, 0),
		&"hip_r": Vector3(80, 0, 5), &"kn_r": Vector3(-120, 0, 0), &"root": Vector3(0, 0.05, 0.05)},
	&"air_dash_punch_hit": {&"torso": Vector3(-40, 30, 0), &"head": Vector3(30, -25, 0),
		&"sh_l": Vector3(-50, 0, -30), &"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(111, 0, 11),
		&"el_r": Vector3(0, 0, 0), &"hip_l": Vector3(10, 0, -5), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(-35, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, 0.15, 0.1)},
	&"air_dash_punch_over": {&"torso": Vector3(-44, 35, 0), &"head": Vector3(32, -30, 0),
		&"sh_l": Vector3(-50, 0, -30), &"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(111, 0, 11),
		&"el_r": Vector3(0, 0, 0), &"hip_l": Vector3(10, 0, -5), &"kn_l": Vector3(-60, 0, 0),
		&"hip_r": Vector3(-35, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, 0.15, 0.1)},
	&"air_dash_punch_back": {&"torso": Vector3(-10, 10, 0), &"head": Vector3(8, -8, 0),
		&"sh_l": Vector3(40, 0, -15), &"el_l": Vector3(90, 0, 0), &"sh_r": Vector3(55, 0, 15),
		&"el_r": Vector3(90, 0, 0), &"hip_l": Vector3(70, 0, -5), &"kn_l": Vector3(-100, 0, 0),
		&"hip_r": Vector3(40, 0, 5), &"kn_r": Vector3(-80, 0, 0), &"root": Vector3(0, 0.05, 0.05)},
	# --- belly_bump: gut thrust, arms flung back (Bulk) ---
	&"belly_bump_load": {&"torso": Vector3(-25, 0, 0), &"head": Vector3(20, 0, 0),
		&"sh_l": Vector3(20, 0, -35), &"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(20, 0, 35),
		&"el_r": Vector3(60, 0, 0), &"hip_l": Vector3(25, 0, -5), &"kn_l": Vector3(-40, 0, 0),
		&"hip_r": Vector3(10, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.08, 0.04)},
	&"belly_bump_hit": {&"torso": Vector3(25, 0, 0), &"head": Vector3(-15, 0, 0),
		&"sh_l": Vector3(-30, 0, -50), &"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(-30, 0, 50),
		&"el_r": Vector3(20, 0, 0), &"hip_l": Vector3(35, 0, -5), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.108, -0.12)},
	&"belly_bump_over": {&"torso": Vector3(30, 0, 0), &"head": Vector3(-15, 0, 0),
		&"sh_l": Vector3(-30, 0, -50), &"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(-30, 0, 50),
		&"el_r": Vector3(20, 0, 0), &"hip_l": Vector3(35, 0, -5), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.108, -0.14)},
	&"belly_bump_back": {&"torso": Vector3(5, 0, 0), &"head": Vector3(0, 0, 0), &"sh_l": Vector3(30, 0, -30),
		&"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(30, 0, 30), &"el_r": Vector3(60, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-25, 0, 0), &"hip_r": Vector3(-10, 0, 5),
		&"kn_r": Vector3(-10, 0, 0), &"root": Vector3(0, -0.052, -0.04)},
	# --- sumo_slaps (Bulk's Thunderclap): square on a wide stance, one palm
	# driven out as the other comes back, the chest turning with it ---
	&"sumo_load": {&"torso": Vector3(-6, 0, 0), &"head": Vector3(4, 0, 0), &"sh_l": Vector3(35, 0, -35),
		&"el_l": Vector3(125, 0, 0), &"sh_r": Vector3(35, 0, 35), &"el_r": Vector3(125, 0, 0),
		&"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0), &"hip_r": Vector3(5, 0, 20),
		&"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0)},
	&"sumo_slap_r": {&"torso": Vector3(-14, 28, 0), &"head": Vector3(10, -24, 0), &"sh_l": Vector3(30, 0, -30),
		&"el_l": Vector3(125, 0, 0), &"sh_r": Vector3(96, 0, 22), &"el_r": Vector3(5, 0, 0),
		&"wr_r": Vector3(-70, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, -0.04)},
	&"sumo_slap_l": {&"torso": Vector3(-14, -28, 0), &"head": Vector3(10, 24, 0), &"sh_l": Vector3(96, 0, -22),
		&"el_l": Vector3(5, 0, 0), &"sh_r": Vector3(30, 0, 30), &"el_r": Vector3(125, 0, 0),
		&"wr_l": Vector3(-70, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, -0.04)},
	# --- thunderclap: arms thrown wide, chest open, then palms together ---
	&"thunderclap_load": {&"torso": Vector3(16, 0, 0), &"head": Vector3(-8, 0, 0), &"sh_l": Vector3(60, 0, -95),
		&"el_l": Vector3(15, 0, 0), &"sh_r": Vector3(60, 0, 95), &"el_r": Vector3(15, 0, 0),
		&"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0), &"hip_r": Vector3(5, 0, 20),
		&"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.03)},
	&"thunderclap_hit": {&"torso": Vector3(-18, 0, 0), &"head": Vector3(14, 0, 0), &"sh_l": Vector3(88, 0, 27),
		&"el_l": Vector3(8, 0, 0), &"sh_r": Vector3(88, 0, -27), &"el_r": Vector3(8, 0, 0),
		&"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0), &"hip_r": Vector3(5, 0, 20),
		&"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, -0.06)},
	# --- quake_drop: spread out flat in the air, then down on the belly (the
	# flop's height is set for Bulk's gut: tests/bulk_kit_test) ---
	&"quake_drop_fly": {&"spin": Vector3(-50, 0, 0), &"torso": Vector3(18, 0, 0), &"head": Vector3(25, 0, 0),
		&"sh_l": Vector3(120, 0, -70), &"el_l": Vector3(15, 0, 0), &"sh_r": Vector3(120, 0, 70),
		&"el_r": Vector3(15, 0, 0), &"hip_l": Vector3(-15, 0, -22), &"kn_l": Vector3(-45, 0, 0),
		&"hip_r": Vector3(-15, 0, 22), &"kn_r": Vector3(-45, 0, 0), &"root": Vector3(0, 0.0, 0.0)},
	&"quake_drop_flop": {&"spin": Vector3(-86, 0, 0), &"torso": Vector3(6, 0, 0), &"head": Vector3(30, 0, 0),
		&"sh_l": Vector3(140, 0, -65), &"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(140, 0, 65),
		&"el_r": Vector3(10, 0, 0), &"hip_l": Vector3(-6, 0, -20), &"kn_l": Vector3(-12, 0, 0),
		&"hip_r": Vector3(-6, 0, 20), &"kn_r": Vector3(-12, 0, 0), &"root": Vector3(0, -0.71, 0.0)},
	# A push-up, then hands and knees, so the legs come under him and not
	# through the floor.
	&"quake_drop_push": {&"spin": Vector3(-72, 0, 0), &"torso": Vector3(2, 0, 0), &"head": Vector3(30, 0, 0),
		&"sh_l": Vector3(85, 0, -30), &"el_l": Vector3(25, 0, 0), &"sh_r": Vector3(85, 0, 30),
		&"el_r": Vector3(25, 0, 0), &"hip_l": Vector3(8, 0, -16), &"kn_l": Vector3(-14, 0, 0),
		&"hip_r": Vector3(8, 0, 16), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.42, 0.0)},
	&"quake_drop_rise": {&"spin": Vector3(-55, 0, 0), &"torso": Vector3(-5, 0, 0), &"head": Vector3(30, 0, 0),
		&"sh_l": Vector3(70, 0, -20), &"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(70, 0, 20),
		&"el_r": Vector3(20, 0, 0), &"hip_l": Vector3(75, 0, -15), &"kn_l": Vector3(-100, 0, 0),
		&"hip_r": Vector3(75, 0, 15), &"kn_r": Vector3(-100, 0, 0), &"root": Vector3(0, -0.2, 0.0)},
	# --- lance (Titan's ki blast): arm cocked high behind the ear like a
	# javelin, the other pointing; thrown over the shoulder at full stretch ---
	&"lance_load": {&"torso": Vector3(8, -42, 0), &"head": Vector3(0, 36, 0),
		&"sh_l": Vector3(88, 0, -12), &"el_l": Vector3(8, 0, 0), &"sh_r": Vector3(105, 0, 62),
		&"el_r": Vector3(105, 0, 0), &"hip_l": Vector3(28, 0, -5), &"kn_l": Vector3(-22, 0, 0),
		&"hip_r": Vector3(-18, 0, 5), &"kn_r": Vector3(-28, 0, 0), &"root": Vector3(0, -0.06, 0.05)},
	&"lance_throw": {&"torso": Vector3(-18, 38, 0), &"head": Vector3(12, -32, 0),
		&"sh_l": Vector3(-20, 0, -28), &"el_l": Vector3(50, 0, 0), &"sh_r": Vector3(105, 0, 18),
		&"el_r": Vector3(4, 0, 0), &"hip_l": Vector3(38, 0, -5), &"kn_l": Vector3(-42, 0, 0),
		&"hip_r": Vector3(-26, 8, 5), &"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.11, -0.07)},
	# --- Rising colossus (Titan): knee driven up and through, the other leg
	# trailing, arms thrown back ---
	&"flying_knee_hit": {&"torso": Vector3(10, -14, 0), &"head": Vector3(-6, 10, 0),
		&"sh_l": Vector3(70, 0, -20), &"el_l": Vector3(95, 0, 0), &"sh_r": Vector3(-45, 0, 28),
		&"el_r": Vector3(55, 0, 0), &"hip_l": Vector3(-28, 0, -4), &"kn_l": Vector3(-55, 0, 0),
		&"hip_r": Vector3(112, 0, 0), &"kn_r": Vector3(-125, 0, 0), &"root": Vector3(0, 0.3, -0.05)},
	# --- Skyline (Titan): both palms out at shoulder height, the whole trunk
	# turning with the beam ---
	&"skyline_load": {&"torso": Vector3(4, -70, 0), &"head": Vector3(0, 40, 0), &"sh_l": Vector3(60, 0, 35),
		&"el_l": Vector3(100, 0, 0), &"sh_r": Vector3(40, 0, 25), &"el_r": Vector3(115, 0, 0),
		&"hip_l": Vector3(8, 0, -22), &"kn_l": Vector3(-34, 0, 0), &"hip_r": Vector3(8, 0, 22),
		&"kn_r": Vector3(-34, 0, 0), &"root": Vector3(0, -0.1, 0.0)},
	&"skyline_left": {&"torso": Vector3(-2, -50, 0), &"head": Vector3(2, 8, 0), &"sh_l": Vector3(96, 0, 26),
		&"el_l": Vector3(8, 0, 0), &"sh_r": Vector3(96, 0, -26), &"el_r": Vector3(8, 0, 0),
		&"hip_l": Vector3(8, 0, -22), &"kn_l": Vector3(-30, 0, 0), &"hip_r": Vector3(8, 0, 22),
		&"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.085, 0.0)},
	&"skyline_right": {&"torso": Vector3(-2, 50, 0), &"head": Vector3(2, -8, 0), &"sh_l": Vector3(96, 0, 26),
		&"el_l": Vector3(8, 0, 0), &"sh_r": Vector3(96, 0, -26), &"el_r": Vector3(8, 0, 0),
		&"hip_l": Vector3(8, 0, -22), &"kn_l": Vector3(-30, 0, 0), &"hip_r": Vector3(8, 0, 22),
		&"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.085, 0.0)},
	# --- Eclipse (Titan): both arms straight up under the ball, then heaved ---
	&"eclipse_hold": {&"torso": Vector3(12, 0, 0), &"head": Vector3(20, 0, 0), &"sh_l": Vector3(172, 0, -18),
		&"el_l": Vector3(12, 0, 0), &"sh_r": Vector3(172, 0, 18), &"el_r": Vector3(12, 0, 0),
		&"hip_l": Vector3(8, 0, -16), &"kn_l": Vector3(-26, 0, 0), &"hip_r": Vector3(8, 0, 16),
		&"kn_r": Vector3(-26, 0, 0), &"root": Vector3(0, -0.05, 0.02)},
	&"eclipse_heave": {&"torso": Vector3(-30, 0, 0), &"head": Vector3(26, 0, 0), &"sh_l": Vector3(100, 0, -8),
		&"el_l": Vector3(6, 0, 0), &"sh_r": Vector3(100, 0, 8), &"el_r": Vector3(6, 0, 0),
		&"hip_l": Vector3(40, 0, -5), &"kn_l": Vector3(-46, 0, 0), &"hip_r": Vector3(-24, 0, 5),
		&"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.13, -0.06)},
	# --- drop_kick (Sprite's Blink barrage): knees folding under it as it lands ---
	&"drop_kick_land": {&"torso": Vector3(-10, 0, 0), &"head": Vector3(8, 0, 0), &"sh_l": Vector3(40, 0, -35),
		&"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(40, 0, 35), &"el_r": Vector3(60, 0, 0),
		&"hip_l": Vector3(60, 0, -5), &"kn_l": Vector3(-80, 0, 0), &"hip_r": Vector3(35, 0, 5),
		&"kn_r": Vector3(-55, 0, 0), &"root": Vector3(0, -0.06, 0.0)},
	# --- pinball (Sprite): a hop off the coil, then headfirst, body stretched
	# flat behind, arms swept back ---
	&"pinball_hop": {&"spin": Vector3(-25, 0, 0), &"torso": Vector3(-16, 0, 0), &"head": Vector3(25, 0, 0),
		&"sh_l": Vector3(0, 0, -26), &"el_l": Vector3(25, 0, 0), &"sh_r": Vector3(0, 0, 26),
		&"el_r": Vector3(25, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-70, 0, 0),
		&"hip_r": Vector3(15, 0, 5), &"kn_r": Vector3(-60, 0, 0), &"root": Vector3(0, 0.08, 0.0)},
	&"pinball_fly": {&"spin": Vector3(-68, 0, 0), &"torso": Vector3(-6, 0, 0), &"head": Vector3(42, 0, 0),
		&"sh_l": Vector3(-25, 0, -22), &"el_l": Vector3(12, 0, 0), &"sh_r": Vector3(-25, 0, 22),
		&"el_r": Vector3(12, 0, 0), &"hip_l": Vector3(-6, 0, -4), &"kn_l": Vector3(-10, 0, 0),
		&"hip_r": Vector3(-6, 0, 4), &"kn_r": Vector3(-28, 0, 0), &"root": Vector3(0, -0.15, 0.0)},
	# --- throw: two-handed grab ---
	&"throw_load": {&"torso": Vector3(-8, 0, 0), &"head": Vector3(5, 0, 0), &"sh_l": Vector3(50, 0, -45),
		&"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(50, 0, 45), &"el_r": Vector3(60, 0, 0),
		&"kn_l": Vector3(-30, 0, 0), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.05, 0.0)},
	&"throw_hit": {&"torso": Vector3(-20, 0, 0), &"head": Vector3(14, 0, 0), &"sh_l": Vector3(66, 0, 28),
		&"el_l": Vector3(14, 0, 0), &"sh_r": Vector3(66, 0, -28), &"el_r": Vector3(14, 0, 0),
		&"hip_l": Vector3(35, 0, -5), &"kn_l": Vector3(-40, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-10, 0, 0), &"root": Vector3(0, -0.108, -0.06)},
	&"throw_back": {&"torso": Vector3(-5, 0, 0), &"head": Vector3(4, 0, 0), &"sh_l": Vector3(40, 0, -15),
		&"el_l": Vector3(90, 0, 0), &"sh_r": Vector3(40, 0, 15), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-25, 0, 0), &"hip_r": Vector3(-12, 0, 5),
		&"kn_r": Vector3(-12, 0, 0), &"root": Vector3(0, -0.05, -0.02)},
	# --- jump_kick: airborne, tucked, one leg shot down-forward ---
	&"jump_kick_load": {&"torso": Vector3(5, 0, 0), &"head": Vector3(-4, 0, 0), &"sh_l": Vector3(40, 0, -30),
		&"el_l": Vector3(90, 0, 0), &"sh_r": Vector3(40, 0, 30), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(90, 0, -5), &"kn_l": Vector3(-120, 0, 0), &"hip_r": Vector3(95, 0, 5),
		&"kn_r": Vector3(-125, 0, 0), &"root": Vector3(0, 0.0, 0.0)},
	&"jump_kick_hit": {&"an_r": Vector3(25, 0, 0), &"torso": Vector3(15, 0, 0), &"head": Vector3(-10, 0, 0), &"sh_l": Vector3(20, 0, -45),
		&"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(-20, 0, 40), &"el_r": Vector3(60, 0, 0),
		&"hip_l": Vector3(80, 0, -5), &"kn_l": Vector3(-120, 0, 0), &"hip_r": Vector3(71, 0, -1),
		&"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, 0.0, 0.0)},
	&"jump_kick_over": {&"an_r": Vector3(25, 0, 0), &"torso": Vector3(18, 0, 0), &"head": Vector3(-12, 0, 0),
		&"sh_l": Vector3(20, 0, -45), &"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(-20, 0, 40),
		&"el_r": Vector3(60, 0, 0), &"hip_l": Vector3(80, 0, -5), &"kn_l": Vector3(-120, 0, 0),
		&"hip_r": Vector3(71, 0, -1), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, 0.0, 0.0)},
	&"jump_kick_back": {&"torso": Vector3(5, 0, 0), &"head": Vector3(-4, 0, 0), &"sh_l": Vector3(40, 0, -30),
		&"el_l": Vector3(90, 0, 0), &"sh_r": Vector3(40, 0, 30), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(90, 0, -5), &"kn_l": Vector3(-120, 0, 0), &"hip_r": Vector3(95, 0, 5),
		&"kn_r": Vector3(-125, 0, 0), &"root": Vector3(0, 0.0, 0.0)},
	# --- dive_kick: tucked, then a leg stabbed down-forward, leaning back ---
	&"dive_kick_load": {&"torso": Vector3(-10, 0, 0), &"head": Vector3(8, 0, 0), &"sh_l": Vector3(30, 0, -30),
		&"el_l": Vector3(90, 0, 0), &"sh_r": Vector3(30, 0, 30), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(95, 0, -5), &"kn_l": Vector3(-125, 0, 0), &"hip_r": Vector3(100, 0, 5),
		&"kn_r": Vector3(-130, 0, 0), &"root": Vector3(0, 0.0, 0.0)},
	&"dive_kick_hit": {&"torso": Vector3(20, 0, 0), &"head": Vector3(-12, 0, 0),
		&"sh_l": Vector3(-20, 0, -45), &"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(-20, 0, 45),
		&"el_r": Vector3(30, 0, 0), &"hip_l": Vector3(85, 0, -5), &"kn_l": Vector3(-115, 0, 0),
		&"hip_r": Vector3(52, 0, -1), &"kn_r": Vector3(1, 0, 0), &"root": Vector3(0, 0.0, 0.0)},
	&"dive_kick_over": {&"torso": Vector3(24, 0, 0), &"head": Vector3(-12, 0, 0),
		&"sh_l": Vector3(-20, 0, -45), &"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(-20, 0, 45),
		&"el_r": Vector3(30, 0, 0), &"hip_l": Vector3(85, 0, -5), &"kn_l": Vector3(-115, 0, 0),
		&"hip_r": Vector3(52, 0, -1), &"kn_r": Vector3(1, 0, 0), &"root": Vector3(0, 0.0, 0.0)},
	&"dive_kick_back": {&"torso": Vector3(-10, 0, 0), &"head": Vector3(8, 0, 0), &"sh_l": Vector3(40, 0, -25),
		&"el_l": Vector3(80, 0, 0), &"sh_r": Vector3(40, 0, 25), &"el_r": Vector3(80, 0, 0),
		&"hip_l": Vector3(60, 0, -5), &"kn_l": Vector3(-80, 0, 0), &"hip_r": Vector3(50, 0, 5),
		&"kn_r": Vector3(-70, 0, 0), &"root": Vector3(0, -0.213, 0.0)},
	# --- duck_kick: stays in the crouch, sweeps a leg out along the floor ---
	&"duck_kick_load": {&"torso": Vector3(-40, 15, 0), &"head": Vector3(30, -10, 0),
		&"sh_l": Vector3(60, 0, -20), &"el_l": Vector3(80, 0, 0), &"sh_r": Vector3(60, 0, 20),
		&"el_r": Vector3(80, 0, 0), &"hip_l": Vector3(110, 0, -5), &"kn_l": Vector3(-140, 0, 0),
		&"hip_r": Vector3(105, 0, 5), &"kn_r": Vector3(-145, 0, 0), &"root": Vector3(0, -0.698, 0.0)},
	&"duck_kick_hit": {&"torso": Vector3(-35, -20, 0), &"head": Vector3(28, 15, 0),
		&"sh_l": Vector3(70, 0, -25), &"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(45, 0, 30),
		&"el_r": Vector3(80, 0, 0), &"hip_l": Vector3(110, 0, -5), &"kn_l": Vector3(-140, 0, 0),
		&"hip_r": Vector3(88, 0, -1), &"kn_r": Vector3(-3, 0, 0), &"root": Vector3(0, -0.698, -0.03)},
	&"duck_kick_over": {&"torso": Vector3(-35, -28, 0), &"head": Vector3(28, 20, 0),
		&"sh_l": Vector3(70, 0, -25), &"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(45, 0, 30),
		&"el_r": Vector3(80, 0, 0), &"hip_l": Vector3(110, 0, -5), &"kn_l": Vector3(-140, 0, 0),
		&"hip_r": Vector3(88, 0, -1), &"kn_r": Vector3(-3, 0, 0), &"root": Vector3(0, -0.698, -0.03)},
	&"duck_kick_back": {&"torso": Vector3(-40, 15, 0), &"head": Vector3(30, -10, 0),
		&"sh_l": Vector3(60, 0, -20), &"el_l": Vector3(80, 0, 0), &"sh_r": Vector3(60, 0, 20),
		&"el_r": Vector3(80, 0, 0), &"hip_l": Vector3(110, 0, -5), &"kn_l": Vector3(-140, 0, 0),
		&"hip_r": Vector3(105, 0, 5), &"kn_r": Vector3(-145, 0, 0), &"root": Vector3(0, -0.698, 0.0)},
	# --- ki_blast: hand drawn to the hip, palm thrust at the spawn point ---
	&"ki_blast_load": {&"torso": Vector3(-6, -35, 0), &"head": Vector3(4, 30, 0),
		&"sh_l": Vector3(60, 0, -15), &"el_l": Vector3(100, 0, 0), &"sh_r": Vector3(-25, 0, 20),
		&"el_r": Vector3(110, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(-10, 0, 5), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.057, 0.02)},
	&"ki_blast_back": {&"torso": Vector3(-8, 10, 0), &"head": Vector3(5, -8, 0), &"sh_l": Vector3(45, 0, -10),
		&"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(60, 0, 15), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-25, 0, 0), &"hip_r": Vector3(-14, 5, 5),
		&"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.05, -0.02)},
	&"ki_blast_shot": {&"torso": Vector3(-10, 30, 0), &"head": Vector3(8, -25, 0),
		&"sh_l": Vector3(40, 0, -20), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(87, 0, 27),
		&"el_r": Vector3(5, 0, 0), &"hip_l": Vector3(25, 0, -5), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(-20, 10, 5), &"kn_r": Vector3(-8, 0, 0), &"root": Vector3(0, -0.068, -0.04)},
	# --- air_ki_blast: ki_blast fired mid-jump. Legs tucked, leaning back with
	# the off hand aimed at the target and the throwing hand cocked behind the
	# head, then the chest pitches over the palm as it stabs down-forward (the
	# shot aims down from the air), the off arm yanked back and the rear leg
	# kicked out straight; the body recoils back off the shot (root z) ---
	&"air_ki_blast_load": {&"torso": Vector3(15, -45, 0), &"head": Vector3(-10, 38, 0),
		&"sh_l": Vector3(80, 0, -10), &"el_l": Vector3(25, 0, 0), &"sh_r": Vector3(-45, 0, 35),
		&"el_r": Vector3(115, 0, 0), &"hip_l": Vector3(95, 0, -8), &"kn_l": Vector3(-125, 0, 0),
		&"hip_r": Vector3(70, 0, 8), &"kn_r": Vector3(-115, 0, 0), &"root": Vector3(0, 0.0, 0.05)},
	&"air_ki_blast_shot": {&"torso": Vector3(-32, 35, 0), &"head": Vector3(24, -28, 0),
		&"sh_l": Vector3(-55, 0, -40), &"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(108, 0, 38),
		&"el_r": Vector3(0, 0, 0), &"hip_l": Vector3(95, 0, -8), &"kn_l": Vector3(-120, 0, 0),
		&"hip_r": Vector3(-40, 0, 10), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, 0.12, 0.22)},
	&"air_ki_blast_back": {&"torso": Vector3(-6, 12, 0), &"head": Vector3(4, -10, 0),
		&"sh_l": Vector3(30, 0, -35), &"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(55, 0, 20),
		&"el_r": Vector3(70, 0, 0), &"hip_l": Vector3(75, 0, -5), &"kn_l": Vector3(-105, 0, 0),
		&"hip_r": Vector3(35, 0, 5), &"kn_r": Vector3(-80, 0, 0), &"root": Vector3(0, 0.05, 0.1)},
	# --- beam: hands cupped at the hip, then both palms out, held ---
	&"beam_load": {&"torso": Vector3(-4, 60, 0), &"head": Vector3(4, -50, 0), &"sh_l": Vector3(40, 0, 40),
		&"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(-30, 0, 20), &"el_r": Vector3(100, 0, 0),
		&"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0), &"hip_r": Vector3(5, 0, 20),
		&"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0)},
	&"beam_shot": {&"torso": Vector3(-8, 0, 0), &"head": Vector3(6, 0, 0), &"sh_l": Vector3(86, 0, 29),
		&"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(86, 0, -29), &"el_r": Vector3(10, 0, 0),
		&"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0), &"hip_r": Vector3(5, 0, 20),
		&"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	# --- air_beam: beam (super / ultimate) fired mid-jump, which hangs in the
	# air the whole move and aims down at the target (Fighter._beam_aim).
	# Knees tucked, twisted away with the hands cupped at the hip, then the
	# chest pitched over both palms driven down-forward, the front knee kept
	# up and the rear leg braced out straight behind against the push ---
	&"air_beam_load": {&"torso": Vector3(8, 60, 0), &"head": Vector3(-6, -50, 0),
		&"sh_l": Vector3(40, 0, 40), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(-30, 0, 20),
		&"el_r": Vector3(100, 0, 0), &"hip_l": Vector3(95, 0, -10), &"kn_l": Vector3(-120, 0, 0),
		&"hip_r": Vector3(60, 0, 10), &"kn_r": Vector3(-110, 0, 0), &"root": Vector3(0, 0.0, 0.05)},
	&"air_beam_shot": {&"torso": Vector3(-35, 0, 0), &"head": Vector3(26, 0, 0),
		&"sh_l": Vector3(94, 0, 28), &"el_l": Vector3(1, 0, 0), &"sh_r": Vector3(94, 0, -28),
		&"el_r": Vector3(1, 0, 0), &"hip_l": Vector3(90, 0, -8), &"kn_l": Vector3(-115, 0, 0),
		&"hip_r": Vector3(-30, 0, 10), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, 0.2, 0.2)},
	&"air_beam_back": {&"torso": Vector3(-5, 20, 0), &"head": Vector3(4, -15, 0),
		&"sh_l": Vector3(45, 0, -10), &"el_l": Vector3(70, 0, 0), &"sh_r": Vector3(45, 0, 10),
		&"el_r": Vector3(70, 0, 0), &"hip_l": Vector3(75, 0, -5), &"kn_l": Vector3(-105, 0, 0),
		&"hip_r": Vector3(35, 0, 5), &"kn_r": Vector3(-80, 0, 0), &"root": Vector3(0, 0.05, 0.1)},
	# Horns first, square on both feet (Bulwark's Helm butt and Siege ram,
	# Warden's antler toss).
	&"horns_rear": {&"torso": Vector3(-16, 0, 0), &"head": Vector3(24, 0, 0),
		&"sh_l": Vector3(30, 0, -45), &"el_l": Vector3(85, 0, 0), &"sh_r": Vector3(30, 0, 45),
		&"el_r": Vector3(85, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0)},
	&"horns_toss": {&"torso": Vector3(18, 0, 0), &"head": Vector3(28, 0, 0),
		&"sh_l": Vector3(158, 0, -22), &"el_l": Vector3(18, 0, 0), &"sh_r": Vector3(158, 0, 22),
		&"el_r": Vector3(18, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	&"horns_load": {&"torso": Vector3(-28, 0, 0), &"head": Vector3(-24, 0, 0),
		&"sh_l": Vector3(-25, 0, -32), &"el_l": Vector3(80, 0, 0), &"sh_r": Vector3(-25, 0, 32),
		&"el_r": Vector3(80, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0),
		&"tail_1": Vector3(-34, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(34, 0, 0)},
	&"horns_hit": {&"torso": Vector3(-42, 0, 0), &"head": Vector3(-22, 0, 0),
		&"sh_l": Vector3(72, 0, 24), &"el_l": Vector3(45, 0, 0), &"sh_r": Vector3(72, 0, -24),
		&"el_r": Vector3(45, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0),
		&"tail_1": Vector3(-42, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(11, 0, 0), &"tail_5": Vector3(36, 0, 0)},
	# Coming back to stance from the Zoner's and Grappler's big moves.
	&"kit_back": {&"torso": Vector3(-10, 6, 0), &"head": Vector3(6, -5, 0), &"sh_l": Vector3(45, 0, -18),
		&"el_l": Vector3(95, 0, 0), &"sh_r": Vector3(38, 0, 18), &"el_r": Vector3(95, 0, 0),
		&"hip_l": Vector3(30, 0, -5), &"kn_l": Vector3(-35, 0, 0), &"hip_r": Vector3(-15, 0, 5),
		&"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.086, -0.02), &"tail_1": Vector3(-14, 0, 0),
		&"tail_2": Vector3(-10, 0, 0), &"tail_3": Vector3(-7, 0, 0), &"tail_4": Vector3(7, 0, 0),
		&"tail_5": Vector3(18, 0, 0)},
	# --- flame_burst (Zoner heavy): coils inward, then throws arms wide -------
	&"flame_burst_load": {&"torso": Vector3(-22, 0, 0), &"head": Vector3(-10, 0, 0),
		&"sh_l": Vector3(50, 0, 22), &"el_l": Vector3(130, 0, 0), &"sh_r": Vector3(50, 0, -22),
		&"el_r": Vector3(130, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-36, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(30, 0, 0)},
	&"flame_burst_hit": {&"torso": Vector3(14, 0, 0), &"head": Vector3(16, 0, 0),
		&"sh_l": Vector3(30, 0, -82), &"el_l": Vector3(15, 0, 0), &"sh_r": Vector3(30, 0, 82),
		&"el_r": Vector3(15, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-42, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(11, 0, 0), &"tail_5": Vector3(36, 0, 0)},
	&"flame_burst_over": {&"torso": Vector3(20, 0, 0), &"head": Vector3(20, 0, 0),
		&"sh_l": Vector3(16, 0, -92), &"el_l": Vector3(5, 0, 0), &"sh_r": Vector3(16, 0, 92),
		&"el_r": Vector3(5, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-42, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(11, 0, 0), &"tail_5": Vector3(36, 0, 0)},
	# --- ground_breath (Zoner heavy_low): rears back, breathes down at floor --
	&"ground_breath_load": {&"torso": Vector3(16, 0, 0), &"head": Vector3(22, 0, 0),
		&"sh_l": Vector3(-15, 0, -35), &"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(-15, 0, 35),
		&"el_r": Vector3(60, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-36, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(30, 0, 0)},
	&"ground_breath_shot": {&"torso": Vector3(-34, 0, 0), &"head": Vector3(-20, 0, 0),
		&"sh_l": Vector3(-25, 0, -45), &"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(-25, 0, 45),
		&"el_r": Vector3(30, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-42, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(11, 0, 0), &"tail_5": Vector3(36, 0, 0)},
	&"ground_breath_over": {&"torso": Vector3(-40, 0, 0), &"head": Vector3(-16, 0, 0),
		&"sh_l": Vector3(-35, 0, -53), &"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(-35, 0, 53),
		&"el_r": Vector3(30, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-42, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(11, 0, 0), &"tail_5": Vector3(36, 0, 0)},
	# --- lobbed_fireball (Zoner charged blast): low windup, high arc hurl -----
	&"lobbed_fireball_load": {&"torso": Vector3(-14, -40, 0), &"head": Vector3(8, 34, 0),
		&"sh_l": Vector3(65, 0, -15), &"el_l": Vector3(90, 0, 0), &"sh_r": Vector3(-45, 0, 25),
		&"el_r": Vector3(95, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-24, -22, 0), &"tail_2": Vector3(-16, -18, 0), &"tail_3": Vector3(-10, -14, 0),
		&"tail_4": Vector3(10, -10, 0), &"tail_5": Vector3(28, -8, 0)},
	&"lobbed_fireball_shot": {&"torso": Vector3(10, 34, 0), &"head": Vector3(-6, -28, 0),
		&"sh_l": Vector3(25, 0, -30), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(135, 0, 22),
		&"el_r": Vector3(10, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-24, 22, 0), &"tail_2": Vector3(-16, 18, 0), &"tail_3": Vector3(-10, 14, 0),
		&"tail_4": Vector3(10, 10, 0), &"tail_5": Vector3(28, 8, 0)},
	&"lobbed_fireball_over": {&"torso": Vector3(-16, 44, 0), &"head": Vector3(8, -36, 0),
		&"sh_l": Vector3(15, 0, -45), &"el_l": Vector3(110, 0, 0), &"sh_r": Vector3(70, 0, -18),
		&"el_r": Vector3(20, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-24, 22, 0), &"tail_2": Vector3(-16, 18, 0), &"tail_3": Vector3(-10, 14, 0),
		&"tail_4": Vector3(10, 10, 0), &"tail_5": Vector3(28, 8, 0)},
	# --- firestorm (Zoner super1): gathers palms, fans three fireballs wide ---
	&"firestorm_load": {&"torso": Vector3(-10, 0, 0), &"head": Vector3(6, 0, 0), &"sh_l": Vector3(55, 0, 24),
		&"el_l": Vector3(115, 0, 0), &"sh_r": Vector3(55, 0, -24), &"el_r": Vector3(115, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0), &"hip_r": Vector3(-5, 0, 5),
		&"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04), &"tail_1": Vector3(-36, 0, 0),
		&"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(30, 0, 0)},
	&"firestorm_shot": {&"torso": Vector3(-6, 0, 0), &"head": Vector3(6, 0, 0), &"sh_l": Vector3(88, 0, -48),
		&"el_l": Vector3(8, 0, 0), &"sh_r": Vector3(88, 0, 48), &"el_r": Vector3(8, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06), &"tail_1": Vector3(-18, 0, 0),
		&"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(28, 0, 0)},
	&"firestorm_over": {&"torso": Vector3(0, 0, 0), &"head": Vector3(10, 0, 0), &"sh_l": Vector3(74, 0, -58),
		&"el_l": Vector3(-2, 0, 0), &"sh_r": Vector3(74, 0, 58), &"el_r": Vector3(-2, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06), &"tail_1": Vector3(-18, 0, 0),
		&"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(28, 0, 0)},
	# --- Dragon's furnace (Zoner ultimate): HIGH (head raised) vs LOW (crouch) -
	&"furnace_high_load": {&"torso": Vector3(24, -45, 0), &"head": Vector3(28, 15, 0),
		&"sh_l": Vector3(-15, 0, -55), &"el_l": Vector3(50, 0, 0), &"sh_r": Vector3(-15, 0, 55),
		&"el_r": Vector3(50, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-36, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(30, 0, 0)},
	&"furnace_high_left": {&"torso": Vector3(8, -58, 0), &"head": Vector3(14, -22, 0),
		&"sh_l": Vector3(20, 0, -68), &"el_l": Vector3(25, 0, 0), &"sh_r": Vector3(20, 0, 68),
		&"el_r": Vector3(25, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-24, 22, 0), &"tail_2": Vector3(-16, 18, 0), &"tail_3": Vector3(-10, 14, 0),
		&"tail_4": Vector3(10, 10, 0), &"tail_5": Vector3(28, 8, 0)},
	&"furnace_high_right": {&"torso": Vector3(8, 58, 0), &"head": Vector3(14, 22, 0),
		&"sh_l": Vector3(20, 0, -68), &"el_l": Vector3(25, 0, 0), &"sh_r": Vector3(20, 0, 68),
		&"el_r": Vector3(25, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-24, -22, 0), &"tail_2": Vector3(-16, -18, 0), &"tail_3": Vector3(-10, -14, 0),
		&"tail_4": Vector3(10, -10, 0), &"tail_5": Vector3(28, -8, 0)},
	&"furnace_low_load": {&"torso": Vector3(-36, -40, 0), &"head": Vector3(-22, 12, 0),
		&"sh_l": Vector3(-25, 0, -45), &"el_l": Vector3(45, 0, 0), &"sh_r": Vector3(-25, 0, 45),
		&"el_r": Vector3(45, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-36, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(30, 0, 0)},
	&"furnace_low_left": {&"torso": Vector3(-34, -58, 0), &"head": Vector3(-18, -22, 0),
		&"sh_l": Vector3(-20, 0, -60), &"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(-20, 0, 60),
		&"el_r": Vector3(30, 0, 0), &"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0),
		&"hip_r": Vector3(-35, 20, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, 0),
		&"tail_1": Vector3(-24, 22, 0), &"tail_2": Vector3(-16, 18, 0), &"tail_3": Vector3(-10, 14, 0),
		&"tail_4": Vector3(10, 10, 0), &"tail_5": Vector3(28, 8, 0)},
	&"furnace_low_right": {&"torso": Vector3(-34, 58, 0), &"head": Vector3(-18, 22, 0),
		&"sh_l": Vector3(-20, 0, -60), &"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(-20, 0, 60),
		&"el_r": Vector3(30, 0, 0), &"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0),
		&"hip_r": Vector3(-35, 20, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, 0),
		&"tail_1": Vector3(-24, -22, 0), &"tail_2": Vector3(-16, -18, 0), &"tail_3": Vector3(-10, -14, 0),
		&"tail_4": Vector3(10, -10, 0), &"tail_5": Vector3(28, -8, 0)},
	# --- Grappler ("the clinch") signature poses -----------------------------
	# Clinch (high grab): arms raised wide, clear duck tell.
	&"clinch_load": {&"torso": Vector3(8, 0, 0), &"head": Vector3(6, 0, 0), &"sh_l": Vector3(115, 0, -45),
		&"el_l": Vector3(45, 0, 0), &"sh_r": Vector3(115, 0, 45), &"el_r": Vector3(45, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0), &"hip_r": Vector3(-5, 0, 5),
		&"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04), &"tail_1": Vector3(-36, 0, 0),
		&"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(30, 0, 0)},
	&"clinch_hit": {&"torso": Vector3(-12, 0, 0), &"head": Vector3(10, 0, 0), &"sh_l": Vector3(105, 0, 24),
		&"el_l": Vector3(35, 0, 0), &"sh_r": Vector3(105, 0, -24), &"el_r": Vector3(35, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06), &"tail_1": Vector3(-18, 0, 0),
		&"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(28, 0, 0)},
	&"clinch_over": {&"torso": Vector3(-18, 0, 0), &"head": Vector3(14, 0, 0), &"sh_l": Vector3(97, 0, 34),
		&"el_l": Vector3(73, 0, 0), &"sh_r": Vector3(97, 0, -34), &"el_r": Vector3(73, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06), &"tail_1": Vector3(-18, 0, 0),
		&"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(28, 0, 0)},
	# Leg pick (low grab): crouched low, hands reaching toward shins.
	&"leg_pick_load": {&"torso": Vector3(-34, 0, 0), &"head": Vector3(16, 0, 0), &"sh_l": Vector3(40, 0, -35),
		&"el_l": Vector3(70, 0, 0), &"sh_r": Vector3(40, 0, 35), &"el_r": Vector3(70, 0, 0),
		&"hip_l": Vector3(75, 0, -8), &"kn_l": Vector3(-105, 0, 0), &"hip_r": Vector3(40, 0, 8),
		&"kn_r": Vector3(-95, 0, 0), &"root": Vector3(0, -0.257, 0), &"tail_1": Vector3(-18, 0, 0),
		&"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(28, 0, 0)},
	&"leg_pick_hit": {&"torso": Vector3(-44, 0, 0), &"head": Vector3(22, 0, 0), &"sh_l": Vector3(58, 0, 18),
		&"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(58, 0, -18), &"el_r": Vector3(20, 0, 0),
		&"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0), &"hip_r": Vector3(-35, 20, 5),
		&"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, 0), &"tail_1": Vector3(-42, 0, 0),
		&"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0), &"tail_4": Vector3(11, 0, 0),
		&"tail_5": Vector3(36, 0, 0)},
	&"leg_pick_over": {&"torso": Vector3(-50, 0, 0), &"head": Vector3(26, 0, 0), &"sh_l": Vector3(50, 0, 28),
		&"el_l": Vector3(58, 0, 0), &"sh_r": Vector3(50, 0, -28), &"el_r": Vector3(58, 0, 0),
		&"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0), &"hip_r": Vector3(-35, 20, 5),
		&"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, 0), &"tail_1": Vector3(-42, 0, 0),
		&"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0), &"tail_4": Vector3(11, 0, 0),
		&"tail_5": Vector3(36, 0, 0)},
	# Bull catch (anti-air grab): arms flung skyward to snatch jumpers.
	&"bull_catch_load": {&"torso": Vector3(-16, 0, 0), &"head": Vector3(24, 0, 0),
		&"sh_l": Vector3(30, 0, -45), &"el_l": Vector3(85, 0, 0), &"sh_r": Vector3(30, 0, 45),
		&"el_r": Vector3(85, 0, 0), &"hip_l": Vector3(75, 0, -8), &"kn_l": Vector3(-105, 0, 0),
		&"hip_r": Vector3(40, 0, 8), &"kn_r": Vector3(-95, 0, 0), &"root": Vector3(0, -0.257, 0),
		&"tail_1": Vector3(-18, 0, 0), &"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(28, 0, 0)},
	&"bull_catch_hit": {&"torso": Vector3(18, 0, 0), &"head": Vector3(28, 0, 0),
		&"sh_l": Vector3(158, 0, -22), &"el_l": Vector3(18, 0, 0), &"sh_r": Vector3(158, 0, 22),
		&"el_r": Vector3(18, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-36, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(30, 0, 0)},
	&"bull_catch_over": {&"torso": Vector3(23, 0, 0), &"head": Vector3(30, 0, 0),
		&"sh_l": Vector3(164, 0, -12), &"el_l": Vector3(38, 0, 0), &"sh_r": Vector3(164, 0, 12),
		&"el_r": Vector3(38, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-36, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(30, 0, 0)},
	# Belt lasso: right hand circling overhead, then flung forward along the belt.
	&"lasso_twirl_r": {&"torso": Vector3(8, -22, 0), &"head": Vector3(6, 18, 0), &"sh_l": Vector3(55, 0, -28),
		&"el_l": Vector3(40, 0, 0), &"sh_r": Vector3(165, 0, 30), &"el_r": Vector3(25, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0), &"hip_r": Vector3(-5, 0, 5),
		&"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04), &"tail_1": Vector3(-36, 8, 0),
		&"tail_2": Vector3(-18, 6, 0), &"tail_3": Vector3(-12, 4, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(30, 0, 0)},
	&"lasso_twirl_l": {&"torso": Vector3(10, -12, 0), &"head": Vector3(4, 10, 0), &"sh_l": Vector3(62, 0, -24),
		&"el_l": Vector3(36, 0, 0), &"sh_r": Vector3(172, 0, 2), &"el_r": Vector3(32, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0), &"hip_r": Vector3(-5, 0, 5),
		&"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04), &"tail_1": Vector3(-36, -8, 0),
		&"tail_2": Vector3(-18, -6, 0), &"tail_3": Vector3(-12, -4, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(30, 0, 0)},
	&"lasso_hit": {&"torso": Vector3(-14, 26, 0), &"head": Vector3(10, -22, 0), &"sh_l": Vector3(-20, 0, -30),
		&"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(98, 0, -8), &"el_r": Vector3(6, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06), &"tail_1": Vector3(-18, 0, 0),
		&"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(28, 0, 0)},
	&"lasso_over": {&"torso": Vector3(-20, 34, 0), &"head": Vector3(14, -26, 0), &"sh_l": Vector3(-10, 0, -28),
		&"el_l": Vector3(55, 0, 0), &"sh_r": Vector3(62, 0, -14), &"el_r": Vector3(24, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06), &"tail_1": Vector3(-18, 0, 0),
		&"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(28, 0, 0)},
	# Spear (dash tackle) & Mountain carry: horns lowered, driving shoulder tackle.
	&"spear_load": {&"torso": Vector3(-28, 0, 0), &"head": Vector3(-24, 0, 0), &"sh_l": Vector3(-25, 0, -32),
		&"el_l": Vector3(80, 0, 0), &"sh_r": Vector3(-25, 0, 32), &"el_r": Vector3(80, 0, 0),
		&"hip_l": Vector3(75, 0, -8), &"kn_l": Vector3(-105, 0, 0), &"hip_r": Vector3(40, 0, 8),
		&"kn_r": Vector3(-95, 0, 0), &"root": Vector3(0, -0.257, 0), &"tail_1": Vector3(-34, 0, 0),
		&"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0), &"tail_4": Vector3(10, 0, 0),
		&"tail_5": Vector3(34, 0, 0)},
	&"spear_hit": {&"torso": Vector3(-42, 0, 0), &"head": Vector3(-22, 0, 0), &"sh_l": Vector3(72, 0, 24),
		&"el_l": Vector3(45, 0, 0), &"sh_r": Vector3(72, 0, -24), &"el_r": Vector3(45, 0, 0),
		&"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0), &"hip_r": Vector3(-35, 20, 5),
		&"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, 0), &"tail_1": Vector3(-42, 0, 0),
		&"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0), &"tail_4": Vector3(11, 0, 0),
		&"tail_5": Vector3(36, 0, 0)},
	&"spear_over": {&"torso": Vector3(-48, 0, 0), &"head": Vector3(-18, 0, 0), &"sh_l": Vector3(64, 0, 34),
		&"el_l": Vector3(83, 0, 0), &"sh_r": Vector3(64, 0, -34), &"el_r": Vector3(83, 0, 0),
		&"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0), &"hip_r": Vector3(-35, 20, 5),
		&"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, 0), &"tail_1": Vector3(-42, 0, 0),
		&"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0), &"tail_4": Vector3(11, 0, 0),
		&"tail_5": Vector3(36, 0, 0)},
	# Giant swing grab: low coil into wide two-handed reach.
	&"giant_swing_load": {&"torso": Vector3(-18, -32, 0), &"head": Vector3(10, 24, 0),
		&"sh_l": Vector3(45, 0, -52), &"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(45, 0, 52),
		&"el_r": Vector3(60, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-24, -22, 0), &"tail_2": Vector3(-16, -18, 0), &"tail_3": Vector3(-10, -14, 0),
		&"tail_4": Vector3(10, -10, 0), &"tail_5": Vector3(28, -8, 0)},
	&"giant_swing_hit": {&"torso": Vector3(-22, 24, 0), &"head": Vector3(12, -16, 0),
		&"sh_l": Vector3(82, 0, 26), &"el_l": Vector3(25, 0, 0), &"sh_r": Vector3(82, 0, -26),
		&"el_r": Vector3(25, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-24, 22, 0), &"tail_2": Vector3(-16, 18, 0), &"tail_3": Vector3(-10, 14, 0),
		&"tail_4": Vector3(10, 10, 0), &"tail_5": Vector3(28, 8, 0)},
	&"giant_swing_over": {&"torso": Vector3(-26, 40, 0), &"head": Vector3(14, -28, 0),
		&"sh_l": Vector3(76, 0, 34), &"el_l": Vector3(55, 0, 0), &"sh_r": Vector3(76, 0, -34),
		&"el_r": Vector3(55, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-24, 22, 0), &"tail_2": Vector3(-16, 18, 0), &"tail_3": Vector3(-10, 14, 0),
		&"tail_4": Vector3(10, 10, 0), &"tail_5": Vector3(28, 8, 0)},
	# Title match (ultimate): beats chest, horns glowing, then huge bear-hug lunge.
	&"title_match_beat": {&"torso": Vector3(16, 0, 0), &"head": Vector3(18, 0, 0),
		&"sh_l": Vector3(62, 0, 32), &"el_l": Vector3(125, 0, 0), &"sh_r": Vector3(62, 0, -32),
		&"el_r": Vector3(125, 0, 0), &"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-36, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(30, 0, 0)},
	&"title_match_roar": {&"torso": Vector3(22, 0, 0), &"head": Vector3(26, 0, 0),
		&"sh_l": Vector3(36, 0, -76), &"el_l": Vector3(55, 0, 0), &"sh_r": Vector3(36, 0, 76),
		&"el_r": Vector3(55, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0),
		&"tail_1": Vector3(-44, -14, 0), &"tail_2": Vector3(-20, 14, 0), &"tail_3": Vector3(-12, 16, 0),
		&"tail_4": Vector3(8, -12, 0), &"tail_5": Vector3(24, -14, 0)},
	&"title_match_hit": {&"torso": Vector3(-24, 0, 0), &"head": Vector3(12, 0, 0),
		&"sh_l": Vector3(95, 0, 32), &"el_l": Vector3(22, 0, 0), &"sh_r": Vector3(95, 0, -32),
		&"el_r": Vector3(22, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-42, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(11, 0, 0), &"tail_5": Vector3(36, 0, 0)},
	&"title_match_over": {&"torso": Vector3(-30, 0, 0), &"head": Vector3(16, 0, 0),
		&"sh_l": Vector3(87, 0, 42), &"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(87, 0, -42),
		&"el_r": Vector3(60, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-42, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(11, 0, 0), &"tail_5": Vector3(36, 0, 0)},
	# --- Bulwark ("the fortress") stomps: the rear knee lifted high on the
	# idle stance's lead leg (the tell), then driven down into a wide, sunk
	# stance (the hammer's legs), fists clenched low at the sides.
	&"stomp_lift": {&"torso": Vector3(8, -8, 0), &"head": Vector3(-4, 8, 0),
		&"sh_l": Vector3(30, 0, -35), &"el_l": Vector3(70, 0, 0), &"sh_r": Vector3(25, 0, 35),
		&"el_r": Vector3(70, 0, 0), &"hip_l": Vector3(15, 0, -5), &"kn_l": Vector3(-20, 0, 0),
		&"hip_r": Vector3(80, 0, 8), &"kn_r": Vector3(-95, 0, 0), &"root": Vector3(0, -0.04, 0),
		&"tail_1": Vector3(-36, 0, 0), &"tail_2": Vector3(-18, 0, 0), &"tail_3": Vector3(-12, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(30, 0, 0)},
	&"stomp_hit": {&"torso": Vector3(-22, 0, 0), &"head": Vector3(14, 0, 0),
		&"sh_l": Vector3(15, 0, -30), &"el_l": Vector3(40, 0, 0), &"sh_r": Vector3(15, 0, 30),
		&"el_r": Vector3(40, 0, 0), &"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-18, 0, 0), &"tail_2": Vector3(-14, 0, 0), &"tail_3": Vector3(-10, 0, 0),
		&"tail_4": Vector3(10, 0, 0), &"tail_5": Vector3(28, 0, 0)},
	# --- club_tail (Bulwark heavy_low): radial low spin with the heavy club
	# tail extended flat at shin height. Coils back-left, whips through the
	# front with the club trailing then snapping past, pivots back to stance.
	&"club_tail_load": {&"spin": Vector3(0, -55, 0), &"torso": Vector3(-22, -25, 0),
		&"head": Vector3(16, 48, 0), &"sh_l": Vector3(40, 0, -35), &"el_l": Vector3(80, 0, 0),
		&"sh_r": Vector3(25, 0, 40), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, 0.0),
		&"tail_1": Vector3(-18, -26, 0), &"tail_2": Vector3(-16, -24, 0), &"tail_3": Vector3(-10, -20, 0),
		&"tail_4": Vector3(10, -16, 0), &"tail_5": Vector3(32, -12, 0)},
	&"club_tail_hit": {&"spin": Vector3(0, 165, 0), &"torso": Vector3(-28, 22, -8),
		&"head": Vector3(20, -30, 6), &"sh_l": Vector3(25, 0, -65), &"el_l": Vector3(45, 0, 0),
		&"sh_r": Vector3(35, 0, 55), &"el_r": Vector3(50, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, 0.0),
		&"tail_1": Vector3(-15, -12, 0), &"tail_2": Vector3(-18, -10, 0), &"tail_3": Vector3(-12, -8, 0),
		&"tail_4": Vector3(11, -5, 0), &"tail_5": Vector3(35, -4, 0)},
	&"club_tail_over": {&"spin": Vector3(0, 205, 0), &"torso": Vector3(-24, 32, -6),
		&"head": Vector3(18, -42, 4), &"sh_l": Vector3(15, 0, -70), &"el_l": Vector3(35, 0, 0),
		&"sh_r": Vector3(45, 0, 45), &"el_r": Vector3(60, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, 0.0),
		&"tail_1": Vector3(-18, 14, 0), &"tail_2": Vector3(-18, 18, 0), &"tail_3": Vector3(-12, 16, 0),
		&"tail_4": Vector3(11, 14, 0), &"tail_5": Vector3(34, 10, 0)},
	&"club_tail_back": {&"spin": Vector3(0, 85, 0), &"torso": Vector3(-12, 12, 0),
		&"head": Vector3(8, -28, 0), &"sh_l": Vector3(35, 0, -25), &"el_l": Vector3(90, 0, 0),
		&"sh_r": Vector3(35, 0, 25), &"el_r": Vector3(95, 0, 0),
		&"hip_l": Vector3(30, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-15, 0, 5), &"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.086, 0.0),
		&"tail_1": Vector3(-10, 10, 0), &"tail_2": Vector3(-8, 10, 0), &"tail_3": Vector3(-6, 8, 0),
		&"tail_4": Vector3(6, 6, 0), &"tail_5": Vector3(16, 4, 0)},
	# --- tail_reaper (Clawer heavy_low): feral low radial sweep with the
	# bladed tail, spinning opposite club_tail with claws flared for balance.
	&"tail_reaper_load": {&"spin": Vector3(0, 55, 0), &"torso": Vector3(-28, 28, 0),
		&"head": Vector3(22, -48, 0), &"sh_l": Vector3(30, 0, -45), &"el_l": Vector3(70, 0, 0),
		&"sh_r": Vector3(45, 0, 40), &"el_r": Vector3(75, 0, 0),
		&"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0),
		&"hip_r": Vector3(-35, 20, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, 0.0),
		&"tail_1": Vector3(-16, 26, 0), &"tail_2": Vector3(-16, 24, 0), &"tail_3": Vector3(-10, 20, 0),
		&"tail_4": Vector3(10, 16, 0), &"tail_5": Vector3(32, 12, 0)},
	&"tail_reaper_hit": {&"spin": Vector3(0, -165, 0), &"torso": Vector3(-32, -24, 8),
		&"head": Vector3(24, 34, -6), &"sh_l": Vector3(35, 0, -65), &"el_l": Vector3(35, 0, 0),
		&"sh_r": Vector3(20, 0, 72), &"el_r": Vector3(30, 0, 0),
		&"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0),
		&"hip_r": Vector3(-35, 20, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, 0.0),
		&"tail_1": Vector3(-15, 14, 0), &"tail_2": Vector3(-18, 12, 0), &"tail_3": Vector3(-12, 8, 0),
		&"tail_4": Vector3(11, 6, 0), &"tail_5": Vector3(36, 4, 0)},
	&"tail_reaper_over": {&"spin": Vector3(0, -205, 0), &"torso": Vector3(-28, -32, 6),
		&"head": Vector3(20, 44, -4), &"sh_l": Vector3(45, 0, -50), &"el_l": Vector3(50, 0, 0),
		&"sh_r": Vector3(10, 0, 75), &"el_r": Vector3(25, 0, 0),
		&"hip_l": Vector3(48, 0, -5), &"kn_l": Vector3(-55, 0, 0),
		&"hip_r": Vector3(-35, 20, 5), &"kn_r": Vector3(-5, 0, 0), &"root": Vector3(0, -0.179, 0.0),
		&"tail_1": Vector3(-18, -14, 0), &"tail_2": Vector3(-18, -18, 0), &"tail_3": Vector3(-12, -16, 0),
		&"tail_4": Vector3(11, -14, 0), &"tail_5": Vector3(36, -12, 0)},
	&"tail_reaper_back": {&"spin": Vector3(0, -85, 0), &"torso": Vector3(-14, -12, 0),
		&"head": Vector3(10, 28, 0), &"sh_l": Vector3(35, 0, -25), &"el_l": Vector3(90, 0, 0),
		&"sh_r": Vector3(35, 0, 25), &"el_r": Vector3(95, 0, 0),
		&"hip_l": Vector3(30, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-15, 0, 5), &"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.086, 0.0),
		&"tail_1": Vector3(-10, -10, 0), &"tail_2": Vector3(-8, -10, 0), &"tail_3": Vector3(-6, -8, 0),
		&"tail_4": Vector3(6, -6, 0), &"tail_5": Vector3(16, -4, 0)},
	# --- whip_tail (Phantom heavy_high): forward high whip-tail lash over
	# the right flank, no body spin: coils high behind like a scorpion, then
	# cracks straight forward at head/chest height.
	&"whip_tail_load": {&"torso": Vector3(12, -32, 8), &"head": Vector3(-8, 28, -6),
		&"sh_l": Vector3(50, 0, -15), &"el_l": Vector3(110, 0, 0),
		&"sh_r": Vector3(15, 0, 35), &"el_r": Vector3(90, 0, 0),
		&"hip_l": Vector3(20, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-5, 0, 5), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, -0.062, 0.04),
		&"tail_1": Vector3(-64, 34, 0), &"tail_2": Vector3(-34, 20, 0), &"tail_3": Vector3(-24, 10, 0),
		&"tail_4": Vector3(-12, 0, 0), &"tail_5": Vector3(-6, 0, 0)},
	&"whip_tail_hit": {&"torso": Vector3(-16, 32, -8), &"head": Vector3(12, -28, 6),
		&"sh_l": Vector3(35, 0, -25), &"el_l": Vector3(115, 0, 0),
		&"sh_r": Vector3(-10, 0, 45), &"el_r": Vector3(65, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06),
		&"tail_1": Vector3(-48, 84, 0), &"tail_2": Vector3(-26, 52, 0), &"tail_3": Vector3(-16, 34, 0),
		&"tail_4": Vector3(-4, 18, 0), &"tail_5": Vector3(0, 10, 0)},
	&"whip_tail_over": {&"torso": Vector3(-20, 40, -10), &"head": Vector3(14, -34, 8),
		&"sh_l": Vector3(30, 0, -30), &"el_l": Vector3(115, 0, 0),
		&"sh_r": Vector3(-15, 0, 50), &"el_r": Vector3(55, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0),
		&"hip_r": Vector3(-25, 0, 5), &"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.08),
		&"tail_1": Vector3(-42, 96, 0), &"tail_2": Vector3(-22, 58, 0), &"tail_3": Vector3(-12, 38, 0),
		&"tail_4": Vector3(2, 24, 0), &"tail_5": Vector3(6, 18, 0)},
	&"whip_tail_back": {&"torso": Vector3(-10, 14, -4), &"head": Vector3(6, -12, 2),
		&"sh_l": Vector3(45, 0, -15), &"el_l": Vector3(105, 0, 0),
		&"sh_r": Vector3(30, 0, 20), &"el_r": Vector3(100, 0, 0),
		&"hip_l": Vector3(30, 0, -5), &"kn_l": Vector3(-35, 0, 0),
		&"hip_r": Vector3(-15, 0, 5), &"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.086, -0.02),
		&"tail_1": Vector3(-22, 40, 0), &"tail_2": Vector3(-12, 24, 0), &"tail_3": Vector3(-6, 14, 0),
		&"tail_4": Vector3(6, 8, 0), &"tail_5": Vector3(16, 6, 0)},
	# --- Warden ("the wall"): the round shield sits on the outside of the left
	# forearm, so its arm poses aim that face (elbow twist = where it looks).
	# Shield bash / charge: the arm cocked back, the face driven forward.
	&"shield_bash_load": {&"torso": Vector3(-2, 28, 0), &"head": Vector3(2, -24, 0),
		&"sh_l": Vector3(-5, 0, -35), &"el_l": Vector3(17, 90, 170), &"sh_r": Vector3(50, 0, 5),
		&"el_r": Vector3(110, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0)},
	&"shield_bash_hit": {&"torso": Vector3(-14, -38, 0), &"head": Vector3(10, 32, 0),
		&"sh_l": Vector3(88, 0, 14), &"el_l": Vector3(23, 2, 27), &"sh_r": Vector3(5, 0, 25),
		&"el_r": Vector3(105, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	&"shield_brace": {&"torso": Vector3(-26, -18, 0), &"head": Vector3(16, 14, 0),
		&"sh_l": Vector3(60, 0, -4), &"el_l": Vector3(46, 57, 112), &"sh_r": Vector3(-20, 0, 30),
		&"el_r": Vector3(80, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0)},
	# Rim strike: the shield edge-on, high overhead (the tell), chopped down.
	&"rim_load": {&"torso": Vector3(12, 18, 0), &"head": Vector3(-6, -14, 0),
		&"sh_l": Vector3(165, 0, -14), &"el_l": Vector3(17, 23, 23), &"sh_r": Vector3(60, 0, 5),
		&"el_r": Vector3(95, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	&"rim_hit": {&"torso": Vector3(-24, -26, 0), &"head": Vector3(16, 20, 0),
		&"sh_l": Vector3(78, 0, 6), &"el_l": Vector3(19, 7, -20), &"sh_r": Vector3(-10, 0, 30),
		&"el_r": Vector3(90, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0)},
	# Shield skid: down on bent knees, the shield flat, swept along the floor.
	&"skid_load": {&"torso": Vector3(-35, 30, 0), &"head": Vector3(24, -24, 0),
		&"sh_l": Vector3(20, 0, -30), &"el_l": Vector3(-11, 161, -54), &"sh_r": Vector3(35, 0, -12),
		&"el_r": Vector3(80, 0, 0), &"hip_l": Vector3(75, 0, -8), &"kn_l": Vector3(-105, 0, 0),
		&"hip_r": Vector3(40, 0, 8), &"kn_r": Vector3(-95, 0, 0), &"root": Vector3(0, -0.257, 0)},
	&"skid_hit": {&"torso": Vector3(-62, -24, 0), &"head": Vector3(44, 18, 0),
		&"sh_l": Vector3(62, 0, 4), &"el_l": Vector3(11, -56, -47), &"sh_r": Vector3(-10, 0, 35),
		&"el_r": Vector3(60, 0, 0), &"hip_l": Vector3(75, 0, -8), &"kn_l": Vector3(-105, 0, 0),
		&"hip_r": Vector3(40, 0, 8), &"kn_r": Vector3(-95, 0, 0), &"root": Vector3(0, -0.257, 0)},
	# Shield throw: wound up across the body, flung flat off the back of the arm.
	&"disc_load": {&"torso": Vector3(-6, -48, 0), &"head": Vector3(4, 42, 0),
		&"sh_l": Vector3(75, 0, 45), &"el_l": Vector3(70, 60, 60), &"sh_r": Vector3(-5, 0, 25),
		&"el_r": Vector3(100, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0)},
	&"disc_hit": {&"torso": Vector3(-10, 30, 0), &"head": Vector3(8, -26, 0),
		&"sh_l": Vector3(88, 0, -40), &"el_l": Vector3(5, 0, 0), &"sh_r": Vector3(20, 0, 10),
		&"el_r": Vector3(100, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	# Absorbing ward: the shield raised at the sky before it, palm behind it.
	&"ward_hold": {&"torso": Vector3(-4, -14, 0), &"head": Vector3(8, 10, 0),
		&"sh_l": Vector3(112, 0, 4), &"el_l": Vector3(8, 63, 63), &"sh_r": Vector3(80, 0, -18),
		&"el_r": Vector3(75, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-30, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-30, 0, 0), &"root": Vector3(0, -0.087, 0.0)},
	# Judgement: upright and still, shield before the belt, a palm raised.
	&"judgement_hold": {&"torso": Vector3(4, -10, 0), &"head": Vector3(-8, 8, 0),
		&"sh_l": Vector3(40, 0, -14), &"el_l": Vector3(45, 9, 77), &"sh_r": Vector3(62, 0, 14),
		&"el_r": Vector3(118, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	# --- The Emperor's greatsword (blade_*). Both fists on the grip; the wrist
	# lays the blade along the forearm (wr_r x about -80), at 0 it stands
	# across it (over the shoulder in blade_idle). Every cut starts with the
	# blade held where it comes from, long enough to read.
	# Drawn back to his right, chest height...
	&"blade_right_load": {&"torso": Vector3(4, -48, 0), &"head": Vector3(2, 44, 0), &"sh_l": Vector3(62, -48, 0),
		&"el_l": Vector3(38, 0, 0), &"sh_r": Vector3(66, -40, 0), &"el_r": Vector3(30, 0, 0), &"wr_r": Vector3(-62, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, 0.02)},
	&"blade_right_hit": {&"torso": Vector3(-10, -26, 0), &"head": Vector3(4, 22, 0), &"sh_l": Vector3(66, -46, 0),
		&"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(68, -30, 0), &"el_r": Vector3(8, 0, 0), &"wr_r": Vector3(-82, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.05)},
	# ...and through to his left, where the second cut starts.
	&"blade_left_load": {&"torso": Vector3(-6, 50, 0), &"head": Vector3(2, -42, 0), &"sh_l": Vector3(62, 4, 0),
		&"el_l": Vector3(26, 0, 0), &"sh_r": Vector3(68, 40, 0), &"el_r": Vector3(20, 0, 0), &"wr_r": Vector3(-70, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.05)},
	&"blade_left_hit": {&"torso": Vector3(-10, 34, 0), &"head": Vector3(4, -28, 0), &"sh_l": Vector3(66, -6, 0),
		&"el_l": Vector3(16, 0, 0), &"sh_r": Vector3(68, 34, 0), &"el_r": Vector3(8, 0, 0), &"wr_r": Vector3(-82, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.05)},
	# The late third: higher, wound right round, held.
	&"blade_late_load": {&"torso": Vector3(10, -62, -6), &"head": Vector3(0, 56, 0), &"sh_l": Vector3(92, -52, 0),
		&"el_l": Vector3(50, 0, 0), &"sh_r": Vector3(98, -34, 0), &"el_r": Vector3(48, 0, 0), &"wr_r": Vector3(-40, 0, 0),
		&"hip_l": Vector3(5, 0, -5), &"kn_l": Vector3(-8, 0, 0), &"hip_r": Vector3(-5, 0, 5),
		&"kn_r": Vector3(-8, 0, 0), &"root": Vector3(0, -0.025, 0.03)},
	# Pommel: the blade back over the shoulder, the grip's end driven out.
	&"blade_pommel_load": {&"torso": Vector3(6, -30, 0), &"head": Vector3(-2, 26, 0), &"sh_l": Vector3(50, -30, 0),
		&"el_l": Vector3(105, 0, 0), &"sh_r": Vector3(30, 0, 14), &"el_r": Vector3(135, 0, 0), &"wr_r": Vector3(12, 0, 0),
		&"hip_l": Vector3(5, 0, -5), &"kn_l": Vector3(-8, 0, 0), &"hip_r": Vector3(-5, 0, 5),
		&"kn_r": Vector3(-8, 0, 0), &"root": Vector3(0, -0.025, 0.03)},
	&"blade_pommel_hit": {&"torso": Vector3(-24, 26, 0), &"head": Vector3(14, -22, 0), &"sh_l": Vector3(70, -34, 0),
		&"el_l": Vector3(50, 0, 0), &"sh_r": Vector3(92, 8, 0), &"el_r": Vector3(44, 0, 0), &"wr_r": Vector3(50, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06)},
	# Cleave: straight up over the head; driven into the floor; stuck there.
	&"blade_cleave_load": {&"torso": Vector3(18, 0, 0), &"head": Vector3(-14, 0, 0), &"sh_l": Vector3(172, 0, 22),
		&"el_l": Vector3(28, 0, 0), &"sh_r": Vector3(176, 0, -14), &"el_r": Vector3(24, 0, 0), &"wr_r": Vector3(-62, 0, 0),
		&"hip_l": Vector3(5, 0, -5), &"kn_l": Vector3(-8, 0, 0), &"hip_r": Vector3(-5, 0, 5),
		&"kn_r": Vector3(-8, 0, 0), &"root": Vector3(0, -0.025, 0.03)},
	&"blade_cleave_hit": {&"torso": Vector3(-36, 0, 0), &"head": Vector3(28, 0, 0), &"sh_l": Vector3(84, -10, 24),
		&"el_l": Vector3(14, 0, 0), &"sh_r": Vector3(84, 6, -18), &"el_r": Vector3(6, 0, 0), &"wr_r": Vector3(-74, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06)},
	&"blade_cleave_over": {&"torso": Vector3(-42, 0, 0), &"head": Vector3(30, 0, 0), &"sh_l": Vector3(74, -10, 24),
		&"el_l": Vector3(14, 0, 0), &"sh_r": Vector3(74, 6, -18), &"el_r": Vector3(6, 0, 0), &"wr_r": Vector3(-76, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.07)},
	# Level cut: coiled right at head height, then the whole body turns
	# through it, arms out.
	&"blade_level_load": {&"spin": Vector3(0, -70, 0), &"torso": Vector3(2, -50, 0), &"head": Vector3(0, 50, 0),
		&"sh_l": Vector3(88, -50, 0), &"el_l": Vector3(34, 0, 0), &"sh_r": Vector3(92, -30, 0), &"el_r": Vector3(22, 0, 0),
		&"wr_r": Vector3(-68, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	&"blade_level_hit": {&"spin": Vector3(0, -45, 0), &"torso": Vector3(-2, -36, 0), &"head": Vector3(0, 30, 0),
		&"sh_l": Vector3(88, -48, 0), &"el_l": Vector3(16, 0, 0), &"sh_r": Vector3(90, -20, 0), &"el_r": Vector3(4, 0, 0),
		&"wr_r": Vector3(-86, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	&"blade_level_over": {&"spin": Vector3(0, 175, 0), &"torso": Vector3(-2, 45, 0), &"head": Vector3(0, -30, 0),
		&"sh_l": Vector3(88, -4, 0), &"el_l": Vector3(16, 0, 0), &"sh_r": Vector3(90, 40, 0), &"el_r": Vector3(4, 0, 0),
		&"wr_r": Vector3(-86, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	&"blade_level_back": {&"spin": Vector3(0, 80, 0), &"torso": Vector3(-6, 10, 0), &"head": Vector3(2, -10, 0),
		&"sh_l": Vector3(50, -20, 0), &"el_l": Vector3(60, 0, 0), &"sh_r": Vector3(50, 0, 10), &"el_r": Vector3(80, 0, 0),
		&"wr_r": Vector3(-20, 0, 0), &"hip_l": Vector3(5, 0, -20), &"kn_l": Vector3(-25, 0, 0),
		&"hip_r": Vector3(5, 0, 20), &"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.074, 0.0)},
	# Reap: folded over the lead knee, the blade skimming the floor.
	&"blade_reap_load": {&"torso": Vector3(-34, -56, 0), &"head": Vector3(22, 48, 0), &"sh_l": Vector3(62, -46, 0),
		&"el_l": Vector3(20, 0, 0), &"sh_r": Vector3(54, -40, 0), &"el_r": Vector3(10, 0, 0), &"wr_r": Vector3(-68, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, 0.0)},
	&"blade_reap_hit": {&"torso": Vector3(-46, -32, 0), &"head": Vector3(34, 26, 0), &"sh_l": Vector3(74, -46, 0),
		&"el_l": Vector3(10, 0, 0), &"sh_r": Vector3(66, -26, 0), &"el_r": Vector3(4, 0, 0), &"wr_r": Vector3(-66, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.05)},
	&"blade_reap_over": {&"torso": Vector3(-42, 50, 0), &"head": Vector3(30, -36, 0), &"sh_l": Vector3(66, 0, 0),
		&"el_l": Vector3(16, 0, 0), &"sh_r": Vector3(64, 34, 0), &"el_r": Vector3(6, 0, 0), &"wr_r": Vector3(-68, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.05)},
	# Thrust: the hilt at the hip, the point at you; then all of it forward.
	&"blade_thrust_load": {&"torso": Vector3(-6, -40, 0), &"head": Vector3(4, 38, 0), &"sh_l": Vector3(70, -36, 0),
		&"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(-14, 0, 14), &"el_r": Vector3(92, 0, 0), &"wr_r": Vector3(-78, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, 0.04)},
	&"blade_thrust_hit": {&"torso": Vector3(-28, 30, 0), &"head": Vector3(22, -26, 0), &"sh_l": Vector3(-20, 0, -40),
		&"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(106, -22, 0), &"el_r": Vector3(6, 0, 0), &"wr_r": Vector3(-84, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.08)},
	# Breath: reared back with the chest full, then the head thrust out; the
	# sword stays on the shoulder.
	&"blade_breath_load": {&"torso": Vector3(18, 0, 0), &"head": Vector3(26, 0, 0), &"sh_l": Vector3(-20, 0, -46),
		&"el_l": Vector3(40, 0, 0), &"sh_r": Vector3(28, 0, 30), &"el_r": Vector3(112, 0, 0), &"wr_r": Vector3(6, 0, 0),
		&"hip_l": Vector3(5, 0, -5), &"kn_l": Vector3(-8, 0, 0), &"hip_r": Vector3(-5, 0, 5),
		&"kn_r": Vector3(-8, 0, 0), &"root": Vector3(0, -0.025, 0.03)},
	&"blade_breath_shot": {&"torso": Vector3(-30, 0, 0), &"head": Vector3(22, 0, 0), &"sh_l": Vector3(-34, 0, -40),
		&"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(44, 0, 34), &"el_r": Vector3(118, 0, 0), &"wr_r": Vector3(10, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.06)},
	# --- Golden Emperor: 4 m tall, so every blow comes DOWN at you: the trunk
	# folds over the lead knee and the arm goes out below the shoulder.
	&"gold_l_load": {&"torso": Vector3(12, 34, 0), &"head": Vector3(-14, -30, 0), &"sh_l": Vector3(168, 0, -16),
		&"el_l": Vector3(46, 0, 0), &"sh_r": Vector3(40, 0, 18), &"el_r": Vector3(80, 0, 0),
		&"hip_l": Vector3(5, 0, -12), &"kn_l": Vector3(-14, 0, 0), &"hip_r": Vector3(-10, 0, 12),
		&"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.05, 0.03)},
	&"gold_l_hit": {&"torso": Vector3(-46, -34, 0), &"head": Vector3(36, 26, 0), &"sh_l": Vector3(96, 0, 6),
		&"el_l": Vector3(4, 0, 0), &"sh_r": Vector3(-30, 0, 34), &"el_r": Vector3(50, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.08)},
	&"gold_r_load": {&"torso": Vector3(8, -44, 0), &"head": Vector3(-10, 40, 0), &"sh_r": Vector3(-34, 0, 36),
		&"el_r": Vector3(104, 0, 0), &"sh_l": Vector3(74, 0, -10), &"el_l": Vector3(30, 0, 0),
		&"hip_l": Vector3(5, 0, -12), &"kn_l": Vector3(-14, 0, 0), &"hip_r": Vector3(-10, 0, 12),
		&"kn_r": Vector3(-14, 0, 0), &"root": Vector3(0, -0.05, 0.05)},
	&"gold_r_hit": {&"torso": Vector3(-46, 36, 0), &"head": Vector3(36, -28, 0), &"sh_r": Vector3(96, 0, -6),
		&"el_r": Vector3(4, 0, 0), &"sh_l": Vector3(-34, 0, -34), &"el_l": Vector3(50, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.08)},
	# The maw: arms flung back, the chest thrust out over you, then hugging.
	&"gold_maw_load": {&"torso": Vector3(24, 0, 0), &"head": Vector3(20, 0, 0), &"sh_l": Vector3(20, 0, -84),
		&"el_l": Vector3(40, 0, 0), &"sh_r": Vector3(20, 0, 84), &"el_r": Vector3(40, 0, 0),
		&"hip_l": Vector3(5, 0, -18), &"kn_l": Vector3(-25, 0, 0), &"hip_r": Vector3(5, 0, 18),
		&"kn_r": Vector3(-25, 0, 0), &"root": Vector3(0, -0.07, 0.04)},
	&"gold_maw_spit": {&"torso": Vector3(-22, 0, 0), &"head": Vector3(34, 0, 0), &"sh_l": Vector3(-40, 0, -50),
		&"el_l": Vector3(30, 0, 0), &"sh_r": Vector3(-40, 0, 50), &"el_r": Vector3(30, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.08)},
	&"gold_maw_bite": {&"torso": Vector3(-34, 0, 0), &"head": Vector3(30, 0, 0), &"sh_l": Vector3(78, 0, 8),
		&"el_l": Vector3(58, 0, 0), &"sh_r": Vector3(78, 0, -8), &"el_r": Vector3(58, 0, 0),
		&"hip_l": Vector3(45, 0, -5), &"kn_l": Vector3(-50, 0, 0), &"hip_r": Vector3(-25, 0, 5),
		&"kn_r": Vector3(-20, 0, 0), &"root": Vector3(0, -0.16, -0.08)},
}

## Move pose -> keys [u, pose, ease].
## Authored tracks; TRACKS adds the claw slashes' (CLAW_SWINGS).
const BASE_TRACKS := {
	&"jab": [
		[0.0, &"jab_load", LINEAR], [0.25, &"jab_load", LINEAR],
		[1.0, &"jab_hit", EASE_REACH], [1.4, &"jab_over", EASE_OUT], [2.0, &"jab_hit", EASE_IN_OUT],
		[2.35, &"jab_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"jab2": [
		[0.0, &"jab2_load", LINEAR], [0.5, &"jab2_load", LINEAR],
		[1.0, &"jab2_hit", EASE_IN], [1.4, &"jab2_over", EASE_OUT], [2.0, &"jab2_hit", EASE_IN_OUT],
		[2.35, &"jab2_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"hook": [
		[0.0, &"hook_load", LINEAR], [0.55, &"hook_load", LINEAR],
		[1.0, &"hook_hit", EASE_IN], [1.4, &"hook_over", EASE_OUT], [2.0, &"hook_over", LINEAR],
		[2.4, &"hook_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"kick": [
		[0.0, &"kick_load", LINEAR], [0.6, &"kick_load", LINEAR],
		[1.0, &"kick_hit", EASE_IN], [1.35, &"kick_over", EASE_OUT], [2.0, &"kick_hit", EASE_IN_OUT],
		[2.35, &"kick_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"heavy": [
		[0.0, &"heavy_load", LINEAR], [0.7, &"heavy_load", LINEAR],
		[1.0, &"heavy_hit", EASE_IN], [1.3, &"heavy_over", EASE_OUT], [2.0, &"heavy_hit", EASE_IN_OUT],
		[2.3, &"heavy_hit", LINEAR], [2.6, &"heavy_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"finisher": [
		[0.0, &"finisher_load", LINEAR], [0.6, &"finisher_load", LINEAR],
		[1.0, &"finisher_hit", EASE_IN], [1.3, &"finisher_over", EASE_OUT], [2.0, &"finisher_hit", EASE_IN_OUT],
		[2.3, &"finisher_hit", LINEAR], [2.6, &"finisher_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"kick_mid": [
		[0.0, &"kick_mid_load", LINEAR], [0.6, &"kick_mid_load", LINEAR],
		[1.0, &"kick_mid_hit", EASE_IN], [1.35, &"kick_mid_over", EASE_OUT], [2.0, &"kick_mid_over", LINEAR],
		[2.4, &"kick_mid_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Turns its back over the startup, kicks out behind, turns back to face.
	&"charge_kick": [
		[0.0, &"charge_kick_load", EASE_OUT], [0.7, &"charge_kick_load", LINEAR],
		[1.0, &"charge_kick_hit", EASE_IN], [1.3, &"charge_kick_over", EASE_OUT], [2.0, &"charge_kick_hit", EASE_IN_OUT],
		[2.4, &"charge_kick_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"smash_right": [
		[0.0, &"smash_right_load", LINEAR], [0.7, &"smash_right_load", LINEAR],
		[1.0, &"smash_right_hit", EASE_IN], [1.35, &"smash_right_over", EASE_OUT],
		[2.0, &"smash_right_over", LINEAR], [2.4, &"smash_right_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"smash_left": [
		[0.0, &"smash_left_load", LINEAR], [0.7, &"smash_left_load", LINEAR],
		[1.0, &"smash_left_hit", EASE_IN], [1.35, &"smash_left_over", EASE_OUT],
		[2.0, &"smash_left_over", LINEAR], [2.4, &"smash_left_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"hammer": [
		[0.0, &"hammer_load", EASE_OUT], [0.7, &"hammer_load", LINEAR],
		[1.0, &"hammer_hit", EASE_IN], [1.3, &"hammer_over", EASE_OUT], [2.0, &"hammer_over", LINEAR],
		[2.3, &"hammer_over", LINEAR], [2.6, &"hammer_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"uppercut": [
		[0.0, &"uppercut_load", EASE_OUT], [0.65, &"uppercut_load", LINEAR],
		[1.0, &"uppercut_hit", EASE_IN], [1.35, &"uppercut_over", EASE_OUT], [2.0, &"uppercut_over", LINEAR],
		[2.4, &"uppercut_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"kick_low": [
		[0.0, &"kick_low_load", EASE_OUT], [0.6, &"kick_low_load", LINEAR],
		[1.0, &"kick_low_hit", EASE_IN], [1.4, &"kick_low_over", EASE_OUT], [2.0, &"kick_low_over", LINEAR],
		[2.4, &"kick_low_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"dash_punch": [
		[0.0, &"dash_punch_load", LINEAR], [0.55, &"dash_punch_load", LINEAR],
		[1.0, &"dash_punch_hit", EASE_IN], [1.4, &"dash_punch_over", EASE_OUT], [2.0, &"dash_punch_hit", EASE_IN_OUT],
		[2.4, &"dash_punch_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# dash_punch while airborne (track_for): only the rush starts in the air,
	# as a dive. Usually lands mid-lunge and blends into dash_punch; a whiff
	# still airborne folds back into the jump tuck.
	&"air_dash_punch": [
		[0.0, &"air_dash_punch_load", EASE_OUT], [0.55, &"air_dash_punch_load", LINEAR],
		[1.0, &"air_dash_punch_hit", EASE_IN], [1.4, &"air_dash_punch_over", EASE_OUT],
		[2.0, &"air_dash_punch_hit", EASE_IN_OUT], [2.4, &"air_dash_punch_back", EASE_OUT],
		[3.0, &"jump", EASE_IN_OUT],
	],
	&"belly_bump": [
		[0.0, &"belly_bump_load", EASE_OUT], [0.6, &"belly_bump_load", LINEAR],
		[1.0, &"belly_bump_hit", EASE_IN], [1.35, &"belly_bump_over", EASE_OUT], [2.0, &"belly_bump_hit", EASE_IN_OUT],
		[2.4, &"belly_bump_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Belly burst: the gut thrown out at the spawn (no active frames), held a
	# few frames, then back.
	&"belly_burst": [
		[0.0, &"belly_bump_load", EASE_OUT], [0.7, &"belly_bump_load", LINEAR],
		[1.0, &"belly_bump_hit", EASE_IN], [2.0, &"belly_bump_hit", LINEAR], [2.25, &"belly_bump_over", EASE_OUT],
		[2.6, &"belly_bump_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Steamroller: gut out all the way across, bouncing as he runs.
	&"steamroller": [
		[0.0, &"belly_bump_load", EASE_OUT], [0.75, &"belly_bump_load", LINEAR],
		[1.0, &"belly_bump_hit", EASE_IN], [1.25, &"belly_bump_over", EASE_IN_OUT],
		[1.5, &"belly_bump_hit", EASE_IN_OUT], [1.75, &"belly_bump_over", EASE_IN_OUT],
		[2.0, &"belly_bump_hit", EASE_IN_OUT], [2.5, &"belly_bump_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Eight slaps, one per hit (Thunderclap: every 6 of its 48 active frames).
	&"sumo_slaps": [
		[0.0, &"sumo_load", EASE_OUT], [0.75, &"sumo_load", LINEAR],
		[1.0, &"sumo_slap_r", EASE_IN], [1.125, &"sumo_slap_l", EASE_IN_OUT],
		[1.25, &"sumo_slap_r", EASE_IN_OUT], [1.375, &"sumo_slap_l", EASE_IN_OUT],
		[1.5, &"sumo_slap_r", EASE_IN_OUT], [1.625, &"sumo_slap_l", EASE_IN_OUT],
		[1.75, &"sumo_slap_r", EASE_IN_OUT], [1.875, &"sumo_slap_l", EASE_IN_OUT],
		[2.0, &"sumo_load", EASE_OUT], [3.0, &"idle", LINEAR],
	],
	&"thunderclap": [
		[0.0, &"sumo_load", LINEAR], [0.45, &"thunderclap_load", EASE_OUT], [0.75, &"thunderclap_load", LINEAR],
		[1.0, &"thunderclap_hit", EASE_IN], [2.3, &"thunderclap_hit", LINEAR],
		[2.6, &"sumo_load", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"lance": [
		[0.0, &"lance_load", EASE_OUT], [0.75, &"lance_load", LINEAR],
		[1.0, &"lance_throw", EASE_IN], [2.0, &"lance_throw", LINEAR],
		[2.45, &"ki_blast_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Rising colossus: crouch, off the floor knee first, down in a deep step.
	&"flying_knee": [
		[0.0, &"stomp_hit", EASE_OUT], [0.55, &"stomp_hit", LINEAR],
		[1.0, &"flying_knee_hit", EASE_IN], [2.0, &"flying_knee_hit", LINEAR],
		[2.3, &"stomp_hit", EASE_OUT], [2.65, &"hammer_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Its hammer: up over the target, fists behind the head, down with the fall.
	&"colossus_hammer": [
		[0.0, &"stomp_hit", EASE_OUT], [0.2, &"stomp_hit", LINEAR], [0.45, &"air_hammer_load", EASE_OUT],
		[0.78, &"air_hammer_load", LINEAR], [1.0, &"hammer_hit", EASE_IN], [1.5, &"hammer_over", EASE_OUT],
		[2.3, &"hammer_over", LINEAR], [2.65, &"hammer_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# (The beam sweeps over the first half of the recovery: 34 of 62 frames.)
	&"skyline": [
		[0.0, &"skyline_load", EASE_OUT], [0.75, &"skyline_load", LINEAR],
		[1.0, &"skyline_left", EASE_IN], [2.0, &"skyline_left", LINEAR], [2.55, &"skyline_right", LINEAR],
		[2.7, &"skyline_right", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"eclipse": [
		[0.0, &"stomp_hit", EASE_OUT], [0.3, &"eclipse_hold", EASE_OUT], [0.85, &"eclipse_hold", LINEAR],
		[1.0, &"eclipse_heave", EASE_IN], [2.0, &"eclipse_heave", LINEAR],
		[2.4, &"eclipse_heave", LINEAR], [2.7, &"hammer_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# A pass of Pinball: coil, dive through (all the active frames), skid out.
	&"pinball": [
		[0.0, &"stomp_hit", EASE_OUT], [0.55, &"stomp_hit", LINEAR], [0.75, &"pinball_hop", EASE_IN],
		[1.0, &"pinball_fly", EASE_IN], [1.85, &"pinball_fly", LINEAR],
		[2.0, &"pinball_hop", EASE_OUT], [2.2, &"stomp_hit", EASE_OUT],
		[2.6, &"hammer_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Blink barrage's end: up, knees tucked, one heel down onto the target.
	&"drop_kick": [
		[0.0, &"stomp_hit", EASE_OUT], [0.3, &"dive_kick_load", EASE_OUT], [0.7, &"dive_kick_load", LINEAR],
		[1.0, &"dive_kick_hit", EASE_IN], [1.3, &"drop_kick_land", EASE_OUT],
		[1.6, &"stomp_hit", EASE_OUT], [2.3, &"stomp_hit", LINEAR], [2.6, &"hammer_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Crouch, spring up and spread out, land flat, lie there, get up.
	&"quake_drop": [
		[0.0, &"stomp_hit", EASE_OUT], [0.25, &"stomp_hit", LINEAR],
		[0.5, &"quake_drop_fly", EASE_OUT], [0.8, &"quake_drop_fly", LINEAR],
		[1.0, &"quake_drop_flop", EASE_IN], [2.3, &"quake_drop_flop", LINEAR],
		[2.45, &"quake_drop_push", EASE_IN_OUT], [2.65, &"quake_drop_rise", EASE_IN_OUT],
		[2.82, &"hammer_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# A connected grab leaves the attack for the THROW state (throw_hold/toss);
	# this plays out a whiff.
	&"throw": [
		[0.0, &"throw_load", LINEAR], [0.5, &"throw_load", LINEAR],
		[1.0, &"throw_hit", EASE_IN], [2.0, &"throw_hit", LINEAR],
		[2.4, &"throw_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"jump_kick": [
		[0.0, &"jump_kick_load", EASE_OUT], [0.5, &"jump_kick_load", LINEAR],
		[1.0, &"jump_kick_hit", EASE_IN], [1.3, &"jump_kick_over", EASE_OUT], [2.0, &"jump_kick_hit", LINEAR],
		[2.5, &"jump_kick_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Played whenever the hammer is swung off the floor (the air smash).
	&"air_hammer": [
		[0.0, &"air_hammer_load", EASE_OUT], [0.7, &"air_hammer_load", LINEAR],
		[1.0, &"air_hammer_hit", EASE_IN], [1.4, &"air_hammer_over", EASE_OUT], [2.0, &"air_hammer_over", LINEAR],
		[2.5, &"air_hammer_back", EASE_OUT], [3.0, &"jump", EASE_IN_OUT],
	],
	&"dive_kick": [
		[0.0, &"dive_kick_load", EASE_OUT], [0.6, &"dive_kick_load", LINEAR],
		[1.0, &"dive_kick_hit", EASE_IN], [1.3, &"dive_kick_over", EASE_OUT], [2.0, &"dive_kick_hit", LINEAR],
		[2.3, &"dive_kick_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"duck_kick": [
		[0.0, &"duck_kick_load", EASE_OUT], [0.5, &"duck_kick_load", LINEAR],
		[1.0, &"duck_kick_hit", EASE_IN], [1.4, &"duck_kick_over", EASE_OUT], [2.0, &"duck_kick_over", LINEAR],
		[2.4, &"duck_kick_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# The full turn over the active frames is procedural (FighterVisual).
	&"getup_kick": [
		[0.0, &"getup_kick_windup", EASE_OUT], [0.6, &"getup_kick_windup", LINEAR],
		[1.0, &"getup_kick", EASE_IN], [2.0, &"getup_kick", LINEAR],
		[2.5, &"wakeup", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# No active frames: the shot spawns as startup ends (u jumps 1 -> 2).
	&"ki_blast": [
		[0.0, &"ki_blast_load", EASE_OUT], [0.65, &"ki_blast_load", LINEAR],
		[1.0, &"ki_blast_shot", EASE_IN], [2.0, &"ki_blast_shot", LINEAR],
		[2.45, &"ki_blast_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# ki_blast while airborne (track_for): the shot held a few frames of the
	# air stall so the throw reads, then back into the jump tuck the fall
	# continues in instead of the standing idle.
	&"air_ki_blast": [
		[0.0, &"air_ki_blast_load", EASE_OUT], [0.65, &"air_ki_blast_load", LINEAR],
		[1.0, &"air_ki_blast_shot", EASE_IN], [2.0, &"air_ki_blast_shot", LINEAR],
		[2.2, &"air_ki_blast_shot", LINEAR], [2.6, &"air_ki_blast_back", EASE_OUT],
		[3.0, &"jump", EASE_IN_OUT],
	],
	# Palms held out while the beam streams (most of the long recovery).
	&"beam": [
		[0.0, &"beam_load", EASE_OUT], [0.75, &"beam_load", LINEAR],
		[1.0, &"beam_shot", EASE_IN], [2.0, &"beam_shot", LINEAR], [2.85, &"beam_shot", LINEAR],
		[3.0, &"idle", EASE_IN_OUT],
	],
	# beam while airborne (track_for): the move hangs in the air throughout,
	# so the push is held as long as the ground one, then the arms drop and
	# the knees fold back into the jump tuck the fall starts in.
	&"air_beam": [
		[0.0, &"air_beam_load", EASE_OUT], [0.75, &"air_beam_load", LINEAR],
		[1.0, &"air_beam_shot", EASE_IN], [2.0, &"air_beam_shot", LINEAR], [2.8, &"air_beam_shot", LINEAR],
		[2.92, &"air_beam_back", EASE_OUT], [3.0, &"jump", EASE_IN_OUT],
	],
	&"flame_burst": [
		[0.0, &"flame_burst_load", EASE_OUT], [0.7, &"flame_burst_load", LINEAR],
		[1.0, &"flame_burst_hit", EASE_IN],
		[1.4, &"flame_burst_over", EASE_OUT], [2.0, &"flame_burst_over", LINEAR],
		[2.3, &"flame_burst_over", LINEAR], [2.65, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"ground_breath": [
		[0.0, &"ground_breath_load", EASE_OUT], [0.65, &"ground_breath_load", LINEAR],
		[1.0, &"ground_breath_shot", EASE_IN],
		[2.0, &"ground_breath_shot", LINEAR], [2.18, &"ground_breath_over", EASE_OUT],
		[2.35, &"ground_breath_over", LINEAR], [2.7, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"lobbed_fireball": [
		[0.0, &"lobbed_fireball_load", EASE_OUT], [0.7, &"lobbed_fireball_load", LINEAR],
		[1.0, &"lobbed_fireball_shot", EASE_IN],
		[2.0, &"lobbed_fireball_shot", LINEAR], [2.18, &"lobbed_fireball_over", EASE_OUT],
		[2.2, &"lobbed_fireball_over", LINEAR], [2.6, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"firestorm": [
		[0.0, &"firestorm_load", EASE_OUT], [0.65, &"firestorm_load", LINEAR],
		[1.0, &"firestorm_shot", EASE_IN],
		[2.0, &"firestorm_shot", LINEAR], [2.18, &"firestorm_over", EASE_OUT],
		[2.35, &"firestorm_over", LINEAR], [2.7, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"furnace": [
		[0.0, &"furnace_high_load", EASE_OUT], [0.75, &"furnace_high_load", LINEAR],
		[1.0, &"furnace_high_left", EASE_IN], [2.0, &"furnace_high_left", LINEAR],
		[2.85, &"furnace_high_right", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"furnace_high": [
		[0.0, &"furnace_high_load", EASE_OUT], [0.75, &"furnace_high_load", LINEAR],
		[1.0, &"furnace_high_left", EASE_IN], [2.0, &"furnace_high_left", LINEAR],
		[2.85, &"furnace_high_right", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"furnace_low": [
		[0.0, &"furnace_low_load", EASE_OUT], [0.75, &"furnace_low_load", LINEAR],
		[1.0, &"furnace_low_left", EASE_IN], [2.0, &"furnace_low_left", LINEAR],
		[2.85, &"furnace_low_right", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"clinch": [
		[0.0, &"clinch_load", LINEAR], [0.55, &"clinch_load", LINEAR],
		[1.0, &"clinch_hit", EASE_IN],
		[1.4, &"clinch_over", EASE_OUT], [2.0, &"clinch_over", LINEAR],
		[2.25, &"clinch_over", LINEAR], [2.6, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"leg_pick": [
		[0.0, &"leg_pick_load", EASE_OUT], [0.6, &"leg_pick_load", LINEAR],
		[1.0, &"leg_pick_hit", EASE_IN],
		[1.4, &"leg_pick_over", EASE_OUT], [2.0, &"leg_pick_over", LINEAR],
		[2.25, &"leg_pick_over", LINEAR], [2.6, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"bull_catch": [
		[0.0, &"bull_catch_load", EASE_OUT], [0.55, &"bull_catch_load", LINEAR],
		[1.0, &"bull_catch_hit", EASE_IN],
		[1.4, &"bull_catch_over", EASE_OUT], [2.0, &"bull_catch_over", LINEAR],
		[2.25, &"bull_catch_over", LINEAR], [2.6, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"spear": [
		[0.0, &"spear_load", EASE_OUT], [0.65, &"spear_load", LINEAR],
		[1.0, &"spear_hit", EASE_IN],
		[1.4, &"spear_over", EASE_OUT], [2.0, &"spear_over", LINEAR],
		[2.3, &"spear_over", LINEAR], [2.65, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"armlock": [
		[0.0, &"clinch_load", LINEAR], [0.5, &"clinch_load", LINEAR],
		[1.0, &"clinch_hit", EASE_IN],
		[1.4, &"clinch_over", EASE_OUT], [2.0, &"clinch_over", LINEAR],
		[2.25, &"clinch_over", LINEAR], [2.6, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Belt off and round overhead (the tell; BeltLash draws the belt), then thrown.
	&"belt_lasso": [
		[0.0, &"lasso_twirl_r", EASE_OUT], [0.25, &"lasso_twirl_l", EASE_IN_OUT],
		[0.5, &"lasso_twirl_r", EASE_IN_OUT], [0.75, &"lasso_twirl_l", EASE_IN_OUT],
		[1.0, &"lasso_hit", EASE_IN], [2.0, &"lasso_hit", LINEAR],
		[2.35, &"lasso_over", EASE_OUT], [2.65, &"kit_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"mountain_carry": [
		[0.0, &"stomp_lift", EASE_OUT], [0.24, &"stomp_hit", EASE_IN], [0.46, &"stomp_lift", EASE_OUT],
		[0.68, &"stomp_hit", EASE_IN], [0.88, &"spear_load", EASE_OUT],
		[1.0, &"spear_hit", EASE_IN],
		[1.4, &"spear_over", EASE_OUT], [2.0, &"spear_over", LINEAR],
		[2.35, &"spear_over", LINEAR], [2.7, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"giant_swing": [
		[0.0, &"giant_swing_load", EASE_OUT], [0.65, &"giant_swing_load", LINEAR],
		[1.0, &"giant_swing_hit", EASE_IN],
		[1.4, &"giant_swing_over", EASE_OUT], [2.0, &"giant_swing_over", LINEAR],
		[2.3, &"giant_swing_over", LINEAR], [2.65, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"title_match": [
		[0.0, &"title_match_beat", EASE_OUT], [0.28, &"title_match_roar", EASE_IN_OUT],
		[0.56, &"title_match_beat", EASE_IN_OUT], [0.82, &"title_match_roar", EASE_IN_OUT],
		[1.0, &"title_match_hit", EASE_IN],
		[1.4, &"title_match_over", EASE_OUT], [2.0, &"title_match_over", LINEAR],
		[2.35, &"title_match_over", LINEAR], [2.7, &"kit_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# --- Bulwark: slow, huge blows on the hammer, spear and sweep keys ---
	&"hammer_fist": [
		[0.0, &"hammer_load", EASE_OUT], [0.85, &"hammer_load", LINEAR],
		[1.0, &"hammer_hit", EASE_IN], [1.3, &"hammer_over", EASE_OUT], [2.0, &"hammer_over", LINEAR],
		[2.4, &"hammer_over", LINEAR], [2.7, &"hammer_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"helm_butt": [
		[0.0, &"horns_rear", EASE_OUT], [0.7, &"horns_rear", LINEAR],
		[1.0, &"horns_hit", EASE_IN], [2.0, &"horns_hit", LINEAR],
		[2.5, &"horns_load", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"club_tail": [
		[0.0, &"club_tail_load", EASE_OUT], [0.65, &"club_tail_load", LINEAR],
		[1.0, &"club_tail_hit", EASE_IN], [1.45, &"club_tail_over", EASE_OUT], [2.0, &"club_tail_over", LINEAR],
		[2.45, &"club_tail_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"tail_reaper": [
		[0.0, &"tail_reaper_load", EASE_OUT], [0.6, &"tail_reaper_load", LINEAR],
		[1.0, &"tail_reaper_hit", EASE_IN], [1.45, &"tail_reaper_over", EASE_OUT], [2.0, &"tail_reaper_over", LINEAR],
		[2.45, &"tail_reaper_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# --- Clawer ("the raider") ---
	# Pounce / Raptor rake: a crouch (the tell), the talons raised through the
	# leap, raked down claws first on landing (the claw hammer's swing).
	&"pounce": [
		[0.0, &"stomp_hit", EASE_OUT], [0.28, &"stomp_hit", LINEAR],
		[0.4, &"claw_hammer_load", EASE_IN], [0.85, &"claw_hammer_load", LINEAR],
		[1.0, &"claw_hammer_hit", EASE_IN], [1.3, &"claw_hammer_over", EASE_OUT], [2.0, &"claw_hammer_over", LINEAR],
		[2.6, &"claw_hammer_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Twitch (feint): the lead rake's wind-up, cut off (it sways out at u 1).
	&"twitch": [
		[0.0, &"claw_jab_load", LINEAR], [0.8, &"claw_jab_load", LINEAR],
		[2.0, &"claw_jab_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"whip_tail": [
		[0.0, &"whip_tail_load", EASE_OUT], [0.65, &"whip_tail_load", LINEAR],
		[1.0, &"whip_tail_hit", EASE_IN], [1.4, &"whip_tail_over", EASE_OUT], [2.0, &"whip_tail_over", LINEAR],
		[2.45, &"whip_tail_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Whip tail on a body without a tail (shop-taught): a long high kick.
	&"whip_kick": [
		[0.0, &"kick_load", EASE_OUT], [0.65, &"kick_load", LINEAR],
		[1.0, &"kick_hit", EASE_IN], [1.4, &"kick_over", EASE_OUT], [2.0, &"kick_over", LINEAR],
		[2.45, &"kick_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Tail snare: the body whips round and the tail lashes out low in front.
	&"tail_snare": [
		[0.0, &"club_tail_load", EASE_OUT], [0.7, &"club_tail_load", LINEAR],
		[1.0, &"club_tail_hit", EASE_IN], [1.5, &"club_tail_over", EASE_OUT], [2.0, &"club_tail_over", LINEAR],
		[2.45, &"club_tail_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Claws raised as it goes (the Phantom's long blinks); no strike of its own.
	&"cloak_rise": [
		[0.0, &"claw_hammer_load", EASE_OUT], [2.0, &"claw_hammer_load", LINEAR],
		[3.0, &"idle", EASE_IN_OUT],
	],
	# Two floor scrapes (the tell), then the shoulder charge.
	&"siege_ram": [
		[0.0, &"stomp_lift", EASE_OUT], [0.22, &"stomp_hit", EASE_IN], [0.44, &"stomp_lift", EASE_OUT],
		[0.66, &"stomp_hit", EASE_IN], [0.85, &"horns_load", EASE_OUT],
		[1.0, &"horns_hit", EASE_IN], [2.0, &"horns_hit", LINEAR],
		[2.5, &"horns_load", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"quake_rise": [
		[0.0, &"stomp_lift", EASE_OUT], [0.7, &"stomp_lift", LINEAR],
		[1.0, &"stomp_hit", EASE_IN], [2.0, &"stomp_hit", LINEAR],
		[2.5, &"hammer_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Three stomps: at the spawn (u 1) and every spawn_interval through the
	# recovery (Avalanche: 26 of 82 frames, u 2.32 and 2.63).
	&"avalanche": [
		[0.0, &"stomp_lift", EASE_OUT], [0.8, &"stomp_lift", LINEAR],
		[1.0, &"stomp_hit", EASE_IN], [2.0, &"stomp_hit", LINEAR],
		[2.18, &"stomp_lift", EASE_OUT], [2.32, &"stomp_hit", EASE_IN],
		[2.49, &"stomp_lift", EASE_OUT], [2.63, &"stomp_hit", EASE_IN],
		[2.82, &"stomp_hit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"fault_line": [
		[0.0, &"hammer_load", EASE_OUT], [0.8, &"hammer_load", LINEAR],
		[1.0, &"hammer_hit", EASE_IN], [1.3, &"hammer_over", EASE_OUT], [2.0, &"hammer_over", LINEAR],
		[2.5, &"hammer_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Crouch, spring up with the fists raised through the leap, come down on
	# them, stuck there (the long recovery).
	&"fortress_fall": [
		[0.0, &"stomp_hit", EASE_OUT], [0.22, &"stomp_hit", LINEAR],
		[0.32, &"hammer_load", EASE_IN], [0.9, &"hammer_load", LINEAR],
		[1.0, &"hammer_hit", EASE_IN], [1.3, &"hammer_over", EASE_OUT], [2.0, &"hammer_over", LINEAR],
		[2.6, &"hammer_over", LINEAR], [2.85, &"hammer_back", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# --- Warden ("the wall") ---
	&"shield_bash": [
		[0.0, &"shield_bash_load", EASE_OUT], [0.5, &"shield_bash_load", LINEAR],
		[1.0, &"shield_bash_hit", EASE_IN], [2.0, &"shield_bash_hit", LINEAR],
		[2.5, &"shield_brace", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"rim_strike": [
		[0.0, &"rim_load", EASE_OUT], [0.8, &"rim_load", LINEAR],
		[1.0, &"rim_hit", EASE_IN], [2.0, &"rim_hit", LINEAR],
		[2.5, &"shield_brace", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"shield_skid": [
		[0.0, &"skid_load", EASE_OUT], [0.65, &"skid_load", LINEAR],
		[1.0, &"skid_hit", EASE_IN], [2.0, &"skid_hit", LINEAR],
		[2.4, &"skid_load", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Braced behind the shield all the way in, then skidding to a stop, open.
	&"shield_charge": [
		[0.0, &"shield_brace", EASE_OUT], [1.0, &"shield_brace", LINEAR],
		[1.9, &"shield_brace", LINEAR], [2.1, &"shield_bash_hit", EASE_OUT],
		[2.6, &"shield_bash_hit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"shield_throw": [
		[0.0, &"disc_load", EASE_OUT], [0.8, &"disc_load", LINEAR],
		[1.0, &"disc_hit", EASE_IN], [2.0, &"disc_hit", LINEAR],
		[2.4, &"disc_hit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"absorbing_ward": [
		[0.0, &"ward_hold", EASE_OUT], [0.9, &"ward_hold", LINEAR],
		[1.0, &"shield_bash_hit", EASE_IN], [2.7, &"shield_bash_hit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"judgement": [
		[0.0, &"judgement_hold", EASE_OUT], [0.92, &"judgement_hold", LINEAR],
		[1.0, &"hammer_hit", EASE_IN], [2.4, &"hammer_over", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	# Antler toss: hooked under with the head and thrown up.
	&"antler_toss": [
		[0.0, &"horns_hit", EASE_OUT], [0.5, &"horns_hit", LINEAR],
		[1.0, &"horns_toss", EASE_IN], [2.0, &"horns_toss", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	# --- Emperor, greatsword. The heavies stay down through most of the
	# recovery: stretched over a stuck blade (Fighter.recovery_extra), he is
	# seen hauling at it.
	&"blade_cut_right": [
		[0.0, &"blade_right_load", EASE_OUT], [0.75, &"blade_right_load", LINEAR],
		[1.0, &"blade_right_hit", EASE_IN], [2.0, &"blade_left_load", LINEAR],
		[2.5, &"blade_left_load", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"blade_cut_left": [
		[0.0, &"blade_left_load", EASE_OUT], [0.7, &"blade_left_load", LINEAR],
		[1.0, &"blade_left_hit", EASE_IN], [2.0, &"blade_right_load", LINEAR],
		[2.5, &"blade_right_load", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"blade_cut_late": [
		[0.0, &"blade_late_load", EASE_OUT], [0.88, &"blade_late_load", LINEAR],
		[1.0, &"blade_right_hit", EASE_IN], [2.0, &"blade_left_load", LINEAR],
		[2.6, &"blade_left_load", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"blade_pommel": [
		[0.0, &"blade_pommel_load", EASE_OUT], [0.5, &"blade_pommel_load", LINEAR],
		[1.0, &"blade_pommel_hit", EASE_IN], [2.2, &"blade_pommel_hit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"blade_cleave": [
		[0.0, &"blade_cleave_load", EASE_OUT], [0.86, &"blade_cleave_load", LINEAR],
		[1.0, &"blade_cleave_hit", EASE_IN], [2.0, &"blade_cleave_over", EASE_OUT],
		[2.7, &"blade_cleave_over", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"blade_level": [
		[0.0, &"blade_level_load", EASE_OUT], [0.82, &"blade_level_load", LINEAR],
		[1.0, &"blade_level_hit", EASE_IN], [2.0, &"blade_level_over", LINEAR],
		[2.5, &"blade_level_over", LINEAR], [2.75, &"blade_level_back", EASE_IN_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"blade_reap": [
		[0.0, &"blade_reap_load", EASE_OUT], [0.8, &"blade_reap_load", LINEAR],
		[1.0, &"blade_reap_hit", EASE_IN], [2.0, &"blade_reap_over", LINEAR],
		[2.7, &"blade_reap_over", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"blade_thrust": [
		[0.0, &"blade_thrust_load", EASE_OUT], [0.85, &"blade_thrust_load", LINEAR],
		[1.0, &"blade_thrust_hit", EASE_IN], [2.0, &"blade_thrust_hit", LINEAR],
		[2.6, &"blade_thrust_hit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"blade_breath": [
		[0.0, &"blade_breath_load", EASE_OUT], [0.85, &"blade_breath_load", LINEAR],
		[1.0, &"blade_breath_shot", EASE_IN], [2.7, &"blade_breath_shot", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	# Heaven's fall: the sword raised (the tell), a crouch, the leap with it
	# still up, brought down on landing.
	&"blade_fall": [
		[0.0, &"blade_cleave_load", EASE_OUT], [0.38, &"blade_cleave_load", LINEAR],
		[0.47, &"blade_thrust_load", EASE_IN_OUT], [0.56, &"blade_cleave_load", EASE_OUT],
		[0.92, &"blade_cleave_load", LINEAR], [1.0, &"blade_cleave_hit", EASE_IN],
		[2.0, &"blade_cleave_over", EASE_OUT], [2.75, &"blade_cleave_over", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	# --- Golden Emperor ---
	&"gold_punch_l": [
		[0.0, &"gold_l_load", EASE_OUT], [0.8, &"gold_l_load", LINEAR],
		[1.0, &"gold_l_hit", EASE_IN], [2.3, &"gold_l_hit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"gold_punch_r": [
		[0.0, &"gold_r_load", EASE_OUT], [0.75, &"gold_r_load", LINEAR],
		[1.0, &"gold_r_hit", EASE_IN], [2.3, &"gold_r_hit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"gold_straight": [
		[0.0, &"gold_r_load", EASE_OUT], [0.88, &"gold_r_load", LINEAR],
		[1.0, &"gold_r_hit", EASE_IN], [2.6, &"gold_r_hit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	# Up on one leg (the tell), then the horns down and across the ring.
	&"gold_ram": [
		[0.0, &"stomp_lift", EASE_OUT], [0.78, &"stomp_lift", LINEAR], [0.9, &"horns_load", EASE_IN],
		[1.0, &"horns_hit", EASE_IN], [2.0, &"horns_hit", LINEAR],
		[2.6, &"horns_load", EASE_OUT], [3.0, &"idle", EASE_IN_OUT],
	],
	&"gold_spew": [
		[0.0, &"gold_maw_load", EASE_OUT], [0.85, &"gold_maw_load", LINEAR],
		[1.0, &"gold_maw_spit", EASE_IN], [2.6, &"gold_maw_spit", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
	&"gold_bite": [
		[0.0, &"gold_maw_load", EASE_OUT], [0.8, &"gold_maw_load", LINEAR],
		[1.0, &"gold_maw_bite", EASE_IN], [2.6, &"gold_maw_bite", LINEAR], [3.0, &"idle", EASE_IN_OUT],
	],
}

## Contact poses -> [striking limb, the move whose hitbox it must reach].
## The limb is named by its elbow / knee; the point measured is the fist
## (FIST_OFFSET from the wrist) or the ball of the foot (FOOT_OFFSET from
## the ankle): effector(). CONTACTS adds the claw slashes' (CLAW_SWINGS).
const BASE_CONTACTS := {
	&"jab_hit": [&"el_l", &"brawler_jab1"],
	&"jab2_hit": [&"el_r", &"brawler_jab2"],
	&"hook_hit": [&"el_r", &"brawler_hook"],
	&"kick_hit": [&"kn_r", &"brawler_kick"],
	&"heavy_hit": [&"el_r", &"brawler_finisher_1"],
	&"finisher_hit": [&"el_r", &"brawler_ender"],
	&"kick_mid_hit": [&"kn_r", &"brawler_kick_mid"],
	&"charge_kick_hit": [&"kn_r", &"brawler_charge_kick"],
	&"smash_right_hit": [&"el_r", &"brawler_smash_right"],
	&"smash_left_hit": [&"el_l", &"brawler_smash_left"],
	&"hammer_hit": [&"el_r", &"brawler_finisher_4"],
	&"uppercut_hit": [&"el_r", &"brawler_upper_hook"],
	&"kick_low_hit": [&"kn_r", &"brawler_sweep"],
	&"dash_punch_hit": [&"el_r", &"brawler_dash_punch"],
	&"throw_hit": [&"el_r", &"brawler_throw"],
	&"jump_kick_hit": [&"kn_r", &"brawler_jump_kick"],
	&"dive_kick_hit": [&"kn_r", &"brawler_dive_kick"],
	&"air_hammer_hit": [&"el_r", &"brawler_air_smash"],
	&"duck_kick_hit": [&"kn_r", &"brawler_duck_kick"],
	# Projectiles: the palm on the shot's spawn point.
	&"ki_blast_shot": [&"el_r", &"brawler_ki_blast_shot"],
	&"air_ki_blast_shot": [&"el_r", &"brawler_ki_blast_shot"],
	&"beam_shot": [&"el_r", &"brawler_beam_shot"],
	&"air_beam_shot": [&"el_r", &"brawler_beam_shot"],
	# The rush is the only move that dives from the air with this pose.
	&"air_dash_punch_hit": [&"el_r", &"brawler_rush"],
}
## Tracks with no single limb contact (the belly hits; radial bursts, breaths,
## fanned blasts and sweeping furnace beams).
const NO_CONTACT: Array[StringName] = [
	&"belly_bump", &"getup_kick", &"flame_burst", &"ground_breath",
	&"lobbed_fireball", &"firestorm", &"furnace", &"furnace_high", &"furnace_low",
	&"clinch", &"leg_pick", &"bull_catch", &"spear", &"armlock",
	&"belt_lasso", &"mountain_carry", &"giant_swing", &"title_match",
	&"helm_butt", &"siege_ram", &"quake_rise", &"avalanche",
	&"club_tail", &"tail_reaper", &"whip_tail", &"twitch",
	&"shield_bash", &"rim_strike", &"shield_skid", &"shield_charge", &"shield_throw",
	&"absorbing_ward", &"antler_toss",
	&"tail_snare", &"cloak_rise",
	&"belly_burst", &"steamroller", &"sumo_slaps", &"thunderclap", &"quake_drop",
	&"pinball",
	&"lance", &"skyline", &"eclipse", &"flying_knee",
	&"blade_cut_right", &"blade_cut_left", &"blade_cut_late", &"blade_pommel", &"blade_cleave", &"blade_level",
	&"blade_reap", &"blade_thrust", &"blade_breath", &"blade_fall",
	&"gold_punch_l", &"gold_punch_r", &"gold_straight", &"gold_ram", &"gold_spew", &"gold_bite",
]
## Tail tracks drawn as another one on a body that has no tail.
const TAILLESS := {&"whip_tail": &"whip_kick"}
## Tracks played in the air: their key poses aren't held to the floor.
const AIRBORNE: Array[StringName] = [&"jump_kick", &"dive_kick", &"air_ki_blast", &"air_beam", &"air_hammer",
	&"air_dash_punch", &"quake_drop", &"pinball", &"drop_kick",
	&"flying_knee", &"colossus_hammer"]
## A move's track, played off the floor, is AIR_PREFIX + its pose when that
## track exists (track_for), else its own.
const AIR_PREFIX := "air_"
const FIST_OFFSET := Vector3(0, -0.08, 0)
const FOOT_OFFSET := Vector3(0, -0.04, -0.06)

# --- claw slashes ------------------------------------------------------------
# The dragon generals strike with their claws: tools/generate_moves.gd poses
# their ground hand strikes on CLAW_PREFIX + the punch's pose. A claw track
# is its punch track with the striking arm swung through an arc instead of
# thrust: the legs, root, torso and head stay the punch's (so the feet stay
# planted and the body drives the same way), and so does the arm on the
# contact key (the hand still lands on the hitbox, its talons opened). The
# arm winds up high / wide with the talons cocked back (`_load`), rakes
# through the hitbox and on past it, down and across with the hand curled
# (`_over`), and holds that follow-through where the punch snaps back to
# its contact pose. tests/move_tracks_test holds the contacts and the arc.

const CLAW_PREFIX := "claw_"
## Punch track -> {striking side -> [load arm, over arm]}, an arm being
## [shoulder, elbow, wrist] (degrees, the joint conventions above: wrist -X
## cocks the hand back, +X curls it).
const CLAW_SWINGS := {
	# Lead (left) backhand rake, high outside to low across.
	&"jab": {&"l": [[Vector3(140, 0, -45), Vector3(60, 0, 0), Vector3(-45, 0, 0)],
		[Vector3(40, 0, 25), Vector3(20, 0, 0), Vector3(40, 0, 0)]]},
	# Rear (right) diagonal slash, high outside to low across.
	&"jab2": {&"r": [[Vector3(145, 0, 45), Vector3(60, 0, 0), Vector3(-45, 0, 0)],
		[Vector3(40, 0, -25), Vector3(20, 0, 0), Vector3(40, 0, 0)]]},
	# Wide horizontal rake: out to the side and back, across the front.
	&"hook": {&"r": [[Vector3(0, -45, 95), Vector3(35, 0, 0), Vector3(-45, 0, 0)],
		[Vector3(75, 0, -40), Vector3(30, 0, 0), Vector3(40, 0, 0)]]},
	# Big diagonal from over the shoulder, down through to the far hip.
	&"heavy": {&"r": [[Vector3(165, 0, 55), Vector3(50, 0, 0), Vector3(-55, 0, 0)],
		[Vector3(15, 0, -30), Vector3(30, 0, 0), Vector3(45, 0, 0)]]},
	# Rising diagonal: from low outside behind, up across to high on the far side.
	&"finisher": {&"r": [[Vector3(-30, 0, 40), Vector3(35, 0, 0), Vector3(-45, 0, 0)],
		[Vector3(150, 0, -40), Vector3(25, 0, 0), Vector3(40, 0, 0)]]},
	# Both claws overhead, raked straight down.
	&"hammer": {&"l": [[Vector3(185, 0, 15), Vector3(30, 0, 0), Vector3(-55, 0, 0)],
		[Vector3(20, 0, 10), Vector3(10, 0, 0), Vector3(45, 0, 0)]],
		&"r": [[Vector3(185, 0, -15), Vector3(30, 0, 0), Vector3(-55, 0, 0)],
		[Vector3(20, 0, -10), Vector3(10, 0, 0), Vector3(45, 0, 0)]]},
	# Sweeps: from high across the body out to the side, falling.
	&"smash_right": {&"r": [[Vector3(125, 0, -50), Vector3(80, 0, 0), Vector3(-45, 0, 0)],
		[Vector3(55, 0, 75), Vector3(15, 0, 0), Vector3(40, 0, 0)]]},
	&"smash_left": {&"l": [[Vector3(125, 0, 50), Vector3(80, 0, 0), Vector3(-45, 0, 0)],
		[Vector3(55, 0, -75), Vector3(15, 0, 0), Vector3(40, 0, 0)]]},
	# Rising gutting rake, low behind to high overhead.
	&"uppercut": {&"r": [[Vector3(-25, 0, 30), Vector3(40, 0, 0), Vector3(-45, 0, 0)],
		[Vector3(165, 0, 5), Vector3(30, 0, 0), Vector3(40, 0, 0)]]},
	# Lunging downward slash.
	&"dash_punch": {&"r": [[Vector3(150, 0, 40), Vector3(50, 0, 0), Vector3(-45, 0, 0)],
		[Vector3(30, 0, -25), Vector3(20, 0, 0), Vector3(40, 0, 0)]]},
}
## The striking hand on the contact key: starting to curl, talons leading.
const CLAW_HIT_WRIST := Vector3(12, 0, 0)
## The other hand while it slashes: open on guard.
const CLAW_GUARD_WRIST := Vector3(-25, 0, 0)

## Every key pose, track and contact: the authored ones plus the claw slashes'.
static var KEY_POSES: Dictionary = _with_claw_poses()
static var TRACKS: Dictionary = _with_claw_tracks()
static var CONTACTS: Dictionary = _with_claw_contacts()


## Claw track of a punch track's pose (&"" if it has none).
static func claw_pose(pose: StringName) -> StringName:
	return StringName(CLAW_PREFIX + String(pose)) if CLAW_SWINGS.has(pose) else &""


## The punch key pose a claw track plays in its place (role from the key's
## suffix), and what it becomes: load / contact / over / back.
static func _claw_key(track: StringName, key: StringName) -> StringName:
	var k := String(key)
	if not k.begins_with(String(track) + "_"):
		return key  # a shared pose (idle)
	return StringName(CLAW_PREFIX + k)


static func _with_claw_poses() -> Dictionary:
	var out := BASE_KEY_POSES.duplicate()
	for track: StringName in CLAW_SWINGS:
		var swing: Dictionary = CLAW_SWINGS[track]
		for key: Array in BASE_TRACKS[track]:
			var id := key[1] as StringName
			if not BASE_KEY_POSES.has(id) or out.has(_claw_key(track, id)):
				continue
			var p: Dictionary = (BASE_KEY_POSES[id] as Dictionary).duplicate()
			var role := String(id).get_slice("_", String(id).get_slice_count("_") - 1)
			for side in [&"l", &"r"]:
				var wr := StringName("wr_" + side)
				if not swing.has(side):
					p[wr] = CLAW_GUARD_WRIST
					continue
				var arm: Array = []
				if role == "load":
					arm = swing[side][0]
				elif role == "over":
					arm = swing[side][1]
				if arm.is_empty():
					p[wr] = CLAW_HIT_WRIST if role == "hit" else Vector3.ZERO
					continue
				p[StringName("sh_" + side)] = arm[0]
				p[StringName("el_" + side)] = arm[1]
				p[wr] = arm[2]
			out[_claw_key(track, id)] = p
	return out


## A claw track keys its punch track's poses' claw versions, except that
## after the contact a return to the contact pose holds the follow-through.
static func _with_claw_tracks() -> Dictionary:
	var out := BASE_TRACKS.duplicate()
	for track: StringName in CLAW_SWINGS:
		var keys: Array = []
		var hit := false
		for key: Array in BASE_TRACKS[track]:
			var id := key[1] as StringName
			var claw := _claw_key(track, id)
			if BASE_CONTACTS.has(id):
				if hit:
					claw = StringName(String(claw).trim_suffix("_hit") + "_over")
				hit = true
			keys.append([key[0], claw, key[2]])
		out[claw_pose(track)] = keys
	return out


static func _with_claw_contacts() -> Dictionary:
	var out := BASE_CONTACTS.duplicate()
	for track: StringName in CLAW_SWINGS:
		for key: Array in BASE_TRACKS[track]:
			var id := key[1] as StringName
			if BASE_CONTACTS.has(id):
				out[_claw_key(track, id)] = BASE_CONTACTS[id]
	return out


## World point of a limb's striking end: `limb` is an elbow (el_l/el_r: the
## fist) or a knee (kn_l/kn_r: the foot); `joints` = FighterVisual._joints.
static func effector(joints: Dictionary, limb: StringName) -> Vector3:
	var arm := String(limb).begins_with("el")
	var end := StringName(String(limb).replace("el_", "wr_").replace("kn_", "an_"))
	return (joints[end] as Node3D).global_transform * (FIST_OFFSET if arm else FOOT_OFFSET)


static func has_track(pose: StringName) -> bool:
	return TRACKS.has(pose)


## Procedural spins on top of a track (FighterVisual._apply_procedural).
const SPIN_PROCEDURAL: Array[StringName] = [&"getup_kick"]
static var _spins := {}
static var _uses_tail := {}


## The move with `pose` turns the whole body on the spin joint (a key of its
## track does, or a procedural spin): its feet can't be held on the ground.
static func spins(pose: StringName) -> bool:
	if pose in SPIN_PROCEDURAL:
		return true
	if not TRACKS.has(pose):
		return false
	if not _spins.has(pose):
		var any := false
		for k: Array in TRACKS[pose]:
			var p := pose_of(k[1] as StringName) if k[1] is StringName else k[1] as Dictionary
			if not (p.get(&"spin", Vector3.ZERO) as Vector3).is_zero_approx():
				any = true
		_spins[pose] = any
	return _spins[pose]


## True when any key of track `pose` explicitly poses a tail bone:
## FighterVisual fades the procedural tail wiggle out so authored tail
## attacks hit their exact keyframes.
static func uses_tail(pose: StringName) -> bool:
	if not TRACKS.has(pose):
		return false
	if not _uses_tail.has(pose):
		var any := false
		for k: Array in TRACKS[pose]:
			var p := pose_of(k[1] as StringName) if k[1] is StringName else k[1] as Dictionary
			if FighterVisual.pose_uses_tail(p):
				any = true
				break
		_uses_tail[pose] = any
	return _uses_tail[pose]


## Track played for a move with `pose`: its air variant while `airborne`
## (a ki blast fired mid-jump), else the pose's own track.
static func track_for(pose: StringName, airborne: bool) -> StringName:
	if airborne:
		var air := StringName(AIR_PREFIX + String(pose))
		if TRACKS.has(air):
			return air
	return pose


## Timeline position of `frame` (may be fractional) in `m`: 0..1 startup,
## 1..2 active, 2..3 recovery. Phases with no frames are skipped.
static func timeline_u(m: MoveData, frame: float) -> float:
	var phases := [m.startup, m.active, m.recovery]
	var u := 0.0
	var f := frame
	for n: int in phases:
		if n <= 0:
			u += 1.0
			continue
		if f < n:
			return u + maxf(f, 0.0) / n
		f -= n
		u += 1.0
	return 3.0


static func pose_of(id: StringName) -> Dictionary:
	if KEY_POSES.has(id):
		return KEY_POSES[id]
	return CrowdPoses.POSES[id] if CrowdPoses.POSES.has(id) else FighterVisual.POSES[id]


## The pose dictionary (every FighterVisual joint + root) of track `pose`
## at timeline `u`; missing joints come from `base` (idle). A held load
## keeps winding up and lets go waist first (StrikeMotion).
static func sample(pose: StringName, u: float, base: Dictionary) -> Dictionary:
	var w := StrikeMotion.windup_of(pose)
	if not w.is_empty() and u < float(w["contact"]):
		return StrikeMotion.sample_windup(w, u)
	return sample_keys(TRACKS[pose], u, base)


## Keys [t, pose, ease] (ascending t) sampled at `u` (StateTracks too).
## Every key is completed (FighterVisual.complete_pose) before blending, so
## joints a key sets that `base` lacks (an explicit ankle or chest) survive
## and the result is already complete. An &"idle" key is `base` itself: the
## character's own stance (CharacterDef.stance).
static func sample_keys(keys: Array, u: float, base: Dictionary) -> Dictionary:
	var full_base := FighterVisual.complete_pose(base)
	var i := 0
	while i < keys.size() and float(keys[i][0]) <= u:
		i += 1
	if i == 0:
		return _full(_key_pose(keys[0][1], full_base), full_base)
	if i >= keys.size():
		return _full(_key_pose(keys[-1][1], full_base), full_base)
	var a: Array = keys[i - 1]
	var b: Array = keys[i]
	var s := (u - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
	var k := ease(clampf(s, 0.0, 1.0), float(b[2]))
	var pa := _key_pose(a[1], full_base)
	var pb := _key_pose(b[1], full_base)
	var out := {}
	for j: StringName in full_base:
		out[j] = (pa.get(j, full_base[j]) as Vector3).lerp(pb.get(j, full_base[j]), k)
	return out


static func _key_pose(id: StringName, full_base: Dictionary) -> Dictionary:
	return full_base if id == &"idle" else FighterVisual.complete_pose(pose_of(id))


static func _full(p: Dictionary, base: Dictionary) -> Dictionary:
	var out := {}
	for j: StringName in base:
		out[j] = p.get(j, base[j])
	return out
