class_name BeltLash
extends MeshInstance3D
## Presentation only: the Grappler's championship belt off its waist (Belt
## lasso): twirling over its hand, thrown straight out, round a caught
## victim, or coming back on a miss. A strap with gold plates, rebuilt each
## drawn frame in world space from the sim's state; it wears the fighter's own
## toon material (no shader of its own: web).

## Points along the strap, and on the loop round a caught victim.
const STRAP_POINTS := 14
const LOOP_POINTS := 10
## A side plate every this many points; the big one is at the free end.
const PLATE_EVERY := 4
## Share of a caught victim's height the loop sits at.
const LOOP_HEIGHT := 0.74

var _fighter: Fighter
var _arrays: ArrayMesh = ArrayMesh.new()
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()


## Whether `f`'s belt is off its waist now.
static func is_out(f: Fighter) -> bool:
	if f.lasso_reel_ratio() >= 0.0:
		return true
	var m := f.current_move()
	if m == null or m.hold_kind != &"lasso" or f.attack_phase() < 0:
		return false
	var v := Tuning.vfx
	return f.state_frame() >= v.lasso_unbuckle_frames \
			and f.state_frame() < m.startup + m.active + roundi(m.recovery * v.lasso_return_share)


func setup(f: Fighter, mat: Material) -> void:
	name = "BeltLash"
	_fighter = f
	mesh = _arrays
	material_override = mat
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Redraw it from the drawn fist (`hand`, world), the body facing `facing`'s -Z.
func refresh(hand: Vector3, facing: Basis) -> void:
	global_transform = Transform3D.IDENTITY
	var pts := _points(hand, -facing.z.normalized())
	_verts.clear()
	_normals.clear()
	_uvs.clear()
	_indices.clear()
	_strap(pts)
	var v := Tuning.vfx
	for i in range(PLATE_EVERY, pts.size() - 1, PLATE_EVERY):
		_plate(pts[i], pts[i] - pts[i - 1], v.lasso_plate_size * 0.6)
	_plate(pts[-1], pts[-1] - pts[-2], v.lasso_plate_size)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	_arrays.clear_surfaces()
	_arrays.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## The strap's middle line, fist to free end (world).
func _points(hand: Vector3, fwd: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var victim := _fighter.director.fighter_for_slot(_fighter.grabbed_victim_slot()) \
			if _fighter.lasso_reel_ratio() >= 0.0 and _fighter.director != null else null
	if victim != null:
		return _round_victim(hand, victim)
	var v := Tuning.vfx
	var m := _fighter.current_move()
	var f := float(_fighter.state_frame())
	if SmoothedVisual.enabled:
		f += Engine.get_physics_interpolation_fraction() - 1.0
	# How far out it is thrown: 0 twirling .. 1 full reach, back to 0 on a miss.
	var thrown := smoothstep(m.startup - v.lasso_throw_frames, m.startup, f)
	var back := clampf((f - m.startup - m.active) / maxf(m.recovery * v.lasso_return_share, 1.0), 0.0, 1.0)
	var reach := m.hitbox_offset.z + m.hitbox_length + m.hitbox_radius
	var tip := _fighter_ground() + fwd * reach + Vector3.UP * m.hitbox_offset.y
	tip = tip.lerp(hand + fwd * v.lasso_twirl_radius * 0.5 + Vector3.DOWN * hand.y * 0.6, back)
	var spin := f / Tuning.match_rules.tick_rate * v.lasso_twirl_turns * TAU
	for i in STRAP_POINTS:
		var s := float(i) / (STRAP_POINTS - 1)
		var a := spin - s * PI * 1.5  # the free end trails the fist
		var round_hand := hand + Vector3(cos(a), 0.0, sin(a)) * v.lasso_twirl_radius * sqrt(s) \
				+ Vector3.UP * v.lasso_twirl_lift * s
		var line := hand.lerp(tip, s) + Vector3.DOWN * sin(s * PI) * v.lasso_sag * (1.0 + back * 2.0)
		out.append(round_hand.lerp(line, thrown))
	return out


## Fist to the victim's chest, then once round it.
func _round_victim(hand: Vector3, victim: Fighter) -> PackedVector3Array:
	var out := PackedVector3Array()
	var at := SmoothedVisual.render_transform_of(victim).origin
	var mid := at + Vector3.UP * victim.tuning.body_height * LOOP_HEIGHT
	var to_hand := Vector3(hand.x - mid.x, 0.0, hand.z - mid.z).normalized()
	var r := Tuning.vfx.lasso_loop_radius
	var near := mid + to_hand * r
	for i in STRAP_POINTS:
		out.append(hand.lerp(near, float(i) / (STRAP_POINTS - 1)))
	for i in range(1, LOOP_POINTS + 1):
		out.append(mid + to_hand.rotated(Vector3.UP, TAU * i / LOOP_POINTS) * r)
	return out


func _fighter_ground() -> Vector3:
	return SmoothedVisual.render_transform_of(_fighter).origin


## A flat strap standing on edge along `pts` (a four-sided tube).
func _strap(pts: PackedVector3Array) -> void:
	var v := Tuning.vfx
	var uv := _slot_uv(FighterModel.Slot.PRIMARY_DARK)
	for i in pts.size() - 1:
		var frame := _frame(pts[i + 1] - pts[i])
		_box(pts[i], pts[i + 1], frame.x * v.lasso_strap_thickness * 0.5, frame.y * v.lasso_strap_width * 0.5, uv)


## A gold plate on the strap at `at`.
func _plate(at: Vector3, along: Vector3, size: float) -> void:
	var frame := _frame(along)
	var half := frame.z * size * 0.5
	_box(at - half, at + half, frame.x * Tuning.vfx.lasso_strap_thickness * 1.2, frame.y * size * 0.5,
			_slot_uv(FighterModel.Slot.GOLD))


## Axes of a piece running `along`: x = across it, y = its up, z = along.
static func _frame(along: Vector3) -> Basis:
	var z := along.normalized() if along.length_squared() > 1e-8 else Vector3.FORWARD
	var x := Vector3.UP.cross(z)
	x = x.normalized() if x.length_squared() > 1e-6 else Vector3.RIGHT
	return Basis(x, z.cross(x), z)


static func _slot_uv(slot: int) -> Vector2:
	return Vector2((slot + 0.5) / FighterModel.PALETTE_SIZE, 0.5)


## Box from `a` to `b`, half-extents `hx` / `hy` across, flat shaded.
func _box(a: Vector3, b: Vector3, hx: Vector3, hy: Vector3, uv: Vector2) -> void:
	var z := (b - a).normalized()
	_quad(a + hx - hy, a + hx + hy, b + hx + hy, b + hx - hy, hx.normalized(), uv)
	_quad(a - hx + hy, a - hx - hy, b - hx - hy, b - hx + hy, -hx.normalized(), uv)
	_quad(a + hx + hy, a - hx + hy, b - hx + hy, b + hx + hy, hy.normalized(), uv)
	_quad(a - hx - hy, a + hx - hy, b + hx - hy, b - hx - hy, -hy.normalized(), uv)
	_quad(a - hx - hy, a - hx + hy, a + hx + hy, a + hx - hy, -z, uv)
	_quad(b + hx - hy, b + hx + hy, b - hx + hy, b - hx - hy, z, uv)


## A face wound to be seen from the side `n` points to (Godot: clockwise).
func _quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, uv: Vector2) -> void:
	var base := _verts.size()
	for p: Vector3 in [p0, p1, p2, p3]:
		_verts.append(p)
		_normals.append(n)
		_uvs.append(uv)
	var order := [0, 1, 2, 0, 2, 3] if (p1 - p0).cross(p2 - p0).dot(n) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i: int in order:
		_indices.append(base + i)
