class_name CrowdPoses
extends RefCounted
## Poses of a story fighter watching from outside the ring (StorySpectators;
## docs/SPEC_story.md §6.1), named "crowd_*" and found through
## MoveTracks.pose_of; StateTracks holds their tracks. Every one names all
## its limbs: nothing falls back on the fighting stance.
##
## Seated ones (SEATED) have the hips SEAT_ROOT down; the real seat's height
## replaces it (FighterVisual.preview_seat_height), as seats don't
## scale with the body. "crowd_up*" are on their feet in front of the seat.

## The seated poses' root height (body space).
const SEAT_ROOT := -0.4

const _SIT_LEGS := {
	&"hip_l": Vector3(82, 0, -9), &"kn_l": Vector3(-84, 0, 0),
	&"hip_r": Vector3(82, 0, 9), &"kn_r": Vector3(-80, 0, 0), &"root": Vector3(0, SEAT_ROOT, 0)}
const _STAND_LEGS := {
	&"hip_l": Vector3(3, 0, -8), &"kn_l": Vector3(-4, 0, 0),
	&"hip_r": Vector3(10, 0, 9), &"kn_r": Vector3(-18, 0, 0), &"root": Vector3(0, -0.03, 0)}
const _HOP_LEGS := {
	&"hip_l": Vector3(14, 0, -8), &"kn_l": Vector3(-34, 0, 0),
	&"hip_r": Vector3(8, 0, 8), &"kn_r": Vector3(-40, 0, 0), &"root": Vector3(0, 0.16, 0)}
## Up from the chair: the feet stay where they were, the hips come over them.
const _UP := Vector3(0, 0, -0.25)

## Upper bodies: seated and standing poses share them.
const _FISTS_UP := {
	&"torso": Vector3(6, 0, 0), &"head": Vector3(10, 0, 0),
	&"sh_l": Vector3(158, 0, -18), &"el_l": Vector3(22, 0, 0),
	&"sh_r": Vector3(162, 0, 18), &"el_r": Vector3(18, 0, 0)}
const _FISTS_LOW := {
	&"torso": Vector3(-6, 0, 0), &"head": Vector3(8, 0, 0),
	&"sh_l": Vector3(88, 0, -26), &"el_l": Vector3(112, 0, 0),
	&"sh_r": Vector3(92, 0, 26), &"el_r": Vector3(108, 0, 0)}
const _PUMP_LOAD := {
	&"torso": Vector3(-4, -10, 0), &"head": Vector3(4, 8, 0),
	&"sh_l": Vector3(20, 0, -14), &"el_l": Vector3(70, 0, 0),
	&"sh_r": Vector3(60, 0, 24), &"el_r": Vector3(128, 0, 0)}
const _PUMP := {
	&"torso": Vector3(-8, 12, 0), &"head": Vector3(8, -8, 0),
	&"sh_l": Vector3(20, 0, -14), &"el_l": Vector3(70, 0, 0),
	&"sh_r": Vector3(166, 0, 10), &"el_r": Vector3(12, 0, 0)}
const _CLAP_OPEN := {
	&"torso": Vector3(-6, 0, 0), &"head": Vector3(4, 0, 0),
	&"sh_l": Vector3(52, 8, -10), &"el_l": Vector3(78, 0, 0),
	&"sh_r": Vector3(52, -8, 10), &"el_r": Vector3(78, 0, 0)}
const _CLAP_SHUT := {
	&"torso": Vector3(-6, 0, 0), &"head": Vector3(4, 0, 0),
	&"sh_l": Vector3(52, -26, -6), &"el_l": Vector3(78, 0, 0),
	&"sh_r": Vector3(52, 26, 6), &"el_r": Vector3(78, 0, 0)}
## Hands to the head, leaning away from what it saw...
const _GROAN := {
	&"torso": Vector3(12, 0, 0), &"head": Vector3(14, 0, 0),
	&"sh_l": Vector3(112, 0, -42), &"el_l": Vector3(138, 0, 0),
	&"sh_r": Vector3(112, 0, 42), &"el_r": Vector3(138, 0, 0)}
## ...then dropped, the head shaken.
const _SLUMP := {
	&"torso": Vector3(-24, 0, 0), &"head": Vector3(-18, 16, 0),
	&"sh_l": Vector3(28, 0, -8), &"el_l": Vector3(42, 0, 0),
	&"sh_r": Vector3(28, 0, 8), &"el_r": Vector3(42, 0, 0)}

static var POSES := {
	# Leaning back, hands on the thighs (not every seat has armrests).
	&"crowd_sit": _join(_SIT_LEGS, {
		&"torso": Vector3(5, 0, 0), &"head": Vector3(-2, 0, 0),
		&"sh_l": Vector3(22, 0, -12), &"el_l": Vector3(42, 0, 0),
		&"sh_r": Vector3(22, 0, 12), &"el_r": Vector3(42, 0, 0)}),
	# Forward over the knees, wanting to see.
	&"crowd_sit_lean": _join(_SIT_LEGS, {
		&"torso": Vector3(-34, 0, 0), &"head": Vector3(24, 0, 0),
		&"sh_l": Vector3(44, -12, -8), &"el_l": Vector3(66, 0, 0),
		&"sh_r": Vector3(44, 12, 8), &"el_r": Vector3(66, 0, 0)}),
	&"crowd_sit_clap_open": _join(_SIT_LEGS, _CLAP_OPEN),
	&"crowd_sit_clap_shut": _join(_SIT_LEGS, _CLAP_SHUT),
	&"crowd_sit_pump_load": _join(_SIT_LEGS, _PUMP_LOAD),
	&"crowd_sit_pump": _join(_SIT_LEGS, _PUMP),
	&"crowd_sit_groan": _join(_SIT_LEGS, _GROAN),
	&"crowd_sit_slump": _join(_SIT_LEGS, _SLUMP),
	# Out of the chair, both fists in the air, hopping.
	&"crowd_up_low": _join(_STAND_LEGS, _FISTS_LOW, _UP),
	&"crowd_up": _join(_STAND_LEGS, _FISTS_UP, _UP),
	&"crowd_up_hop": _join(_HOP_LEGS, _FISTS_UP, _UP),
	# At the rope, weight on one leg, arms loose: not a fighting stance.
	&"crowd_stand": _join(_STAND_LEGS, {
		&"torso": Vector3(3, 0, 0), &"head": Vector3(0, 0, 0),
		&"sh_l": Vector3(-4, 0, -14), &"el_l": Vector3(20, 0, 0),
		&"sh_r": Vector3(4, 0, 14), &"el_r": Vector3(26, 0, 0)}),
	&"crowd_stand_clap_open": _join(_STAND_LEGS, _CLAP_OPEN),
	&"crowd_stand_clap_shut": _join(_STAND_LEGS, _CLAP_SHUT),
	&"crowd_stand_low": _join(_STAND_LEGS, _FISTS_LOW),
	&"crowd_stand_up": _join(_STAND_LEGS, _FISTS_UP),
	&"crowd_stand_hop": _join(_HOP_LEGS, _FISTS_UP),
	&"crowd_stand_groan": _join(_STAND_LEGS, _GROAN),
	&"crowd_stand_slump": _join(_STAND_LEGS, _SLUMP),
}
## On the chair (its hips and legs stay put: only the head breathes).
const SEATED: Array[StringName] = [&"crowd_sit", &"crowd_sit_lean", &"crowd_sit_clap_open",
		&"crowd_sit_clap_shut", &"crowd_sit_pump_load", &"crowd_sit_pump", &"crowd_sit_groan", &"crowd_sit_slump"]
## Off the floor (no floor check).
const AIRBORNE: Array[StringName] = [&"crowd_up_hop", &"crowd_stand_hop"]


## How seated `pose` is: 1 on the chair, 0 on its feet, between them while a
## track gets up or sits down.
static func seated_share(pose: Dictionary) -> float:
	return clampf((pose[&"root"] as Vector3).y / SEAT_ROOT, 0.0, 1.0)


static func _join(legs: Dictionary, upper: Dictionary, shift := Vector3.ZERO) -> Dictionary:
	var out := legs.merged(upper)
	out[&"root"] = (legs[&"root"] as Vector3) + shift
	return out
