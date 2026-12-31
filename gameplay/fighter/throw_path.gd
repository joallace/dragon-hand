class_name ThrowPath
extends RefCounted
## The way a thrower carries its victim: where the held body is, and how far
## it is tipped, over a throw's heave (FighterTuning.throw_heave_frames) or a
## hold. Sim code: Fighter places the victim by it, so nothing jumps when the
## throw's hit lands; FighterVisual reads the same sample for the body's turn
## and ThrowTracks poses the thrower over the same `u`. Plain arithmetic only.
##
## Keys: [u, forward, lift, turn], joined by a smooth curve.
## - forward: along the thrower's facing, 1 = arm's length (the hold
##   distance), negative = behind it.
## - lift: how high, 1 = the thrower's own drawn height; the hips turn in
##   place. Below 0 the feet stay on the floor for the sim and the body is
##   drawn that many meters lower (lying: LYING).
## - turn: degrees over the hips, + = tipped onto its back (its head away from
##   a thrower it faces), - = head first over the thrower.

## Drawn drop (m) and turn of a body flat on its back (the knockdown pose's).
const LYING := -0.66
const FLAT := 88.0

const HURL := &"hurl"  # up overhead, then thrown forward
const SUPLEX := &"suplex"  # over the head and down behind (back throws)
const SLAM := &"slam"  # up overhead, then flat onto the floor ahead
const WHIP := &"whip"  # off the floor behind, over the head, flat ahead
const PILEDRIVER := &"piledriver"  # upended off the floor, dropped on its head
const POWERBOMB := &"powerbomb"  # snatched out of the air, slammed ahead
const CARRY := &"carry"  # held flat overhead on the run
const ARMLOCK := &"armlock"  # wrenched forward, doubled over
const SWING := &"swing"  # by the ankles, the body straight out

const KEYS := {
	HURL: [
		[0.0, 1.0, 0.0, 0.0], [0.4, 0.45, 0.42, 48.0], [0.68, -0.12, 0.62, 84.0],
		[1.0, 0.95, 0.38, 80.0],
	],
	SUPLEX: [
		[0.0, 1.0, 0.0, 0.0], [0.22, 0.72, 0.08, -10.0], [0.55, 0.12, 0.6, -88.0],
		[0.8, -0.75, 0.34, -165.0], [1.0, -1.0, 0.0, -215.0],
	],
	SLAM: [
		[0.0, 1.0, 0.0, 0.0], [0.3, 0.45, 0.42, 48.0], [0.5, 0.0, 0.62, 76.0],
		[0.62, 0.15, 0.58, 80.0], [1.0, 1.05, LYING, FLAT],
	],
	WHIP: [
		[0.0, -1.0, 0.0, -215.0], [0.2, -0.95, 0.06, -200.0], [0.5, -0.15, 0.62, -95.0],
		[0.68, 0.45, 0.6, -20.0], [1.0, 1.1, LYING, FLAT],
	],
	PILEDRIVER: [
		[0.0, 1.1, LYING, FLAT], [0.35, 0.62, 0.3, 172.0], [0.62, 0.55, 0.42, 180.0],
		[0.8, 0.55, 0.44, 180.0], [1.0, 0.55, 0.0, 180.0],
	],
	POWERBOMB: [
		[0.0, 0.6, 0.55, 10.0], [0.35, 0.1, 0.66, 56.0], [0.52, 0.2, 0.62, 72.0],
		[1.0, 1.05, LYING, FLAT],
	],
	CARRY: [[0.0, 1.0, 0.0, 0.0], [1.0, 0.1, 0.6, 84.0]],
	ARMLOCK: [[0.0, 1.0, 0.0, 0.0], [1.0, 0.82, 0.0, -40.0]],
	SWING: [[0.0, 1.0, 0.0, 0.0], [1.0, 1.0, 0.12, 84.0]],
}


## `path` at `u` (0..1): x = forward, y = lift, z = turn. Standing at arm's
## length for an unknown path.
static func sample(path: StringName, u: float) -> Vector3:
	if not KEYS.has(path):
		return Vector3(1.0, 0.0, 0.0)
	var keys: Array = KEYS[path]
	var last := keys.size() - 1
	if u <= 0.0:
		return _point(keys, 0)
	if u >= 1.0:
		return _point(keys, last)
	var i := 0
	while i < last - 1 and float(keys[i + 1][0]) <= u:
		i += 1
	var span := float(keys[i + 1][0]) - float(keys[i][0])
	var t := (u - float(keys[i][0])) / span
	var a := _point(keys, i)
	var b := _point(keys, i + 1)
	# Cubic Hermite: at rest at the start, through the inner keys at the slope
	# between their neighbours, leaving the last one at speed.
	var va := Vector3.ZERO if i == 0 else _slope(keys, i - 1, i + 1) * span
	var vb := (b - a if i + 1 == last else _slope(keys, i, i + 2) * span)
	var t2 := t * t
	var t3 := t2 * t
	return a * (2.0 * t3 - 3.0 * t2 + 1.0) + va * (t3 - 2.0 * t2 + t) \
			+ b * (3.0 * t2 - 2.0 * t3) + vb * (t3 - t2)


static func _point(keys: Array, i: int) -> Vector3:
	return Vector3(keys[i][1], keys[i][2], keys[i][3])


static func _slope(keys: Array, i: int, j: int) -> Vector3:
	return (_point(keys, j) - _point(keys, i)) / (float(keys[j][0]) - float(keys[i][0]))
