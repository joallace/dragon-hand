class_name PickupVisual
extends Node3D
## Look of a story Pickup (presentation only, reads its state): a spinning
## gold coin (bigger for more gold) or a pulsing health orb, both glowing,
## blinking in their last Tuning.story.pickup_blink_frames. Numbers in
## Tuning.vfx "Pickups".

var _pickup: Pickup
var _mesh: MeshInstance3D
var _base_scale := 1.0
var _time := 0.0


func setup(p: Pickup) -> void:
	_pickup = p
	var v := Tuning.vfx
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission_energy_multiplier = v.pickup_glow
	if p.kind == Pickup.Kind.GOLD:
		var coin := CylinderMesh.new()
		coin.top_radius = v.pickup_coin_radius
		coin.bottom_radius = v.pickup_coin_radius
		coin.height = v.pickup_coin_thickness
		coin.radial_segments = 12
		coin.rings = 1
		_mesh.mesh = coin
		_mesh.rotation.x = PI * 0.5  # stand the disc upright
		mat.albedo_color = v.pickup_coin_color
		mat.emission = v.pickup_coin_color
		mat.metallic = 0.6
		mat.roughness = 0.3
		_base_scale = minf(1.0 + maxi(p.value - 1, 0) * v.pickup_coin_value_scale, v.pickup_coin_max_scale)
	else:
		var orb := SphereMesh.new()
		orb.radius = v.pickup_orb_radius
		orb.height = v.pickup_orb_radius * 2.0
		orb.radial_segments = 12
		orb.rings = 6
		_mesh.mesh = orb
		mat.albedo_color = v.pickup_orb_color
		mat.emission = v.pickup_orb_color
	_mesh.material_override = mat
	add_child(_mesh)
	scale = Vector3.ONE * _base_scale


func _process(delta: float) -> void:
	if _pickup == null or not is_instance_valid(_pickup):
		return
	if _pickup.sim_dead:  # collected / expired, freed at the next reap
		visible = false
		return
	var v := Tuning.vfx
	_time += delta
	if _pickup.kind == Pickup.Kind.GOLD:
		rotation.y = fmod(_time * v.pickup_spin_turns, 1.0) * TAU
	else:
		scale = Vector3.ONE * _base_scale * (1.0 + v.pickup_orb_pulse * sin(_time * v.pickup_orb_pulse_hz * TAU))
	var blinking := not _pickup.homing and _pickup.frames_left() < Tuning.story.pickup_blink_frames
	visible = not blinking or fmod(_time * v.pickup_blink_hz, 1.0) < 0.5
