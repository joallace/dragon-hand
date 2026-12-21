class_name BeamVisual
extends Node3D
## Presentation only: draws a Beam's polyline (hands -> bend points -> head),
## rebuilt every frame from the beam's public points(). Each segment is a
## white-hot core cylinder inside a ragged, streaming flame shell; the head
## is a bigger ball of the same, with spinning glints at the head and at the
## hands. All on the shared effect shaders (FxMaterials.Fx; tint and flow on
## each mesh's own material), so a beam compiles no shader. Lives under the beam's
## SmoothedVisual, so points are placed relative to the beam's sim transform
## and ride the smoothed one. Never writes beam state.
##
## When the beam is removed, VfxManager takes this node over and calls
## dissipate(): the last layout freezes and breaks up from the hands to the
## head over Tuning.vfx.beam_fade_time (cores thin and dissolve, flames swell
## and fade, glints flare out), then the node frees itself.
##
## Fire (CharacterDef.ki_fx, the dragon generals): flames instead of ki
## (FxMaterials.set_fire, a bigger shell, hot glints). Breath (&"fire_breath"):
## drawn from the caster's drawn mouth (FighterVisual.mouth_position) instead
## of its hands, the first breath_widen_length m a cone flaring from
## breath_start_width of the beam's width; the sim's beam (hitboxes) is the
## same as any beam's.

var _beam: Beam
var _radius: float = 0.5
var _tint := Color.WHITE
var _seed := 0.0
var _elem := FxMaterials.Element.KI
## Breathing caster's visual (null: from the hands).
var _mouth: FighterVisual
var _flare_color := Color.WHITE
var _cores: Array[MeshInstance3D] = []
var _shells: Array[MeshInstance3D] = []
var _head_core: MeshInstance3D
var _head_shell: MeshInstance3D
var _head_flare: MeshInstance3D
var _hand_flare: MeshInstance3D
## Fade: seconds into it (< 0 while the beam is alive), and every part's
## frozen transform plus where it sits along the beam (0 = hands, 1 = head).
var _fade_t := -1.0
var _fade_parts: Array[MeshInstance3D] = []
var _fade_base: Array[Transform3D] = []
var _fade_along: PackedFloat32Array = PackedFloat32Array()
## Each fade part's kind (pieces cut at fade time aren't in _cores/_shells).
var _fade_kind: PackedByteArray = PackedByteArray()
enum _Part { CORE, SHELL, FLARE }

static var _cyl: CylinderMesh
static var _tube: CylinderMesh
static var _ball: SphereMesh
## The breath's flaring first segment (narrow end at -Y, the mouth).
static var _cone: CylinderMesh
static var _cone_tube: CylinderMesh


## `elem`: ki, or drawn as flames; `mouth`: a breathing caster's visual (the beam
## is drawn from its mouth), null for a beam from the hands.
func setup(beam: Beam, radius: float, tint: Color, elem: FxMaterials.Element = FxMaterials.Element.KI, mouth: FighterVisual = null) -> void:
	var v := Tuning.vfx
	_beam = beam
	_radius = radius
	_elem = elem
	var fire := elem != FxMaterials.Element.KI  # fire or ice: flame shaped
	_mouth = mouth
	_tint = FxMaterials.element_color(elem, tint) if fire else tint
	_flare_color = v.ice_flare_color if elem == FxMaterials.Element.ICE else v.fire_flare_color if fire else Color(_tint.lightened(0.5), 0.95)
	_seed = float(get_instance_id() % 97) / 97.0
	if _cone == null:
		_cone = CylinderMesh.new()
		_cone.top_radius = 0.5
		_cone.height = 1.0
		_cone.radial_segments = 16
		_cone.rings = 1
		_cone_tube = _cone.duplicate() as CylinderMesh
		_cone_tube.cap_top = false
		_cone_tube.cap_bottom = false
		_cone_tube.rings = 4
	_cone.bottom_radius = 0.5 * v.breath_start_width
	_cone_tube.bottom_radius = 0.5 * v.breath_start_width
	if _cyl == null:
		_cyl = CylinderMesh.new()
		_cyl.top_radius = 0.5
		_cyl.bottom_radius = 0.5
		_cyl.height = 1.0
		_cyl.radial_segments = 16
		_cyl.rings = 1
		_tube = _cyl.duplicate() as CylinderMesh
		_tube.cap_top = false
		_tube.cap_bottom = false
		_tube.rings = 4
		_ball = SphereMesh.new()
		_ball.radius = 0.5
		_ball.height = 1.0
		_ball.radial_segments = 20
		_ball.rings = 10
	var head := radius * v.beam_head_scale * 2.0
	_head_core = _part(_ball, FxMaterials.Fx.ENERGY_CORE)
	_head_core.scale = Vector3.ONE * head * v.beam_core_scale
	_head_shell = _part(_ball, FxMaterials.Fx.ENERGY_SHELL)
	_head_shell.scale = Vector3.ONE * head * v.beam_shell_scale * (v.fire_shell_grow if fire else 1.0)
	_head_flare = _flare(radius * v.beam_flare_scale)
	_hand_flare = _flare(radius * v.beam_flare_scale * 0.8)


func _process(delta: float) -> void:
	if _fade_t < 0.0:
		refresh()
		return
	_fade_t += delta
	var p := clampf(_fade_t / maxf(Tuning.vfx.beam_fade_time, 0.001), 0.0, 1.0)
	_apply_fade(p)
	if p >= 1.0:
		queue_free()


## The beam is gone: freeze the last layout and break up, then free.
func dissipate() -> void:
	if _fade_t >= 0.0:
		return
	if _beam != null and is_instance_valid(_beam):
		refresh()
	_beam = null
	_fade_t = 0.0
	# Cut the frozen segments into about beam_fade_pieces pieces (a straight
	# beam is one segment) so the break-up can sweep from hands to head; each
	# piece knows where its middle sits along the beam.
	var total := 0.0
	var drawn: Array[int] = []
	for i in _cores.size():
		if _cores[i].visible:
			drawn.append(i)
			total += _cores[i].transform.basis.y.length()
	var piece_len := total / maxf(float(Tuning.vfx.beam_fade_pieces), 1.0)
	var done := 0.0
	var spare := 0
	for i in drawn:
		var flow: Variant = (_cores[i].material_override as ShaderMaterial).get_shader_parameter(&"fx_flow")
		var core_t := _cores[i].transform
		var shell_t := _shells[i].transform
		var length := core_t.basis.y.length()
		var n := clampi(ceili(length / maxf(piece_len, 0.0001) - 0.001), 1, maxi(Tuning.vfx.beam_fade_pieces, 1))
		if _cores[i].mesh == _cone:
			n = 1  # the breath's flaring cone fades whole (cut, every piece would flare)
		var axis := core_t.basis.y / float(n)
		var start := core_t.origin - core_t.basis.y * 0.5
		for j in n:
			var core := _cores[i]
			var shell := _shells[i]
			if j > 0:
				# Hidden spares first, then new parts (one-off, at fade time).
				while spare < _cores.size() and _cores[spare].visible:
					spare += 1
				if spare < _cores.size():
					core = _cores[spare]
					shell = _shells[spare]
					spare += 1
				else:
					core = _part(_cyl, FxMaterials.Fx.ENERGY_CORE)
					shell = _part(_tube, FxMaterials.Fx.ENERGY_SHELL)
				core.visible = true
				shell.visible = true
				FxMaterials.param(core, &"fx_flow", flow)
				FxMaterials.param(shell, &"fx_flow", flow)
			var mid := start + axis * (float(j) + 0.5)
			core.transform = Transform3D(Basis(core_t.basis.x, axis, core_t.basis.z), mid)
			shell.transform = Transform3D(Basis(shell_t.basis.x, axis, shell_t.basis.z), mid)
			var along := (done + length * (float(j) + 0.5) / float(n)) / maxf(total, 0.0001)
			_add_fade_part(core, along, _Part.CORE)
			_add_fade_part(shell, along, _Part.SHELL)
		done += length
	_add_fade_part(_hand_flare, 0.0, _Part.FLARE)
	_add_fade_part(_head_core, 1.0, _Part.CORE)
	_add_fade_part(_head_shell, 1.0, _Part.SHELL)
	_add_fade_part(_head_flare, 1.0, _Part.FLARE)
	_apply_fade(0.0)


func is_dissipating() -> bool:
	return _fade_t >= 0.0


func _add_fade_part(mi: MeshInstance3D, along: float, kind: _Part) -> void:
	_fade_kind.append(kind)
	_fade_parts.append(mi)
	_fade_base.append(mi.transform)
	_fade_along.append(clampf(along, 0.0, 1.0))


## Fade look at progress p (0 = whole, 1 = gone): each part starts later the
## farther it is from the hands (beam_fade_sweep) and runs the rest.
func _apply_fade(p: float) -> void:
	var v := Tuning.vfx
	var sweep := clampf(v.beam_fade_sweep, 0.0, 0.95)
	for i in _fade_parts.size():
		var mi := _fade_parts[i]
		var q := clampf((p - sweep * _fade_along[i]) / (1.0 - sweep), 0.0, 1.0)
		var out := 1.0 - q
		var base := _fade_base[i]
		var is_flare := _fade_kind[i] == _Part.FLARE
		var is_shell := _fade_kind[i] == _Part.SHELL
		var is_head := mi == _head_core or mi == _head_shell
		var k: float
		if is_flare:
			k = 1.0 + q
			FxMaterials.param(mi, &"fx_color", Color(_flare_color, _flare_color.a * out))
		elif is_shell:
			var swell := v.energy_fade_swell if is_head else v.beam_fade_swell
			k = 1.0 + swell * (1.0 - out * out)
		else:
			k = 1.0 - (v.energy_fade_shrink if is_head else v.beam_fade_thin) * q
		if not is_flare:
			FxMaterials.param(mi, &"fx_dissolve", q)
		var b := base.basis
		if is_head or is_flare:
			b = b.scaled(Vector3.ONE * k)
		else:
			# Segments thin (core) or swell (shell) across, keep their length.
			b.x *= k
			b.z *= k
		mi.transform = Transform3D(b, base.origin)


## Lay the meshes along the beam's current points (public for tests).
func refresh() -> void:
	if _beam == null or not _beam.is_inside_tree():
		return
	var v := Tuning.vfx
	var to_local := _beam.global_transform.affine_inverse()
	var pts := PackedVector3Array()
	for p in _beam.points():
		pts.append(to_local * p)
	var breath: Variant = _breath_start()
	if breath != null:
		# From the drawn mouth (the visual's own, smoothed, space), the first
		# breath_widen_length m drawn as the flaring cone.
		pts[0] = breath
		var first := pts[1] - pts[0]
		if first.length() > v.breath_widen_length + 0.05:
			pts.insert(1, pts[0] + first.normalized() * v.breath_widen_length)
	var n := pts.size() - 1
	while _cores.size() < n:
		_cores.append(_part(_cyl, FxMaterials.Fx.ENERGY_CORE))
		_shells.append(_part(_tube, FxMaterials.Fx.ENERGY_SHELL))
	var last_dir := -_beam.global_basis.z
	var grow := v.fire_shell_grow if _elem != FxMaterials.Element.KI else 1.0
	for i in _cores.size():
		var core := _cores[i]
		var shell := _shells[i]
		var a := pts[mini(i, n)]
		var b := pts[mini(i + 1, n)]
		var seg := b - a
		var length := seg.length()
		var on := i < n and length > 0.0001
		core.visible = on
		shell.visible = on
		if not on:
			continue
		var cone := breath != null and i == 0
		core.mesh = _cone if cone else _cyl
		shell.mesh = _cone_tube if cone else _tube
		# Cylinder runs along local Y: Y = segment, X/Z any perpendicular pair.
		var y := seg / length
		var x := y.cross(Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		var d_core := _radius * 2.0 * v.beam_core_scale * (v.breath_core_scale if _mouth != null else 1.0)
		var d_shell := _radius * 2.0 * v.beam_shell_scale * grow
		core.transform = _seg_transform(x * d_core, y * length, z * d_core, (a + b) * 0.5)
		shell.transform = _seg_transform(x * d_shell, y * length, z * d_shell, (a + b) * 0.5)
		var world_dir := (_beam.global_basis * seg).normalized()
		last_dir = world_dir
		var flow := world_dir * v.beam_flow_speed
		FxMaterials.param(core, &"fx_flow", flow)
		FxMaterials.param(shell, &"fx_flow", flow)
	var head := pts[pts.size() - 1]
	_head_core.position = head
	_head_shell.position = head
	_head_flare.position = head
	_hand_flare.position = pts[0]
	var head_flow := last_dir * v.beam_flow_speed
	FxMaterials.param(_head_core, &"fx_flow", head_flow)
	FxMaterials.param(_head_shell, &"fx_flow", head_flow)


## Breath: the caster's drawn mouth in this node's space; null otherwise
## (or once its visual is gone).
func _breath_start() -> Variant:
	if _mouth == null or not is_instance_valid(_mouth) or not _mouth.is_inside_tree():
		return null
	return global_transform.affine_inverse() * _mouth.mouth_position()


## Whether the beam is drawn from a mouth (tests).
func is_breath() -> bool:
	return _mouth != null


func _seg_transform(x: Vector3, y: Vector3, z: Vector3, origin: Vector3) -> Transform3D:
	var basis := Basis.IDENTITY
	basis.x = x
	basis.y = y
	basis.z = z
	return Transform3D(basis, origin)


func _part(mesh: Mesh, fx: FxMaterials.Fx) -> MeshInstance3D:
	var v := Tuning.vfx
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = FxMaterials.material(fx)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shell := fx == FxMaterials.Fx.ENERGY_SHELL
	FxMaterials.param(mi, &"fx_color", _tint.lightened(0.15) if shell else _tint)
	FxMaterials.param(mi, &"fx_seed", _seed)
	FxMaterials.param(mi, &"fx_wobble", _radius * v.beam_wobble)
	FxMaterials.param(mi, &"fx_freq", v.energy_freq / maxf(_radius * 2.0, 0.25))
	if _elem != FxMaterials.Element.KI:
		FxMaterials.set_fire(mi, _elem)
	add_child(mi)
	return mi


func _flare(size: float) -> MeshInstance3D:
	var v := Tuning.vfx
	var mi := FxMaterials.sprite(FxMaterials.Shape.FLARE, _flare_color)
	mi.scale = Vector3.ONE * size
	FxMaterials.param(mi, &"fx_spin", v.beam_flare_spin)
	FxMaterials.param(mi, &"fx_seed", _seed)
	FxMaterials.param(mi, &"fx_progress", 0.2)
	add_child(mi)
	return mi
