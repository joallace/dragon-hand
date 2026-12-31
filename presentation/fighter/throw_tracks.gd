class_name ThrowTracks
extends RefCounted
## The thrower's poses along each ThrowPath: keys [u, pose, ease] over the
## path's own 0..1 (what the victim is carried by), then 1..2 through the
## recovery after the release. The hands are put on the victim afterwards
## (FighterVisual._grip_victim), so the arms here only matter once it is gone.
## Poses: FighterVisual.POSES. (On this rig torso / head +X tilts BACK.)

const _IN := MoveTracks.EASE_IN
const _OUT := MoveTracks.EASE_OUT
const _IO := MoveTracks.EASE_IN_OUT

const TRACKS := {
	ThrowPath.HURL: [
		[0.0, &"throw_hold", _IO], [0.2, &"throw_dip", _OUT], [0.62, &"throw_press", _IO],
		[1.0, &"throw_fling", _IN], [1.45, &"throw_fling", _OUT], [2.0, &"idle", _IO],
	],
	ThrowPath.SUPLEX: [
		[0.0, &"throw_hold", _IO], [0.2, &"throw_dip", _OUT], [0.55, &"throw_press", _IO],
		[1.0, &"throw_bridge", _IN], [1.45, &"throw_bridge", _OUT], [2.0, &"idle", _IO],
	],
	ThrowPath.SLAM: [
		[0.0, &"throw_hold", _IO], [0.2, &"throw_dip", _OUT], [0.48, &"throw_press", _IO],
		[0.62, &"throw_press", _IO], [1.0, &"throw_slam", _IN], [1.5, &"throw_slam", _OUT], [2.0, &"idle", _IO],
	],
	ThrowPath.WHIP: [
		[0.0, &"throw_bridge", _IO], [0.55, &"throw_press", _IO], [1.0, &"throw_slam", _IN],
		[2.0, &"idle", _IO],
	],
	ThrowPath.PILEDRIVER: [
		[0.0, &"throw_slam", _IO], [0.35, &"throw_dip", _IO], [0.65, &"throw_upend", _OUT],
		[0.8, &"throw_upend", _IO], [1.0, &"throw_drop", _IN], [1.5, &"throw_drop", _OUT], [2.0, &"idle", _IO],
	],
	ThrowPath.POWERBOMB: [
		[0.0, &"throw_press", _IO], [0.52, &"throw_press", _IO], [1.0, &"throw_slam", _IN],
		[1.5, &"throw_slam", _OUT], [2.0, &"idle", _IO],
	],
	ThrowPath.CARRY: [
		[0.0, &"throw_dip", _IO], [1.0, &"throw_haul", _OUT], [1.2, &"throw_slam", _OUT],
		[1.5, &"throw_slam", _OUT], [2.0, &"idle", _IO],
	],
	ThrowPath.ARMLOCK: [
		[0.0, &"throw_hold", _IO], [1.0, &"throw_armlock", _OUT], [1.2, &"throw_fling", _OUT],
		[1.5, &"throw_fling", _OUT], [2.0, &"idle", _IO],
	],
	ThrowPath.SWING: [
		[0.0, &"throw_dip", _IO], [1.0, &"throw_swing", _OUT], [1.2, &"throw_fling", _OUT],
		[1.5, &"throw_fling", _OUT], [2.0, &"idle", _IO],
	],
}


static func has(path: StringName) -> bool:
	return TRACKS.has(path)


static func sample(path: StringName, u: float, base: Dictionary) -> Dictionary:
	return MoveTracks.sample_keys(TRACKS[path], u, base)
