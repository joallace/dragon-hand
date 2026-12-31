class_name DodgeFlight
extends RefCounted
## How the drawn body moves through a dodge, over its StateTracks poses
## (presentation only; feel in Tuning.anim "Dodges"). The sim carries a
## dodging fighter at one speed from its first frame (Fighter._tick_dodge:
## FighterTuning backflip_distance over backflip_move_frames, sway_distance
## over sway_move_frames); drawn that way a backflip slides back while it
## crouches and turns like a wheel, a sway glides. So the drawn body keeps
## its own timing and meets the sim where its travel ends: FighterVisual
## draws it `drawn_scale` (its travel share over the sim's) of the way the
## sim has carried it since the dodge began, so a dodge stopped short (a
## wall, the ring's edge) is drawn short too, and the two agree once the
## sim's travel is over.
##
## A track's "flight" names one of these (StateTracks.flight_of):
## - BACKFLIP, by state frame (the poses come from its track):
##   crouch: on the floor, holding its ground, until backflip_takeoff_frame,
##   the hips driving back over the last backflip_push_frames;
##   flight: off the floor until touchdown (backflip_move_frames), the hips
##   on a gravity arc (up fast, a hang at the top, a hard drop), the body
##   turning over the hips: slow off the floor, fastest tucked (upside down
##   backflip_spin_half of the way), slowing to a stop as it opens for the
##   landing;
##   landing: on its feet at touchdown, the travel sliding on a little
##   (backflip_skid_frames) as the knees take it (FighterVisual kicks the
##   springs: the Landing dip).
## - AIR_FLIP (an air tech), over backflip_move_frames, which the visual
##   stretches over the real fall: the backflip's turn and lift without its
##   crouch, from leaning back as it falls (the launched pose's tilt) to
##   upright at the landing, on top of the sim's own height; it travels as
##   the sim does.
## - SWAY_L / SWAY_R: no turn or lift; the travel keeps the sim's speed,
##   then eases into the stop around the sim's dead one (sway_skid_frames).

const BACKFLIP := &"backflip"
const AIR_FLIP := &"air_flip"
const SWAY_L := &"sway_l"
const SWAY_R := &"sway_r"


## Flight `kind` at state frame `frame` (fractional) for `tuning`: x = turn
## over the hips (deg, + = backward), y = hips' lift (m, before the body's
## scale), z = share of the dodge's distance travelled (0 .. 1). Zero for
## an unknown kind.
static func sample(kind: StringName, frame: float, tuning: FighterTuning) -> Vector3:
	match kind:
		BACKFLIP:
			return backflip(frame, tuning)
		AIR_FLIP:
			return air_flip(sim_share(kind, frame, tuning))
		SWAY_L, SWAY_R:
			return Vector3(0.0, 0.0, sway_travel(frame, tuning))
	return Vector3.ZERO


## Share of `kind`'s distance the sim has carried the body at (smoothed)
## state frame `frame`: one speed from frame 0 to the dodge's move frames
## (Fighter._tick_dodge; drawn a tick late, so frame f - 1 + blend).
static func sim_share(kind: StringName, frame: float, tuning: FighterTuning) -> float:
	var frames := 1
	match kind:
		BACKFLIP, AIR_FLIP:
			frames = tuning.backflip_move_frames
		SWAY_L, SWAY_R:
			frames = tuning.sway_move_frames
	return clampf(frame / float(maxi(frames, 1)), 0.0, 1.0)


## Share of the lying pose a get-up roll playing `kind` still has in it at
## `frame`: a backflip rises out of it through the crouch (upright halfway
## into the push, so the legs drive off the floor), a sway into its lunge.
static func lean_share(kind: StringName, frame: float) -> float:
	var a := Tuning.anim
	match kind:
		BACKFLIP:
			var up := maxf(a.backflip_takeoff_frame - a.backflip_push_frames * 0.5, 1.0)
			return 1.0 - smoothstep(0.0, up, frame)
		SWAY_L, SWAY_R:
			return 1.0 - smoothstep(0.0, maxf(a.sway_rise_frames, 1.0), frame)
	return 0.0


## Where the sim carries the body over `kind`'s whole travel, from a
## fighter facing `basis` (world, m; Fighter._tick_dodge: straight back, or
## sideways; a sway's orbit round the target is near enough straight).
static func sim_travel(kind: StringName, tuning: FighterTuning, basis: Basis) -> Vector3:
	match kind:
		BACKFLIP:
			return basis.z.normalized() * tuning.backflip_distance
		SWAY_L:
			return -basis.x.normalized() * tuning.sway_distance
		SWAY_R:
			return basis.x.normalized() * tuning.sway_distance
	return Vector3.ZERO


## How much of the sim's travel so far (from the dodge's start) to draw:
## the drawn share over the sim's share, 0 before the sim moves, 1 once
## both are done. Never over 1 (the curves never lead the sim): a body
## drawn ahead would cross where a travel held up (the ring's edge, a
## body) stopped.
static func drawn_scale(drawn: float, sim: float) -> float:
	if sim <= 0.0:
		return 0.0
	return minf(drawn / sim, 1.0)


## The backflip at state frame `frame` for `tuning` (see sample).
static func backflip(frame: float, tuning: FighterTuning) -> Vector3:
	var a := Tuning.anim
	var land := float(maxi(tuning.backflip_move_frames, 1))
	var t0 := clampf(a.backflip_takeoff_frame, 0.0, land - 1.0)
	var u := clampf((frame - t0) / (land - t0), 0.0, 1.0)
	return Vector3(360.0 * spin_share(u), a.backflip_height * lift_share(u),
		backflip_travel(frame, t0, land))


## The air tech's flip `u` (0..1) of the way through the fall (see sample).
static func air_flip(u: float) -> Vector3:
	var tilt: float = FighterVisual.POSES[&"launched"][&"spin"].x
	return Vector3(lerpf(tilt, 360.0, spin_share(u)), Tuning.anim.backflip_height * lift_share(u), u)


## Turn done (0..1) `u` of the way through the flight: an ease in to
## halfway round at backflip_spin_half, then out, speeds matched there (the
## tuck spins fastest), slowing to a stop at touchdown.
static func spin_share(u: float) -> float:
	var a := Tuning.anim
	var half := a.backflip_spin_half
	var p := a.backflip_spin_ease
	if u <= 0.0:
		return 0.0
	if u >= 1.0:
		return 1.0
	if u <= half:
		return 0.5 * pow(u / half, p)
	var q := maxf(p * (1.0 - half) / half, 1.0)
	return 0.5 + 0.5 * (1.0 - pow(1.0 - (u - half) / (1.0 - half), q))


## Hips' lift (share of backflip_height) `u` of the way through the
## flight: two gravity half-arcs meeting at the apex (backflip_apex_share),
## at rest on the floor at both ends.
static func lift_share(u: float) -> float:
	var apex := Tuning.anim.backflip_apex_share
	if u <= 0.0 or u >= 1.0:
		return 0.0
	if u < apex:
		var x := 1.0 - u / apex
		return 1.0 - x * x
	var y := (u - apex) / (1.0 - apex)
	return 1.0 - y * y


## Share of the backflip's distance drawn travelled at `frame`: still in
## the crouch, the speed building over the push, one speed in the air
## (takeoff `t0` .. touchdown `land`), easing off over the skid.
static func backflip_travel(frame: float, t0: float, land: float) -> float:
	var a := Tuning.anim
	var push := clampf(a.backflip_push_frames, 0.0, t0)
	var skid := maxf(a.backflip_skid_frames, 0.0)
	var air := land - t0
	var v := 1.0 / (push * 0.5 + air + skid * 0.5)  # share per frame in the air
	var start := t0 - push
	if frame <= start:
		return 0.0
	if frame < t0:
		var d := frame - start
		return v * d * d / (2.0 * push)
	if frame < land:
		return v * (push * 0.5 + frame - t0)
	if frame < land + skid:
		var d := frame - land
		return v * (push * 0.5 + air + d - d * d / (2.0 * skid))
	return 1.0


## How fast the hips come down at touchdown (m/s, before the body's
## scale): the landing's FighterVisual.land_scale.
static func backflip_fall_speed(tuning: FighterTuning) -> float:
	var a := Tuning.anim
	var land := float(maxi(tuning.backflip_move_frames, 1))
	var t0 := clampf(a.backflip_takeoff_frame, 0.0, land - 1.0)
	var flight := (land - t0) / float(Tuning.match_rules.tick_rate)
	return 2.0 * a.backflip_height / (1.0 - a.backflip_apex_share) / flight


## Share of a sway's distance drawn travelled at `frame`: the sim's (full
## speed at once) until sway_skid_frames before its stop (sway_move_frames),
## then easing off at an even rate, at rest that long after it.
static func sway_travel(frame: float, tuning: FighterTuning) -> float:
	var m := float(maxi(tuning.sway_move_frames, 1))
	var skid := clampf(Tuning.anim.sway_skid_frames, 0.0, m)
	var from := m - skid
	if frame <= from:
		return maxf(frame, 0.0) / m
	if frame >= m + skid:
		return 1.0
	var d := frame - from
	return (from + d - d * d / (4.0 * skid)) / m
