class_name KiBlastVisual
extends Node3D
## Presentation only: how a KiBlast looks. A white-hot core ball, a ragged
## flame shell around it, a flickering comet tail streaming behind it and a
## spinning glint, all in the caster's colour on the shared effect shaders
## (FxMaterials.Fx; a small material per mesh, no shader). Lives under the blast's
## SmoothedVisual; reads the blast's public velocity() only.
##
## When the blast is removed, VfxManager takes this node over and calls
## dissipate(): it stops following the blast and breaks up over
## Tuning.vfx.blast_fade_time, then frees itself.

var _blast: KiBlast
var _core: MeshInstance3D
var _shell: MeshInstance3D
var _tail: MeshInstance3D
var _flare: MeshInstance3D
## Length (m) trailing behind the head (MoveData.hitbox_length): the ball is
## drawn stretched into a lance. Set before setup().
var length := 0.0
var _tail_length := 1.0
var _tail_alpha := 0.9
var _flare_alpha := 0.9
var _tint := Color.WHITE
var _elem := FxMaterials.Element.KI
var _tail_color := Color.WHITE
var _flare_color := Color.WHITE
var _core_scale := Vector3.ONE
var _shell_scale := Vector3.ONE
var _flare_scale := Vector3.ONE
## Flight direction and velocity, kept for the fade once the blast is gone.
var _last_dir := Vector3.FORWARD
var _last_vel := Vector3.ZERO
## Seconds into the fade; < 0 while the blast is alive.
var _fade_t := -1.0

static var _ball: SphereMesh


## `elem`: ki, or drawn as a fireball (CharacterDef.ki_fx; FxMaterials.set_fire):
## flame-coloured, a bigger licking shell, a fire tail and a hot glint.
func setup(blast: KiBlast, radius: float, tint: Color, elem: FxMaterials.Element = FxMaterials.Element.KI) -> void:
	var v := Tuning.vfx
	name = "KiBlastVisual"
	_blast = blast
	_elem = elem
	var fire := elem != FxMaterials.Element.KI  # fire or ice: flame shaped
	if fire:
		tint = FxMaterials.element_color(elem, tint)
		_tail_color = v.ice_tail_color if elem == FxMaterials.Element.ICE else v.fire_tail_color
		_flare_color = v.ice_flare_color if elem == FxMaterials.Element.ICE else v.fire_flare_color
	else:
		_tail_color = Color(tint.lightened(0.2), _tail_alpha)
		_flare_color = Color(tint.lightened(0.5), _flare_alpha)
	_tint = tint
	var fx_seed := fmod(float(get_instance_id() % 997) * 0.618, 1.0)
	var dir := _dir()
	var flow := dir * v.energy_flow_speed
	var shell_r := radius * v.blast_shell_scale * (v.fire_shell_grow if fire else 1.0)
	_core = _sphere(FxMaterials.Fx.ENERGY_CORE, radius * v.blast_core_scale, tint, flow, fx_seed)
	_shell = _sphere(FxMaterials.Fx.ENERGY_SHELL, shell_r, tint.lightened(0.15), flow, fx_seed)
	FxMaterials.param(_shell,&"fx_wobble", v.energy_wobble)
	FxMaterials.param(_shell,&"fx_freq", v.energy_freq)
	if fire:
		FxMaterials.set_fire(_core, elem)
		FxMaterials.set_fire(_shell, elem)
	_core.scale.z += length
	_shell.scale.z += length
	_core_scale = _core.scale
	_shell_scale = _shell.scale
	_tail_length = radius * v.blast_tail_length
	_tail = FxMaterials.sprite(FxMaterials.Shape.TAIL, _tail_color, FxMaterials.Facing.AXIS)
	_tail.scale = Vector3(radius * v.blast_tail_width, _tail_length, 1.0)
	FxMaterials.param(_tail,&"fx_seed", fx_seed)
	add_child(_tail)
	_flare = FxMaterials.sprite(FxMaterials.Shape.FLARE, _flare_color)
	_flare.scale = Vector3.ONE * radius * v.blast_flare_scale
	_flare_scale = _flare.scale
	FxMaterials.param(_flare,&"fx_spin", v.blast_flare_spin)
	FxMaterials.param(_flare,&"fx_seed", fx_seed)
	FxMaterials.param(_flare,&"fx_progress", 0.35)
	add_child(_flare)
	_orient()


## The blast is gone: stop following it and break up, then free.
func dissipate() -> void:
	if _fade_t >= 0.0:
		return
	if _blast != null and is_instance_valid(_blast):
		_last_dir = _dir()
		_last_vel = _blast.velocity()
	_blast = null
	_fade_t = 0.0
	_apply_fade(0.0)


func is_dissipating() -> bool:
	return _fade_t >= 0.0


func _process(delta: float) -> void:
	if _fade_t < 0.0:
		_orient()
		return
	var v := Tuning.vfx
	_fade_t += delta
	var p := clampf(_fade_t / maxf(v.blast_fade_time, 0.001), 0.0, 1.0)
	position += _last_vel * v.blast_fade_drift * (1.0 - p) * delta
	_apply_fade(p)
	if p >= 1.0:
		queue_free()


## Fade look at progress p (0 = whole, 1 = gone).
func _apply_fade(p: float) -> void:
	var v := Tuning.vfx
	var out := 1.0 - p
	FxMaterials.param(_core, &"fx_dissolve", p)
	FxMaterials.param(_shell, &"fx_dissolve", p)
	_core.scale = _core_scale * (1.0 - v.energy_fade_shrink * p)
	# The shell bursts outward fast, then slows (ease out).
	_shell.scale = _shell_scale * (1.0 + v.energy_fade_swell * (1.0 - out * out))
	_tail.scale.y = _tail_length * out * out
	FxMaterials.param(_tail, &"fx_color", Color(_tail_color, _tail_color.a * out))
	_flare.scale = _flare_scale * (1.0 + p)
	FxMaterials.param(_flare, &"fx_color", Color(_flare_color, _flare_color.a * out))
	_orient()


## Tail behind the ball, along the flight direction.
func _orient() -> void:
	if not is_inside_tree():
		return
	var dir := _dir()
	FxMaterials.param(_tail,&"fx_dir", dir)
	_tail.global_position = global_position - dir * (length + _tail.scale.y * 0.5)
	if length > 0.0:
		var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
		for mi: MeshInstance3D in [_core, _shell]:
			var s := mi.scale
			mi.global_transform = Transform3D(Basis.looking_at(dir, up) * Basis.from_scale(s),
					global_position - dir * length * 0.5)
	var flow := dir * Tuning.vfx.energy_flow_speed
	FxMaterials.param(_core,&"fx_flow", flow)
	FxMaterials.param(_shell,&"fx_flow", flow)


func _dir() -> Vector3:
	if _blast == null:
		return _last_dir
	var vel := _blast.velocity()
	return vel.normalized() if vel.length_squared() > 0.0001 else -_blast.global_basis.z


func _sphere(fx: FxMaterials.Fx, radius: float, tint: Color, flow: Vector3, fx_seed: float) -> MeshInstance3D:
	if _ball == null:
		_ball = SphereMesh.new()
		_ball.radius = 0.5
		_ball.height = 1.0
		_ball.radial_segments = 20
		_ball.rings = 10
	var mi := MeshInstance3D.new()
	mi.mesh = _ball
	mi.scale = Vector3.ONE * radius * 2.0
	mi.material_override = FxMaterials.material(fx)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	FxMaterials.param(mi, &"fx_color", tint)
	FxMaterials.param(mi, &"fx_flow", flow)
	FxMaterials.param(mi, &"fx_seed", fx_seed)
	add_child(mi)
	return mi
