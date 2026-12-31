class_name BladeTrail
extends MeshInstance3D
## Presentation only: what makes the Emperor's greatsword readable. While he
## winds up, the blade heats up in the colour of the dodge that beats it
## (MoveData.dodge_answers: Tuning.vfx blade_swing_color = front dodge or
## backflip, blade_sway_color = side sway) and flares when it is time to dodge; while it
## cuts, the arc it sweeps hangs behind it in the same colour. Read from the
## sim every drawn frame, so a rollback or a cancel leaves nothing behind. The
## ribbon draws with the effect sprites' shader (no shader of its own: web).

var _fighter: Fighter
var _blade_mat: ShaderMaterial
var _glint: MeshInstance3D
var _arrays := ArrayMesh.new()
## The blade's line (guard, point) on the last drawn frames, oldest first,
## and each one's age (s).
var _from := PackedVector3Array()
var _to := PackedVector3Array()
var _age := PackedFloat32Array()
var _glow := 0.0


func setup(f: Fighter, blade_mat: ShaderMaterial) -> void:
	name = "BladeTrail"
	_fighter = f
	_blade_mat = blade_mat
	mesh = _arrays
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = FxMaterials.material(FxMaterials.Fx.SPRITE)
	FxMaterials.param(self, &"fx_shape", FxMaterials.Shape.TAIL)
	FxMaterials.param(self, &"fx_facing", FxMaterials.Facing.NODE)
	_glint = FxMaterials.sprite(FxMaterials.Shape.FLARE, Color.WHITE)
	_glint.name = "BladeGlint"
	_glint.top_level = true
	_glint.visible = false
	_glint.set_meta(FighterVisual.NO_AFTERIMAGE, true)
	set_meta(FighterVisual.NO_AFTERIMAGE, true)
	FxMaterials.param(_glint, &"fx_spin", Tuning.vfx.blade_glint_spin)
	add_child(_glint)


## The dodge colour of `m`.
static func color_of(m: MoveData) -> Color:
	return Tuning.vfx.blade_sway_color if m.dodged_by(InputFrame.Dodge.LEFT) else Tuning.vfx.blade_swing_color


## How hot the blade is in `m` at frame `f`: 0 .. 1 at the cue, held
## through the cut.
static func heat(m: MoveData, f: float) -> float:
	if f >= float(m.startup + m.active):
		return 0.0
	return clampf(f / float(maxi(m.tell_frame(Tuning.boss.blade_tell_lead_frames), 1)), 0.0, 1.0)


## `line`: the drawn blade (FighterVisual.blade_line, world).
func refresh(line: PackedVector3Array, delta: float) -> void:
	global_transform = Transform3D.IDENTITY
	var v := Tuning.vfx
	var m := _fighter.current_move()
	var cutting := false
	var hot := 0.0
	_glint.visible = false
	if m != null and m.dodge_answers != 0 and _fighter.current_state_name() == &"attack" and line.size() == 2:
		var f := float(_fighter.state_frame())
		var c := color_of(m)
		hot = heat(m, f)
		cutting = f >= float(m.startup - v.blade_trail_lead_frames) and f <= float(m.startup + m.active)
		FxMaterials.param(self, &"fx_color", c)
		var since := f - float(m.tell_frame(Tuning.boss.blade_tell_lead_frames))
		if since >= 0.0 and since < float(v.blade_glint_frames):
			var u := since / float(v.blade_glint_frames)
			_glint.visible = true
			_glint.global_position = line[0].lerp(line[1], v.blade_glint_at)
			_glint.scale = Vector3.ONE * v.blade_glint_size * lerpf(0.5, 1.0, sqrt(u))
			FxMaterials.param(_glint, &"fx_color", c)
			FxMaterials.param(_glint, &"fx_progress", u * u)
		if hot > 0.0:
			FighterModel.set_glow(_blade_mat, c, hot * v.blade_glow)
	if hot == 0.0 and _glow != 0.0:
		FighterModel.set_glow(_blade_mat, Color.WHITE, 0.0)
	_glow = hot
	_track(line, cutting, 0.0 if _fighter.hitstop_left() > 0 else delta)
	_draw_ribbon()


## Nothing of it left (the sword leaves the hand, a new round).
func clear() -> void:
	_from.clear()
	_to.clear()
	_age.clear()
	_arrays.clear_surfaces()
	_glint.visible = false
	if _glow != 0.0:
		FighterModel.set_glow(_blade_mat, Color.WHITE, 0.0)
		_glow = 0.0


func _track(line: PackedVector3Array, cutting: bool, delta: float) -> void:
	for i in _age.size():
		_age[i] += delta
	while not _age.is_empty() and _age[0] > Tuning.vfx.blade_trail_seconds:
		_from.remove_at(0)
		_to.remove_at(0)
		_age.remove_at(0)
	# (Up to the very blade: in hitstop it still settles where it hit.)
	if cutting and (_to.is_empty() or not _to[-1].is_equal_approx(line[1])):
		_from.append(line[0].lerp(line[1], Tuning.vfx.blade_trail_from))
		_to.append(line[1])
		_age.append(0.0)


func _draw_ribbon() -> void:
	if _arrays.get_surface_count() > 0:
		_arrays.clear_surfaces()
	if _age.size() < 2:
		return
	var v := Tuning.vfx
	# Between two drawn frames a fast cut turns a long way: follow the arc
	# round his shoulders, not the chord.
	var hub := SmoothedVisual.render_transform_of(_fighter).origin \
			+ Vector3.UP * _fighter.tuning.body_height * v.blade_trail_hub
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var steps := maxi(v.blade_trail_steps, 1)
	for i in _age.size():
		for k in (steps if i < _age.size() - 1 else 1):
			var u := float(k) / float(steps)
			var n := mini(i + 1, _age.size() - 1)
			var old := clampf(lerpf(_age[i], _age[n], u) / v.blade_trail_seconds, 0.0, 1.0)
			verts.append(hub + (_from[i] - hub).slerp(_from[n] - hub, u))
			verts.append(hub + (_to[i] - hub).slerp(_to[n] - hub, u))
			uvs.append(Vector2(0.0, old))
			uvs.append(Vector2(1.0, old))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	_arrays.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
