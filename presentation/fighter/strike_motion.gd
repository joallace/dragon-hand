class_name StrikeMotion
extends RefCounted
## What a strike's track (MoveTracks) leaves to the joints and to how the
## strike went (presentation only; numbers in Tuning.anim "Strikes"):
## - the wind-up keeps coiling: a track that holds one load pose plays it
##   from partly unwound to a little past the load, the waist first, then
##   the chest, the shoulders and the fists, and lets go in that order (all
##   of them reach the contact key together, on its frame);
## - a strike that connected stops on its target and rebounds a little; one
##   that hit nothing turns on past it and stumbles (it can be punished);
## - which way a blow travels, for the victim's recoil.

## Joint -> its place in the chain, waist to fist. A kicking leg's hip and
## knee count as a shoulder and an elbow; the other joints (planted legs,
## root, spin, tail) hold the load and follow the track's own curve.
const CHAIN := {
	&"torso": 0, &"chest": 1, &"head": 1, &"sh_l": 2, &"sh_r": 2,
	&"el_l": 3, &"el_r": 3, &"wr_l": 3, &"wr_r": 3,
}
const CHAIN_END := 3

## Strikes that carry on through what they hit (launchers, slams, sweeps).
const THROUGH: Array[StringName] = [
	&"uppercut", &"hammer", &"hammer_fist", &"fortress_fall",
	&"kick_low", &"duck_kick", &"pounce",
]
## Braced stances, not wind-ups: held still. The Emperor's blade too: coiling
## on swung it through every angle, and its angle says which dodge to use.
const BRACED: Array[StringName] = [
	&"absorbing_ward", &"blade_cut_right", &"blade_cut_left", &"blade_chop", &"blade_cleave", &"blade_level",
	&"blade_reap", &"blade_thrust", &"blade_fall",
]
## No follow-through of their own: a grab, and what only throws ki
## or a ring (the strike itself touches nobody: no hit, no whiff).
const NO_FOLLOW: Array[StringName] = [&"throw", &"ki_blast", &"beam", &"fault_line", &"judgement"]

## Which way each punch / kick travels at contact, in the attacker's space
## (x right, y up, z forward). Unlisted: straight ahead. The claw versions
## share it.
const BLOWS := {
	&"jab": Vector3(0.6, 0.0, 1.0), &"jab2": Vector3(-0.6, 0.0, 1.0),
	&"hook": Vector3(-1.0, 0.0, 0.4), &"heavy": Vector3(-0.7, 0.1, 1.0),
	&"finisher": Vector3(-0.5, -0.5, 1.0), &"kick_mid": Vector3(-1.0, 0.0, 0.4),
	&"smash_right": Vector3(1.0, 0.0, 0.3), &"smash_left": Vector3(-1.0, 0.0, 0.3),
	&"hammer": Vector3(0.0, -1.0, 0.4), &"uppercut": Vector3(0.0, 1.0, 0.4),
	&"kick_low": Vector3(-1.0, 0.0, 0.3), &"dash_punch": Vector3(-0.4, 0.0, 1.0),
	&"blade_cut_right": Vector3(-1.0, 0.0, 0.4), &"blade_cut_left": Vector3(1.0, 0.0, 0.4),
	&"blade_chop": Vector3(0.0, -1.0, 0.4), &"blade_level": Vector3(-1.0, 0.0, 0.3),
	&"blade_reap": Vector3(1.0, 0.0, 0.3), &"blade_cleave": Vector3(0.0, -1.0, 0.4),
	&"blade_fall": Vector3(0.0, -1.0, 0.4),
	&"gold_punch_l": Vector3(0.5, -0.4, 1.0), &"gold_punch_r": Vector3(-0.5, -0.4, 1.0),
	&"gold_straight": Vector3(-0.4, -0.3, 1.0),
}

## Follow-through timing on the track's timeline (MoveTracks.timeline_u):
## [starts, full, still full, gone].
const HIT_SPAN: Array[float] = [1.0, 1.0, 2.0, 2.5]
const REBOUND_SPAN: Array[float] = [1.1, 1.6]
const WHIFF_SPAN: Array[float] = [1.5, 2.1, 2.35, 2.9]

## Per track, worked out once: {} = plays as keyed.
static var _windups := {}
static var _follows := {}


## The kicking leg's joints in the chain of a contact pose, else {}.
static func _kick_chain(contact: StringName) -> Dictionary:
	var c: Array = MoveTracks.CONTACTS.get(contact, [])
	if c.is_empty() or not String(c[0]).begins_with("kn_"):
		return {}
	var knee := c[0] as StringName
	return {StringName(String(knee).replace("kn_", "hip_")): 2, knee: 3}


static func _full(id: StringName) -> Dictionary:
	var out := FighterVisual.rest_pose()
	out.merge(FighterVisual.complete_pose(MoveTracks.pose_of(id)), true)
	return out


## The wind-up of track `pose`: {hold, contact (u), ease, chain, start,
## load, deep, hit (full poses)}; {} if it doesn't open by holding a load.
static func windup_of(pose: StringName) -> Dictionary:
	if _windups.has(pose):
		return _windups[pose]
	var w := {}
	var keys: Array = MoveTracks.TRACKS[pose]
	if pose not in BRACED and keys.size() > 2 and keys[0][1] == keys[1][1] and is_zero_approx(keys[0][0]) \
			and float(keys[1][0]) < 1.0 and float(keys[2][0]) <= 1.0 and float(keys[2][2]) > 1.0 \
			and MoveTracks.KEY_POSES.has(keys[0][1]):
		var a := Tuning.anim
		var rest := FighterVisual.complete_pose(FighterVisual.NEUTRAL)
		var load_pose := _full(keys[0][1])
		var chain := CHAIN.duplicate()
		var kick := _kick_chain(keys[2][1])
		# (A leg folded under a deep crouch would unwind through the floor.)
		if (load_pose[FighterVisual.ROOT] as Vector3).y > -a.windup_crouch_depth:
			chain.merge(kick)
		var start := load_pose.duplicate()
		var deep := load_pose.duplicate()
		for j: StringName in chain:
			var from_rest := (load_pose[j] as Vector3) - (rest[j] as Vector3)
			start[j] = (load_pose[j] as Vector3) - from_rest * a.windup_unwound
			deep[j] = (load_pose[j] as Vector3) + (from_rest * a.windup_coil).limit_length(a.windup_coil_max_deg)
		w = {"hold": float(keys[1][0]), "contact": float(keys[2][0]), "ease": float(keys[2][2]),
			"chain": chain, "start": start, "deep": deep, "hit": _full(keys[2][1])}
	_windups[pose] = w
	return w


## Where a charge strike is drawn: its sim frame waits at `charge_u` while
## it charges, so track `pose` is wound all the way up by then.
static func charge_u(pose: StringName, u: float, charge_at: float) -> float:
	var w := windup_of(pose)
	if w.is_empty() or charge_at >= float(w["hold"]):
		return u
	var hold: float = w["hold"]
	return u / charge_at * hold if u < charge_at else maxf(u, hold)


## Full pose of wind-up `w` at `u` (before its contact).
static func sample_windup(w: Dictionary, u: float) -> Dictionary:
	var a := Tuning.anim
	var chain: Dictionary = w["chain"]
	var deep: Dictionary = w["deep"]
	var out := {}
	var hold: float = w["hold"]
	if u < hold:
		var start: Dictionary = w["start"]
		var k: Array[float] = []
		for link in CHAIN_END + 1:
			var late := a.windup_stagger * link / CHAIN_END
			k.append(ease(clampf((u / hold - late) / (1.0 - late), 0.0, 1.0), a.windup_ease))
		for j: StringName in deep:
			out[j] = (start[j] as Vector3).lerp(deep[j], k[chain[j]]) if chain.has(j) else deep[j]
		return out
	var hit: Dictionary = w["hit"]
	var s := clampf((u - hold) / maxf(float(w["contact"]) - hold, 0.0001), 0.0, 1.0)
	var e: float = w["ease"]
	var plain := ease(s, e)
	var go: Array[float] = []
	for link in CHAIN_END + 1:
		# Every link lands at s = 1; an earlier one is further along till then.
		go.append(ease(s, maxf(e * lerpf(a.strike_lead_ease, a.strike_last_ease, float(link) / CHAIN_END), 1.0)))
	for j: StringName in deep:
		out[j] = (deep[j] as Vector3).lerp(hit[j], go[chain[j]] if chain.has(j) else plain)
	return out


## Follow-through of track `pose`: {chain, load, hit, over (full poses),
## stops}; {} for one that has none (no single contact, in the air).
static func _follow_of(pose: StringName) -> Dictionary:
	if _follows.has(pose):
		return _follows[pose]
	var f := {}
	var keys: Array = MoveTracks.TRACKS[pose]
	if pose not in NO_FOLLOW and pose not in MoveTracks.AIRBORNE and not MoveTracks.spins(pose):
		for i in range(1, keys.size() - 1):
			if not is_equal_approx(keys[i][0], 1.0) or not MoveTracks.CONTACTS.has(keys[i][1]):
				continue
			var chain := CHAIN.duplicate()
			chain.merge(_kick_chain(keys[i][1]))
			f = {"chain": chain, "load": _full(keys[i - 1][1]), "hit": _full(keys[i][1]),
				"over": _full(keys[i + 1][1]), "limb": MoveTracks.CONTACTS[keys[i][1]][0],
				# A claw rakes on through (that is the slash).
				"stops": pose not in THROUGH and not String(pose).begins_with(MoveTracks.CLAW_PREFIX)}
			break
	_follows[pose] = f
	return f


static func _span(s: Array[float], u: float) -> float:
	return (1.0 if u >= s[1] else smoothstep(s[0], s[1], u)) * (1.0 - smoothstep(s[2], s[3], u))


## Changes `out` (the full pose of track `pose` at `u`) for how the strike
## went: `connected` (hit or blocked) or nothing touched so far; `heavy`
## whiffs stumble in full, light ones by whiff_light_scale.
static func follow_through(pose: StringName, u: float, out: Dictionary, connected: bool, heavy: bool) -> void:
	if u < 1.0:
		return
	var f := _follow_of(pose)
	if f.is_empty():
		return
	var a := Tuning.anim
	var hit: Dictionary = f["hit"]
	var from: Dictionary = f["load"]
	if connected:
		if not f["stops"]:
			return
		var w := _span(HIT_SPAN, u) * a.hit_stop_share
		var back := smoothstep(REBOUND_SPAN[0], REBOUND_SPAN[1], u) * a.hit_rebound
		for j: StringName in f["chain"]:
			var stopped := (hit[j] as Vector3) \
					+ (((from[j] as Vector3) - (hit[j] as Vector3)) * back).limit_length(a.hit_rebound_max_deg)
			out[j] = (out[j] as Vector3).lerp(stopped, w)
		return
	var w := _span(WHIFF_SPAN, u) * (1.0 if heavy else a.whiff_light_scale)
	if w <= 0.0:
		return
	var over: Dictionary = f["over"]
	for j: StringName in f["chain"]:
		out[j] = (out[j] as Vector3).lerp(over[j], w * a.whiff_linger)
	for j: StringName in [&"torso", &"chest"]:
		var on := (((hit[j] as Vector3) - (from[j] as Vector3)) * a.whiff_over_turn).limit_length(a.whiff_over_max_deg)
		out[j] = (out[j] as Vector3) + Vector3(0.0, on.y, 0.0) * w
	out[&"torso"] = (out[&"torso"] as Vector3) + Vector3(-a.whiff_lean_deg, 0.0, 0.0) * w
	out[&"head"] = (out[&"head"] as Vector3) + Vector3(a.whiff_lean_deg * a.whiff_head_level, 0.0, 0.0) * w
	if not String(f["limb"]).begins_with("kn_"):  # (a kick has one foot to stand on: it stays put)
		out[FighterVisual.ROOT] = (out[FighterVisual.ROOT] as Vector3) \
				+ Vector3(0.0, -a.whiff_dip, -a.whiff_stumble) * w
	# The arm that didn't strike is thrown out for balance.
	for side: Array in [[&"sh_l", &"el_l", -1.0], [&"sh_r", &"el_r", 1.0]]:
		if side[1] != f["limb"]:
			out[side[0]] = (out[side[0]] as Vector3) + Vector3(0.0, 0.0, a.whiff_arm_deg * (side[2] as float)) * w


## Which way a strike with `pose` travels (attacker space, unit: x right,
## y up, z forward).
static func blow_of(pose: StringName) -> Vector3:
	var id := StringName(String(pose).trim_prefix(MoveTracks.CLAW_PREFIX).trim_prefix(MoveTracks.AIR_PREFIX))
	return (BLOWS.get(id, Vector3.BACK) as Vector3).normalized()
