extends Node
## Headless test for the fighters' CPU variants (the clan's henchmen:
## build_fighter.py char=<fighter>_cpu): every roster body has one, lighter on
## accessories and in the clan's gold; co-op and story enemies wear it (after a
## rollback rebuild too), the players, versus CPUs and the generals don't.
##   godot --headless res://tests/cpu_variants_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
## Gold triangles that have to be on the chest: collar + leash in front of its
## pivot, the emblem behind.
const MIN_GOLD_TRIS := 20

var _failures := 0


func _ready() -> void:
	_test_models()
	_test_coop()
	_test_story()
	_test_versus()
	print("CPU VARIANTS TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1


func _test_models() -> void:
	for id in CharacterRegistry.ids():
		var d := CharacterRegistry.load_def(id)
		FighterModel._parts_cache.clear()
		var clan := FighterVisual.model_path_for(d, true)
		_check(FighterModel._parts_cache.keys() == [clan], "%s: only the variant is loaded for a henchman" % id)
		var plain := FighterVisual.model_path_for(d)
		_check(clan == FighterModel.cpu_variant_path(plain) and clan != plain, "%s has a CPU variant (%s)" % [id, clan])
		var v := FighterVisual.new()
		v.preview_def = d
		v.preview_henchman = true
		add_child(v)
		_check(_wears_variant(v, d), "%s: a henchman preview wears it, in metallic gold" % id)
		_test_gold(id, v)
		v.free()
	for id in CharacterRegistry.GENERAL_IDS:
		var d := CharacterRegistry.load_def(id)
		_check(FighterVisual.model_path_for(d, true) == d.model_path, "%s has no CPU variant, keeps its body" % id)


## Gold is on the chest bone only (no other jewellery left), front and back.
func _test_gold(id: StringName, v: FighterVisual) -> void:
	var arrays := (v._skeleton.get_node(^"Body") as MeshInstance3D).mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var chest := v._skeleton.find_bone(&"chest")
	var front := 0
	var back := 0
	var elsewhere := 0
	for i in range(0, indices.size(), 3):
		var k := indices[i]
		if int(uvs[k].x * FighterModel.PALETTE_SIZE) != FighterModel.Slot.GOLD:
			continue
		if bones[k * 4] != chest:
			elsewhere += 1
		elif verts[k].z < 0.0:
			front += 1
		else:
			back += 1
	_check(elsewhere == 0 and front > MIN_GOLD_TRIS and back > MIN_GOLD_TRIS,
		"%s: gold only at the collar, leash and emblem (front %d, back %d, elsewhere %d)" % [id, front, back, elsewhere])


func _test_coop() -> void:
	var d := _director(MatchConfig.Mode.COOP)
	_check(_all_dressed(d), "co-op: the enemies wear the variant, the CPU-driven players don't")
	_check(not d.fighters.any(func(f: Fighter) -> bool: return _visual(f)._take_form()),
		"the variant isn't taken for a new form (the body would be rebuilt every frame)")
	var snap := d.save_state()
	for f in d.fighters.duplicate():
		if f.team == CoopRun.ENEMY_TEAM:
			d.remove_fighter(f)
	d.load_state(snap)
	_check(_all_dressed(d), "enemies rebuilt by a rollback wear it too")
	d.free()


func _test_story() -> void:
	var chars: Array[StringName] = [&"brawler"]
	var d := Util.director(self, 21, chars, 0)
	_check(_all_dressed(d), "story: the minions wear the variant")
	d.free()


func _test_versus() -> void:
	var d := _director(MatchConfig.Mode.VERSUS_CPU)
	_check(d.fighters.size() == 2 and d.fighters.all(func(f: Fighter) -> bool:
		return not f.henchman and not _wears_variant(_visual(f), f.def)), "versus: a CPU opponent is one of the main cast")
	d.free()


func _director(mode: MatchConfig.Mode) -> MatchDirector:
	var cfg := MatchConfig.from_defaults(mode)
	cfg.rng_seed = 1234
	if mode == MatchConfig.Mode.COOP:
		cfg.coop = CoopConfig.new()
		cfg.coop.enemy_count = 3
	cfg.players.clear()
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	return d


func _all_dressed(d: MatchDirector) -> bool:
	var foes := 0
	for f in d.fighters:
		var foe := f.team == CoopRun.ENEMY_TEAM and not f.boss
		foes += int(foe)
		if f.henchman != foe or _wears_variant(_visual(f), f.def) != foe:
			return false
	return foes > 0


func _visual(f: Fighter) -> FighterVisual:
	return f.find_children("*", "FighterVisual", true, false)[0] as FighterVisual


## The drawn body is the variant's mesh (more or fewer vertices than the main
## one's), its gold metallic.
func _wears_variant(v: FighterVisual, d: CharacterDef) -> bool:
	var ref := FighterVisual.new()
	ref.preview_def = d
	add_child(ref)
	var same := _mesh(ref) == _mesh(v)
	ref.free()
	return not same and is_equal_approx(float(v._mat.get_shader_parameter(&"gold_metallic")), 1.0)


## The merged mesh, cached per model file and rig (FighterModel).
func _mesh(v: FighterVisual) -> Mesh:
	return (v._skeleton.get_node(^"Body") as MeshInstance3D).mesh
