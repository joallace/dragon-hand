extends Node
## Headless test for the web load-hitch work (docs/web_performance.md):
## - every stage built a part per frame (Arena.build_next, as the loading
##   curtain does) equals the one it builds in _ready all at once: the same
##   nodes, transforms, meshes and prop placements;
## - the curtain builds the match's stage in its STAGE row and the match
##   takes that one (Game.take_arena), not a second build; a mismatched
##   stage or radius gets nothing;
## - right after the scene change the match's 3D is staged off its render
##   layers, and every mesh is back on its layers when the curtain lifts;
## - a load cancelled while the stage builds frees that stage;
## - CharacterRegistry keeps each def for the session; LobbyLineup.warm_up
##   shows the base roster at once, then the generals one at a time, and
##   frees itself after its frames.
## - Stage thumbnails and portraits are imported lossy (a lossless copy of
##   a WebP is several times its size in the web download).
##   godot --headless res://tests/load_hitches_test.tscn

const MAX_FRAMES := 900
const ARENA := &"great_wall"

var _ok := true


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()  # real pads plugged into the machine


func _ready() -> void:
	await _become_spectator()
	_test_arena_parts()
	_test_registry_cache()
	_test_draw_key()
	_test_picture_imports()
	await _test_lineup_warm_up()
	await _test_curtain_stage()
	await _test_cancel_while_building()
	print("PASS load_hitches_test" if _ok else "FAIL load_hitches_test")
	get_tree().quit(0 if _ok else 1)


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)


## The curtain's scene change frees the current scene: hand it a dummy.
func _become_spectator() -> void:
	var dummy := Control.new()
	dummy.name = "Dummy"
	get_tree().root.add_child.call_deferred(dummy)
	await get_tree().process_frame
	get_tree().current_scene = dummy


func _versus() -> MatchConfig:
	var cfg := MatchConfig.from_defaults()
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.device_kind = Bindings.Kind.KEYBOARD
		p.character_id = [&"brawler", &"titan"][i]
		cfg.players.append(p)
	cfg.arena_id = ARENA
	return cfg


# --- stages built in parts ---------------------------------------------------------

func _test_arena_parts() -> void:
	var radius := Tuning.match_rules.arena_radius
	for id: StringName in ArenaCatalog.IDS:
		var whole := Arena.create(id)
		whole.radius = radius
		add_child(whole)  # built in _ready
		var parts := Arena.create(id)
		parts.radius = radius
		_check(is_zero_approx(parts.build_progress()), "%s: no progress before the build" % id)
		# Progress may step back when a part splits into more (Arena._then):
		# the curtain's gauge keeps its high mark.
		var n := 1
		while parts.build_next():
			n += 1
		_check(is_equal_approx(parts.build_progress(), 1.0), "%s: built = progress 1" % id)
		_check(n > 1, "%s: built in more than one part (%d)" % [id, n])
		_check(not parts.build_next(), "%s: nothing left after the build" % id)
		add_child(parts)  # _ready must not build it again
		var a := _signature(whole)
		var b := _signature(parts)
		_check(a == b, "%s: built in parts = built at once (%d vs %d nodes)" % [id, a.size(), b.size()])
		if whole is PropArena:
			_check(str((whole as PropArena).placements) == str((parts as PropArena).placements),
					"%s: same prop placements" % id)
		whole.free()
		parts.free()


## Every node under `root`: path (auto names reduced to their class), class,
## transform, mesh surface and vertex counts, instance count.
static func _signature(root: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for n in root.find_children("*", "", true, false):
		var path := String(root.get_path_to(n))
		var parts := PackedStringArray()
		for p in path.split("/"):
			parts.append(p.get_slice("@", 1) if p.begins_with("@") else p)
		var line := "/".join(parts) + " " + n.get_class()
		if n is Node3D:
			line += " " + str((n as Node3D).transform)
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
			line += " x%d" % (n as MultiMeshInstance3D).multimesh.instance_count
		if mesh != null:
			var verts := 0
			for s in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(s)
				verts += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() if not arrays.is_empty() else 0
			line += " surfaces %d verts %d" % [mesh.get_surface_count(), verts]
		out.append(line)
	return out


# --- small pieces ------------------------------------------------------------------

func _test_registry_cache() -> void:
	var a := CharacterRegistry.load_def(&"brawler")
	var b := CharacterRegistry.load_def(&"brawler")
	_check(a != null and a == b, "a def is loaded once per session")


func _test_draw_key() -> void:
	var shader := Shader.new()
	shader.code = "shader_type spatial;"
	var sm := ShaderMaterial.new()
	sm.shader = shader
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = sm
	_check(LoadingCurtain.draw_key(mi) == shader, "a ShaderMaterial groups by its Shader")
	var std := StandardMaterial3D.new()
	mi.material_override = null
	(mi.mesh as BoxMesh).material = std
	_check(LoadingCurtain.draw_key(mi) == std, "a mesh's own material when no override")
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = MultiMesh.new()
	mmi.multimesh.mesh = mi.mesh
	_check(LoadingCurtain.draw_key(mmi) == std, "a MultiMesh groups by its mesh's material")
	mi.free()
	mmi.free()


func _test_lineup_warm_up() -> void:
	var u := UiTheme.tuning()
	var base := CharacterRegistry.ids()
	var ids := CharacterRegistry.playable_ids()
	var l := LobbyLineup.warm_up(self)
	_check(is_instance_valid(l) and l.is_inside_tree(), "the warm-up lineup is up")
	_check(l.modulate.a == 0.0, "the warm-up lineup is never seen")
	var seen := {}
	for i in ids.size():
		if l.visual_of(i) != null:
			seen[ids[i]] = true
	_check(seen.size() == base.size(), "only the base roster loads in the first frame (%d)" % seen.size())
	var most_new := 0
	for f in MAX_FRAMES:
		await get_tree().process_frame
		if not is_instance_valid(l):
			break
		var before := seen.size()
		for i in ids.size():
			if l.visual_of(i) != null:
				seen[ids[i]] = true
		most_new = maxi(most_new, seen.size() - before)
	_check(not is_instance_valid(l), "the warm-up lineup frees itself")
	_check(seen.size() == ids.size(), "every playable character was shown (%d of %d)" % [seen.size(), ids.size()])
	_check(most_new == 1, "the generals load one per frame at most (%d)" % most_new)
	# Leaving the menu mid-warm-up: a scene change takes it out of the tree
	# first and frees it later; nothing may load or run on after that.
	var cut := LobbyLineup.warm_up(self)
	for i in u.lineup_warmup_frames + 1:
		await get_tree().process_frame
	remove_child(cut)
	for i in u.lineup_warmup_gap_frames + 2:
		await get_tree().process_frame
	_check(is_instance_valid(cut) and not cut.is_queued_for_deletion(), "a warm-up out of the tree stops where it was")
	if is_instance_valid(cut):
		for i in ids.size():
			_check(cut.visual_of(i) == null, "nobody else loads once the menu left (%s)" % ids[i])
		cut.free()


func _test_picture_imports() -> void:
	const LOSSY := 1  # ResourceImporterTexture compress/mode
	for dir: String in ["res://assets/ui/stages", CharacterRegistry.PORTRAIT_DIR]:
		var count := 0
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".webp.import"):
				continue
			count += 1
			var cf := ConfigFile.new()
			_check(cf.load(dir.path_join(file)) == OK, "%s reads" % file)
			_check(int(cf.get_value("params", "compress/mode", -1)) == LOSSY, "%s is imported lossy" % file)
		_check(count > 0, "%s has pictures" % dir)


# --- the curtain -------------------------------------------------------------------

func _curtain() -> LoadingCurtain:
	return Game.curtain as LoadingCurtain


func _test_curtain_stage() -> void:
	var cfg := _versus()
	var radius := MatchDirector.arena_radius_for(cfg)
	Game.start_match(cfg)
	var c := _curtain()
	var built: Node3D = null
	var staged := 0
	var hidden := 0
	var matched := false
	for i in MAX_FRAMES:
		await get_tree().process_frame
		if not is_instance_valid(c) or c.is_revealed:
			break
		if c._arena != null:
			built = c._arena
			_check(not built.is_inside_tree(), "the stage is built off the tree")
		var m := get_tree().current_scene as MatchScene
		if m != null and not matched:
			matched = true
			staged = c.staged_groups()
			for n in m.find_children("*", "GeometryInstance3D", true, false):
				hidden += int((n as GeometryInstance3D).layers == 0)
	_check(built != null, "the curtain built a stage")
	var m := get_tree().current_scene as MatchScene
	_check(m != null and m.arena == built, "the match took the curtain's stage")
	_check(staged > 0 and hidden > 0, "the first draw was staged (%d groups, %d meshes off)" % [staged, hidden])
	if m != null:
		var off := 0
		for n in m.find_children("*", "GeometryInstance3D", true, false):
			off += int((n as GeometryInstance3D).layers == 0)
		_check(off == 0, "every mesh is back on its layers once revealed (%d off)" % off)
	_check(is_instance_valid(c) and c.take_arena(ARENA, radius) == null, "the stage is handed over once")
	await _until_no_curtain()


func _test_cancel_while_building() -> void:
	Game.start_match(_versus())
	var c := _curtain()
	var arena: Node3D = null
	for i in MAX_FRAMES:
		await get_tree().process_frame
		if c._arena != null:
			arena = c._arena
			break
	_check(arena != null and c.take_arena(&"default", MatchDirector.arena_radius_for(_versus())) == null,
			"another stage gets nothing")
	_check(arena != null and c.take_arena(ARENA, 1.0) == null, "another radius gets nothing")
	var ref: WeakRef = weakref(arena)
	Game.goto(Game.SCENE_MAIN_MENU)
	await _until_no_curtain()
	for i in 5:
		await get_tree().process_frame
	_check(ref.get_ref() == null, "a cancelled load frees the stage it was building")
	_check(not get_tree().current_scene is MatchScene, "no match after the cancel")


func _until_no_curtain() -> void:
	for i in MAX_FRAMES:
		var alive := false
		for c in Game.get_children():
			alive = alive or (c is LoadingCurtain and not c.is_queued_for_deletion())
		if not alive:
			return
		await get_tree().process_frame
