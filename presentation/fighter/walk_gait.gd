class_name WalkGait
extends RefCounted
## The walk cycle FighterVisual plays (presentation only, never read by the
## sim). The feet step where the drawn body actually goes: the cycle (two
## steps) advances with the distance the body travels over the cycle's length
## (GaitStyle step lengths at this speed and direction; the steps are laid
## out along the stride axis, the smoothed direction of travel), so the
## footfalls keep up with any speed, stick tilt, turn or character and a
## planted foot never slides. Turning, the axis lags the travel: a swing
## keeps re-aiming while its landing spot is far off (less and less as it
## comes down, so it never sweeps the floor), and a planted foot the body has
## left too far behind lifts off early (a catch step), so the legs never
## splay (Tuning.anim walk_aim_slack, walk_max_reach). Walking round a curve
## (circling), the landing spots are laid along the curve the travel bends,
## and the side walk's narrow crossover stance stays for a straight strafe,
## so the feet stay under the body instead of gliding round a wider circle
## (walk_curve_*, walk_turn_stance_deg).
##
## A planted foot's spot stays put on the ground (carried back and turned
## against the body's own motion every frame) while the body passes over it,
## the boot rolling heel to toe; lifting off, the foot swings to the spot the
## gait wants next on an arc eased to a standstill at both ends.
## FighterVisual puts the ankles there with leg IK (foot()); body_overlay()
## bobs, sways, twists and leans the body and swings the arms with the steps.
##
## The left foot lands at phase 0, the right one half a cycle later: the feet
## alternate in every direction. Sideways that makes a crossover step: the
## stance narrows (GaitStyle.side_stance_width), so the trailing foot swings
## past the planted leading one and lands crossed over it, then the leading
## foot uncrosses out again. The trailing (crossing) foot walks a boot length
## + Tuning.anim.side_step_gap ahead of the other, so the boots pass without
## touching, and the pelvis turns with the crossing; backing away at an angle
## it crosses behind the other instead (_crossing), or the legs would go
## through each other. Walking while the body turns, steps land turned and
## placed ahead for the turn and get shorter in a sharp one
## (walk_turn_lead_max_deg, walk_stance_turn_max_deg), so the knees aren't
## wrung by planted boots. The backpedal is the forward walk played
## backward in time (toes land first, heels leave last) with its own step
## length, duty and lift. A reversal (travel turning more than
## Tuning.anim.walk_reverse_deg off the axis; a smaller turn swings the
## axis round) flips the axis and
## mirrors the phase (phase -> duty - phase): a planted foot stays planted, a
## swinging one plays its swing backward from where it is.
##
## Each foot keeps its own state (planted or swinging, where it lifted off),
## so a change of speed, rhythm or direction bends the steps under way
## instead of popping a foot. Stopping in IDLE the feet settle: a foot in the
## air finishes its step onto its spot in the stance (the pose's own ankle),
## then a planted foot far from its own steps into it, and only then the walk
## fades out. Leaving for another state it fades out at once.
##
## Ground space: the drawn fighter's frame on the floor, in m: x = right,
## -z = forward, y = up from the floor. Fighter space = Vector2(right,
## forward). Body space = FighterVisual's body node (rig units).
##
## Turning in place (standing, or a creep that is mostly turning: TURN), the
## feet pivot instead of striding: each stays planted while the body turns
## and drifts over it, and once it has fallen behind its spot in the stance
## (Tuning.anim turn_gait_step_deg of yaw, or turn_gait_step_legs away) it
## steps back under the body, one foot at a time, the inside one first,
## landing ahead of the turn (and drift) by what the body will do over
## turn_gait_lead swings (its aim turning with the body while it swings).
## The character's own swing time and lift pace the steps. A turn ending in IDLE settles the feet as a stopping walk does.
##
## The dash runs on the same cycle: FighterVisual swaps in the character's
## run (GaitStyle.as_dash) at its dash speed for the startup and travel
## (the rear foot pushes off, long bounding strides with a flight phase),
## and its end lag skids (SKID): the feet step into the braking pose's
## stance, as settling does, and planted feet slide on with
## Tuning.anim.dash_skid_slide of the body's travel until it stops (so the
## body slides on past its braced feet; standing again, they settle).
##
## Grounded attacks (STRIKE) keep the move's track: its pose places the
## feet, lifts a kicking leg, plants a stance. What the gait adds is the
## ground: each foot keeps an offset (ground space) from where the track
## puts it, so a boot on the floor stays where it is while the lunge (or
## the attack's turn to its target) carries the body over it, and the
## track moving a foot doesn't slide it either (the track turning a boot on
## its spot still turns it: only the body's turn is taken out). While the
## move lunges (FighterVisual passes in the lunge still ahead), a foot that
## is or will be Tuning.anim.strike_step_legs off its spot by the lunge's
## end steps there, so one committed step per foot covers the lunge: the
## lead foot first (a step-in), then the other, one at a time. Otherwise
## a foot steps only once strike_hold_legs (or strike_step_deg) off: the
## track's small drifts are held through. Swings last at least
## strike_min_swing_time, a landed foot stays down strike_min_plant_time; a
## lunge faster than the steps drags the boot past strike_max_reach_legs (a
## skid, never a snap). No foot is further from its hip than its leg reaches
## (strike_reach): a boot about to be pushes off without waiting for the
## other's step (toe-off), is towed in the air with the knee folding, and
## lands under the body rather than at the end of a lunge that may be cut
## short. A foot the
## track lifts off the floor (strike_free_height) follows the track, its
## offset easing out; so does one the track sweeps along the floor (a low
## kick: due to step mostly because its spot moved, strike_sweep_rest_share)
## until its spot holds still; and both under hips crouched below
## strike_free_hip_legs (a sweep: the track folds the legs under the
## body). The strike starts with the walk's body overlay as it
## was shown (none from standing), fading. Leaving the attack into a walk,
## IDLE or a skid, the feet carry on from where they are (walking, settling,
## skidding); cut short by anything else (hitstun, a dodge), a step in the
## air sets down where it is and the strike's feet fade into the new pose. Moves that spin the
## whole body (MoveTracks.spins) don't strike.
##
## foot_down(i) fires each time foot `i` comes down from a swing (walking,
## running, turning, skidding, settling or striking; footstep sounds),
## never for a hitch's re-plant.

signal foot_down(foot: int)

## A foot this near (m) the end of its leg counts as at it.
const AT_REACH := 1e-3

enum Mode { OFF, WALK, SETTLE, FADE, TURN, SKID, STRIKE }

const LEFT := 0
const RIGHT := 1
## body_overlay()'s body offset key (rig units, like POSES' root); the
## pelvis turn is the spin joint's yaw.
const ROOT := &"root"
## Travel slower than this (m/s) keeps the axis and the travel shares.
const MIN_TRAVEL_SPEED := 0.05
## A fore-aft travel share under this leaves the backpedal blend alone (going
## sideways the sign of a tiny forward share flips back and forth).
const MIN_BACK_SHARE := 0.1
## Forward share of the axis over which the bounce's timing blends from the
## forward walk's to the backpedal's (time-reversed).
const TIME_BLEND := 0.3
## Shortest cycle (m), and the most of a cycle one frame may advance (a
## longer frame is a hitch: the feet skip ahead, they don't skip states).
const MIN_CYCLE := 0.05
const MAX_FRAME_PHASE := 0.25
## Turning slower than this (rad/s) has no inside foot: the turn step goes
## to the foot furthest behind.
const MIN_TURN_RATE := 0.05

var style: GaitStyle = GaitStyle.new()
## Full stride speed (m/s): the character's walk speed.
var walk_speed := 6.0
## The body's scale (body_scale): rig units -> m.
var body_scale := Vector3.ONE
## Leg length (m): hip height times the body's height scale.
var leg := 0.95
## The pose's hips' height over the floor now (m, ground space; the drawer
## sets it before advance): a deep crouch lets the strike's feet follow the
## track (Tuning.anim strike_free_hip_legs).
var track_hip := 0.95
## The pose's hip joints now (ground space) and the thigh + shin length (rig
## units): what a strike's foot can reach. Set by FighterVisual each frame.
var hip_at: Array[Vector3] = [Vector3(0, 0.95, 0), Vector3(0, 0.95, 0)]
var leg_full := 0.88
## Boot geometry in the ankle's own space (rig units): sole depth under the
## ankle, toe tip z (ahead = negative), heel z, half the sole's width.
var sole := 0.072
var toe_z := -0.21
var heel_z := 0.10
var foot_half_width := 0.105

## The left foot's phase in its cycle (0..1, landing at 0); the right foot
## keeps its own (local_phase).
var phase := 0.0
## Stride axis (fighter space, unit): the smoothed direction of travel.
var axis := Vector2(0, 1)
## 0..1: how much of the walk is shown (FighterVisual's leg IK and overlay).
var weight := 0.0
## Smoothed speed of the drawn body (m/s).
var speed := 0.0
## The speed the steps are sized for (m/s): follows a walk speeding up almost
## at once (the sim starts at full speed: a first step sized for the smoothed
## speed is a rushed shuffle), slowing down as `speed` does. The larger of
## `speed` and a quicker average, `_quick`: one filter rising faster than it
## falls reads high when the body moves only on some frames (motion smoothing
## off on a fast screen).
var pace := 0.0
var _quick := 0.0
## Smoothed forward and right shares of the travel (-1..1), and the
## backpedal blend (0..1).
var fwd := 0.0
var lat := 0.0
var back := 0.0
## 0..1, eased: how much of the gait is pivot steps (TURN) rather than the
## walk's stride; the body overlays (and FighterVisual's turn lead) blend by
## it, so switching between them never pops the body.
var turn_share := 0.0
## 0..1, eased: how much of the gait is strike steps (STRIKE); the walk's
## body overlay fades out by it (the track poses the body).
var strike_share := 0.0

var _mode := Mode.OFF
## STRIKE, per foot: its offset from the track's spot (ground space, m,
## on the floor; a swing's start), the boot's yaw off the track's (rad), a
## swing's landing offset and its height at the start (rig units), and
## whether the track holds it up (a kick).
var _s_off: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _s_to: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _s_yaw := PackedFloat32Array([0.0, 0.0])
var _s_h := PackedFloat32Array([0.0, 0.0])
var _s_free: Array[bool] = [false, false]
## STRIKE, per foot: how fast the track moves its spot along the floor now
## (ground space, m/s); the track's spot when the foot was last set down
## (ground space, on the floor); whether the track sweeps it (due to step
## mostly because the track carried its spot from there, Tuning.anim
## strike_sweep_rest_share: a low kick skimming the floor, free like a
## lifted foot) and for how long its spot has been still since (s).
var _s_track_speed := PackedFloat32Array([0.0, 0.0])
var _s_anchor: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _s_sweep: Array[bool] = [false, false]
var _s_still := PackedFloat32Array([0.0, 0.0])
## STRIKE, per foot: seconds down since it last landed, and a swing that
## only sets the foot down where it is (a step cut short), no arc.
var _s_down := PackedFloat32Array([0.0, 0.0])
var _s_drop: Array[bool] = [false, false]
## STRIKE, per foot: a swing that trails the lunge on its toes (the rear
## boot pushing off), not up in the air.
var _s_drag: Array[bool] = [false, false]
## Per foot: seconds down since it last landed from any swing (or since
## the gait started: standing feet count as long down).
var _since_land := PackedFloat32Array([INF, INF])
## STRIKE, per foot: how far off its spot it was before this frame's travel.
var _s_len := PackedFloat32Array([0.0, 0.0])
## The lunge's own speed (m/s; 0 = none, or stopped) and how long until it
## starts (s), from the move, not the drawn frames: those stand still between
## ticks (motion smoothing off), in hitstop and before the lunge.
var lunge_speed := 0.0
var lunge_wait := 0.0
## STRIKE, per foot: it has stepped in this attack.
var _s_stepped: Array[bool] = [false, false]
## How far past its reach (strike_reach) each strike foot still is (m): what
## it came into the attack with, or the pose's hips moving off, easing in.
var _s_excess := PackedFloat32Array([0.0, 0.0])
## STRIKE fading out: the attack was cut short by a state that isn't a
## walk, idle or skid (no steps, weight easing to 0, the new pose taking
## the feet back).
var _strike_out := false
## STRIKE: the drawn body's travel this frame (fighter space, m/s), and how
## far forward the move's lunge will still carry it (m).
var _s_vel := Vector2.ZERO
var _s_lunge := 0.0
## _rest holds a frame's pose (advance ran before).
var _rest_seen := false
var _psi_r := 0.0
## Heel-toe roll shown (0..1): in while walking, out while stopping.
var _roll := 0.0
## Per foot: in the air (else planted), and swing progress (0 = lift-off,
## 1 = landing; never runs back).
var _swinging: Array[bool] = [false, false]
var _progress := PackedFloat32Array([0.0, 0.0])
## Per foot: local phase at lift-off (walk swings end at phase 1), and
## progress per second (settle swings, timed).
var _lift_psi := PackedFloat32Array([0.0, 0.0])
var _swing_rate := PackedFloat32Array([0.0, 0.0])
## Per foot, settling: done (back in the stance, or stepped once).
var _settled: Array[bool] = [false, false]
## Per foot: where it stands, or where its swing started (ground space, on
## the floor; carried with the ground), the boot's yaw there (rad), and for
## a swing its height above the floor (rig units) and pitch (rad) there.
var _spot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Per foot in the air: where it will land (ground space; carried with the
## ground, chasing the gait's landing spot).
var _aim: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Per foot in the air: the boot's yaw where it lands (rad): walking on the
## ground (carried like _aim), else body-relative, not carried (the stance's
## toe-out, turning plus the turn's lead).
var _aim_yaw := PackedFloat32Array([0.0, 0.0])
## Per foot in the air: its aim holds (a step cut short, set down on the way).
var _held: Array[bool] = [false, false]
## Per foot in the air: how far through its strike step it was as the attack
## ended (_end_strike starts its swing over), until its next swing starts.
var _through := PackedFloat32Array([0.0, 0.0])
var _spot_yaw := PackedFloat32Array([0.0, 0.0])
var _spot_h := PackedFloat32Array([0.0, 0.0])
var _spot_pitch := PackedFloat32Array([0.0, 0.0])
## The pose's own ankles this frame (ground space): where a walk starts from
## and settles onto.
var _rest: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

# Derived each frame (_derive).
var _duty := 0.5
## The right foot lands this share of a cycle after the left (the feet
## alternate in every direction).
const _lag := 0.5
## One cycle of travel along the axis (ground space, m), and its length.
var _stride := Vector3.ZERO
var _cycle := 1.0
## Landing spot as a share of the stride ahead of a foot's neutral spot.
var _land_at := 0.25
## Swing height (rig units), sideways share of the axis, speed share.
var _lift := 0.0
var _side := 0.0
var _share := 0.0
## Feet apart sideways (m, centers), and the fore-aft stagger of the
## crossing foot ahead of the other (m, grows with _side).
var _width := 0.34
var _stagger := 0.0
## Which foot passes ahead of the other as the legs cross, smoothed (+1 = the
## left one, -1 = the right one): the crossing (trailing) foot, going right
## the left one; backing away at an angle it crosses behind instead, so it is
## the other. A change swaps the stagger and the pelvis turn over a few
## frames, not at once.
var _cross_side := 0.0
## Backing away at an angle: the crossing foot passes behind (latched,
## Tuning.anim walk_cross_back_*).
var _cross_behind := false
## The travel's smoothed heading (fighter space, unit) and how fast it bends
## (rad per m, + = left): landing spots are laid along that curve, and a
## walk turning this way keeps its stance (Tuning.anim walk_curve_*).
var _heading := Vector2(0, 1)
var _curve := 0.0
## How fast the body turns as it walks (rad per m of travel, + = left).
var _yaw_bend := 0.0
## 0..1: how much the walk is turning (a quarter turn per cycle = 1).
var _turning := 0.0
## One swing at full speed (s) and the ground it covers (m, a cycle): the
## pace of settle steps.
var _swing_time := 0.2
var _full_cycle := 2.0
## Turning: the drawn body's smoothed yaw rate (rad/s, + = left) and travel
## (fighter space, m/s), and where a turn step lands past the stance: turned
## by _lead_yaw (rad) and shifted by _lead_shift (ground space, m).
var _turn_rate := 0.0
var _vel := Vector2.ZERO
var _lead_yaw := 0.0
var _lead_shift := Vector3.ZERO


func setup(p_style: GaitStyle, p_walk_speed: float, p_scale: Vector3, p_leg: float) -> void:
	style = p_style
	walk_speed = p_walk_speed
	body_scale = p_scale
	leg = p_leg


## Walk with `p_style` at full stride at `p_walk_speed` from now on (the
## walk <-> dash run swap). A foot in the air starts a new swing from where
## it is, so the new lift and rhythm don't pop it.
func set_style(p_style: GaitStyle, p_walk_speed: float) -> void:
	if p_style == style and p_walk_speed == walk_speed:
		return
	style = p_style
	walk_speed = p_walk_speed
	if _mode == Mode.OFF:
		return
	for i in 2:
		if _swinging[i]:
			_rebase(i)
			_held[i] = false  # it re-aims at the new stride
			# A walk's swing runs on the phase: from here to its landing.
			_lift_psi[i] = local_phase(i)


## Boot geometry from the boot's support points (FighterModel.support_points,
## in the ankle's space).
func set_boot(points: PackedVector3Array) -> void:
	if points.is_empty():
		return
	var lo := points[0]
	var hi := points[0]
	for p in points:
		lo = lo.min(p)
		hi = hi.max(p)
	sole = -lo.y
	toe_z = lo.z
	heel_z = hi.z
	foot_half_width = maxf(-lo.x, hi.x)


## Stride share (0..1) of a walk at `speed` for a character walking at
## `walk_speed`: full from Tuning.anim.walk_full_stride_speed_ratio of it up.
## A creeping turn hands the rest of the legs to the turn steps.
static func stride_amount(p_speed: float, p_walk_speed: float) -> float:
	var full := p_walk_speed * Tuning.anim.walk_full_stride_speed_ratio
	return clampf(p_speed / maxf(full, 1e-3), 0.0, 1.0)


## Back to standing: no walk shown, the next one starts from the pose's feet.
func reset() -> void:
	weight = 0.0
	turn_share = 0.0
	strike_share = 0.0
	_strike_out = false
	_mode = Mode.OFF
	_roll = 0.0
	for i in 2:
		_swinging[i] = false
		_settled[i] = false
		_s_drop[i] = false
		_s_drag[i] = false
		_since_land[i] = INF
		_held[i] = false


## One drawn frame. `moved`: the drawn body's travel since the last frame
## (fighter space at the last frame's facing, m); `turned`: its yaw change
## (rad, + = left); `walking`: in the WALK state; `settle`: not walking but
## standing (IDLE), so the feet settle into the stance before the walk fades
## (otherwise another state took over: it fades at once); `turn_amount`:
## FighterVisual's turning in place (0..1), which takes the legs over as
## pivot steps (TURN) when standing or creeping (Tuning.anim
## turn_gait_enter / turn_gait_exit); `rest_l` / `rest_r`: the pose's own
## ankles now (ground space); `skid`: braking to a stop (the dash's end lag,
## SKID): the feet step into the pose's stance and slide on with
## Tuning.anim.dash_skid_slide of the travel; `strike`: a grounded attack
## (STRIKE: the pose's feet, held on the ground and stepping), the move's
## lunge still to carry the body `lunge_ahead` m forward.
func advance(moved: Vector2, turned: float, delta: float, walking: bool, settle: bool,
		turn_amount: float, rest_l: Vector3, rest_r: Vector3, skid := false, strike := false,
		lunge_ahead := 0.0) -> void:
	var a := Tuning.anim
	var travel := moved.length()
	var v := travel / delta if delta > 0.0 else 0.0
	var k_speed := 1.0 - exp(-a.walk_speed_smoothing * delta)
	speed = lerpf(speed, v, k_speed)
	_quick = lerpf(_quick, v, 1.0 - exp(-a.walk_pace_rate * delta))
	pace = maxf(speed, _quick)
	if delta > 0.0:
		_vel = _vel.lerp(moved / delta, k_speed)
		_turn_rate = lerpf(_turn_rate, turned / delta, 1.0 - exp(-a.turn_rate_smoothing * delta))
		_s_vel = moved / delta
	_s_lunge = lunge_ahead
	for i in 2:
		if not _swinging[i]:
			_since_land[i] += delta
	var was_rest: Array[Vector3] = [_rest[LEFT], _rest[RIGHT]]
	_rest[LEFT] = rest_l
	_rest[RIGHT] = rest_r
	if not _rest_seen:
		was_rest = [rest_l, rest_r]  # no frame before: as it stands now
	_rest_seen = true
	var dir := moved / travel if v > MIN_TRAVEL_SPEED else Vector2.ZERO
	if _mode == Mode.STRIKE:
		# How far off the feet were before this frame's travel (the drag
		# clamp keeps a planted one from falling further behind).
		for i in 2:
			_s_len[i] = strike_offset(i).length()
			var slid := Vector2(_rest[i].x - was_rest[i].x, _rest[i].z - was_rest[i].z).length()
			_s_track_speed[i] = slid / delta if delta > 0.0 else 0.0
		_strike_carry(moved, turned, was_rest)
	elif _mode != Mode.OFF:
		_carry(moved, turned, skid)
	if _mode == Mode.STRIKE and not strike:
		if walking or settle or skid:
			_end_strike()
			if settle:
				_begin_settle()
		else:
			# Cut short (hitstun, a dodge...): the strike's feet fade into the
			# new pose where they are (converting would drop a kicking leg to
			# the floor and square the boots at once); a step under way stops
			# where it is and sets down there (its spot was the lunge's end).
			if not _strike_out:
				for i in 2:
					if _swinging[i]:
						_s_h[i] = strike_height(i)
						_s_yaw[i] = _strike_yaw(i)
						_s_off[i] = strike_offset(i)
						_s_to[i] = _s_off[i]
						_progress[i] = 0.0
						_swing_rate[i] = 1.0 / maxf(Tuning.anim.strike_min_swing_time, 1e-3)
						_s_drop[i] = true
			_strike_out = true
	var pivot := turn_amount * (1.0 - stride_amount(speed, walk_speed))
	var hold := a.turn_gait_exit if _mode == Mode.TURN else a.turn_gait_enter
	if strike:
		if _mode != Mode.STRIKE:
			_begin_strike(moved, turned, was_rest)
		elif _strike_out:
			_resume_strike()
	elif skid:
		if _mode != Mode.SKID:
			_begin_settle(Mode.SKID)
	elif (walking or settle) and pivot > hold:
		if _mode != Mode.TURN:
			_begin_turn()
	elif walking and dir != Vector2.ZERO and _mode != Mode.WALK:
		_start(dir)
	elif _mode == Mode.TURN or _mode == Mode.SKID:
		if walking or settle:
			_begin_settle()
		else:
			# Another state took over: a foot in the air holds where it is (a
			# new swing from there, so the walk's lift doesn't pop it).
			for i in 2:
				if _swinging[i]:
					_rebase(i)
			_mode = Mode.FADE
	elif not walking and _mode == Mode.WALK:
		if settle:
			_begin_settle()
		else:
			_mode = Mode.FADE
	elif not walking and not settle and _mode == Mode.SETTLE:
		_mode = Mode.FADE
	if _mode == Mode.OFF:
		return
	var k := 1.0 - exp(-a.walk_blend_rate * delta)
	var want := 0.0
	if _mode == Mode.WALK:
		var moving := clampf(speed / maxf(walk_speed * a.walk_min_speed_ratio, 1e-3), 0.0, 1.0)
		want = moving * (1.0 - turn_amount * (1.0 - stride_amount(speed, walk_speed)))
		if dir != Vector2.ZERO:
			if axis.dot(dir) < cos(deg_to_rad(a.walk_reverse_deg)):
				_mirror()
				_heading = dir
				_curve = 0.0
			else:
				# How the travel bends (rad per m), from a smoothed heading:
				# a circle turns it steadily, one turn spreads over a moment.
				var k_curve := 1.0 - exp(-a.walk_curve_rate * delta)
				var was := _heading
				_heading = Vector2.from_angle(lerp_angle(_heading.angle(), dir.angle(), k_curve))
				_curve = wrapf(_heading.angle() - was.angle(), -PI, PI) / maxf(travel, 1e-6)
			var k_axis := 1.0 - exp(-a.walk_axis_rate * delta)
			axis = Vector2.from_angle(lerp_angle(axis.angle(), dir.angle(), k_axis))
			fwd = lerpf(fwd, dir.y, k)
			lat = lerpf(lat, dir.x, k)
			_cross_side = lerpf(_cross_side, _crossing(dir), k)
			if absf(dir.y) > MIN_BACK_SHARE:
				back = lerpf(back, 1.0 if dir.y < 0.0 else 0.0, k)
		_roll = lerpf(_roll, 1.0, k)
		_derive()
		# The whole travel, not its share along the axis: the axis lags a
		# turn, and the cadence carries on through it (the feet keep up).
		_step(minf(travel / _cycle, MAX_FRAME_PHASE))
		_chase_aims(delta)
	elif _mode == Mode.TURN:
		_roll = lerpf(_roll, 0.0, k)
		_derive()
		_lift = style.lift * a.turn_gait_lift
		var ahead := _turn_swing_time() * a.turn_gait_lead
		# Under a full step ahead, so a foot just landed is never a step off
		# its stance once the turn stops (turn_lag counts either way then).
		var most := deg_to_rad(a.turn_gait_step_deg) * a.turn_gait_max_lead
		_lead_yaw = clampf(_turn_rate * ahead, -most, most)
		_lead_shift = Vector3(_vel.x, 0.0, -_vel.y) * ahead
		_lead_shift = _lead_shift.limit_length(a.turn_gait_step_legs * leg * a.turn_gait_max_lead)
		_chase_aims(delta)
		_turn_step(delta)
		want = 1.0
	elif _mode == Mode.STRIKE:
		_roll = lerpf(_roll, 0.0, k)
		_derive()
		_strike_step(delta)
		want = 0.0 if _strike_out else 1.0
	else:
		_roll = lerpf(_roll, 0.0, k)
		_derive()
		_chase_aims(delta)
		if _mode == Mode.SKID:
			_settle_step(delta)
			want = 1.0  # the feet stay on the floor until the skid ends
		elif _mode == Mode.SETTLE:
			_settle_step(delta)
			if not settled():
				want = weight  # held until the feet are back in the stance
	turn_share = lerpf(turn_share, 1.0 if _mode == Mode.TURN else 0.0, k)
	strike_share = lerpf(strike_share, 1.0 if _mode == Mode.STRIKE else 0.0, k)
	weight = lerpf(weight, want, 1.0 - exp(-a.walk_fade_rate * delta))
	if want <= 0.0 and weight < 0.01:
		reset()


## A walk (re)starting along `dir`: from standing, the feet start where the
## pose has them; resuming, where they are (a foot in the air carries on).
## The planted foot furthest along the travel counts as just landed
## (sideways the trailing one, so the lead steps out first), the other one
## lifts off next.
func _start(dir: Vector2) -> void:
	if _mode == Mode.OFF or _mode == Mode.TURN:
		# From standing or pivoting: the walk's direction starts fresh (a
		# pivot leaves the last walk's backpedal / crossover behind).
		if _mode == Mode.OFF:
			_plant_at_rest()
		fwd = dir.y
		lat = dir.x
		_cross_behind = false
		_cross_side = _crossing(dir)
		back = 1.0 if dir.y < -MIN_BACK_SHARE else 0.0
	# Both feet in the air (a step cut short twice): one comes down soon.
	var first := _first_down()
	for i in 2:
		if _swinging[i]:
			_rebase(i)
	_mode = Mode.WALK
	_held = [false, false]
	axis = dir
	_heading = dir
	_curve = 0.0
	_derive()
	var u := Vector3(axis.x, 0.0, -axis.y)
	var anchor := LEFT
	if first >= 0:
		anchor = first
	elif _swinging[LEFT] != _swinging[RIGHT]:
		anchor = RIGHT if _swinging[LEFT] else LEFT
	elif _side > 0.5:
		anchor = LEFT if axis.x > 0.0 else RIGHT
	elif _spot[RIGHT].dot(u) > _spot[LEFT].dot(u):
		anchor = RIGHT
	var at := 1.0 - Tuning.anim.walk_resume_land_share if first >= 0 else 0.0
	if anchor == LEFT:
		phase = at
		_psi_r = fposmod(at - _lag, 1.0)
	else:
		_psi_r = at
		phase = fposmod(at + _lag, 1.0)
	for i in 2:
		_settled[i] = false
		if _swinging[i]:
			_lift_psi[i] = local_phase(i)
			_aim[i] = _target(i)
			_aim_yaw[i] = _target_yaw(i)
	if first >= 0:
		# No time for a full step: set down on the way to it.
		_aim[first] = _spot[first].lerp(_aim[first], 0.5)
		_held[first] = true


## With both feet in the air, the one further along its swing (it comes down
## first); else -1.
func _first_down() -> int:
	if not (_swinging[LEFT] and _swinging[RIGHT]):
		return -1
	return LEFT if maxf(_progress[LEFT], _through[LEFT]) >= maxf(_progress[RIGHT], _through[RIGHT]) else RIGHT


## Which foot passes ahead going `dir` (_cross_side's target). Stepping along
## `dir` past the planted foot, the boots clear each other by the stance's
## width and the stagger seen across the travel: going back, a foot crossing
## in front takes the stagger off the width (the legs went through each
## other), one crossing behind adds it.
func _crossing(dir: Vector2) -> float:
	var a := Tuning.anim
	_cross_behind = dir.y < -(a.walk_cross_back_exit if _cross_behind else a.walk_cross_back_enter)
	return -signf(dir.x) if _cross_behind else signf(dir.x)


## Both feet planted where the pose has them (starting from standing).
func _plant_at_rest() -> void:
	for i in 2:
		_spot[i] = Vector3(_rest[i].x, 0.0, _rest[i].z)
		_aim[i] = _spot[i]
		_spot_yaw[i] = _rest_yaw(i)
		_aim_yaw[i] = _spot_yaw[i]
		_spot_h[i] = 0.0
		_spot_pitch[i] = 0.0
		_swinging[i] = false


## Turning in place (TURN): from standing the feet plant where the pose has
## them; from a walk or settle they stay where they are, a foot in the air
## carrying on toward its spot by the turn.
func _begin_turn() -> void:
	if _mode == Mode.OFF:
		_plant_at_rest()
		turn_share = 1.0  # no walk to blend from
	else:
		for i in 2:
			if _swinging[i]:
				_rebase(i)
	_mode = Mode.TURN
	_lead_yaw = 0.0
	_lead_shift = Vector3.ZERO
	for i in 2:
		_settled[i] = false
		if _swinging[i]:
			_aim[i] = _target(i)
			_aim_yaw[i] = _target_yaw(i)
			_swing_rate[i] = 1.0 / _turn_swing_time()


## One turn step's swing (s): the character's full-speed forward swing
## (whatever way it last walked), scaled by Tuning.anim.turn_gait_swing_share;
## quicker on a fast turn, so the feet keep up: two swings (one per foot)
## per two steps' worth of turn (turn_gait_step_deg) at most.
func _turn_swing_time() -> float:
	var a := Tuning.anim
	var fwd_swing := (1.0 - style.duty) * 2.0 * style.step_legs * leg / maxf(walk_speed, 0.01)
	var t := fwd_swing * a.turn_gait_swing_share
	var rate := absf(_turn_rate)
	if rate > MIN_TURN_RATE:
		t = minf(t, deg_to_rad(a.turn_gait_step_deg) / rate)
	return maxf(t, 1e-3)


## How far planted foot `i` has fallen behind its spot in the stance: its
## yaw behind the stance's (against the turn; either way once it stops)
## over turn_gait_step_deg, or its drift behind (against the travel; the
## turn about the body taken out) over turn_gait_step_legs, whichever is
## further (1 = time to step). A foot landed ahead of the turn is not behind.
func turn_lag(i: int) -> float:
	var a := Tuning.anim
	var yaw_off := wrapf(_spot_yaw[i] - _rest_yaw(i), -PI, PI)
	var yaw := absf(yaw_off)
	if absf(_turn_rate) > MIN_TURN_RATE:
		yaw = maxf(-signf(_turn_rate) * yaw_off, 0.0)
	var rest := Basis(Vector3.UP, yaw_off) * Vector3(_rest[i].x, 0.0, _rest[i].z)
	var d := Vector2(_spot[i].x - rest.x, -(_spot[i].z - rest.z))  # fighter space
	if _vel.length() > MIN_TRAVEL_SPEED:
		var u := _vel.normalized()
		var along := d.dot(u)
		d -= u * maxf(along, 0.0)  # ahead of the travel: not behind
	return maxf(yaw / deg_to_rad(a.turn_gait_step_deg), d.length() / maxf(a.turn_gait_step_legs * leg, 1e-3))


## Turn steps: a foot in the air comes down at the end of its swing; with
## both down, a foot fallen behind (turn_lag >= 1; the furthest behind, or
## the one on the turn's side once it is Tuning.anim.turn_gait_inside_lag
## behind: the inside foot opens the turn) lifts off toward its spot past the stance.
func _turn_step(delta: float) -> void:
	var air := false
	for i in 2:
		if _swinging[i]:
			_progress[i] = minf(_progress[i] + _swing_rate[i] * delta, 1.0)
			if _progress[i] >= 1.0:
				_land(i)
			else:
				air = true
	if air:
		return
	var lag_l := turn_lag(LEFT)
	var lag_r := turn_lag(RIGHT)
	if lag_l < 1.0 and lag_r < 1.0:
		return
	var pick := LEFT if lag_l >= lag_r else RIGHT
	if absf(_turn_rate) > MIN_TURN_RATE:
		var inside := LEFT if _turn_rate > 0.0 else RIGHT
		if turn_lag(inside) >= Tuning.anim.turn_gait_inside_lag:
			pick = inside
	_lift_off(pick)
	_swing_rate[pick] = 1.0 / _turn_swing_time()


## Reversal: flip the axis and mirror the phases, so a planted foot stays
## planted and a swinging one plays its swing backward: from where it is
## back down where it lifted off, in the time it took to get there (its aim
## then moves on toward the new direction's spot, _chase_aims).
func _mirror() -> void:
	var land_pitch := _land_pitch()
	for i in 2:
		if _swinging[i]:
			var s := _shape(i)
			var from := _spot[i]
			var from_yaw := _spot_yaw[i]
			_spot_yaw[i] = lerp_angle(from_yaw, _aim_yaw[i], _ease(s))
			_spot[i] = _aim[i]
			_aim[i] = from
			_held[i] = false
			_aim_yaw[i] = from_yaw  # back toward the angle it lifted off with
			_spot_pitch[i] = land_pitch
			_spot_h[i] = 0.0
			_progress[i] = 1.0 - s
	axis = -axis
	phase = fposmod(_duty - phase, 1.0)
	_psi_r = fposmod(_duty - _psi_r, 1.0)
	_derive()
	for i in 2:
		if _swinging[i]:
			# The rest of the swing over what is left of the foot's cycle.
			_lift_psi[i] = 1.0 - (1.0 - local_phase(i)) / maxf(1.0 - _progress[i], 1e-3)


## Stopping in IDLE: a foot in the air finishes its step onto its spot in
## the stance instead. Skidding (`mode` SKID) the same steps go into the
## braking pose's stance, the feet sliding on as they plant (_carry).
func _begin_settle(mode := Mode.SETTLE) -> void:
	if _mode == Mode.OFF:
		_plant_at_rest()  # a skid with no run before it (a snap mid-dash)
	# Both in the air: one sets down first, quickly. Not braking from a run,
	# whose strides have both up: its feet may have far to go.
	var first := _first_down() if mode == Mode.SETTLE else -1
	for i in 2:
		_settled[i] = false
		if _swinging[i]:
			_rebase(i)
	_mode = mode
	for i in 2:
		if _swinging[i]:
			_aim[i] = _target(i)
			_aim_yaw[i] = _target_yaw(i)
			_swing_rate[i] = _settle_rate(i)
	if first >= 0:
		_swing_rate[first] = 1.0 / maxf(_swing_time * Tuning.anim.walk_settle_min_share, 1e-3)


## Progress per second of foot `i`'s settle step: the full-speed swing's
## pace over the way it has to go (a quick one for a short way).
func _settle_rate(i: int) -> float:
	var to := _target(i)
	var d := Vector2(to.x - _spot[i].x, to.z - _spot[i].z).length()
	var share := clampf(d / maxf(_full_cycle, 1e-3), Tuning.anim.walk_settle_min_share, 1.0)
	return 1.0 / maxf(_swing_time * share, 1e-3)


## Settle steps: feet in the air land on their stance spot; with both down,
## the one furthest from its own (past Tuning.anim.walk_settle_distance)
## steps into it, once.
func _settle_step(delta: float) -> void:
	var air := false
	for i in 2:
		if not _swinging[i]:
			continue
		_progress[i] = minf(_progress[i] + _swing_rate[i] * delta, 1.0)
		if _progress[i] >= 1.0:
			_land(i)
			_settled[i] = true
		else:
			air = true
	if air:
		return
	var pick := -1
	var a := Tuning.anim
	var far := 1.0
	for i in 2:
		if _settled[i]:
			continue
		# Off its spot, or turned off its angle (a turn in place ending), in
		# shares of how far it may be and stay.
		var d := Vector2(_spot[i].x - _rest[i].x, _spot[i].z - _rest[i].z).length()
		var yaw := absf(wrapf(_spot_yaw[i] - _rest_yaw(i), -PI, PI))
		var off := maxf(d / maxf(a.walk_settle_distance, 1e-6), yaw / deg_to_rad(a.turn_settle_yaw_deg))
		if off <= 1.0:
			_settled[i] = true
		elif off > far:
			far = off
			pick = i
	if pick >= 0:
		_lift_off(pick)  # aimed at its stance spot (settling)
		_swing_rate[pick] = _settle_rate(pick)


## Into an attack (STRIKE): from standing a boot on the floor stays where
## the last frame's pose had it (`was_rest`, carried by this frame's
## `moved` / `turned`), not where the move's first pose jumps it; from a
## walk, turn or settle each keeps where it is (shown at the walk's weight,
## which jumps to 1), a foot in the air swinging on toward its spot.
func _begin_strike(moved: Vector2, turned: float, was_rest: Array[Vector3]) -> void:
	var flat := sole * body_scale.y
	_s_free = [false, false]  # both, before either foot is aimed (_strike_landing)
	_s_stepped = [false, false]
	for i in 2:
		var off := Vector3.ZERO
		var yaw := 0.0
		var h := 0.0
		if _mode == Mode.OFF:
			if was_rest[i].y - flat <= Tuning.anim.strike_free_height:
				var was := Vector3(was_rest[i].x, 0.0, was_rest[i].z)
				off = Basis(Vector3.UP, -turned) * (was - Vector3(moved.x, 0.0, -moved.y)) \
						- Vector3(_rest[i].x, 0.0, _rest[i].z)
		else:
			var e := _ease(_shape(i)) if _swinging[i] else 0.0
			var at := ground_spot(i)
			off = Vector3(at.x - _rest[i].x, 0.0, at.z - _rest[i].z) * weight
			yaw = wrapf(lerp_angle(_spot_yaw[i], _aim_yaw[i], e) - _rest_yaw(i), -PI, PI) * weight
			h = _swing_height(i) * weight if _swinging[i] else 0.0
		_s_off[i] = off
		_s_to[i] = Vector3.ZERO
		_s_yaw[i] = yaw
		_s_h[i] = h
		_s_sweep[i] = false
		_s_still[i] = 0.0
		_s_track_speed[i] = 0.0
		_s_anchor[i] = Vector3(_rest[i].x, 0.0, _rest[i].z)
		# Down as long as it has been (a walk's step just landed stays a
		# moment, a foot from standing may step at once).
		_s_down[i] = _since_land[i]
		_s_drop[i] = false
		_s_drag[i] = false
		_settled[i] = false
		_held[i] = false
		_progress[i] = 0.0
		if _swinging[i]:
			_strike_aim(i)
		# Where the last frame left it may be past this pose's reach: eased in.
		# (Unclamped: a swing starts at its _s_off.)
		_s_excess[i] = clampf(_from_hip(i, _s_off[i]).length() - strike_reach(i), 0.0,
				Tuning.anim.strike_toe_off_legs * leg)
	_mode = Mode.STRIKE
	_strike_out = false
	# The walk's body overlay was shown at weight * (1 - strike_share): kept
	# as it is, then fading (none from standing).
	strike_share = 1.0 - weight * (1.0 - strike_share)
	weight = 1.0


## Back into an attack while a cut-short one fades: what is shown (its
## offsets at the faded weight) is where the new one starts.
func _resume_strike() -> void:
	for i in 2:
		_s_off[i] *= weight
		_s_to[i] *= weight
		_s_yaw[i] *= weight
		_s_h[i] *= weight
	_strike_out = false
	weight = 1.0


## Out of an attack: the strike's feet become the walk's spots where they
## are now (a foot in the air, or held up by the track, starts a swing from
## there; the next mode aims it). The mode is FADE until one takes over.
func _end_strike() -> void:
	var land_pitch := _land_pitch()
	for i in 2:
		var off := strike_offset(i)
		var at := Vector3(_rest[i].x + off.x, 0.0, _rest[i].z + off.z)
		var yaw := _rest_yaw(i) + _strike_yaw(i)
		_spot[i] = at
		_aim[i] = at
		_spot_yaw[i] = yaw
		_aim_yaw[i] = yaw
		_spot_pitch[i] = 0.0
		if _swinging[i]:
			_spot_pitch[i] = _drag_pitch(i) if _s_drag[i] else land_pitch
		# Free only for crouched hips (strike_crouched), it is on the floor:
		# set down where it is, not lifted (both at once was a hop).
		var lifted := _rest[i].y - sole * body_scale.y > Tuning.anim.strike_free_height
		var up := _swinging[i] or (_s_free[i] and (lifted or _s_sweep[i]))
		# (Dragged on its toes, the pitch about them already lifts the ankle.)
		_spot_h[i] = maxf(strike_height(i), 0.0) if _swinging[i] and not _s_drag[i] else 0.0
		_through[i] = _progress[i] if _swinging[i] else 0.0
		_swinging[i] = up
		_progress[i] = 0.0
		_swing_rate[i] = 1.0 / maxf(_swing_time, 1e-3)
		_settled[i] = false
	_mode = Mode.FADE


## The strike's feet ride the ground: a foot on the floor, and a swing's
## lift-off and landing spots, stay where they are (carried back by the
## body's travel and turned against its yaw), against the track's spot that
## moved from `was_rest` to _rest. A foot the track holds up follows it.
func _strike_carry(moved: Vector2, turned: float, was_rest: Array[Vector3]) -> void:
	var shift := Vector3(moved.x, 0.0, -moved.y)
	var rot := Basis(Vector3.UP, -turned)
	for i in 2:
		if _s_free[i] and not _swinging[i]:
			continue
		var was := Vector3(was_rest[i].x, 0.0, was_rest[i].z)
		var now := Vector3(_rest[i].x, 0.0, _rest[i].z)
		_s_off[i] = rot * (was + _s_off[i] - shift) - now
		_s_yaw[i] = wrapf(_s_yaw[i] - turned, -PI, PI)
		if _swinging[i]:
			_s_to[i] = rot * (was + _s_to[i] - shift) - now


## One frame of strike steps: swings land; feet the track lifts follow it;
## a foot off its spot (strike_lag >= 1) steps, the one furthest along the
## travel first, once the other is down or strike_overlap through its swing
## (at once if it is as far as strike_max_reach_legs); a foot still on the
## floor further off than that is dragged.
func _strike_step(delta: float) -> void:
	_strike_re_aim(delta)
	var swung: Array[bool] = [_swinging[LEFT], _swinging[RIGHT]]
	_strike_lift_off(delta, not _strike_out)
	var reach := Tuning.anim.strike_max_reach_legs * leg
	for i in 2:
		# (A foot landing this frame lands where it aimed: held from the next.)
		if not _swinging[i] and not _s_free[i] and not swung[i]:
			# Past the reach it is dragged: kept from falling further behind
			# than last frame (_s_len), never snapped in (a step that landed
			# short of a long lunge).
			_s_off[i] = _s_off[i].limit_length(maxf(reach, _s_len[i]))
	var k := exp(-Tuning.anim.strike_reach_rate * delta)
	for i in 2:
		_s_excess[i] *= k
		var going := _strike_velocity()
		if _s_vel.length() > MIN_TRAVEL_SPEED:
			# Pushing off: towed a little past the floor's reach, the straight
			# leg draws the boot up off the floor instead of scuffing it along.
			var off := _s_off[i].lerp(_s_to[i], _strike_ease(i)) if _swinging[i] else _s_off[i]
			var from := _from_hip(i, off)
			if from.x * going.x - from.z * going.y < 0.0:
				_s_excess[i] = maxf(_s_excess[i],
						minf(from.length() - strike_reach(i), Tuning.anim.strike_toe_off_legs * leg))
		if _s_free[i] and not _swinging[i]:
			_s_excess[i] = 0.0
		elif not _swinging[i]:
			# On the floor at the end of the leg, the boot comes along (it
			# steps as soon as it may: _strike_strained).
			_s_off[i] = _in_reach(i, _s_off[i])
		else:
			# Towed in the air, where it lifted off comes along too, so the
			# foot never springs back as its reach grows with its height; and
			# coming down out ahead, it lands where the leg reaches now, not
			# riding forward with the body as it touches down.
			var e := _strike_ease(i)
			var at := _s_off[i].lerp(_s_to[i], e)
			var pull := _in_reach(i, at) - at
			_s_off[i] += pull * (1.0 - e)
			_s_to[i] += pull * e


## Swinging strike feet keep aiming at where the lunge will really end: one
## cut short (it connected, reached its target) would leave the foot landing
## out ahead of a body that never comes. Less and less as the foot comes
## down, so it never sweeps the floor.
func _strike_re_aim(delta: float) -> void:
	var k := 1.0 - exp(-Tuning.anim.strike_aim_rate * delta)
	for i in 2:
		if _swinging[i] and not _strike_out:
			_s_to[i] = _s_to[i].lerp(_strike_landing(i), k * (1.0 - _strike_ease(i)))


## Offset `off` of strike foot `i` seen from its hip joint, along the floor.
func _from_hip(i: int, off: Vector3) -> Vector3:
	return Vector3(_rest[i].x + off.x - hip_at[i].x, 0.0, _rest[i].z + off.z - hip_at[i].z)


## How far from under its hip (m, along the floor) strike foot `i`'s ankle
## may be: the leg stretched to strike_reach_share of its length (trailing in
## mid-swing, strike_swing_reach_share) at the ankle's height now, or as far
## as the track's own pose has it.
func strike_reach(i: int) -> float:
	var ankle := maxf(_rest[i].y, sole * body_scale.y) + strike_height(i) * body_scale.y
	var down := (hip_at[i].y - ankle) / body_scale.y
	var share := Tuning.anim.strike_reach_share
	if _swinging[i] and _from_hip(i, _s_off[i].lerp(_s_to[i], _strike_ease(i))).z > 0.0:
		# Mid-swing the knee folds: a trailing leg is pulled in, not towed
		# straight (one reaching ahead may straighten).
		share = lerpf(share, Tuning.anim.strike_swing_reach_share, sin(PI * _shape(i)))
	var full := leg_full * share
	var along := sqrt(maxf(full * full - down * down, 0.0)) * body_scale.x
	return maxf(along, _from_hip(i, Vector3.ZERO).length())


## `off` brought within strike foot `i`'s reach (plus what is left of the
## excess it came in with), toward its hip.
func _in_reach(i: int, off: Vector3) -> Vector3:
	var d := _from_hip(i, off)
	var most := strike_reach(i) + _s_excess[i]
	if d.length() <= most:
		return off
	return off + d.limit_length(most) - d


## Strike foot `i` on the floor is at the end of its leg behind the body, or
## will be within strike_push_off_time at the body's speed: time to push off.
func _strike_strained(i: int) -> bool:
	var t := _strike_travel()
	if t == Vector2.ZERO:
		return false
	var behind := -_from_hip(i, _s_off[i]).dot(Vector3(t.x, 0.0, -t.y))
	return behind > 0.0 and behind + _strike_velocity().length() * Tuning.anim.strike_push_off_time >= strike_reach(i)


## The pose's hips crouch so low (Tuning.anim strike_free_hip_legs) that
## the strike's feet follow the track, as lifted ones do.
func strike_crouched() -> bool:
	return track_hip < Tuning.anim.strike_free_hip_legs * leg


## Swings land and lifted feet follow the track; with `step`, a foot off its
## spot lifts off.
func _strike_lift_off(delta: float, step: bool) -> void:
	var a := Tuning.anim
	var flat := sole * body_scale.y
	for i in 2:
		var spot := Vector3(_rest[i].x, 0.0, _rest[i].z)
		var lifted := _rest[i].y - flat > a.strike_free_height
		# A foot due to step mostly because the track carried its spot along
		# the floor (a sweep) would only chase it, step after step: the track
		# takes it over as a lift does, until its spot holds still a moment
		# (a sweep slowing at its ends doesn't flip it back and forth); the
		# foot is then down where the track has it.
		if _s_sweep[i]:
			if _s_track_speed[i] < a.strike_sweep_still_legs_per_s * leg:
				_s_still[i] += delta
			else:
				_s_still[i] = 0.0
			if _s_still[i] >= a.strike_sweep_hold_time:
				_s_sweep[i] = false
		elif step and not _swinging[i] and not lifted and strike_lag(i) >= 1.0:
			# The track's part of the offset (a foot held still while its spot
			# moves is off by minus that move), and the rest (the body's
			# travel carried it); a drift under a step's own length isn't a
			# sweep (a foot due for its yaw alone steps).
			var drift := _s_anchor[i] - spot
			# (nor is one stepping for its reach's sake, short of the hold).
			var least := a.strike_step_legs if _s_lunge > 0.0 else a.strike_hold_legs
			if drift.length() >= least * leg \
					and (_s_off[i] - drift).length() <= a.strike_sweep_rest_share * drift.length():
				_s_sweep[i] = true
				_s_still[i] = 0.0
		# Under deeply crouched hips the track folds the legs under the body:
		# held back on the floor the leg lay flat out of the back.
		var crouched := strike_crouched()
		if _swinging[i] or lifted or _s_sweep[i] or crouched:
			_s_anchor[i] = spot
		_s_free[i] = lifted or _s_sweep[i] or crouched
		if _swinging[i]:
			_progress[i] = minf(_progress[i] + _swing_rate[i] * delta, 1.0)
			if _progress[i] >= 1.0:
				_s_off[i] = _in_reach(i, _s_to[i])
				_s_stepped[i] = true
				_s_yaw[i] = 0.0
				_s_h[i] = 0.0
				_swinging[i] = false
				_progress[i] = 0.0
				_s_down[i] = 0.0
				_since_land[i] = 0.0
				_s_drop[i] = false
				foot_down.emit(i)
		elif _s_free[i]:
			var k := exp(-a.strike_free_rate * delta)
			_s_off[i] *= k
			_s_yaw[i] *= k
		else:
			_s_down[i] += delta
	if not step:
		return
	var pick := -1
	var t := _strike_travel()
	var u := Vector3(t.x, 0.0, -t.y)
	var moving := t != Vector2.ZERO
	for i in 2:
		var other := 1 - i
		if _swinging[i] or _s_free[i] or strike_lag(i) < 1.0:
			continue
		# Waiting on the other's swing, unless this one would be dragged; and
		# a foot just landed stays down a moment whatever (a step, not a flick).
		# (Behind only: a foot planted ahead for the lunge isn't stretched.)
		var stretched := _behind(Vector2(_s_off[i].x, -_s_off[i].z)) >= a.strike_max_reach_legs * leg - 1e-4 \
				or _strike_strained(i)
		if _swinging[other] and _progress[other] < a.strike_overlap and not stretched:
			continue
		if _s_down[i] < a.strike_min_plant_time:
			continue
		if pick < 0:
			pick = i
		elif moving:
			if _rest[i].dot(u) > _rest[pick].dot(u):
				pick = i
		elif strike_lag(i) > strike_lag(pick):
			pick = i
	if pick < 0:
		return
	_swinging[pick] = true
	_s_drop[pick] = false
	_s_drag[pick] = _s_lunge > 0.0 and _rest[pick].z > hip_at[pick].z
	_progress[pick] = 0.0
	_s_h[pick] = 0.0
	_strike_aim(pick)


## Aim swinging strike foot `i` (and time its swing): on the ground where
## the track's spot will be once the move's lunge has carried the body on
## (at most strike_max_stride_legs ahead of it now), so one step covers the
## lunge and the body ends over it; with no lunge, the track's spot.
func _strike_aim(i: int) -> void:
	_s_to[i] = Vector3(0.0, 0.0, -_s_lunge).limit_length(Tuning.anim.strike_max_stride_legs * leg)
	_swing_rate[i] = _strike_rate(i)
	_s_to[i] = _strike_landing(i)


## Where strike foot `i`'s step lands, off the track's spot: at the lunge's
## end, or about as far as the body gets by the time it lands
## (strike_travel_share) and, the front foot, a short lead
## (strike_lead_legs). A string's next hit may cut the lunge short: aimed at
## its far end, both feet stood out ahead of a body sitting back.
func _strike_landing(i: int) -> Vector3:
	var a := Tuning.anim
	var left := (1.0 - _progress[i]) / maxf(_swing_rate[i], 1e-3)
	# The rear foot gets no lead: it stays behind the hips, holding the body up.
	var lead := a.strike_lead_legs * leg if _rest[i].z < hip_at[i].z else 0.0
	var way := lunge_speed * maxf(left - lunge_wait, 0.0)
	var ahead := minf(_s_lunge, way * a.strike_travel_share + lead)
	# The only foot to stand on (the other one kicks): one step, all the way.
	if _s_free[1 - i]:
		ahead = _s_lunge
	return Vector3(0.0, 0.0, -minf(ahead, a.strike_max_stride_legs * leg))


## The body's velocity (fighter space, m/s): the lunge's own once it runs,
## else the drawn travel's.
func _strike_velocity() -> Vector2:
	return Vector2(0.0, lunge_speed) if lunge_speed > 0.0 and lunge_wait <= 0.0 else _s_vel


## Which way the body travels (fighter space, unit; zero standing): forward
## while the move still lunges, else the drawn travel.
func _strike_travel() -> Vector2:
	if _s_lunge > 0.0:
		return Vector2(0.0, 1.0)
	if _s_vel.length() > MIN_TRAVEL_SPEED:
		return _s_vel.normalized()
	return Vector2.ZERO


## How far strike foot `i` is off the track's spot (1 = time to step): its
## yaw over strike_step_deg, or its offset over strike_step_legs while the
## move lunges (where it is, or will be once the lunge has carried the body
## on: one step covers the lunge), else over strike_hold_legs (the track's
## small drifts are held through). A foot ahead along the travel isn't off:
## the body is still coming onto it (a step landed for the lunge's end).
func strike_lag(i: int) -> float:
	var a := Tuning.anim
	var d := Vector2(_s_off[i].x, -_s_off[i].z)  # fighter space
	var lunging := _s_lunge > 0.0
	var dist := _behind(d)
	# (A foot that has stepped waits for the body to come onto it first.)
	if lunging and not (_s_stepped[i] and d.y > 0.0):
		dist = maxf(dist, _behind(d - Vector2(0.0, _s_lunge)))
	var limit := a.strike_step_legs if lunging else a.strike_hold_legs
	# Not lunging, a foot the pose has pulled to the end of its leg steps
	# (once a step's own length off) rather than sliding after the body.
	if not lunging and not _swinging[i] \
			and _from_hip(i, _s_off[i]).length() >= strike_reach(i) - AT_REACH:
		limit = a.strike_step_legs
	return maxf(dist / maxf(limit * leg, 1e-3), absf(_s_yaw[i]) / deg_to_rad(a.strike_step_deg))


## Length of fighter-space offset `d` less any part ahead along the travel.
func _behind(d: Vector2) -> float:
	var u := _strike_travel()
	if u != Vector2.ZERO:
		d -= u * maxf(d.dot(u), 0.0)
	return d.length()


## Progress per second of strike foot `i`'s swing: strike_swing_time for a
## full walk step's way, a shorter way quicker, never under
## strike_min_swing_time (a quick flick reads as flicker).
func _strike_rate(i: int) -> float:
	var a := Tuning.anim
	var d := Vector2(_s_to[i].x - _s_off[i].x, _s_to[i].z - _s_off[i].z).length()
	var share := clampf(d / maxf(style.step_legs * leg, 1e-3), 0.0, 1.0)
	return 1.0 / maxf(a.strike_swing_time * share, maxf(a.strike_min_swing_time, 1e-3))


## Strike foot `i`'s offset from the track's spot now (ground space, m).
func strike_offset(i: int) -> Vector3:
	if not _swinging[i]:
		return _s_off[i]
	# In the air the foot is towed at the end of its leg, never left behind.
	return _in_reach(i, _s_off[i].lerp(_s_to[i], _strike_ease(i)))


## Strike foot `i`'s boot yaw off the track's now (rad).
func _strike_yaw(i: int) -> float:
	return lerpf(_s_yaw[i], 0.0, _strike_ease(i)) if _swinging[i] else _s_yaw[i]


## How far along the ground swinging strike foot `i` is (0..1): the boot
## lifts first and sets down last (Tuning.anim.strike_lift_first of the
## swing at each end), so a quick step never scuffs the floor.
func _strike_ease(i: int) -> float:
	var edge := Tuning.anim.strike_lift_first
	return _ease((_shape(i) - edge) / maxf(1.0 - 2.0 * edge, 1e-3))


## Strike foot `i`'s height over the track's (rig units): up its swing's arc.
func strike_height(i: int) -> float:
	if not _swinging[i]:
		return 0.0
	var s := _shape(i)
	if _s_drop[i]:
		return lerpf(_s_h[i], 0.0, _ease(s))
	var lift := style.lift * Tuning.anim.strike_lift
	if _s_drag[i]:
		lift = minf(lift, -toe_z * sin(deg_to_rad(Tuning.anim.strike_toe_drag_deg)))
	return lerpf(_s_h[i], 0.0, _ease(s)) + maxf(lift - _s_h[i], 0.0) * sin(PI * s)


## Pitch (rad, heel up) that keeps the toes of dragging strike foot `i` on
## the floor at its ankle's height now.
func _drag_pitch(i: int) -> float:
	return -asin(clampf(strike_height(i) / maxf(-toe_z, 1e-3), 0.0, 1.0))


## STRIKE: foot `i`'s ankle target and boot basis in body space, from the
## track's ankle (where advance() measured it: before the body overlays,
## which the leg IK then absorbs, so a fading walk sway doesn't drag a
## planted boot) and boot angle now (`pose`), and `body_from_ground`: moved
## by its offset, turned by its yaw, and swinging, raised up its arc from
## the floor (a crouching pose has the ankle under it, which ground_feet
## would lift back onto the floor, flattening the arc into a scuff).
func strike_foot(i: int, pose: Transform3D, body_from_ground: Transform3D) -> Transform3D:
	var o := body_from_ground.basis.orthonormalized()
	var turn := o * Basis(Vector3.UP, _strike_yaw(i)) * o.transposed()
	var g := _rest[i] + strike_offset(i)
	var h := strike_height(i)
	if h > 0.0:
		g.y = maxf(g.y, sole * body_scale.y) + h * body_scale.y
	var boot := turn * pose.basis
	# (Unless the track has raised the foot meanwhile: a kick, a knee.)
	if h > 0.0 and _s_drag[i] and not _s_free[i]:
		# Heel up about the toes, which stay on the floor.
		var pitch := _drag_pitch(i)
		boot = boot * Basis(Vector3.RIGHT, pitch)
		g.y = (sole * cos(pitch) + toe_z * sin(pitch)) * body_scale.y
	return Transform3D(boot, body_from_ground * g)


## Settling done: both feet down in the stance.
func settled() -> bool:
	return _settled[LEFT] and _settled[RIGHT] and not _swinging[LEFT] and not _swinging[RIGHT]


## Advance the cycle by `dphi` (share of a cycle). The right foot's phase
## drifts toward its lag behind the left (Tuning.anim walk_rhythm_*: feet
## out of step, as a walk resumes mid-swing, fall back in over a step or
## two); a planted
## foot lifts off once past the duty, a swinging one lands at the end of its
## cycle.
func _step(dphi: float) -> void:
	var a := Tuning.anim
	var err := wrapf(fposmod(phase - _lag, 1.0) - _psi_r, -0.5, 0.5)
	var rate := 1.0 + clampf(err * a.walk_rhythm_gain, -a.walk_rhythm_max_rate, a.walk_rhythm_max_rate)
	var raw_l := phase + dphi
	var raw_r := _psi_r + dphi * rate
	phase = fposmod(raw_l, 1.0)
	_psi_r = fposmod(raw_r, 1.0)
	_foot_step(LEFT, raw_l >= 1.0)
	_foot_step(RIGHT, raw_r >= 1.0)


func _foot_step(i: int, wrapped: bool) -> void:
	var psi := local_phase(i)
	if _swinging[i]:
		if wrapped:
			_land(i)
		else:
			_progress[i] = maxf(_progress[i], (psi - _lift_psi[i]) / maxf(1.0 - _lift_psi[i], 1e-3))
	elif wrapped:
		# A long frame carried it past its whole swing: it lands where this
		# step lands (the feet skip ahead with the hitch, never a step).
		_spot[i] = _neutral(i) + _stride * (_land_at - psi)
		_spot_yaw[i] = _rest_yaw(i)
	elif psi >= _duty or _overreach(i):
		_lift_off(i)
		_lift_psi[i] = psi


## Planted foot `i` left too far from its spot under the hips (the body
## turned away mid-stance): it steps now (Tuning.anim.walk_max_reach).
func _overreach(i: int) -> bool:
	var off := _spot[i] - _neutral(i)
	return Vector2(off.x, off.z).length() > Tuning.anim.walk_max_reach * leg


func _lift_off(i: int) -> void:
	_spot_pitch[i] = _stance_pitch(i)
	_spot_h[i] = 0.0
	_aim[i] = _target(i)
	_aim_yaw[i] = _target_yaw(i)
	_swinging[i] = true
	_progress[i] = 0.0
	_through[i] = 0.0


## Foot `i` down: on its aim once past the middle of its swing, else (a
## swing cut short) where it is.
func _land(i: int) -> void:
	var full := _progress[i] >= 0.5
	_spot[i] = _aim[i] if full else ground_spot(i)
	_spot_yaw[i] = _aim_yaw[i] if full else lerp_angle(_spot_yaw[i], _aim_yaw[i], _ease(_shape(i)))
	_swinging[i] = false
	_progress[i] = 0.0
	_since_land[i] = 0.0
	_held[i] = false
	foot_down.emit(i)


## Swinging feet re-aim at their landing spot (Tuning.anim.walk_aim_rate:
## a turn or a change of speed moves it), less and less as they come down
## (a foot about to land is committed to its spot), but only while the aim
## is within Tuning.anim.walk_aim_slack of it: a turn late in the swing
## still pulls the foot round instead of landing it off to the side. Coming
## down, that pull fades with the foot's height (sin of the arc), so a foot
## never sweeps along the floor onto a moved spot; what is left over the
## catch step takes up (_overreach).
func _chase_aims(delta: float) -> void:
	if _mode == Mode.TURN:
		# Turn steps land where the body will want them (the lead): the aim
		# turns with the body, like the boot's yaw does.
		for i in 2:
			if _swinging[i]:
				_aim[i] = _target(i)
				_aim_yaw[i] = _target_yaw(i)
		return
	var a := Tuning.anim
	var k := 1.0 - exp(-a.walk_aim_rate * delta)
	var slack := a.walk_aim_slack * leg
	for i in 2:
		if _swinging[i] and not _held[i]:
			var to := _target(i)
			var d := Vector2(to.x - _aim[i].x, to.z - _aim[i].z).length()
			var s := _shape(i)
			var free := 1.0 - _ease(s) * minf(1.0, slack / maxf(d, 1e-6))
			if s > 0.5:
				free *= sin(PI * s)
			_aim[i] = _aim[i].lerp(to, k * free)
			_aim_yaw[i] = lerp_angle(_aim_yaw[i], _target_yaw(i), k * free)


## How far along its arc swinging foot `i` is (0..1).
func _shape(i: int) -> float:
	return _progress[i]


## A swinging foot starts a new swing from where it is now (position,
## height, yaw, pitch), so a new target or timing doesn't pop it.
func _rebase(i: int) -> void:
	var e := _ease(_shape(i))
	var h := _swing_height(i)
	var pitch := lerpf(_spot_pitch[i], _land_pitch(), e)
	_spot_yaw[i] = lerp_angle(_spot_yaw[i], _aim_yaw[i], e)
	_spot[i] = _spot[i].lerp(_aim[i], e)
	_spot_h[i] = h
	_spot_pitch[i] = pitch
	_progress[i] = 0.0
	_through[i] = 0.0
	_held[i] = false


## Ground spots ride with the ground: back by the body's travel, turned
## against its yaw.
## Skidding (`skid`: this frame's travel brakes), planted feet slide on
## with Tuning.anim.dash_skid_slide of it.
func _carry(moved: Vector2, turned: float, skidding: bool) -> void:
	var shift := Vector3(moved.x, 0.0, -moved.y)
	var rot := Basis(Vector3.UP, -turned)
	var skid := Tuning.anim.dash_skid_slide if skidding else 0.0
	for i in 2:
		var slide := skid if not _swinging[i] else 0.0
		_spot[i] = rot * (_spot[i] - shift * (1.0 - slide))
		_aim[i] = rot * (_aim[i] - shift)
		_spot_yaw[i] -= turned
		if _mode == Mode.WALK:
			_aim_yaw[i] -= turned  # a walk's landing angle is on the ground (it leads the turn)


## Stride, duty, rhythm, landing spots and lift for this speed and direction.
func _derive() -> void:
	var st := style
	var ax := absf(axis.x)
	_side = ax / maxf(ax + absf(axis.y), 1e-6)
	_share = clampf(speed / maxf(walk_speed, 0.01), 0.0, 1.0)
	var fwd_step := lerpf(st.step_legs, st.step_legs * st.back_step_scale, back)
	var full_step := lerpf(fwd_step, st.side_step_legs, _side) * leg
	var paced := clampf(pace / maxf(walk_speed, 0.01), 0.0, 1.0)
	var step := full_step * maxf(st.min_step_ratio, pow(paced, st.slow_step_exp))
	var full_duty := lerpf(lerpf(st.duty, st.back_duty, back), st.side_duty, _side)
	_duty = lerpf(st.slow_duty, full_duty, paced)
	_yaw_bend = _turn_rate / maxf(pace, MIN_TRAVEL_SPEED) if _mode == Mode.WALK else 0.0
	# Turning sharply the steps shorten (and quicken), so the body doesn't
	# turn too far over one planted boot.
	var stance_turn := absf(_yaw_bend) * _duty * 2.0 * step
	var most := deg_to_rad(Tuning.anim.walk_stance_turn_max_deg)
	if stance_turn > most:
		# (Down to two-frame swings at the lock-on's fastest turn. Longer steps
		# there wring the knees far worse: gait_probe only=turn rate=720.)
		step = maxf(step * most / stance_turn, full_step * st.min_step_ratio)
	_cycle = maxf(2.0 * step, MIN_CYCLE)
	_swing_time = (1.0 - full_duty) * 2.0 * full_step / maxf(walk_speed, 0.01)
	_stride = Vector3(axis.x, 0.0, -axis.y) * _cycle
	_full_cycle = 2.0 * full_step
	_land_at = 0.5 * _duty
	# Sideways: a narrower stance (the trailing foot crosses over) and the
	# crossing foot a boot length + side_step_gap ahead, so the boots pass.
	# Only a strafe: circling, the direction passes sideways for a moment and
	# the feet keep the stance (else they bunch up and glide round outside).
	var a := Tuning.anim
	_turning = clampf(absf(_curve) * _cycle / deg_to_rad(a.walk_turn_stance_deg), 0.0, 1.0)
	var strafe := _side * (1.0 - _turning)
	_width = lerpf(st.stance_width, st.side_stance_width, strafe) * body_scale.x
	_stagger = (heel_z - toe_z + a.side_step_gap) * body_scale.z * strafe
	var lift_scale := lerpf(1.0, st.back_lift_scale, back) * lerpf(1.0, st.side_lift_scale, _side)
	_lift = st.lift * lift_scale * sqrt(step / maxf(full_step, 1e-3))


static func _ease(t: float) -> float:
	return 0.5 - 0.5 * cos(PI * clampf(t, 0.0, 1.0))


## Phase of foot `i` in its own cycle (0 = landing).
func local_phase(i: int) -> float:
	return phase if i == LEFT else _psi_r


func planted(i: int) -> bool:
	return not _swinging[i]


func mode() -> Mode:
	return _mode


## Length of one cycle (two steps) now (m).
func cycle_length() -> float:
	return _cycle


## Share of a cycle a foot stays planted now.
func current_duty() -> float:
	return _duty


## Foot `i`'s spot with the body standing over it: its side of the stance,
## centered stance_back behind the hips, the crossing foot ahead going
## sideways (ground space).
func _neutral(i: int) -> Vector3:
	var x := _width * (-0.5 if i == LEFT else 0.5)
	# This foot's share of the stagger: +1 passing ahead (by side_cross_ahead
	# of it), -1 the other one (behind by the rest).
	var c := _cross_side if i == LEFT else -_cross_side
	var ahead := style.side_cross_ahead
	var z := style.stance_back * body_scale.z + _stagger * (-ahead * maxf(c, 0.0) + (1.0 - ahead) * maxf(-c, 0.0))
	return Vector3(x, 0.0, z)


func _rest_yaw(i: int) -> float:
	return deg_to_rad(style.toe_out_deg) * (1.0 if i == LEFT else -1.0)


## Where foot `i`'s swing lands: walking, its landing spot ahead of the
## body plus the travel the body still makes before it lands (a spot on the
## ground, not on the body); settling, its spot in the stance.
## Turning in place, its spot in the stance turned and shifted ahead by the
## turn's lead.
func _target(i: int) -> Vector3:
	var stance := Vector3(_rest[i].x, 0.0, _rest[i].z)
	if _mode == Mode.SETTLE or _mode == Mode.SKID:
		return stance
	if _mode == Mode.TURN:
		return Basis(Vector3.UP, _lead_yaw) * stance + _lead_shift
	var dist := _to_mid_stance(i)
	return Basis(Vector3.UP, _turn_ahead(dist)) * _neutral(i) + _ahead(dist)


## The boot's yaw where foot `i`'s swing lands (body-relative): the stance's
## toe-out, plus the turn's lead (turning in place), or as far as the body
## will have turned by the middle of the foot's stance (walking while
## turning: the body then turns over the boot half before, half after).
func _target_yaw(i: int) -> float:
	match _mode:
		Mode.TURN:
			return _rest_yaw(i) + _lead_yaw
		Mode.WALK:
			return _rest_yaw(i) + _turn_ahead(_to_mid_stance(i))
	return _rest_yaw(i)


## Travel left (m) until swinging foot `i` has landed and stands under the hips.
func _to_mid_stance(i: int) -> float:
	return _cycle * (_land_at + 1.0 - local_phase(i))


## How far the walking body turns (rad, + = left) over `dist` more m of
## travel, at most Tuning.anim.walk_turn_lead_max_deg.
func _turn_ahead(dist: float) -> float:
	var most := deg_to_rad(Tuning.anim.walk_turn_lead_max_deg)
	return clampf(_yaw_bend * dist, -most, most)


## Where the body will be after `dist` more m of travel (ground space): along
## the stride axis, bending with the travel's curve and the body's turn (at most
## Tuning.anim.walk_curve_max_deg), so a circling walk's footfalls land on
## its circle, not outside it.
func _ahead(dist: float) -> Vector3:
	var bend := clampf((_curve + _yaw_bend) * dist, -deg_to_rad(Tuning.anim.walk_curve_max_deg),
		deg_to_rad(Tuning.anim.walk_curve_max_deg))
	var d := axis * dist
	if absf(bend) > 1e-4:
		# The chord of an arc of length `dist` turning `bend`: half the bend
		# off the axis, sin(b/2)/(b/2) as long.
		var half := 0.5 * bend
		d = Vector2.from_angle(axis.angle() + half) * dist * sin(half) / half
	return Vector3(d.x, 0.0, -d.y)


## Foot `i` on the floor now (ground space): its spot, or along its swing.
func ground_spot(i: int) -> Vector3:
	if not _swinging[i]:
		return _spot[i]
	return _spot[i].lerp(_aim[i], _ease(_shape(i)))


## Height of swinging foot `i` above the floor (rig units): down from where
## the swing started, up an arc as high as the lift (less what it started
## with).
func _swing_height(i: int) -> float:
	var s := _shape(i)
	return lerpf(_spot_h[i], 0.0, _ease(s)) + maxf(_lift - _spot_h[i], 0.0) * sin(PI * s)


## Boot pitch (rad, + = toes up) of planted foot `i`: forward it lands heel
## first, rolls flat and pushes off its toes; backpedaling the same played
## backward in time; sideways flat.
func _stance_pitch(i: int) -> float:
	var amount := absf(axis.y) * _roll
	if amount < 1e-3:
		return 0.0
	var st := style
	var psi := minf(local_phase(i), _duty)
	var u := psi if axis.y > 0.0 else _duty - psi
	var heel := _duty * st.heel_roll
	var toe := _duty * st.toe_roll
	var p := 0.0
	if heel > 0.0 and u < heel:
		p = deg_to_rad(st.heel_strike_deg) * (1.0 - _ease(u / heel))
	elif toe > 0.0 and u > _duty - toe:
		p = -deg_to_rad(st.toe_off_deg) * _ease((u - (_duty - toe)) / toe)
	return p * amount


## The pitch a swing lands with: heel first forward, toes first back.
func _land_pitch() -> float:
	var st := style
	var p := deg_to_rad(st.heel_strike_deg) if axis.y > 0.0 else -deg_to_rad(st.toe_off_deg)
	return p * absf(axis.y) * _roll


## Ankle target (origin) and boot basis of foot `i` in body space
## (`body_from_ground`: ground space -> FighterVisual's body node): on its
## spot, pitched about the heel (toes up) or the toe (heel up), up its arc
## while swinging.
func foot(i: int, body_from_ground: Transform3D) -> Transform3D:
	var p := _spot[i]
	var yaw := _spot_yaw[i]
	var pitch := 0.0
	var h := 0.0
	if _swinging[i]:
		var e := _ease(_shape(i))
		p = p.lerp(_aim[i], e)
		yaw = lerp_angle(yaw, _aim_yaw[i], e)
		pitch = lerpf(_spot_pitch[i], _land_pitch(), e)
		h = _swing_height(i)
	else:
		pitch = _stance_pitch(i)
	var turn := Basis(Vector3.UP, yaw)
	var zp := heel_z if pitch > 0.0 else toe_z
	var pivot := body_from_ground * Vector3(p.x, 0.0, p.z) + turn * Vector3(0.0, 0.0, zp)
	var rel := Vector3(0.0, sole * cos(pitch) + zp * sin(pitch), sole * sin(pitch) - zp * cos(pitch))
	return Transform3D(turn * Basis(Vector3.RIGHT, pitch), pivot + turn * rel + Vector3(0.0, h, 0.0))


## The body's share of the walk (before the weight): joint -> rotation delta
## (deg; the spin joint's yaw turns the pelvis, the waist turns the rest
## back) and ROOT -> body offset (rig units). Everything grows with the
## speed, so a walk starting or stopping eases in and out.
func body_overlay() -> Dictionary:
	var s := turn_share
	var out := {}
	if s <= 0.0:
		out = _walk_body()
	else:
		out = _turn_body()
		for j: StringName in out:
			out[j] = (out[j] as Vector3) * s
		if s < 1.0:
			var walk := _walk_body()
			for j: StringName in walk:
				out[j] = (out.get(j, Vector3.ZERO) as Vector3) + (walk[j] as Vector3) * (1.0 - s)
	# Striking, the move's track poses the body.
	if strike_share > 0.0:
		for j: StringName in out:
			out[j] = (out[j] as Vector3) * (1.0 - strike_share)
	return out


## The walk's share of body_overlay.
func _walk_body() -> Dictionary:
	var st := style
	var r := _share
	var s := _side
	var out := {}
	# Weight over the planted foot (+ = right), from each foot's stance.
	var over := _load(RIGHT) - _load(LEFT)
	var crouch := lerpf(st.crouch, st.side_crouch, s) * sqrt(r)
	var bob := st.bounce * r * (1.0 - 2.0 * _dip())
	out[ROOT] = Vector3(st.sway * (1.0 - s) * r * over, bob - crouch, 0.0)
	# Feet apart fore-aft (+ = right foot ahead, beyond the sideways stagger)
	# against a full step, and apart sideways beyond the stance (+ = spread,
	# - = crossed).
	var ref := maxf(st.step_legs * leg, 1e-3)
	var pl := ground_spot(LEFT)
	var pr := ground_spot(RIGHT)
	var stagger := _neutral(LEFT).z - _neutral(RIGHT).z
	var q := clampf((pl.z - pr.z - stagger) / ref, -1.0, 1.0) * r
	var spread := clampf((pr.x - pl.x - _width) / ref, -1.0, 1.0)
	var lean := (-st.lean_deg * maxf(fwd, 0.0) + st.back_lean_deg * maxf(-fwd, 0.0)) * r
	var roll := (-st.side_lean_deg * lat - st.roll_deg * (1.0 - s) * over) * r
	# Crossing over sideways the pelvis turns with the legs (the hip of the
	# foot passing ahead comes forward), opening back as the legs spread.
	var side_ref := maxf(st.side_step_legs * leg, 1e-3)
	var cross := clampf((_width - (pr.x - pl.x)) / side_ref, -1.0, 1.0)
	var yaw := st.hip_yaw_deg * q - st.side_hip_yaw_deg * cross * _cross_side * s * r
	var twist := -st.twist_deg * q
	out[&"spin"] = Vector3(0.0, yaw, 0.0)
	out[&"torso"] = Vector3(lean, -yaw, roll)
	out[&"chest"] = Vector3(0.0, twist, 0.0)
	out[&"head"] = -Vector3(lean, twist, roll) * st.head_keep
	var guard := back * (1.0 - s) * r
	var swing := st.arm_swing_deg * q
	var pump := st.elbow_pump_deg * q
	var carry := st.back_guard_deg * guard - st.arm_drop_deg * r - st.side_arm_deg * s * r * spread
	var elbow := st.back_guard_elbow_deg * guard
	var arms_out := st.arm_out_deg * r
	out[&"sh_l"] = Vector3(swing + carry, 0.0, -arms_out)
	out[&"sh_r"] = Vector3(-swing + carry, 0.0, arms_out)
	out[&"el_l"] = Vector3(pump + elbow, 0.0, 0.0)
	out[&"el_r"] = Vector3(-pump + elbow, 0.0, 0.0)
	return out


## Turning in place: the body dips while a foot is up (Tuning.anim
## turn_bob) and the arms swing against the stepping leg (turn_arm_deg);
## FighterVisual's turn lead turns the chest and head.
func _turn_body() -> Dictionary:
	var a := Tuning.anim
	var up := 0.0
	for i in 2:
		if _swinging[i]:
			var s := sin(PI * _shape(i)) * (1.0 if i == RIGHT else -1.0)
			up = s if absf(s) > absf(up) else up
	return {
		ROOT: Vector3(0.0, -absf(up) * a.turn_bob, 0.0),
		&"sh_l": Vector3(up * a.turn_arm_deg, 0.0, 0.0),
		&"sh_r": Vector3(-up * a.turn_arm_deg, 0.0, 0.0),
	}


## 0..1: how much foot `i` carries the body (a bump over its stance).
func _load(i: int) -> float:
	var u := fposmod(local_phase(i) - 0.5 * _duty + 0.5, 1.0) - 0.5
	return 0.5 + 0.5 * cos(TAU * u)


## 0..1: how low the body is (1 = bottom of a footfall's dip): one dip per
## footfall, bounce_low_at into the stance (time-reversed backpedaling),
## narrower and sharper with bounce_sharpness; two feet down together dip
## once.
func _dip() -> float:
	var st := style
	var low_fwd := st.bounce_low_at * 0.5 * _duty
	var w := smoothstep(-TIME_BLEND, TIME_BLEND, axis.y)
	var low := lerpf(_duty - low_fwd, low_fwd, w)
	var d := 0.0
	for i in 2:
		var u := fposmod(local_phase(i) - low + 0.5, 1.0) - 0.5
		if absf(u) < 0.25:
			d += pow(0.5 + 0.5 * cos(TAU * 2.0 * u), st.bounce_sharpness)
	return minf(d, 1.0)
