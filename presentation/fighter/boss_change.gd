class_name BossChange
extends RefCounted
## The final boss's two changes as they are drawn (docs/SPEC_story.md §10.3;
## presentation only): his poses, where his body and his sword are, and the
## camera's shots, all worked out from the sim's state frame and the beats in
## Tuning.boss, so a rollback or a restart in place needs nothing here.
##
## BLADE (sword -> Dragon Hand): he drives the greatsword into the floor and
## walks past it. GOLD (-> Golden Emperor): in the sim he never leaves his
## spot; drawn, he leaps into the mountain of gold (`dive_spot`, from
## Arena.boss_dive_spot; FighterVisual.dive_spot) and bursts out of it back to
## that spot. Without one (another stage) he goes up and down in place.

enum Kind { NONE, BLADE, GOLD }

const E_IN := MoveTracks.EASE_IN
const E_OUT := MoveTracks.EASE_OUT
const E_IN_OUT := MoveTracks.EASE_IN_OUT
const LIN := MoveTracks.LINEAR
## Shots of the last change (`shot`) treated apart.
const WAVE_SHOT := 2
const CHASE_SHOT := 3


static func kind_of(f: Fighter) -> Kind:
	if f == null or not f.in_form_change():
		return Kind.NONE
	return Kind.GOLD if f.def.fresh_health else Kind.BLADE


## The smoothed frame of the change (`fraction` as in SmoothedVisual).
static func frame_of(f: Fighter, fraction: float) -> float:
	return maxf(f.state_frame() + (fraction - 1.0 if SmoothedVisual.enabled else 0.0), 0.0)


static func length_of(kind: Kind) -> int:
	return Tuning.boss.golden_transition_frames if kind == Kind.GOLD else Tuning.boss.blade_change_frames


# --- the body ------------------------------------------------------------------

## His key poses: [frame, pose, ease], sampled like a StateTracks track.
static func keys_of(kind: Kind) -> Array:
	var b := Tuning.boss
	if kind == Kind.BLADE:
		var rise := float(b.blade_rise_frame)
		var up := float(b.blade_raise_frame)
		var plant := float(b.blade_plant_frame)
		var off := float(b.blade_release_frame)
		var crack := float(b.blade_knuckle_frame)
		return [
			[0.0, &"idle", LIN], [9.0, &"change_blade_kneel", E_OUT], [rise, &"change_blade_kneel", LIN],
			[up, &"change_blade_raise", E_IN_OUT], [plant - 6.0, &"change_blade_raise", LIN],
			[plant, &"change_blade_drive", E_IN], [off - 6.0, &"change_blade_drive", LIN],
			[off + 12.0, &"idle", E_IN_OUT], [crack - 8.0, &"idle", LIN],
			[crack, &"change_knuckles_l", E_OUT], [crack + 10.0, &"change_knuckles_l", LIN],
			[crack + 16.0, &"change_knuckles_r", E_OUT], [crack + 26.0, &"change_knuckles_r", LIN],
			[float(b.blade_change_frames), &"idle", E_IN_OUT],
		]
	var look := float(b.golden_look_frame)
	var stand := float(b.golden_rise_frame)
	var wave := float(b.golden_wave_frame)
	var leap := float(b.golden_leap_frame)
	var dive := float(b.golden_dive_frame)
	var burst := float(b.golden_burst_frame)
	var land := float(b.golden_land_frame)
	return [
		[0.0, &"idle", LIN], [10.0, &"gilded_kneel", E_OUT], [look, &"gilded_kneel", LIN],
		[look + 14.0, &"change_look", E_IN_OUT], [stand, &"change_look", LIN],
		[wave - 6.0, &"change_wave_load", E_IN_OUT], [wave - 2.0, &"change_wave_load", LIN],
		[wave + 4.0, &"phase_turn", E_OUT], [wave + 26.0, &"phase_turn", LIN],
		[leap - 12.0, &"change_leap_load", E_IN_OUT], [leap - 3.0, &"change_leap_load", LIN],
		[leap + 5.0, &"change_leap", E_OUT], [lerpf(leap, dive, 0.5), &"change_dive", E_IN_OUT],
		[burst - 1.0, &"change_dive", LIN], [burst, &"phase_turn", LIN], [land - 16.0, &"phase_turn", LIN],
		[land - 3.0, &"change_leap", E_IN_OUT], [land + 2.0, &"change_land", E_OUT],
		[land + 20.0, &"change_land", LIN], [land + 32.0, &"phase_turn", E_OUT],
		[land + 62.0, &"phase_turn", LIN], [float(b.golden_transition_frames), &"idle", E_IN_OUT],
	]


## The pose at `frame`; `gold_yaw` (deg, + = left): where the gold is from him.
static func pose(kind: Kind, frame: float, gold_yaw: float, base: Dictionary) -> Dictionary:
	var length := float(length_of(kind))
	var keys := keys_of(kind)
	for k: Array in keys:
		k[0] = float(k[0]) / length
	var out := MoveTracks.sample_keys(keys, frame / length, base)
	if kind == Kind.GOLD:
		var b := Tuning.boss
		var w := smoothstep(b.golden_look_frame, b.golden_look_frame + 16.0, frame) \
				* (1.0 - smoothstep(b.golden_rise_frame, b.golden_wave_frame - 4.0, frame))
		if w > 0.0:
			var most := Tuning.anim.change_look_yaw
			out[&"torso"] += Vector3(0, clampf(gold_yaw, -most.x, most.x) * w, 0)
			out[&"head"] += Vector3(0, clampf(gold_yaw, -most.y, most.y) * w, 0)
	return out


## Under the gold: nothing of him is drawn, and his body changes here.
static func is_buried(kind: Kind, frame: float) -> bool:
	return kind == Kind.GOLD and frame < Tuning.boss.golden_burst_frame and frame >= bury_frame()


static func bury_frame() -> float:
	return Tuning.boss.golden_dive_frame + Tuning.anim.change_bury_frames


## Height (m) of the body drawn: the old one's until he is under the gold (the
## sim has had the new form since the change began).
static func drawn_height(boss: Fighter) -> float:
	var h := boss.tuning.body_height
	if kind_of(boss) == Kind.GOLD and boss.state_frame() < Tuning.boss.golden_burst_frame:
		h *= boss.base_def().body_scale.y / boss.def.body_scale.y
	return h


## Yaw (deg, + = left) from `at`'s facing to the gold.
static func gold_yaw(at: Transform3D, spot: Vector3) -> float:
	var to := at.basis.orthonormalized().inverse() * (spot - at.origin)
	return rad_to_deg(atan2(-to.x, -to.z)) if Vector2(to.x, to.z).length() > 1.0 else 0.0


## Where he is drawn at `frame` of the last change, `home` being his place in
## the sim and `height` his body's.
static func body_transform(home: Transform3D, spot: Vector3, frame: float, height: float) -> Transform3D:
	var b := Tuning.boss
	var a := Tuning.anim
	var out := home
	var to := spot - home.origin
	var yaw := 0.0
	if Vector2(to.x, to.z).length() > 1.0:
		yaw = deg_to_rad(gold_yaw(home, spot))
	# He turns to the gold after the wave of fire, and flies out of it facing the ring.
	var turned := smoothstep(b.golden_leap_frame - 30.0, b.golden_leap_frame - 14.0, frame)
	if frame < b.golden_burst_frame:
		out.basis = Basis(Vector3.UP, yaw * turned) * home.basis
	if frame <= b.golden_leap_frame or frame >= b.golden_land_frame:
		return out
	if frame < b.golden_burst_frame:
		var u := (frame - b.golden_leap_frame) / float(b.golden_dive_frame - b.golden_leap_frame)
		var path := func(k: float) -> Vector3:
			return home.origin.lerp(spot, k) + Vector3.UP * (4.0 * a.change_leap_height * k * (1.0 - k))
		out.origin = path.call(minf(u, 1.0))
		# Head first along his path, turned over his hips, and on down into the gold.
		var ahead: Vector3 = path.call(minf(u, 1.0)) - path.call(minf(u, 1.0) - 0.02)
		var flat := Vector2(ahead.x, ahead.z).length()
		var pitch := atan2(ahead.y, maxf(flat, 0.001))
		var over := smoothstep(0.2, 0.75, u)
		var hips := Vector3.UP * height * 0.5
		out.basis = out.basis * Basis(Vector3.RIGHT, (pitch - PI * 0.5) * over)
		out.origin += hips - out.basis.orthonormalized() * hips
		if u > 1.0:
			out.origin += ahead.normalized() * height * 2.0 * minf((frame - b.golden_dive_frame) / a.change_bury_frames, 1.0)
		return out
	var v := (frame - b.golden_burst_frame) / float(b.golden_land_frame - b.golden_burst_frame)
	var from := spot + Vector3.DOWN * height
	out.origin = from.lerp(home.origin, v) + Vector3.UP * (4.0 * a.change_return_height * v * (1.0 - v))
	return out


# --- the sword -----------------------------------------------------------------

## The greatsword (grip at the origin, blade along +Y) at `frame` of the first
## change, before scaling: in his hand (`hand`), then where it stands (`stood`).
## `blade`: grip to point (m).
static func sword_transform(hand: Transform3D, stood: Transform3D, facing: Basis, blade: float, frame: float) -> Transform3D:
	var b := Tuning.boss
	if frame >= b.blade_plant_frame:
		return stood
	var fwd := -facing.orthonormalized().z
	# On his knee he hangs on it, its point on the floor ahead of him.
	var dip := asin(clampf(hand.origin.y / blade, 0.0, 1.0))
	var prop := _pointing(fwd * cos(dip) + Vector3.DOWN * sin(dip), facing)
	var held := Quaternion(hand.basis.orthonormalized())
	var q := held.slerp(Quaternion(prop), smoothstep(0.0, 9.0, frame))
	q = q.slerp(Quaternion(stood.basis.orthonormalized()), smoothstep(b.blade_rise_frame, b.blade_raise_frame, frame))
	var down := smoothstep(b.blade_plant_frame - 6.0, b.blade_plant_frame, frame)
	return Transform3D(Basis(q), hand.origin.lerp(stood.origin, down * down))


## A basis whose +Y is `dir`, its flat across his facing.
static func _pointing(dir: Vector3, facing: Basis) -> Basis:
	var y := dir.normalized()
	var x := facing.orthonormalized().x
	x = (x - y * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


# --- the camera ----------------------------------------------------------------

## The shot at `frame`: [camera position, look point, shot index]. A new index
## is a cut. `home` = his place in the sim (drawn), `at` = where he is drawn,
## `size` = his body's height, `blade` = where his sword stands.
static func shot(kind: Kind, frame: float, home: Transform3D, at: Vector3, spot: Vector3, size: float, blade: Vector3) -> Array:
	var b := Tuning.boss
	var c := Tuning.camera
	var fwd := -home.basis.orthonormalized().z
	var right := fwd.cross(Vector3.UP)
	var p := frame / float(length_of(kind))
	if kind == Kind.BLADE:
		# Low in front of him, swinging slowly; closer once the sword is in.
		if frame < b.blade_release_frame:
			var a := deg_to_rad(lerpf(c.change_blade_yaw.x, c.change_blade_yaw.y, frame / b.blade_release_frame))
			return [home.origin + (fwd * cos(a) + right * sin(a)) * size * c.change_wide + Vector3.UP * size * 0.28,
					home.origin + fwd * size * 0.2 + Vector3.UP * size * 0.7, 0]
		var u := inverse_lerp(b.blade_release_frame, b.blade_change_frames, frame)
		var a2 := deg_to_rad(lerpf(c.change_hand_yaw.x, c.change_hand_yaw.y, u))
		return [at + (fwd * cos(a2) + right * sin(a2)) * size * c.change_close + Vector3.UP * size * 0.5,
				at + Vector3.UP * size * 0.74, 1]
	var to := spot - home.origin
	to.y = 0.0
	var gold := to.normalized() if to.length() > 1.0 else fwd
	var side := gold.cross(Vector3.UP)
	# The side of him his sword isn't on.
	var clear := 1.0 if (blade - home.origin).dot(right) < 0.0 else -1.0
	if frame < b.golden_look_frame:  # beaten, on one knee
		var a := deg_to_rad(lerpf(28.0, 16.0, frame / b.golden_look_frame)) * clear
		return [home.origin + (fwd * cos(a) + right * sin(a)) * size * c.change_close * 1.15 + Vector3.UP * size * 0.3,
				home.origin + Vector3.UP * size * 0.45, 0]
	if frame < b.golden_rise_frame:  # past his shoulder, what he sees
		var u := smoothstep(b.golden_look_frame, b.golden_rise_frame, frame)
		return [home.origin - gold * size * lerpf(1.35, 1.15, u) + side * size * 0.45 + Vector3.UP * size * 0.6,
				home.origin + gold * size * 6.0 - side * size * 0.3 + Vector3.UP * size * lerpf(0.7, 1.5, u), 1]
	if frame < b.golden_leap_frame - 26.0:  # the wave of fire, from the side of him with more ring
		var turn := deg_to_rad(c.change_wave_yaw)
		var from := fwd.rotated(Vector3.UP, turn)
		if (home.origin + from).length() > (home.origin + fwd.rotated(Vector3.UP, -turn)).length():
			from = fwd.rotated(Vector3.UP, -turn)
		return [home.origin + from * size * c.change_wave + Vector3.UP * size * 0.9,
				home.origin + Vector3.UP * size * 0.5, WAVE_SHOT]
	if frame < b.golden_burst_frame + c.change_burst_hold:  # after him, up to the mountain; it waits there
		var from := home.origin - gold * size * 1.9 + side * size * 0.6 + Vector3.UP * size * 0.7
		var follow := smoothstep(b.golden_leap_frame - 4.0, b.golden_leap_frame + 16.0, frame)
		var u := smoothstep(b.golden_leap_frame, b.golden_dive_frame, frame)
		var behind := at - gold * lerpf(size * 2.0, c.change_gold_back, u) + Vector3.UP * lerpf(size * 0.4, c.change_gold_up, u)
		var stay := smoothstep(b.golden_dive_frame - 14.0, b.golden_dive_frame, frame)
		var creep := clampf(inverse_lerp(b.golden_dive_frame, b.golden_burst_frame, frame), 0.0, 1.0)
		var far := spot - gold * (c.change_gold_back - creep * c.change_gold_creep) + Vector3.UP * c.change_gold_up
		var out := smoothstep(b.golden_burst_frame, b.golden_burst_frame + 10.0, frame)
		return [from.lerp(behind, follow).lerp(far, stay),
				(at + Vector3.UP * size * 0.4).lerp(spot, stay * (1.0 - out)), 3]
	# In the ring again, low: he comes down on it.
	var a := deg_to_rad(lerpf(c.change_land_yaw.x, c.change_land_yaw.y, inverse_lerp(0.7, 1.0, p))) * clear
	var near := home.origin + (fwd * cos(a) + right * sin(a)) * size * c.change_wide * 1.05 + Vector3.UP * size * 0.16
	return [near, at + Vector3.UP * size * 0.55, 4]


## The shot of `boss`'s change right now (`shot`), kept where a camera has room:
## inside its usual reach of the ring, except on its way to the gold.
static func shot_of(boss: Fighter) -> Array:
	var v := SmoothedVisual.of(boss) as FighterVisual
	if v == null:
		return []
	var s := shot(kind_of(boss), frame_of(boss, Engine.get_physics_interpolation_fraction()), v.home_transform(),
			v.render_transform().origin, v.change_spot(), drawn_height(boss), boss.planted_blade_position())
	if s[2] != CHASE_SHOT:
		var p: Vector3 = s[0]
		var flat := Vector2(p.x, p.z).limit_length(boss.director.arena_radius + Tuning.camera.radius_margin)
		s[0] = Vector3(flat.x, maxf(p.y, Tuning.camera.min_camera_height), flat.y)
	return s


## `f` stands between the camera and the boss in such a shot: not drawn (every
## view shows the same shot). Everyone is, as the wave of fire hits them.
static func hides(f: Fighter) -> bool:
	var boss := f.director.scene_boss() if f.director != null else null
	if boss == null or boss == f:
		return false
	var kind := kind_of(boss)
	if shot_weight(kind, frame_of(boss, Engine.get_physics_interpolation_fraction())) < 1.0:
		return false
	var s := shot_of(boss)
	if s.is_empty() or s[2] == WAVE_SHOT or s[2] == CHASE_SHOT:
		return false
	return StorySpectators.blocks(s[0], boss.global_position, f.global_position, Tuning.camera.change_clear_view)


## Weight of the shots over the usual framing: 1, easing out at the end.
static func shot_weight(kind: Kind, frame: float) -> float:
	var length := float(length_of(kind))
	return 1.0 - smoothstep(length - Tuning.camera.change_blend_out_frames, length, frame)


## The HUD's black bands over the scene, 0..1.
static func band_weight(kind: Kind, frame: float) -> float:
	return smoothstep(0.0, 10.0, frame) * shot_weight(kind, frame)
