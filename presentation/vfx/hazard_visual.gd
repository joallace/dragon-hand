class_name HazardVisual
extends Node3D
## Presentation only: cel-shaded visual for a Hazard (burning ground fire patch
## or expanding shockwave ring). Built strictly on FxMaterials shared shaders
## (no `instance uniform`s, no shader recompiles). Reads Hazard's public state.

var _hazard: Hazard
var _base_ring: MeshInstance3D
var _flames: Array[MeshInstance3D] = []
var _flame_scales: Array[Vector3] = []
var _ring_color := Color(1.0, 0.4, 0.08, 0.9)
var _time := 0.0

static var _dome: SphereMesh


func setup(hazard: Hazard, tint: Color) -> void:
	name = "HazardVisual"
	_hazard = hazard
	var v := Tuning.vfx
	var fire_col := FxMaterials.fire_color(tint)
	_ring_color = Color(fire_col.r, fire_col.g * 0.8, fire_col.b * 0.5, 0.9)
	if hazard.shape != Hazard.Shape.PATCH:  # shockwave rings, floor cracks: dust, not fire
		var frost := hazard.caster != null and FxMaterials.is_ice(hazard.caster.def)
		_ring_color = Color(v.ice_color if frost else v.ground_bounce_color, 0.9)
	if _dome == null:
		_dome = SphereMesh.new()
		_dome.radius = 0.5
		_dome.height = 1.0
		_dome.radial_segments = 12
		_dome.rings = 6
	var fx_seed := fmod(float(get_instance_id() % 997) * 0.618, 1.0)
	_base_ring = FxMaterials.sprite(FxMaterials.Shape.RING, _ring_color, FxMaterials.Facing.NODE)
	_base_ring.rotation.x = -PI * 0.5
	_base_ring.position.y = 0.04
	FxMaterials.param(_base_ring, &"fx_seed", fx_seed)
	FxMaterials.param(_base_ring, &"fx_progress", 0.35)
	add_child(_base_ring)
	if hazard.shape == Hazard.Shape.PATCH:
		var offsets: Array[Vector3] = [
			Vector3(0.0, 0.14, 0.0),
			Vector3(0.38, 0.10, 0.22),
			Vector3(-0.34, 0.10, 0.26),
			Vector3(0.05, 0.10, -0.38),
		]
		var widths: Array[float] = [0.72, 0.48, 0.45, 0.46]
		var heights: Array[float] = [0.55, 0.42, 0.38, 0.40]
		for i in offsets.size():
			var mi := MeshInstance3D.new()
			mi.mesh = _dome
			mi.material_override = FxMaterials.material(FxMaterials.Fx.ENERGY_SHELL)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			FxMaterials.param(mi, &"fx_color", fire_col)
			FxMaterials.param(mi, &"fx_flow", Vector3(0.0, v.energy_flow_speed * 0.9, 0.0))
			FxMaterials.param(mi, &"fx_wobble", v.energy_wobble * 1.1)
			FxMaterials.param(mi, &"fx_freq", v.energy_freq)
			FxMaterials.param(mi, &"fx_seed", fmod(fx_seed + i * 0.23, 1.0))
			FxMaterials.set_fire(mi)
			mi.position = offsets[i] * hazard.radius
			var sc := Vector3(widths[i] * hazard.radius, heights[i] * maxf(hazard.height, 0.45), widths[i] * hazard.radius)
			mi.scale = sc
			add_child(mi)
			_flames.append(mi)
			_flame_scales.append(sc)
	_refresh(0.0)


func _process(delta: float) -> void:
	_time += delta
	_refresh(delta)


func _refresh(_delta: float) -> void:
	if _hazard == null or not is_instance_valid(_hazard) or _hazard.sim_dead:
		visible = false
		return
	visible = true
	var ratio := _hazard.life_ratio()
	var fade := clampf((ratio - 0.8) / 0.2, 0.0, 1.0)
	var out := 1.0 - fade
	var pulse := 1.0 + 0.08 * sin(_time * 9.0)
	var d := _hazard.radius * 2.0 * (0.95 + 0.05 * pulse)
	_base_ring.scale = Vector3(d, d, 1.0)
	FxMaterials.param(_base_ring, &"fx_color", Color(_ring_color, _ring_color.a * out))
	for i in _flames.size():
		var f := _flames[i]
		var bob := 0.88 + 0.16 * sin(_time * (10.0 + i * 2.3) + i * 1.7)
		var base_sc := _flame_scales[i]
		f.scale = Vector3(base_sc.x * out, base_sc.y * bob * out, base_sc.z * out)
		FxMaterials.param(f, &"fx_dissolve", fade)
