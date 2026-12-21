class_name WardenShieldVisual
extends Node3D
## Presentation only: the Warden's shield off its arm (WardenShield): a
## spinning disc in flight, flat on the floor when dropped, standing in it
## once planted. Same three parts and palette as on the model
## (tools/blender/build_fighter.py, style "warden"); `ice` = the disc an
## Unbound warden throws, all ice. Drawn with the fighters' toon material.

## The model's shield: [radius, thickness, height off its middle, slot] (m).
const PARTS: Array[Array] = [
	[0.24, 0.05, 0.0, FighterModel.Slot.GOLD],
	[0.255, 0.012, 0.012, FighterModel.Slot.PRIMARY_DARK],
	[0.09, 0.025, 0.036, FighterModel.Slot.TRIM],
]
const SIDES := 10
## Planted: how much of it stands in the floor (share of its radius), lean (deg).
const PLANT_SINK := 0.35
const PLANT_LEAN := 12.0

static var _shared: ArrayMesh

var _shield: WardenShield
var _disc: MeshInstance3D
var _flare: MeshInstance3D
var _time := 0.0


func setup(p_shield: WardenShield) -> void:
	name = "WardenShieldVisual"
	_shield = p_shield
	var v := Tuning.vfx
	var d := _shield.caster.def if _shield.caster != null else null
	var tint := _shield.caster.tint() if _shield.caster != null else Color.WHITE
	_disc = MeshInstance3D.new()
	_disc.mesh = _mesh()
	if _shield.ice:
		var icy := {}
		for slot: String in ["gold", "trim", "primary_dark"]:
			icy[slot] = v.ice_hot if slot == "trim" else v.ice_color
		_disc.material_override = FighterModel.make_material(v.ice_color, icy)
	else:
		_disc.material_override = FighterModel.make_material(tint, d.palette if d != null else {},
				d != null and d.metallic_gold)
	add_child(_disc)
	if d != null:
		_disc.scale = d.body_scale
	_flare = FxMaterials.sprite(FxMaterials.Shape.FLARE, v.ice_flare_color)
	_flare.scale = Vector3.ONE * v.shield_flare_size
	FxMaterials.param(_flare, &"fx_progress", 0.35)
	add_child(_flare)
	_refresh()


func _process(delta: float) -> void:
	_time += delta
	_refresh()


func _refresh() -> void:
	if _shield == null or not is_instance_valid(_shield) or _shield.sim_dead:
		visible = false
		return
	visible = true
	var flying := _shield.is_flying()
	_flare.visible = flying
	var size := _disc.scale
	var r: float = PARTS[0][0] * size.x
	var basis_now := Basis.IDENTITY
	_disc.position = Vector3.ZERO
	if flying:
		basis_now = Basis(Vector3.UP, fmod(_time * Tuning.vfx.shield_spin_turns, 1.0) * TAU)
	elif _shield.mode == WardenShield.Mode.PLANTED:
		basis_now = Basis(Vector3.RIGHT, deg_to_rad(90.0 - PLANT_LEAN))
		_disc.position.y = r * (1.0 - PLANT_SINK)
	else:
		_disc.position.y = PARTS[0][1] * size.y * 0.5
	_disc.basis = basis_now.scaled_local(size)


## The three parts merged, palette slots in UV.x (toon.gdshader).
static func _mesh() -> ArrayMesh:
	if _shared != null:
		return _shared
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for p: Array in PARTS:
		var cyl := CylinderMesh.new()
		cyl.top_radius = p[0]
		cyl.bottom_radius = p[0]
		cyl.height = p[1]
		cyl.radial_segments = SIDES
		cyl.rings = 0
		var a := cyl.get_mesh_arrays()
		var base := verts.size()
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in pv.size():
			verts.append(pv[i] + Vector3.UP * float(p[2]))
			uvs.append(Vector2((int(p[3]) + 0.5) / FighterModel.PALETTE_SIZE, 0.5))
		normals.append_array(a[Mesh.ARRAY_NORMAL])
		for i: int in a[Mesh.ARRAY_INDEX]:
			indices.append(base + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_shared = ArrayMesh.new()
	_shared.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _shared
