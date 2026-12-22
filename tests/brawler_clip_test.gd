extends Node
## Headless test: the Brawler's bare trunk stays under his jacket. The waist
## ("torso" bone), the chest and the jacket ("chest" bone) are separate rigid
## shells, so a skin edge crossing a jacket face is skin showing through the
## cloth. Checked as built and with the chest turned up to BEND: the poses' own
## turn plus room for the look-at turn and spring overshoot.
##   godot --headless res://tests/brawler_clip_test.tscn

const BEND := Vector3(5, 60, 5)  # degrees
const JACKET_SLOTS: Array[int] = [FighterModel.Slot.PRIMARY, FighterModel.Slot.PRIMARY_DARK]

var _ok := true


func _ready() -> void:
	var v := FighterVisual.new()
	v.preview_def = CharacterRegistry.load_def(&"brawler")
	add_child(v)
	for x: float in [-1.0, 0.0, 1.0]:
		for y: float in [-1.0, 0.0, 1.0]:
			for z: float in [-1.0, 0.0, 1.0]:
				var bend := BEND * Vector3(x, y, z)
				v.snap_to_pose({&"chest": bend})
				var n := _count_crossings(v)
				_check(n == 0, "chest turned %s: %d skin edges cross the jacket" % [bend, n])
	_test_bend_covers_poses(v)
	print("BRAWLER CLIP TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


## Edges of the trunk's skin that pass through a jacket triangle.
func _count_crossings(v: FighterVisual) -> int:
	var skel := v._skeleton
	var arrays := (skel.get_node(^"Body") as MeshInstance3D).mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var points := FighterModel.posed_points(skel)
	var torso := skel.find_bone(&"torso")
	var chest := skel.find_bone(&"chest")
	var skin := PackedVector3Array()
	var jacket := PackedVector3Array()
	for i in range(0, indices.size(), 3):
		var k := indices[i]
		var slot := int(uvs[k].x * FighterModel.PALETTE_SIZE)
		var bone := ids[k * 4]
		if (bone == torso or bone == chest) and slot == FighterModel.Slot.SKIN:
			for e in 3:
				skin.append_array([points[indices[i + e]], points[indices[i + (e + 1) % 3]]])
		elif slot in JACKET_SLOTS and bone == chest:
			for e in 3:
				jacket.append(points[indices[i + e]])
	_check(not skin.is_empty() and not jacket.is_empty(), "the model has a bare trunk and a jacket")
	var count := 0
	for s in range(0, skin.size(), 2):
		for j in range(0, jacket.size(), 3):
			if Geometry3D.segment_intersects_triangle(skin[s], skin[s + 1], jacket[j], jacket[j + 1], jacket[j + 2]) != null:
				count += 1
				break
	return count


## BEND covers what the poses use: static / state poses and attack key poses,
## with the look-at's share of the chest on top.
func _test_bend_covers_poses(v: FighterVisual) -> void:
	var most := Vector3.ZERO
	var look := Tuning.anim.look_max_yaw_deg * Tuning.anim.look_chest_share
	for poses: Dictionary in [FighterVisual.POSES, MoveTracks.KEY_POSES]:
		for id: StringName in poses:
			v.snap_to_pose(poses[id])
			var turned := (v._joints[&"chest"] as Node3D).rotation_degrees.abs() + Vector3(0, look, 0)
			most = most.max(turned)
			_check(turned.x <= BEND.x + 0.01 and turned.y <= BEND.y + 0.01 and turned.z <= BEND.z + 0.01,
				"%s turns the chest %s, past BEND %s" % [id, turned, BEND])
	print("poses turn the chest up to %s, look-at included" % most)
