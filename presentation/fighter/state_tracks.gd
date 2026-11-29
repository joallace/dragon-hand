class_name StateTracks
extends RefCounted
## Keyframed non-attack states (presentation only): like MoveTracks, but on
## the state's own frame count. A track is keyed by the fighter's
## current_pose() (dodge kinds) or state name, runs over `frames` state
## frames (a FighterTuning property name, or an int), and its keys are
## [t, pose, ease] with t = 0..1 of that length (MoveTracks.sample, so
## the same ease conventions; poses from FighterVisual.POSES / KEY_POSES).
## Past t = 1 the last key holds (loops like the charge stay on it).
## States without a track use FighterVisual.pose_id_for as before.
## A state may also have one track per character, "<state>_<character id>"
## (the taunts); characters without one play the plain "<state>" track.

const E_IN := MoveTracks.EASE_IN
const E_OUT := MoveTracks.EASE_OUT
const E_IN_OUT := MoveTracks.EASE_IN_OUT
const LIN := MoveTracks.LINEAR

## States with per-character tracks (key_for only builds "<state>_<id>" for
## these: no per-frame string work for the others).
const PER_CHARACTER: Array[StringName] = [&"taunt"]

const TRACKS := {
	# Sways: drop under the blow fast, ride it, rise back into stance.
	&"sway_l": {"frames": &"sway_total_frames", "keys": [
		[0.0, &"sway_l_dip", E_OUT], [0.3, &"sway_l_dip", LIN], [0.6, &"sway_l", E_IN_OUT],
		[0.8, &"sway_l", LIN], [1.0, &"idle", E_IN_OUT],
	]},
	&"sway_r": {"frames": &"sway_total_frames", "keys": [
		[0.0, &"sway_r_dip", E_OUT], [0.3, &"sway_r_dip", LIN], [0.6, &"sway_r", E_IN_OUT],
		[0.8, &"sway_r", LIN], [1.0, &"idle", E_IN_OUT],
	]},
	# Backflip: crouch and push off, tuck through the (procedural) spin, land
	# in a crouch, stand.
	&"backflip": {"frames": &"backflip_total_frames", "keys": [
		[0.0, &"backflip_load", E_OUT], [0.08, &"backflip_load", LIN], [0.2, &"backflip", E_IN],
		[0.62, &"backflip", LIN], [0.76, &"backflip_land", E_OUT], [0.88, &"backflip_land", LIN],
		[1.0, &"idle", E_IN_OUT],
	]},
	# Ki charge: gather in over the wind-up, then burst into the power-up.
	&"charge": {"frames": &"charge_windup_frames", "keys": [
		[0.0, &"charge_gather", E_OUT], [0.6, &"charge_gather", LIN], [1.0, &"charge", E_IN],
	]},
	# Taunts, one per character, over the taunt's length (~1.7 s). Readable at
	# full speed: every change takes >= 6 frames and each pose holds; strikes
	# (slaps, pounds, the knuckle push, the slit) arrive accelerating (E_IN)
	# and hold on the hit, so they land with weight. The ki is paid on the last
	# frame: each ends held on its flourish, then the springs ease to stance.
	# Brawler, and any character without its own: "come on" twice, a knuckle
	# crack, a neck roll.
	&"taunt": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.1, &"taunt", E_OUT], [0.16, &"taunt", LIN],
		[0.24, &"taunt_beckon", E_IN_OUT], [0.28, &"taunt_beckon", LIN],
		[0.35, &"taunt", E_IN_OUT], [0.38, &"taunt", LIN],
		[0.46, &"taunt_beckon", E_IN_OUT], [0.5, &"taunt_beckon", LIN], [0.57, &"taunt", E_IN_OUT],
		[0.66, &"taunt_crack", E_IN_OUT], [0.71, &"taunt_crack", LIN],
		[0.75, &"taunt_crack_push", E_IN], [0.8, &"taunt_crack_push", LIN], [0.86, &"taunt_crack", E_OUT],
		[0.94, &"taunt_neck_roll", E_IN_OUT], [1.0, &"taunt_neck_roll", LIN],
	]},
	# Titan: slow and heavy. Arms folded, looking down at the opponent; a
	# scoff away, then a thumb drawn across the throat.
	&"taunt_titan": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.16, &"taunt_titan_cross", E_IN_OUT], [0.34, &"taunt_titan_cross", LIN],
		[0.44, &"taunt_titan_scoff", E_IN_OUT], [0.58, &"taunt_titan_scoff", LIN],
		[0.7, &"taunt_titan_slit_load", E_IN_OUT], [0.76, &"taunt_titan_slit_load", LIN],
		[0.81, &"taunt_titan_slit", E_IN], [1.0, &"taunt_titan_slit", LIN],
	]},
	# Bulk: two belly slaps, four chest pounds, a double-biceps roar.
	&"taunt_bulk": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.08, &"taunt_bulk_wide", E_OUT], [0.12, &"taunt_bulk_wide", LIN],
		[0.17, &"taunt_bulk_slap", E_IN], [0.21, &"taunt_bulk_slap", LIN],
		[0.28, &"taunt_bulk_wide", E_OUT], [0.31, &"taunt_bulk_wide", LIN],
		[0.36, &"taunt_bulk_slap", E_IN], [0.4, &"taunt_bulk_slap", LIN], [0.47, &"taunt_bulk_wide", E_OUT],
		[0.53, &"taunt_bulk_pound_l", E_IN], [0.57, &"taunt_bulk_pound_l", LIN],
		[0.62, &"taunt_bulk_pound_r", E_IN], [0.66, &"taunt_bulk_pound_r", LIN],
		[0.71, &"taunt_bulk_pound_l", E_IN], [0.74, &"taunt_bulk_pound_l", LIN],
		[0.79, &"taunt_bulk_pound_r", E_IN], [0.82, &"taunt_bulk_pound_r", LIN],
		[0.89, &"taunt_bulk_roar", E_OUT], [1.0, &"taunt_bulk_roar", LIN],
	]},
	# Sprite: two bunny hops, a hands-behind-the-head sway, a point.
	&"taunt_sprite": {"frames": &"taunt_frames", "keys": [
		[0.0, &"idle", LIN], [0.06, &"taunt_sprite_load", E_OUT], [0.09, &"taunt_sprite_load", LIN],
		[0.15, &"taunt_sprite_hop", E_OUT], [0.21, &"taunt_sprite_load", E_IN], [0.25, &"taunt_sprite_load", LIN],
		[0.31, &"taunt_sprite_hop", E_OUT], [0.37, &"taunt_sprite_load", E_IN], [0.41, &"taunt_sprite_load", LIN],
		[0.5, &"taunt_sprite_lounge_l", E_IN_OUT], [0.57, &"taunt_sprite_lounge_l", LIN],
		[0.66, &"taunt_sprite_lounge_r", E_IN_OUT], [0.72, &"taunt_sprite_lounge_r", LIN],
		[0.8, &"taunt_sprite_lounge_l", E_IN_OUT], [0.83, &"taunt_sprite_lounge_l", LIN],
		[0.88, &"taunt_sprite_point", E_OUT], [1.0, &"taunt_sprite_point", LIN],
	]},
}


## The track key for a fighter's current state, or &"" when it has none.
## Only a grounded dodge plays a dodge track: an air tech also reports the
## backflip pose, but starts in the air and lasts until it lands.
## `character` (CharacterDef.id) plays its own "<state>_<id>" track if any.
static func key_for(state_name: StringName, pose: StringName,
		dodge_kind: Fighter.DodgeKind = Fighter.DodgeKind.DODGE, character: StringName = &"") -> StringName:
	if state_name == &"dodge":
		return pose if dodge_kind == Fighter.DodgeKind.DODGE and TRACKS.has(pose) else &""
	if character != &"" and state_name in PER_CHARACTER:
		var own := StringName("%s_%s" % [state_name, character])
		if TRACKS.has(own):
			return own
	if TRACKS.has(state_name):
		return state_name
	return &""


## Every taunt track: the plain one and each character's own.
static func taunt_tracks() -> Array[StringName]:
	var out: Array[StringName] = []
	for key: StringName in TRACKS:
		if key == &"taunt" or String(key).begins_with("taunt_"):
			out.append(key)
	return out


## Poses keyed by the taunt tracks (idle aside); `grounded_only` leaves out
## FighterVisual.TAUNT_AIRBORNE (floor tests).
static func taunt_poses(grounded_only := false) -> Array[StringName]:
	var out: Array[StringName] = []
	for key in taunt_tracks():
		for k: Array in TRACKS[key]["keys"]:
			var p: StringName = k[1]
			if p == &"idle" or p in out or (grounded_only and p in FighterVisual.TAUNT_AIRBORNE):
				continue
			out.append(p)
	return out


## Length in frames of `key`'s track for `tuning`.
static func frames_of(key: StringName, tuning: FighterTuning) -> int:
	var f: Variant = TRACKS[key]["frames"]
	if f is int:
		return maxi(f, 1)
	return maxi(int(tuning.get(f)) if tuning != null else 1, 1)


## Pose dictionary of `key` at state frame `frame` (fractional ok).
static func sample(key: StringName, frame: float, tuning: FighterTuning, base: Dictionary) -> Dictionary:
	var t := clampf(frame / frames_of(key, tuning), 0.0, 1.0)
	return MoveTracks.sample_keys(TRACKS[key]["keys"], t, base)
