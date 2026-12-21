extends Node
## The story's dragon generals look and strike like themselves (presentation
## only; docs/SPEC_story.md §10.2):
## - each has its own body (build_fighter.py char=<id>) and palette, applied
##   to its toon material's palette slots;
## - its ground hand strikes slash with the claws (MoveTracks claw tracks),
##   the air smash and the rush keep their air tracks, and no roster
##   character changes;
## - its ki is fire: a fire blast / beam draws its energy meshes with fx_fire,
##   a roster character's doesn't; the zoner breathes its beams from the
##   drawn mouth (a flaring cone), the others fire theirs from the hands.
##   godot --headless res://tests/general_looks_test.tscn

## Max distance (m) between a breath's drawn start and the drawn mouth.
const MOUTH_TOLERANCE := 0.05
## Brawler moves that start in the air and keep their own pose.
const AIR_STARTS: Array[String] = ["air_smash", "rush"]

var _ok := true


func _check(cond: bool, what: String) -> void:
	print(("PASS " if cond else "FAIL ") + what)
	if not cond:
		_ok = false


func _ready() -> void:
	_test_bodies()
	_test_gold_material()
	_test_claw_poses()
	await _test_fire_blast()
	await _test_beams()
	print("GENERAL LOOKS TESTS: %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _test_bodies() -> void:
	var models := {}
	var palettes := {}
	for id in CharacterRegistry.GENERAL_IDS:
		var d := CharacterRegistry.load_def(id)
		models[d.model_path] = true
		palettes[str(d.palette)] = true
		_check(d.model_path == "res://assets/models/fighter_%s.glb" % id and FighterModel.available(d.model_path),
			"%s has its own body (%s)" % [id, d.model_path])
		var p := FighterModel.palette_for(d.color, d.palette)
		var all_set := not d.palette.is_empty()
		for key: String in d.palette:
			var slot: int = FighterModel.Slot.keys().find(key.to_upper())
			all_set = all_set and slot > 0 and p[slot] == d.palette[key]
		_check(all_set and p[FighterModel.Slot.PRIMARY] == d.color,
			"%s's palette overrides its slots, primary = its colour" % id)
		var ice := id == &"dragon_warden"
		_check(FxMaterials.is_ice(d) == ice and FxMaterials.is_fire(d) != ice,
			"%s's ki is %s" % [id, "ice" if ice else "fire"])
		_check(FxMaterials.is_breath(d) == (id == &"dragon_zoner"), "%s breathes its beams: %s" % [id,
			FxMaterials.is_breath(d)])
	_check(models.size() == CharacterRegistry.GENERAL_IDS.size() and palettes.size() == models.size(),
		"six bodies, six palettes")
	for id in CharacterRegistry.ids():
		var d := CharacterRegistry.load_def(id)
		_check(d.palette.is_empty() and d.ki_fx == &"" and not d.metallic_gold,
			"roster %s keeps the shared palette, ki and matte gold" % id)
	# The shared palette is untouched by an empty override.
	var plain := FighterModel.palette_for(Color.RED)
	_check(plain[FighterModel.Slot.SKIN] == Tuning.vfx.skin_color, "no override = the shared skin colour")


## Metallic Gold material: SLOT_GOLD matches toon.gdshader, every general turns
## it on (base roster stays matte), and story gold coins draw with Fx.GOLD on
## the cached beveled coin mesh.
func _test_gold_material() -> void:
	var toon_code := FileAccess.get_file_as_string("res://presentation/fighter/toon.gdshader")
	_check(toon_code.contains("const int SLOT_GOLD = %d;" % FighterModel.Slot.GOLD),
		"toon.gdshader SLOT_GOLD matches FighterModel.Slot.GOLD")
	for id in CharacterRegistry.GENERAL_IDS:
		var d := CharacterRegistry.load_def(id)
		var v := FighterVisual.new()
		v.preview_def = d
		add_child(v)
		var m := v._mat as ShaderMaterial
		_check(d.metallic_gold and m != null and is_equal_approx(float(m.get_shader_parameter(&"gold_metallic")), 1.0),
			"%s enables metallic gold on its toon material" % id)
		v.free()
	for id in CharacterRegistry.ids():
		var d := CharacterRegistry.load_def(id)
		var v := FighterVisual.new()
		v.preview_def = d
		add_child(v)
		var m := v._mat as ShaderMaterial
		_check(not d.metallic_gold and m != null and is_zero_approx(float(m.get_shader_parameter(&"gold_metallic"))),
			"roster %s keeps matte toon gold" % id)
		v.free()
	var gold_shader := FxMaterials.shared(FxMaterials.Fx.GOLD).shader
	var coin_p := Pickup.new()
	coin_p.kind = Pickup.Kind.GOLD
	coin_p.value = 5
	var coin_v := PickupVisual.new()
	add_child(coin_v)
	coin_v.setup(coin_p)
	var cm := coin_v._mesh.material_override as ShaderMaterial
	_check(cm != null and cm.shader == gold_shader and cm != FxMaterials.shared(FxMaterials.Fx.GOLD),
		"gold coin draws with its own ShaderMaterial on FxMaterials.Fx.GOLD")
	var cmesh := coin_v._mesh.mesh as ArrayMesh
	_check(cmesh != null and cmesh.get_surface_count() == 1 and cmesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() > 60,
		"gold coin uses the beveled procedural ArrayMesh")
	var coin_p2 := Pickup.new()
	coin_p2.kind = Pickup.Kind.GOLD
	coin_p2.value = 1
	var coin_v2 := PickupVisual.new()
	add_child(coin_v2)
	coin_v2.setup(coin_p2)
	_check(coin_v2._mesh.mesh == cmesh, "gold coins share the cached beveled mesh")
	coin_v.free()
	coin_v2.free()
	coin_p.free()
	coin_p2.free()


func _test_claw_poses() -> void:
	var brawler := CharacterRegistry.load_def(&"brawler")
	for id in CharacterRegistry.GENERAL_IDS:
		var d := CharacterRegistry.load_def(id)
		var claws := 0
		var ok := true
		for m in d.moves:
			var key := String(m.id).trim_prefix(String(id) + "_")
			var src := brawler.move(StringName("brawler_" + key))
			if src == null:
				continue
			var claw := MoveTracks.claw_pose(src.pose)
			var want := src.pose if claw == &"" or key in AIR_STARTS else claw
			ok = ok and m.pose == want
			if m.pose != src.pose:
				claws += 1
		_check(ok and claws >= 10, "%s slashes with its claws (%d moves on claw tracks), air starts kept"
			% [id, claws])
	for id in CharacterRegistry.ids():
		var any := false
		for m in CharacterRegistry.load_def(id).moves:
			any = any or String(m.pose).begins_with(MoveTracks.CLAW_PREFIX)
		_check(not any, "roster %s punches (no claw tracks)" % id)


func _new_match(chars: Array[StringName]) -> MatchDirector:
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in chars.size():
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = chars[i]
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in chars.size():
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	return d


static func _fire_of(root: Node) -> Array[float]:
	var out: Array[float] = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as ShaderMaterial
		if m == null or not (m.shader == FxMaterials.shared(FxMaterials.Fx.ENERGY_CORE).shader
				or m.shader == FxMaterials.shared(FxMaterials.Fx.ENERGY_SHELL).shader):
			continue
		var v: Variant = m.get_shader_parameter(&"fx_fire")
		out.append(float(v) if v != null else 0.0)
	return out


func _test_fire_blast() -> void:
	var d := _new_match([&"dragon_clawer", &"brawler"])
	for i in 2:
		var f := d.fighters[i]
		var blast := KiBlast.new()
		d.spawn_entity(blast)
		blast.launch(f, f.def.move(f.def.ki_blast).spawn_move, f.global_position + Vector3.UP,
			d.fighters[1 - i].global_position + Vector3.UP)
		await get_tree().process_frame
		var fire := _fire_of(blast)
		var want := 1.0 if i == 0 else 0.0
		var all := fire.size() >= 2
		for x in fire:
			all = all and is_equal_approx(x, want)
		_check(all, "%s's ki blast %s fire (%s)" % [f.def.id, "is" if i == 0 else "is not", fire])
	d.queue_free()
	await get_tree().process_frame


## A beam (its super2's) fired by `f`, grown a while, its visual laid out.
func _beam_of(d: MatchDirector, f: Fighter) -> BeamVisual:
	var beam := Beam.new()
	d.spawn_entity(beam)
	beam.fire(f, f.def.move(f.def.super2).spawn_move, f.current_move_serial())
	await get_tree().process_frame
	for k in 30:
		beam._grow()
	var look := beam.find_children("*", "BeamVisual", true, false)[0] as BeamVisual
	look.refresh()
	return look


func _test_beams() -> void:
	for id: StringName in [&"dragon_zoner", &"dragon_bulwark", &"brawler"]:
		var d := _new_match([id, &"brawler"])
		var f := d.fighters[0]
		var fv := SmoothedVisual.of(f) as FighterVisual
		await get_tree().process_frame
		var look: BeamVisual = await _beam_of(d, f)
		var fire := _fire_of(look)
		var lit := fire.size() > 0
		for x in fire:
			lit = lit and is_equal_approx(x, 1.0 if id != &"brawler" else 0.0)
		_check(lit, "%s's beam %s fire" % [id, "is" if id != &"brawler" else "is not"])
		var first := look._cores[0]
		var start := first.global_transform * Vector3(0, -0.5, 0)  # the segment's -Y end
		if id == &"dragon_zoner":
			_check(look.is_breath() and fv != null and start.distance_to(fv.mouth_position()) <= MOUTH_TOLERANCE,
				"the zoner breathes its beam from its mouth (%.3f m off)" % start.distance_to(fv.mouth_position()))
			_check(first.mesh != look._cores[1].mesh and (first.mesh as CylinderMesh).bottom_radius
				< (first.mesh as CylinderMesh).top_radius, "the breath flares from the mouth (a cone first)")
		else:  # from the sim's beam origin, the hands (beam_test covers where that is)
			_check(not look.is_breath() and (first.mesh as CylinderMesh).bottom_radius
				== (first.mesh as CylinderMesh).top_radius, "%s fires its beam from the hands (no cone)" % id)
		d.queue_free()
		await get_tree().process_frame
