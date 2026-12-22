extends Node
## Headless test: every roster body's bare trunk stays under what it wears on
## the chest (jacket, vest, crop top, Titan's strap). The waist ("torso" bone),
## the chest and the garment ("chest" bone) are separate rigid shells, so a skin
## edge crossing a garment face is skin showing through the cloth. Checked as
## built and with the chest turned up to BEND: the poses' own turn plus room for
## the look-at turn and spring overshoot.
##   godot --headless res://tests/body_clip_test.tscn

const BEND := Vector3(5, 60, 5)  # degrees
## Shares of BEND.y tested. Not only the ends: the rings have 12 sides, so
## their corners stand furthest out of the other's faces at 15 and 45 degrees.
const YAWS: Array[float] = [-1.0, -0.75, -0.25, 0.0, 0.25, 0.75, 1.0]
const GARMENT_SLOTS: Array[int] = [FighterModel.Slot.PRIMARY, FighterModel.Slot.PRIMARY_DARK]
## Bones whose skin must stay clear of the garment, by character. Titan's chest
## is left out: his stripes, strap and pauldron are laid on its skin on purpose.
const SKIN_BONES := {
	&"brawler": [&"torso", &"chest"],
	&"bulk": [&"torso", &"chest"],
	&"sprite": [&"torso", &"chest"],
	&"titan": [&"torso"],
}

var _ok := true


func _ready() -> void:
	for id in CharacterRegistry.all_ids():
		if CharacterRegistry.is_general(id):
			continue
		_check(SKIN_BONES.has(id), "%s is listed in SKIN_BONES" % id)
		if SKIN_BONES.has(id):
			_test_body(id)
	print("BODY CLIP TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


func _test_body(id: StringName) -> void:
	var v := FighterVisual.new()
	v.preview_def = CharacterRegistry.load_def(id)
	add_child(v)
	for x: float in [-1.0, 0.0, 1.0]:
		for y in YAWS:
			for z: float in [-1.0, 0.0, 1.0]:
				var bend := BEND * Vector3(x, y, z)
				v.snap_to_pose({&"chest": bend})
				var n := _count_crossings(id, v)
				_check(n == 0, "%s, chest turned %s: %d skin edges cross the garment" % [id, bend, n])
	_test_bend_covers_poses(id, v)
	v.queue_free()


## Edges of the trunk's skin that pass through a garment triangle.
func _count_crossings(id: StringName, v: FighterVisual) -> int:
	var skel := v._skeleton
	var arrays := (skel.get_node(^"Body") as MeshInstance3D).mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var points := FighterModel.posed_points(skel)
	var chest := skel.find_bone(&"chest")
	var skin_bones: Array[int] = []
	for bone_name: StringName in SKIN_BONES[id]:
		skin_bones.append(skel.find_bone(bone_name))
	var skin := PackedVector3Array()
	var garment := PackedVector3Array()
	for i in range(0, indices.size(), 3):
		var k := indices[i]
		var slot := int(uvs[k].x * FighterModel.PALETTE_SIZE)
		var bone := ids[k * 4]
		if bone in skin_bones and slot == FighterModel.Slot.SKIN:
			for e in 3:
				skin.append_array([points[indices[i + e]], points[indices[i + (e + 1) % 3]]])
		elif slot in GARMENT_SLOTS and bone == chest:
			for e in 3:
				garment.append(points[indices[i + e]])
	_check(not skin.is_empty() and not garment.is_empty(), "%s has a bare trunk and a garment" % id)
	var count := 0
	for s in range(0, skin.size(), 2):
		for j in range(0, garment.size(), 3):
			if Geometry3D.segment_intersects_triangle(skin[s], skin[s + 1], garment[j], garment[j + 1], garment[j + 2]) != null:
				count += 1
				break
	return count


## BEND covers what the poses use: static / state poses and attack key poses,
## with the look-at's share of the chest on top.
func _test_bend_covers_poses(id: StringName, v: FighterVisual) -> void:
	var most := Vector3.ZERO
	var look := Tuning.anim.look_max_yaw_deg * Tuning.anim.look_chest_share
	for poses: Dictionary in [FighterVisual.POSES, MoveTracks.KEY_POSES]:
		for pose: StringName in poses:
			v.snap_to_pose(poses[pose])
			var turned := (v._joints[&"chest"] as Node3D).rotation_degrees.abs() + Vector3(0, look, 0)
			most = most.max(turned)
			_check(turned.x <= BEND.x + 0.01 and turned.y <= BEND.y + 0.01 and turned.z <= BEND.z + 0.01,
				"%s: %s turns the chest %s, past BEND %s" % [id, pose, turned, BEND])
	print("%s: poses turn the chest up to %s, look-at included" % [id, most])
