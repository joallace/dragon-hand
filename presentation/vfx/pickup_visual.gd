class_name PickupVisual
extends Node3D
## Look of a story Pickup (presentation only, reads its state): a spinning
## beveled gold coin (bigger for more gold, drawn with the metallic Gold
## material FxMaterials.Fx.GOLD) or a pulsing glowing health orb, blinking in
## their last Tuning.story.pickup_blink_frames. Numbers in Tuning.vfx "Pickups".

const COIN_SIDES := 16

static var _coin_meshes: Dictionary = {}

var _pickup: Pickup
var _mesh: MeshInstance3D
var _base_scale := 1.0
var _time := 0.0


func setup(p: Pickup) -> void:
	_pickup = p
	var v := Tuning.vfx
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if p.kind == Pickup.Kind.GOLD:
		_mesh.mesh = _coin_mesh(v.pickup_coin_radius, v.pickup_coin_thickness)
		_mesh.material_override = FxMaterials.make_gold(v.pickup_coin_color, v.pickup_coin_glow)
		_base_scale = minf(1.0 + maxi(p.value - 1, 0) * v.pickup_coin_value_scale, v.pickup_coin_max_scale)
	else:
		var orb := SphereMesh.new()
		orb.radius = v.pickup_orb_radius
		orb.height = v.pickup_orb_radius * 2.0
		orb.radial_segments = 12
		orb.rings = 6
		_mesh.mesh = orb
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.emission_energy_multiplier = v.pickup_glow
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


## Cached upright beveled coin mesh (disc in XY, thickness along Z): raised
## outer rim, chamfered edges, recessed face and a central relief medallion so
## metallic specular highlights sweep cleanly across every face as it spins.
static func _coin_mesh(radius: float, thickness: float) -> ArrayMesh:
	var key := "%.4f|%.4f" % [radius, thickness]
	var cached: ArrayMesh = _coin_meshes.get(key)
	if cached != null:
		return cached
	var r := maxf(radius, 0.01)
	var hz := maxf(thickness, 0.005) * 0.5
	# Profile (rho, z) from front centre -> bevelled medallion -> recessed face
	# -> raised rim -> chamfered edge -> mirrored back -> back centre.
	var profile: Array[Vector2] = [
		Vector2(0.0, hz * 0.84),
		Vector2(r * 0.30, hz * 0.84),
		Vector2(r * 0.38, hz * 0.62),
		Vector2(r * 0.72, hz * 0.62),
		Vector2(r * 0.80, hz * 1.00),
		Vector2(r * 0.91, hz * 1.00),
		Vector2(r * 1.00, hz * 0.64),
		Vector2(r * 1.00, -hz * 0.64),
		Vector2(r * 0.91, -hz * 1.00),
		Vector2(r * 0.80, -hz * 1.00),
		Vector2(r * 0.72, -hz * 0.62),
		Vector2(r * 0.38, -hz * 0.62),
		Vector2(r * 0.30, -hz * 0.84),
		Vector2(0.0, -hz * 0.84),
	]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in profile.size() - 1:
		var p0 := profile[i]
		var p1 := profile[i + 1]
		var n2 := Vector2(-(p1.y - p0.y), p1.x - p0.x).normalized()
		for s in COIN_SIDES:
			var a0 := TAU * float(s) / float(COIN_SIDES)
			var a1 := TAU * float((s + 1) % COIN_SIDES) / float(COIN_SIDES)
			var c0 := cos(a0)
			var s0 := sin(a0)
			var c1 := cos(a1)
			var s1 := sin(a1)
			var va := Vector3(p0.x * c0, p0.x * s0, p0.y)
			var vb := Vector3(p0.x * c1, p0.x * s1, p0.y)
			var vc := Vector3(p1.x * c1, p1.x * s1, p1.y)
			var vd := Vector3(p1.x * c0, p1.x * s0, p1.y)
			var na := Vector3(n2.x * c0, n2.x * s0, n2.y)
			var nb := Vector3(n2.x * c1, n2.x * s1, n2.y)
			# Clockwise front faces (Godot ArrayMesh convention).
			if p0.x > 0.0:
				verts.append(va)
				verts.append(vb)
				verts.append(vc)
				normals.append(na)
				normals.append(nb)
				normals.append(nb)
			if p1.x > 0.0:
				verts.append(va)
				verts.append(vc)
				verts.append(vd)
				normals.append(na)
				normals.append(nb)
				normals.append(na)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_coin_meshes[key] = mesh
	return mesh
