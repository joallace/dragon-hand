extends Node
## The Cristo Redentor stage: its layout against the play circle and the
## camera at every arena size (nothing inside the curb, nothing taller than
## a bench where the camera can go, tall props on the terrace), the
## landscape (the ground below the terraces, the bay on +Z with Sugarloaf in
## it, everything inside the far plane), the build (its nodes, batched props,
## the city on land, the statue facing the fight) and a real match on it.
## Run as a scene:  godot --headless res://tests/cristo_redentor_arena_test.tscn

const MATCH_FRAMES := 30

var _fails := 0


func _ready() -> void:
	_test_catalog()
	var biggest := Tuning.match_rules.arena_radius \
			+ Tuning.coop.arena_radius_per_extra_fighter * (Tuning.coop.field_cap - 2)
	for r: float in [Tuning.match_rules.arena_radius, biggest]:
		_test_layout(r)
		_test_landscape(r)
	await _test_build()
	await _test_match_scene()
	print("CRISTO_ARENA %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


func _test_catalog() -> void:
	check(ArenaCatalog.CRISTO_REDENTOR in ArenaCatalog.IDS, "Cristo Redentor is in the lobby's stage list")
	check(ArenaCatalog.display_name(ArenaCatalog.CRISTO_REDENTOR) == "Cristo Redentor", "it has its display name")
	var arena := Arena.create(ArenaCatalog.CRISTO_REDENTOR)
	check(arena is CristoRedentorArena, "cristo_redentor id builds the Corcovado stage")
	arena.free()


func _test_layout(r: float) -> void:
	var c := Tuning.arena_cristo_redentor
	var cam := r + Tuning.camera.radius_margin
	var th := CristoRedentorArena.terrace_half(r)
	check(th > cam, "r=%.1f: balustrades, stairs and the upper terrace's wall are beyond the camera's limit (%.1f m)" % [r, cam])
	# The curb's chords dip toward the circle between segment ends.
	var sag := CristoRedentorArena.curb_inner(r) * (1.0 - cos(PI / CristoRedentorArena.CURB_SEGMENTS))
	check(CristoRedentorArena.curb_inner(r) - sag > r and c.curb_height < CristoRedentorArena.LOW_PROP_HEIGHT,
			"r=%.1f: the curb stands outside the circle, low" % r)

	var low := CristoRedentorArena.low_prop_spots(r)
	check(low.size() >= 8, "r=%.1f: %d low prop spots" % [r, low.size()])
	var low_ok := true
	var stairs_clear := true
	var reach := CristoRedentorArena.LOW_PROP_REACH
	for p in low:
		if p.length() - reach <= r + c.curb_width or CristoRedentorArena.octagon_distance(p) + reach >= th:
			low_ok = false
		if p.y < 0.0 and absf(p.x) < c.stairs_width * 0.5 + reach:
			stairs_clear = false
	check(low_ok, "r=%.1f: low props between the curb and the balustrade" % r)
	check(stairs_clear, "r=%.1f: the stairs' foot is kept clear" % r)

	var tall := CristoRedentorArena.viewer_spots(r)
	check(tall.size() >= 7, "r=%.1f: %d coin binoculars" % [r, tall.size()])
	tall.append_array(CristoRedentorArena.lamp_spots(r))
	tall.append_array(CristoRedentorArena.palm_spots(r))
	var tall_ok := true
	for p in tall:
		if p.length() <= cam or CristoRedentorArena.octagon_distance(p) >= th:
			tall_ok = false
	check(tall_ok, "r=%.1f: binoculars, lamps and palms beyond the camera's limit, on the terrace" % r)

	var spot := CristoRedentorArena.statue_spot(r)
	var front := CristoRedentorArena.upper_front_z(r) - c.stairs_depth
	var back := CristoRedentorArena.upper_back_z(r)
	check(spot.y + c.pedestal_size.z * 0.5 + 1.0 < front and spot.y - c.pedestal_size.z * 0.5 - 1.0 > back,
			"r=%.1f: the pedestal fits on the upper terrace, behind the stairs" % r)
	check(c.stairs_width * 0.5 < CristoRedentorArena.upper_half_width(r), "r=%.1f: the stairs fit in the upper terrace" % r)
	var top := c.upper_height + c.pedestal_size.y + c.statue_height
	check(spot.length() + c.arm_span * 0.5 < Tuning.camera.far * 0.25 and top > th,
			"r=%.1f: the statue (%.0f m) towers over the terrace, close enough to see" % [r, top])


func _test_landscape(r: float) -> void:
	var c := Tuning.arena_cristo_redentor
	var sea := CristoRedentorArena.sea_y()
	var under := true
	var reach := CristoRedentorArena.terrace_outer(r) + 10.0
	var back := CristoRedentorArena.upper_back_z(r) - 10.0
	for i in 13:
		for k in 13:
			var x := -reach + reach * 2.0 * i / 12.0
			var z := back + (reach - back) * k / 12.0
			if CristoRedentorArena.ground_height(x, z, r) > -2.0:
				under = false
	check(under, "r=%.1f: the ground stays below the terraces around them" % r)
	var falls := CristoRedentorArena.ground_height(0.0, CristoRedentorArena.terrace_outer(r) + c.mountain_radius * 0.5, r)
	check(falls < -c.summit_height * 0.5, "r=%.1f: the mountain drops toward the sea (%.0f m)" % [r, falls])
	var bay := CristoRedentorArena.ground_height(0.0, c.coast_z + c.beach_width * 3.0, r)
	var shore := CristoRedentorArena.ground_height(0.0, c.coast_z - c.beach_width * 2.0, r)
	check(bay < sea - 5.0 and shore > sea, "r=%.1f: land before the shore, sea past it (%.0f / %.0f)" % [r, shore - sea, bay - sea])
	for rock: Array in [[c.sugarloaf_pos, c.sugarloaf_radius, "Sugarloaf"], [c.urca_pos, c.urca_radius, "Urca"]]:
		var pos: Vector2 = rock[0]
		var rad: float = rock[1]
		var wet := CristoRedentorArena.ground_height(pos.x, pos.y, r) < sea
		check(wet and pos.y - rad > CristoRedentorArena.coast_z(pos.x) and pos.length() + rad < Tuning.camera.far - 60.0,
				"r=%.1f: %s rises from the bay, inside the far plane" % [r, rock[2]])
	check(c.sugarloaf_height > c.summit_height, "r=%.1f: Sugarloaf's top shows over the terrace's edge" % r)
	var peaks := 0
	for i in 72:
		var a := TAU * i / 72.0
		var at := Vector2(cos(a), sin(a)) * (c.far_end - 10.0)
		if CristoRedentorArena.ground_height(at.x, at.y, r) > 0.0:
			peaks += 1
	check(peaks >= 12, "r=%.1f: far ranges rise over the horizon (%d of 72 bearings)" % [r, peaks])


func _test_build() -> void:
	var arena := Arena.create(ArenaCatalog.CRISTO_REDENTOR) as CristoRedentorArena
	arena.radius = Tuning.match_rules.arena_radius
	add_child(arena)
	await get_tree().process_frame
	var props := arena.get_node("Props")
	for node_name: String in ["Terrace", "Curb", "TerraceWalls", "Balustrades", "Balusters", "UpperTerrace", "Pedestal",
			"Statue", "Benches", "Planters", "Viewers", "Lamps", "Palms", "Sugarloaf", "CableCar", "City", "Trees",
			"BeachPalms", "Boats"]:
		check(props.has_node(node_name), "Cristo Redentor has its %s" % node_name)
	for node_name: String in ["Terrain", "Sea", "Clouds", "FloorBody", "Sun", "WorldEnvironment"]:
		check(arena.has_node(node_name), "Cristo Redentor has its %s" % node_name)
	var c := Tuning.arena_cristo_redentor
	var r := arena.radius
	var sea := CristoRedentorArena.sea_y()
	var city: Array = arena.placements["City"]
	check(city.size() > 300, "a city below (%d buildings and houses)" % city.size())
	var on_land := true
	for xf: Transform3D in city:
		var o := xf.origin
		if o.y < sea or o.z > CristoRedentorArena.coast_z(o.x) or Vector2(o.x, o.z).length() > Tuning.camera.far:
			on_land = false
	check(on_land, "every building stands on land inside the far plane")
	var trees: Array = arena.placements["Trees"]
	check(trees.size() > c.tree_count / 2, "the hills are forested (%d trees)" % trees.size())
	var boats: Array = arena.placements["Boats"]
	var afloat := true
	for xf: Transform3D in boats:
		if CristoRedentorArena.ground_height(xf.origin.x, xf.origin.z, r) > sea - 3.0:
			afloat = false
	check(boats.size() > 5 and afloat, "%d boats in the bay, none aground" % boats.size())
	# The statue: centred on its pedestal, arms along X, facing the fight.
	var statue := (props.get_node("Statue") as MeshInstance3D).mesh.get_aabb()
	var spot := CristoRedentorArena.statue_spot(r)
	check(absf(statue.get_center().x) < 0.5 and absf(statue.size.x - c.arm_span) < 1.5,
			"the statue's arms span %.1f m across X" % statue.size.x)
	check(absf(statue.get_center().z - spot.y) < 2.0 and statue.size.z < c.pedestal_size.z,
			"the statue stands on its pedestal")
	# The face juts out in front of the hair: above the shoulders, the head
	# reaches further toward +Z than toward -Z.
	var verts: PackedVector3Array = (props.get_node("Statue") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var neck := statue.end.y - c.statue_height * 0.12
	var front := -INF
	var behind := -INF
	for v in verts:
		if v.y > neck:
			front = maxf(front, v.z - spot.y)
			behind = maxf(behind, spot.y - v.z)
	check(front > behind + 0.2, "the statue faces +Z, the fight (head %.1f m forward, %.1f m back)" % [front, behind])
	check(absf(statue.end.y - (c.upper_height + c.pedestal_size.y + c.statue_height)) < 2.0,
			"the statue's head is %.0f m up" % statue.end.y)
	# The drawn terrain stays under the terraces.
	var worst := -INF
	var reach := CristoRedentorArena.terrace_outer(r)
	for i in 9:
		for k in 9:
			var x := -reach + reach * 2.0 * i / 8.0
			var z := CristoRedentorArena.upper_back_z(r) + (reach - CristoRedentorArena.upper_back_z(r)) * k / 8.0
			worst = maxf(worst, arena._mesh_height(x, z))
	check(worst < -1.0, "the drawn terrain stays under the terraces (%.1f m)" % worst)
	var labels := 0
	for child in props.get_children():
		if child is Label3D:
			labels += 1
	check(labels == 0, "no wordmarks")
	check(props.get_child_count() < 40, "few nodes: repeated props are batched (%d)" % props.get_child_count())
	arena.queue_free()


func _test_match_scene() -> void:
	var cfg := MatchScene.build_default_config()
	cfg.arena_id = ArenaCatalog.CRISTO_REDENTOR
	for p in cfg.players:
		p.input_kind = PlayerSlotConfig.InputKind.CPU
	Game.current_config = cfg
	var scene := MatchScene.new()
	add_child(scene)
	for i in MATCH_FRAMES:
		await get_tree().process_frame
	check(scene.arena is CristoRedentorArena, "a match with the cristo_redentor id plays on Corcovado")
	check(is_equal_approx(scene.arena.radius, scene.director.arena_radius), "stage and sim agree on the radius")
	check(scene.director.fighters.size() == cfg.players.size(), "the match runs with its fighters")
	Game.current_config = null
	scene.free()
