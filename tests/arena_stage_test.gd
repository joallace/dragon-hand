extends Node
## Stages (ArenaCatalog / Arena.create): the factory, and the beach bar's,
## Times Square's, the Great Wall's, the Eiffel Tower's, the Taj Mahal's and
## Giza's layouts against the play circle and the camera at every arena size:
## nothing stands inside the rope / barricades / cord / chain, nothing tall
## where the camera can go (the tower's legs at every camera height), the sea
## stays clear of the sand's props, the plaza's props stay on the plaza, the
## wall stands on its ridge, Paris's blocks stay off its river and parks and
## stand on its hills, the Taj's trees stay off its dais and canals, Giza's
## monuments stand flat on their plateau beyond the court.
## Plus each build and a real match on each.
## Run as a scene:  godot --headless res://tests/arena_stage_test.tscn

## Footprints around a spot: chairs around a table, an umbrella's canopy.
const TABLE_REACH := 1.5
const UMBRELLA_REACH := BeachArena.UMBRELLA_RADIUS
const MATCH_FRAMES := 30
## Great Wall: the walkway's steepest climb per step, and how far off its
## ridge the wall may stand.
const MAX_WALK_SLOPE := 0.9
const RIDGE_TOLERANCE := 0.5
## Eiffel Tower: how far above its highest framing the camera may go (shake,
## a fighter knocked up), and where to look for the horizon's rooftops.
const CAMERA_HEADROOM := 1.5
const HORIZON_SAMPLES := 16

var _fails := 0


func _ready() -> void:
	_test_catalog()
	_test_layout(Tuning.match_rules.arena_radius)
	var biggest := Tuning.match_rules.arena_radius \
			+ Tuning.coop.arena_radius_per_extra_fighter * (Tuning.coop.field_cap - 2)
	_test_layout(biggest)
	_test_times_square_layout(Tuning.match_rules.arena_radius)
	_test_times_square_layout(biggest)
	_test_great_wall_layout(Tuning.match_rules.arena_radius)
	_test_great_wall_layout(biggest)
	_test_eiffel_layout(Tuning.match_rules.arena_radius)
	_test_eiffel_layout(biggest)
	_test_taj_mahal_layout(Tuning.match_rules.arena_radius)
	_test_taj_mahal_layout(biggest)
	_test_giza_layout(Tuning.match_rules.arena_radius)
	_test_giza_layout(biggest)
	await _test_build()
	_test_stage_shader()
	await _test_times_square_build()
	await _test_great_wall_build()
	await _test_eiffel_build(Tuning.match_rules.arena_radius)
	await _test_eiffel_build(biggest)
	await _test_taj_mahal_build(Tuning.match_rules.arena_radius)
	await _test_taj_mahal_build(biggest)
	await _test_giza_build()
	await _test_light_factors()
	await _test_traffic_pauses(ArenaCatalog.BEACH_BAR)
	await _test_traffic_pauses(ArenaCatalog.TIMES_SQUARE)
	var stages := {
		ArenaCatalog.BEACH_BAR: BeachArena,
		ArenaCatalog.TIMES_SQUARE: TimesSquareArena,
		ArenaCatalog.GREAT_WALL: GreatWallArena,
		ArenaCatalog.EIFFEL_TOWER: EiffelTowerArena,
		ArenaCatalog.TAJ_MAHAL: TajMahalArena,
		ArenaCatalog.GIZA: GizaArena,
	}
	for id: StringName in stages:
		await _test_match_scene(id, stages[id])
	print("ARENA_STAGE %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


func _test_catalog() -> void:
	var stone := Arena.create(ArenaCatalog.DEFAULT)
	var beach := Arena.create(ArenaCatalog.BEACH_BAR)
	var square := Arena.create(ArenaCatalog.TIMES_SQUARE)
	var wall := Arena.create(ArenaCatalog.GREAT_WALL)
	var eiffel := Arena.create(ArenaCatalog.EIFFEL_TOWER)
	var taj := Arena.create(ArenaCatalog.TAJ_MAHAL)
	var giza := Arena.create(ArenaCatalog.GIZA)
	var unknown := Arena.create(&"from_a_newer_build")
	check(stone.get_script() == Arena, "default id builds the stone ring")
	check(beach is BeachArena, "beach_bar id builds the beach")
	check(square is TimesSquareArena, "times_square id builds Times Square")
	check(wall is GreatWallArena, "great_wall id builds the Great Wall")
	check(eiffel is EiffelTowerArena, "eiffel_tower id builds the Eiffel Tower")
	check(taj is TajMahalArena, "taj_mahal id builds the Taj Mahal")
	check(giza is GizaArena, "giza id builds the Pyramids of Giza")
	check(unknown.get_script() == Arena, "an unknown id falls back to the default")
	square.free()
	stone.free()
	beach.free()
	wall.free()
	eiffel.free()
	taj.free()
	giza.free()
	unknown.free()
	for id in ArenaCatalog.IDS:
		check(ArenaCatalog.NAMES.has(id), "%s has a display name" % id)


func _test_layout(r: float) -> void:
	var b := Tuning.arena_beach
	var cam := r + Tuning.camera.radius_margin
	var tables := BeachArena.table_spots(r)
	var umbrellas := BeachArena.umbrella_spots(r)
	check(tables.size() >= 8, "r=%.1f: %d tables" % [r, tables.size()])
	check(umbrellas.size() >= 8, "r=%.1f: %d umbrellas" % [r, umbrellas.size()])
	var inside := 0
	for t in tables:
		if t.length() - TABLE_REACH <= r:
			inside += 1
		if t.y >= 0.0:
			inside += 1
	check(inside == 0, "r=%.1f: tables on the bar's side, outside the rope" % r)
	var bar_clear := true
	for t in tables:
		if -t.y + TABLE_REACH > -BeachArena.bar_z(r):
			bar_clear = false
	check(bar_clear, "r=%.1f: tables between the rope and the bar" % r)
	var tall_clear := true
	var dry := true
	for u in umbrellas:
		if u.length() - UMBRELLA_REACH <= cam:
			tall_clear = false
		if u.y <= 0.0 or u.y + UMBRELLA_REACH >= BeachArena.shore_z(u.x, r) - b.swash_reach:
			dry = false
	check(tall_clear, "r=%.1f: umbrellas beyond the camera's limit (%.1f m)" % [r, cam])
	check(dry, "r=%.1f: umbrellas stay on dry sand" % r)
	check(-BeachArena.bar_z(r) - BeachArena.AWNING_DEPTH > cam, "r=%.1f: the bar and its awning are beyond the camera's limit" % r)
	check(BeachArena.shore_z(0.0, r) - b.swash_reach > cam, "r=%.1f: the water is beyond the camera's limit" % r)
	check(BeachArena.shore_z(200.0, r) < BeachArena.shore_z(0.0, r)
			and BeachArena.shore_z(-200.0, r) > BeachArena.shore_z(0.0, r), "r=%.1f: the bay curves" % r)
	_test_beach_traffic(r)


## The avenue's traffic as RoadTraffic's shader draws it, sampled over two
## minutes: on its lane in the road, beyond the camera, both ways, and never
## closer than traffic_gap_min to the vehicle ahead (wrap included).
func _test_beach_traffic(r: float) -> void:
	var b := Tuning.arena_beach
	var rng := RandomNumberGenerator.new()
	rng.seed = b.scenery_seed
	var vehicles := BeachArena.traffic(r, rng)
	var loop := b.traffic_loop
	var heads := {}
	var buses := 0
	for v: Array in vehicles:
		heads[signf((v[0] as Color).b)] = true
		buses += 1 if v[2] else 0
	check(vehicles.size() >= 30 and heads.size() == 2,
			"r=%.1f: %d vehicles (%d buses) on the avenue, both ways" % [r, vehicles.size(), buses])
	var cam := r + Tuning.camera.radius_margin
	_check_traffic("r=%.1f" % r, vehicles, loop, b.shore_bend, b.traffic_gap_min,
			func(v: Array) -> bool: return v[2],
			func(at: Vector2, _v: Array) -> bool:
				var into := BeachArena.land_z(at.x, BeachArena.road_z(r)) - at.y
				return into >= 1.0 and into <= b.road_width - 1.0 \
						and at.length() - RoadTraffic.BUS_LENGTH * 0.5 > cam)


## Vehicles as RoadTraffic's shader draws them (road space), sampled over two
## minutes: `placed_ok(at, vehicle)` holds at every sample (on its road,
## beyond the camera), they move at their lane's speed and heading, never
## closer than gap_min to the one ahead (wrap included), and the traffic
## clock's rollover is a whole number of loops.
func _check_traffic(label: String, vehicles: Array, loop: float, bend: float, gap_min: float,
		is_bus: Callable, placed_ok: Callable) -> void:
	var placed := true
	var spaced := true
	var moving := true
	for step in 25:
		var t := step * 4.7
		var by_lane := {}
		for v: Array in vehicles:
			var c: Color = v[0]
			var at := RoadTraffic.position_at(c, t, loop, bend)
			if not placed_ok.call(at, v):
				placed = false
			var length := RoadTraffic.BUS_LENGTH if is_bus.call(v) else RoadTraffic.CAR_SIZE.z
			var lane: Array = by_lane.get(c.g, [])
			lane.append(Vector2(at.x, length))
			by_lane[c.g] = lane
			var later := RoadTraffic.position_at(c, t + 0.1, loop, bend)
			var dx := fposmod(later.x - at.x + loop, 2.0 * loop) - loop
			if signf(dx) != signf(c.b) or absf(absf(dx) - absf(c.b) * 0.1) > 0.01:
				moving = false
		for lane: Array in by_lane.values():
			lane.sort_custom(func(a: Vector2, b2: Vector2) -> bool: return a.x < b2.x)
			for i in lane.size():
				var a: Vector2 = lane[i]
				var n: Vector2 = lane[(i + 1) % lane.size()]
				var span := fposmod(n.x - a.x, 2.0 * loop) if lane.size() > 1 else 2.0 * loop
				if span - (a.y + n.y) * 0.5 < gap_min - 0.01:
					spaced = false
	check(placed, "%s: traffic stays in its lanes, beyond the camera's limit" % label)
	check(spaced, "%s: vehicles keep their gaps, round the wrap too" % label)
	check(moving, "%s: vehicles move at their lane's speed and heading" % label)
	var rollover := RoadTraffic.rollover()
	var seamless := true
	for v: Array in vehicles:
		var before := RoadTraffic.position_at(v[0], 7.0, loop, bend)
		var after := RoadTraffic.position_at(v[0], 7.0 + rollover, loop, bend)
		if absf(fposmod(after.x - before.x + loop, 2.0 * loop) - loop) > 0.05:
			seamless = false
	check(seamless, "%s: the traffic clock's rollover is a whole number of loops: no jump" % label)


## The pause menu pauses the tree: the stage's driving traffic must stop with
## it (the renderer's TIME never pauses), and drive on once unpaused.
func _test_traffic_pauses(id: StringName) -> void:
	var arena := Arena.create(id)
	arena.radius = Tuning.match_rules.arena_radius
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE  # as under the match scene; this test node never pauses
	add_child(arena)
	await get_tree().process_frame
	var mats: Array[ShaderMaterial] = []
	for node: Node in arena.get_node("Props").get_children():
		var mi := node as MultiMeshInstance3D
		if mi != null and mi.multimesh.use_custom_data and mi.material_override is ShaderMaterial:
			mats.append(mi.material_override)
	check(not mats.is_empty(), "%s: has driving traffic" % id)
	var untimed := true
	for mat in mats:
		untimed = untimed and not mat.shader.code.contains("TIME")
	check(untimed, "%s: traffic drives on its own clock, not the renderer's TIME" % id)
	var clock := func() -> float:
		var t: Variant = mats[0].get_shader_parameter("drive_time")
		return float(t) if t != null else -1.0
	var start: float = clock.call()
	for i in 3:
		await get_tree().process_frame
	var running: float = clock.call()
	check(start >= 0.0 and running > start, "%s: traffic drives while playing" % id)
	get_tree().paused = true
	var held: float = clock.call()
	for i in 3:
		await get_tree().process_frame
	check(is_equal_approx(clock.call(), held), "%s: traffic stops while paused" % id)
	get_tree().paused = false
	for i in 3:
		await get_tree().process_frame
	check(clock.call() > held, "%s: traffic drives on after unpausing" % id)
	var shared := true
	for mat in mats:
		shared = shared and is_equal_approx(float(mat.get_shader_parameter("drive_time")), clock.call())
	check(shared, "%s: every traffic batch keeps the same clock" % id)
	arena.queue_free()
	await get_tree().process_frame


## Arena.set_light_factors scales the stage's built sun / ambient / exposure
## (the Compatibility correction, Arena header) and never compounds; every
## stage's correction is a sane, positive multiplier.
func _test_light_factors() -> void:
	for id: StringName in ArenaCatalog.IDS:
		var arena := Arena.create(id)
		add_child(arena)
		await get_tree().process_frame
		var sun := arena.get_node("Sun") as DirectionalLight3D
		var env := (arena.get_node("WorldEnvironment") as WorldEnvironment).environment
		var k := arena.light_factors()
		var base := Vector3(sun.light_energy / k.x, env.ambient_light_energy / k.y,
				env.tonemap_exposure / k.z)
		check(Arena.compatibility() or k == Vector3.ONE, "%s: no light correction off Compatibility" % id)
		var look := arena.look()
		for f: Vector3 in [look.compat_shadowed, look.compat_unshadowed]:
			check(f.x > 0.0 and f.y > 0.0 and f.z > 0.0 and f.x <= 3.0 and f.y <= 3.0 and f.z <= 3.0,
					"%s: compat light factors %s in (0, 3]" % [id, f])
		var try := Vector3(0.5, 2.0, 1.5)
		arena.set_light_factors(try)
		arena.set_light_factors(try)
		check(is_equal_approx(sun.light_energy, base.x * try.x)
				and is_equal_approx(env.ambient_light_energy, base.y * try.y)
				and is_equal_approx(env.tonemap_exposure, base.z * try.z),
				"%s: light factors scale the built light, not compounding" % id)
		arena.set_light_factors(Vector3.ONE)
		check(is_equal_approx(sun.light_energy, base.x) and is_equal_approx(env.tonemap_exposure, base.z),
				"%s: factors of one restore the built light" % id)
		arena.queue_free()
		await get_tree().process_frame


func _test_build() -> void:
	var arena := Arena.create(ArenaCatalog.BEACH_BAR)
	arena.radius = Tuning.match_rules.arena_radius
	add_child(arena)
	await get_tree().process_frame
	var props := arena.get_node("Props")
	for node_name: String in ["Tables", "Chairs", "Umbrellas", "Palms", "Towers", "Bar", "Rope", "Cars"]:
		check(props.has_node(node_name), "stage has its %s" % node_name)
	var traffic := props.get_node("Cars") as MultiMeshInstance3D
	check(traffic.material_override is ShaderMaterial and traffic.multimesh.use_custom_data
			and traffic.multimesh.custom_aabb.size.x > Tuning.arena_beach.traffic_loop * 2.0,
			"cars are driven by the traffic shader, bounded over the whole loop")
	var beach := arena as BeachArena
	var built: int = beach.placements["Cars"].size() + beach.placements.get("Buses", []).size()
	check(built >= 30, "the built stage has %d vehicles on the avenue" % built)
	check(arena.has_node("FloorBody"), "stage has the floor collider")
	check(arena.has_node("Sun") and arena.has_node("WorldEnvironment"), "stage has its light and sky")
	var chairs := props.get_node("Chairs") as MultiMeshInstance3D
	check(chairs.multimesh.instance_count > BeachArena.table_spots(arena.radius).size(), "tables have chairs")
	var texts: Array[String] = []
	for c in props.get_children():
		if c is Label3D:
			texts.append(c.text)
	check(Tuning.arena_beach.brand_a_name in texts and Tuning.arena_beach.brand_b_name in texts, "both brands are shown")
	check(texts.size() < 32, "wordmarks stay few enough to be cheap (%d)" % texts.size())
	arena.queue_free()


## Every material a built stage's geometry draws with.
static func _stage_materials(arena: Node) -> Array[Material]:
	var mats: Array[Material] = []
	for n in arena.find_children("*", "GeometryInstance3D", true, false):
		if (n as GeometryInstance3D).material_override != null:
			mats.append((n as GeometryInstance3D).material_override)
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for s in mesh.get_surface_count():
				if mesh.surface_get_material(s) != null:
					mats.append(mesh.surface_get_material(s))
		if mesh is PrimitiveMesh and (mesh as PrimitiveMesh).material != null:
			mats.append((mesh as PrimitiveMesh).material)
	return mats


## Each distinct shader is a blocking first-draw compile on web
## (docs/web_performance.md, item D): the props, plain surfaces, grounds and
## cities of every stage draw with the one shared stage shader
## (StageShader), its `stage_kind` picking the look.
func _test_stage_shader() -> void:
	var code := StageShader.shader().code
	var kinds := {}
	var re := RegEx.create_from_string("const int KIND_(\\w+) = (\\d+);")
	for m in re.search_all(code):
		kinds[m.get_string(1)] = m.get_string(2).to_int()
	var same := kinds.size() == StageShader.Kind.size()
	for k: String in StageShader.Kind:
		same = same and kinds.get(k, -1) == StageShader.Kind[k]
	check(same, "StageShader.Kind matches the shader's KIND_ consts")
	var flat := Arena._flat_mat(Color.RED, 1.0)
	check(flat.shader == StageShader.shader() and PropMesh.material().shader == StageShader.shader(),
			"plain and prop materials are on the shared stage shader")
	check(flat.get_shader_parameter("stage_kind") == StageShader.Kind.PROP, "a plain material draws the prop look")
	var used := {}
	for id: StringName in ArenaCatalog.IDS:
		var arena := Arena.create(id)
		arena.radius = Tuning.match_rules.arena_radius
		while arena.build_next():
			pass
		var standard := 0
		for m in _stage_materials(arena):
			if m is BaseMaterial3D:
				standard += 1
			elif m is ShaderMaterial and (m as ShaderMaterial).shader == StageShader.shader():
				used[(m as ShaderMaterial).get_shader_parameter("stage_kind")] = true
		check(standard == 0, "%s draws no StandardMaterial3D (%d): its props are on the stage shader" % [id, standard])
		arena.free()
	for k: String in StageShader.Kind:
		check(used.has(StageShader.Kind[k]), "a stage draws the stage shader's %s look" % k)


func _test_times_square_layout(r: float) -> void:
	var t := Tuning.arena_times_square
	var cam := r + Tuning.camera.radius_margin
	var tables := TimesSquareArena.table_spots(r)
	check(tables.size() >= 10, "square r=%.1f: %d café tables" % [r, tables.size()])
	var outside := true
	var on_plaza := true
	var planter_x := TimesSquareArena.curb_x(r) - TimesSquareArena.PLANTER_INSET - TimesSquareArena.PLANTER_SIZE.x
	for p in tables:
		if p.length() - TimesSquareArena.TABLE_REACH <= r:
			outside = false
		if absf(p.x) + TimesSquareArena.TABLE_REACH > planter_x \
				or absf(p.y) + TimesSquareArena.TABLE_REACH > TimesSquareArena.cross_z(r):
			on_plaza = false
		if p.y + TimesSquareArena.TABLE_REACH > TimesSquareArena.steps_z(r) and absf(p.x) < t.steps_width * 0.5 + TimesSquareArena.TABLE_REACH:
			on_plaza = false
	check(outside, "square r=%.1f: tables outside the barricades" % r)
	check(on_plaza, "square r=%.1f: tables on the plaza, clear of planters, steps and cross streets" % r)
	# Tall things: lamps and signals on the curbs, the steps, carts, traffic.
	check(TimesSquareArena.curb_x(r) - 0.5 > cam, "square r=%.1f: the curbs (lamps, signals, traffic) are beyond the camera's limit (%.1f m)" % [r, cam])
	var lamps_clear := true
	var lamps_off_streets := true
	for l in TimesSquareArena.lamp_spots(r):
		if Vector2(l.x, l.y).length() <= cam:
			lamps_clear = false
		if TimesSquareArena.in_cross_street(l.y, r, 1.0):
			lamps_off_streets = false
	check(lamps_clear, "square r=%.1f: lamp posts beyond the camera's limit" % r)
	check(lamps_off_streets, "square r=%.1f: no lamp post stands in a cross street" % r)
	check(planter_x > cam, "square r=%.1f: planters (taller than a table) beyond the camera's limit" % r)
	check(TimesSquareArena.steps_z(r) > cam, "square r=%.1f: the red steps are beyond the camera's limit" % r)
	var steps_end := TimesSquareArena.steps_z(r) + t.steps_depth + TimesSquareArena.BOOTH_DEPTH
	check(steps_end < TimesSquareArena.cross_z(r) and t.steps_width * 0.5 < TimesSquareArena.curb_x(r),
			"square r=%.1f: the steps and their booth fit on the plaza" % r)
	var carts_ok := true
	for c in TimesSquareArena.cart_spots(r):
		if c.length() - 1.5 <= cam or absf(c.y) + 1.5 > TimesSquareArena.cross_z(r):
			carts_ok = false
	check(carts_ok, "square r=%.1f: food carts beyond the camera's limit, on the plaza" % r)
	check(-TimesSquareArena.tower_z(r) > TimesSquareArena.cross_z(r) + t.cross_width,
			"square r=%.1f: the tower stands past the -Z cross street" % r)
	check(t.tower_size.x * 0.5 < TimesSquareArena.curb_x(r), "square r=%.1f: the tower stays off the avenues" % r)
	_test_avenue_traffic(r)


## Times Square's avenues flow toward -Z on RoadTraffic (road x = -world z,
## road z = world x), and wrap only inside the buildings closing the canyon.
func _test_avenue_traffic(r: float) -> void:
	var t := Tuning.arena_times_square
	var rng := RandomNumberGenerator.new()
	rng.seed = TimesSquareArena.avenue_seed()
	var vehicles := TimesSquareArena.avenue_traffic(r, rng)
	var loop := TimesSquareArena.avenue_loop()
	var south := true
	var sides := {}
	for v: Array in vehicles:
		var c: Color = v[0]
		south = south and c.b > 0.0
		sides[signf(c.g)] = true
	check(vehicles.size() >= 100 and south and sides.size() == 2,
			"square r=%.1f: %d vehicles flowing toward -Z on both avenues" % [r, vehicles.size()])
	var road := TimesSquareArena.avenue_road()
	var ahead := road * Transform3D(Basis.IDENTITY, Vector3(1.0, 0.0, 2.0))
	check(ahead.origin.is_equal_approx(Vector3(2.0, 0.0, -1.0)), "square: the avenue road runs toward -Z, its z on world x")
	var cam := r + Tuning.camera.radius_margin
	var curb := TimesSquareArena.curb_x(r)
	_check_traffic("square r=%.1f" % r, vehicles, loop, 0.0, t.avenue_gap_min,
			func(v: Array) -> bool: return v[2] == TimesSquareArena.Vehicle.BUS,
			func(at: Vector2, _v: Array) -> bool:
				# Running along Z: its side toward the plaza is half a bus's width in.
				var x := absf(at.y)
				return x >= curb + 1.0 and x <= curb + t.road_width - 1.0 and x - 1.3 > cam)
	# The wrap (where they shrink, 1 m before it) happens behind the end
	# buildings' faces and inside their depth.
	var half_bus := RoadTraffic.BUS_LENGTH * 0.5
	check(loop - TimesSquareArena.AVENUE_WRAP_FADE - half_bus >= t.facade_span
			and loop + half_bus <= t.facade_span + TimesSquareArena.FACADE_DEPTH * 0.8,
			"square: avenue traffic wraps inside the buildings closing the canyon")


func _test_times_square_build() -> void:
	var arena := Arena.create(ArenaCatalog.TIMES_SQUARE)
	arena.radius = Tuning.match_rules.arena_radius
	add_child(arena)
	await get_tree().process_frame
	var props := arena.get_node("Props")
	for node_name: String in ["Barricades", "Tables", "Chairs", "Planters", "Steps", "StepsGlow", "Lamps", "Cars",
			"TaxiSigns", "AvenueCars", "AvenueCarLights", "AvenueTaxiSigns", "Buildings", "Screens", "Ball"]:
		check(props.has_node(node_name), "square has its %s" % node_name)
	check(arena.has_node("FloorBody"), "square has the floor collider")
	check(arena.has_node("Sun") and arena.has_node("WorldEnvironment"), "square has its light and sky")
	var screens := props.get_node("Screens") as MultiMeshInstance3D
	check(screens.multimesh.instance_count >= 30, "the square is covered in screens (%d)" % screens.multimesh.instance_count)
	# Every barricade outside the play circle.
	var r := arena.radius
	var square := arena as TimesSquareArena
	var ring: Array = square.placements["Barricades"]
	var ring_ok := true
	for xf: Transform3D in ring:
		if Vector2(xf.origin.x, xf.origin.z).length() <= r:
			ring_ok = false
	check(ring_ok and ring.size() > 20, "%d barricades ring the play circle" % ring.size())
	# Every car off the plaza (on an avenue or a cross street).
	var cars: Array = square.placements["Cars"] + square.placements["AvenueCars"] \
			+ square.placements.get("AvenueBuses", [])
	var avenue := props.get_node("AvenueCars") as MultiMeshInstance3D
	check(avenue.material_override is ShaderMaterial and avenue.multimesh.use_custom_data
			and avenue.multimesh.custom_aabb.size.x > TimesSquareArena.avenue_loop() * 2.0
			and avenue.transform.is_equal_approx(TimesSquareArena.avenue_road()),
			"avenue cars are driven by the traffic shader along the avenues, bounded over the whole loop")
	# Lights and cab signs ride with their vehicle: same road, bounds, drive
	# uniforms; car lights share the cars' custom data instance for instance.
	var car_mat := avenue.material_override as ShaderMaterial
	var riding := true
	for node_name: String in ["AvenueBuses", "AvenueCarLights", "AvenueBusLights", "AvenueTaxiSigns"]:
		var mi := props.get_node_or_null(node_name) as MultiMeshInstance3D
		if mi == null:
			continue
		var mat := mi.material_override as ShaderMaterial
		riding = riding and mi.transform.is_equal_approx(avenue.transform) \
				and mi.multimesh.custom_aabb.is_equal_approx(avenue.multimesh.custom_aabb)
		for p: String in ["loop_half", "bend", "wrap_fade"]:
			riding = riding and is_equal_approx(mat.get_shader_parameter(p), car_mat.get_shader_parameter(p))
	check(is_equal_approx(car_mat.get_shader_parameter("wrap_fade"), TimesSquareArena.AVENUE_WRAP_FADE),
			"avenue traffic fades over AVENUE_WRAP_FADE")
	var lights := props.get_node("AvenueCarLights") as MultiMeshInstance3D
	riding = riding and lights.multimesh.instance_count == avenue.multimesh.instance_count
	for i in mini(lights.multimesh.instance_count, avenue.multimesh.instance_count):
		riding = riding and lights.multimesh.get_instance_custom_data(i) == avenue.multimesh.get_instance_custom_data(i)
	check(riding, "avenue lights and cab signs ride with their vehicles")
	var cam := r + Tuning.camera.radius_margin
	var cars_ok := true
	for xf: Transform3D in cars:
		var o := xf.origin
		if Vector2(o.x, o.z).length() - TimesSquareArena.CAR_SIZE.z * 0.5 <= cam:
			cars_ok = false
		if absf(o.x) < TimesSquareArena.curb_x(r) and not TimesSquareArena.in_cross_street(o.z, r):
			cars_ok = false
	check(cars_ok and cars.size() > 40, "%d cars and buses, all in the streets beyond the camera" % cars.size())
	var texts: Array[String] = []
	for c in props.get_children():
		if c is Label3D:
			texts.append(c.text)
	check(texts.size() > 0 and texts.size() <= Tuning.arena_times_square.max_wordmarks,
			"a few wordmarks on the screens (%d)" % texts.size())
	var fictional := true
	for text in texts:
		if text not in Tuning.arena_times_square.brands:
			fictional = false
	check(fictional, "wordmarks come from the tuning's fictional brands")
	arena.queue_free()


## A whole match scene on a stage: config -> Arena.create -> running.
func _test_match_scene(id: StringName, stage: Script) -> void:
	var cfg := MatchScene.build_default_config()
	cfg.arena_id = id
	for p in cfg.players:
		p.input_kind = PlayerSlotConfig.InputKind.CPU
	Game.current_config = cfg
	var scene := MatchScene.new()
	add_child(scene)
	for i in MATCH_FRAMES:
		await get_tree().process_frame
	check(scene.arena.get_script() == stage, "a match with the %s id plays on that stage" % id)
	check(is_equal_approx(scene.arena.radius, scene.director.arena_radius), "stage and sim agree on the radius")
	check(scene.director.fighters.size() == cfg.players.size(), "the match runs with its fighters")
	Game.current_config = null
	scene.free()


func _test_great_wall_layout(r: float) -> void:
	var g := Tuning.arena_great_wall
	var cam := r + Tuning.camera.radius_margin
	var th := GreatWallArena.terrace_half(r)
	check(th > cam, "r=%.1f: the parapets and the gate tower's face are beyond the camera's limit (%.1f m)" % [r, cam])
	var low := GreatWallArena.low_prop_spots(r)
	check(low.size() >= 8, "r=%.1f: %d low prop spots" % [r, low.size()])
	var low_ok := true
	for p in low:
		if p.length() - GreatWallArena.LOW_PROP_REACH <= r + 0.3 or absf(p.x) + GreatWallArena.LOW_PROP_REACH >= th \
				or absf(p.y) + GreatWallArena.LOW_PROP_REACH >= th:
			low_ok = false
	check(low_ok, "r=%.1f: low props between the cord and the parapets" % r)
	var tall := GreatWallArena.banner_spots(r)
	check(tall.size() >= 8, "r=%.1f: %d banners" % [r, tall.size()])
	var openings_clear := true
	for p in tall:
		if p.y < -th * 0.9 and absf(p.x) < g.gate_width * 0.5:
			openings_clear = false
		if absf(p.x) > th * 0.9 and absf(p.y) < g.walkway_width * 0.5:
			openings_clear = false
	check(openings_clear, "r=%.1f: no banner in the wall's openings" % r)
	tall.append_array(GreatWallArena.lantern_spots(r))
	var tall_ok := true
	for p in tall:
		if p.length() <= cam or maxf(absf(p.x), absf(p.y)) >= th:
			tall_ok = false
	check(tall_ok, "r=%.1f: banners and lanterns beyond the camera's limit, on the terrace" % r)

	var under := true
	var reach := GreatWallArena.terrace_outer(r) + 10.0
	for i in 11:
		for k in 11:
			var x := -reach + reach * 2.0 * i / 10.0
			var z := -reach + reach * 2.0 * k / 10.0
			if GreatWallArena.ground_height(x, z, r) > -2.0:
				under = false
	check(under, "r=%.1f: the ground stays below the terrace around it" % r)

	for side: float in [1.0, -1.0]:
		var path := GreatWallArena.wall_path(side, r)
		check(is_zero_approx(path[0].y) and is_equal_approx(absf(path[0].x), GreatWallArena.terrace_outer(r)),
				"r=%.1f side %+d: the wall leaves the terrace level with it" % [r, side])
		var steepest := 0.0
		var off_ridge := 0.0
		var trench := -INF
		var climbs := 0.0
		for i in path.size():
			var p := path[i]
			off_ridge = maxf(off_ridge, absf(GreatWallArena.ground_height(p.x, p.z, r) - (p.y - g.terrace_height)))
			climbs = maxf(climbs, p.y)
			# Across the wall, the ground falls away from it on both sides.
			for across: float in [-1.0, 1.0]:
				for off: float in [15.0, 30.0, 60.0]:
					trench = maxf(trench, GreatWallArena.ground_height(p.x, p.z + across * off, r) - p.y)
			if i > 0:
				var d := p - path[i - 1]
				steepest = maxf(steepest, absf(d.y) / Vector2(d.x, d.z).length())
		check(steepest <= MAX_WALK_SLOPE, "r=%.1f side %+d: walkway slope at most %.2f (%.2f)" % [r, side, MAX_WALK_SLOPE, steepest])
		check(off_ridge <= RIDGE_TOLERANCE, "r=%.1f side %+d: the wall stands on its ridge (%.2f m off)" % [r, side, off_ridge])
		check(trench < 0.0, "r=%.1f side %+d: the wall keeps to its crest, the ground below it (%.1f m)" % [r, side, trench])
		check(climbs > g.ridge_rise * 0.5, "r=%.1f side %+d: the wall climbs the ridge (%.0f m)" % [r, side, climbs])
		var end := path[path.size() - 1]
		check(Vector2(end.x, end.z).length() < Tuning.camera.far, "r=%.1f side %+d: the wall ends inside the far plane" % [r, side])


func _test_great_wall_build() -> void:
	var arena := Arena.create(ArenaCatalog.GREAT_WALL)
	arena.radius = Tuning.match_rules.arena_radius
	add_child(arena)
	await get_tree().process_frame
	var props := arena.get_node("Props")
	for node_name: String in ["Posts", "Cord", "Bastion", "GateTower", "Pavilion", "WallEast", "WallWest",
			"WatchtowersEast", "WatchtowersWest", "Banners", "BannerPoles", "Lanterns", "Trees"]:
		check(props.has_node(node_name), "Great Wall has its %s" % node_name)
	for node_name: String in ["Terrace", "Terrain", "Mist", "FloorBody", "Sun", "WorldEnvironment"]:
		check(arena.has_node(node_name), "Great Wall has its %s" % node_name)
	var trees := props.get_node("Trees") as MultiMeshInstance3D
	var conifers := props.get_node("Conifers") as MultiMeshInstance3D
	var tree_total := trees.multimesh.instance_count + conifers.multimesh.instance_count
	check(tree_total > Tuning.arena_great_wall.tree_count / 2, "the slopes are wooded (%d trees)" % tree_total)
	# The drawn terrain (coarser than ground_height) meets the wall's body:
	# below the walkway, above the foot of the wall.
	var g := Tuning.arena_great_wall
	var wall := arena as GreatWallArena
	var worst_high := -INF
	var worst_low := -INF
	for side: float in [1.0, -1.0]:
		for p in GreatWallArena.wall_path(side, arena.radius):
			var h := wall._mesh_height(p.x, p.z)
			worst_high = maxf(worst_high, h - p.y)
			worst_low = maxf(worst_low, (p.y - g.terrace_height - g.wall_footing) - h)
	check(worst_high < -1.0, "the drawn terrain stays under the walkway (%.1f m)" % worst_high)
	check(worst_low < 0.0, "the wall's foot is buried in the drawn terrain (%.1f m)" % worst_low)
	check(props.get_child_count() < 40, "few nodes: repeated props are batched (%d)" % props.get_child_count())
	arena.queue_free()


func _test_eiffel_layout(r: float) -> void:
	var e := Tuning.arena_eiffel_tower
	var cam := r + Tuning.camera.radius_margin
	var cam_top := Tuning.camera.max_height + CAMERA_HEADROOM
	var dh := EiffelTowerArena.deck_half(r)
	check(dh > cam, "eiffel r=%.1f: the railings are beyond the camera's limit (%.1f m)" % [r, cam])
	check(EiffelTowerArena.glass_radius(r) < r - 1.0, "eiffel r=%.1f: the glass floor is inside the ring" % r)
	# The legs' inner corners at every height the camera can reach.
	var legs_clear := true
	var y := 0.0
	while y <= cam_top:
		if EiffelTowerArena.leg_inner(y, r) * sqrt(2.0) <= cam:
			legs_clear = false
		y += 0.25
	check(legs_clear, "eiffel r=%.1f: the legs stand beyond the camera's limit up to %.1f m" % [r, cam_top])
	check(EiffelTowerArena.leg_inner(0.0, r) < dh and EiffelTowerArena.leg_outer(0.0, r) > dh,
			"eiffel r=%.1f: the legs pass through the deck's corners" % r)
	check(EiffelTowerArena.pavilion_front(r) > cam, "eiffel r=%.1f: the pavilions are beyond the camera's limit" % r)
	check(EiffelTowerArena.pavilion_half_length(r) < EiffelTowerArena.leg_inner(0.0, r) - 1.0,
			"eiffel r=%.1f: the pavilions fit between the legs" % r)

	var low := EiffelTowerArena.low_prop_spots(r)
	check(low.size() >= 8, "eiffel r=%.1f: %d low prop spots" % [r, low.size()])
	var low_ok := true
	for p in low:
		if p.length() - EiffelTowerArena.LOW_PROP_REACH <= r + 0.3 \
				or maxf(absf(p.x), absf(p.y)) + EiffelTowerArena.LOW_PROP_REACH >= EiffelTowerArena.pavilion_front(r):
			low_ok = false
	check(low_ok, "eiffel r=%.1f: benches and planters between the chain and the pavilions" % r)
	var tall := EiffelTowerArena.telescope_spots(r)
	var lamps := EiffelTowerArena.lamp_spots(r)
	check(tall.size() >= 6 and lamps.size() >= 6, "eiffel r=%.1f: %d telescopes, %d lamps" % [r, tall.size(), lamps.size()])
	tall.append_array(lamps)
	var tall_ok := true
	var inner := EiffelTowerArena.leg_inner(0.0, r)
	for p in tall:
		if p.length() <= cam or maxf(absf(p.x), absf(p.y)) >= dh:
			tall_ok = false
		if absf(p.x) >= inner and absf(p.y) >= inner:
			tall_ok = false  # inside a leg
		if absf(p.x) > EiffelTowerArena.pavilion_front(r) and absf(p.y) < EiffelTowerArena.pavilion_half_length(r) + 0.5:
			tall_ok = false  # inside a pavilion
	check(tall_ok, "eiffel r=%.1f: telescopes and lamps beyond the camera's limit, on the deck, clear of legs and pavilions" % r)
	var far := EiffelTowerArena.top_y(r) + (e.cabin_size.y + e.lantern_height + e.antenna_height) * EiffelTowerArena.tower_scale(r)
	check(far < Tuning.camera.far, "eiffel r=%.1f: the spire ends inside the far plane (%.0f m)" % [r, far])

	# The city below.
	var ph := EiffelTowerArena.plaza_half(r)
	var yg := EiffelTowerArena.ground_y(r)
	var river_clear := true
	for x in range(int(-ph) - 40, int(ph) + 41, 5):
		if EiffelTowerArena.river_near(x, r) - e.quay_width < ph:
			river_clear = false
	for x in range(int(-e.garden_half_width), int(e.garden_half_width) + 1, 5):
		if EiffelTowerArena.river_far(x, r) + e.quay_width > EiffelTowerArena.garden_z(r) + 0.01:
			river_clear = false
	check(river_clear, "eiffel r=%.1f: the river's bend keeps off the plaza and the gardens, past their quays" % r)
	var lots := EiffelTowerArena.city_lots(r)
	check(lots.size() > 200, "eiffel r=%.1f: %d city lots" % [r, lots.size()])
	var lots_ok := true
	for lot in lots:
		if lot.get_center().length() > Tuning.camera.far - 10.0:
			lots_ok = false
		if lot.intersects(Rect2(-ph, -ph, ph * 2.0, ph * 2.0)) or lot.intersects(EiffelTowerArena.park_rect(r)) \
				or lot.intersects(EiffelTowerArena.gardens_rect(r)):
			lots_ok = false
		for k in 5:
			var x := lerpf(lot.position.x, lot.end.x, k / 4.0)
			if lot.end.y > EiffelTowerArena.river_near(x, r) and lot.position.y < EiffelTowerArena.river_far(x, r):
				lots_ok = false
	check(lots_ok, "eiffel r=%.1f: city blocks off the plaza, the river, the park and the gardens, inside the far plane" % r)
	var flat := true
	for x in range(-400, 401, 40):
		for z: float in [EiffelTowerArena.river_near(x, r), EiffelTowerArena.river_far(x, r)]:
			if not is_equal_approx(EiffelTowerArena.ground_height(x, z, r), yg):
				flat = false
	for p: Vector2 in [Vector2(ph, ph), Vector2(0.0, -e.academy_distance), Vector2(0.0, EiffelTowerArena.garden_z(r) + e.garden_depth)]:
		if not is_equal_approx(EiffelTowerArena.ground_height(p.x, p.y, r), yg):
			flat = false
	check(flat, "eiffel r=%.1f: the river banks, the plaza, the park and the gardens are flat" % r)
	# From the middle of the deck, rooftops show over its edge in most
	# directions (the flat park and gardens are the exceptions).
	var edge := dh + EiffelTowerArena.DECK_LEDGE
	var eye := Tuning.camera.base_height
	var seen := 0
	for i in HORIZON_SAMPLES:
		var dir := Vector2(cos(TAU * i / HORIZON_SAMPLES), sin(TAU * i / HORIZON_SAMPLES))
		var to_edge := edge / maxf(absf(dir.x), absf(dir.y))
		var d := e.hills_start
		while d < e.city_reach:
			var top := EiffelTowerArena.ground_height(dir.x * d, dir.y * d, r) + e.building_min_height
			if top > eye - eye * d / to_edge:
				seen += 1
				break
			d += 10.0
	check(seen >= HORIZON_SAMPLES / 2, "eiffel r=%.1f: rooftops show over the deck's edge in %d/%d directions" % [r, seen, HORIZON_SAMPLES])


func _test_eiffel_build(r: float) -> void:
	var arena := Arena.create(ArenaCatalog.EIFFEL_TOWER)
	arena.radius = r
	add_child(arena)
	await get_tree().process_frame
	var props := arena.get_node("Props")
	for node_name: String in ["Posts", "Chain", "Tower", "Railings", "Joists", "Footings", "Telescopes", "Lamps", "Pavilions",
			"Ground", "River", "Fountains", "Buildings", "Roofs", "Bridges", "Monuments", "Domes", "Trees", "People", "Boats"]:
		check(props.has_node(node_name), "eiffel r=%.1f has its %s" % [r, node_name])
	for node_name: String in ["Deck", "Glass", "FloorBody", "Sun", "WorldEnvironment"]:
		check(arena.has_node(node_name), "eiffel r=%.1f has its %s" % [r, node_name])
	check(props.get_child_count() < 40, "eiffel: few nodes, repeated props are batched (%d)" % props.get_child_count())
	var cam := r + Tuning.camera.radius_margin
	var cam_top := Tuning.camera.max_height + CAMERA_HEADROOM
	# Nothing of the tower's iron where the camera goes.
	var iron_clear := true
	for node_name: String in ["Tower", "Railings", "Pavilions"]:
		var verts: PackedVector3Array = (props.get_node(node_name) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v in verts:
			if v.y > -0.5 and v.y < cam_top and Vector2(v.x, v.z).length() <= cam:
				iron_clear = false
	check(iron_clear, "eiffel r=%.1f: no iron, railing or pavilion within the camera's reach" % r)
	var eiffel := arena as EiffelTowerArena
	var low_ok := true
	for batch: String in ["Benches", "Planters"]:
		for xf: Transform3D in eiffel.placements.get(batch, []):
			if Vector2(xf.origin.x, xf.origin.z).length() - EiffelTowerArena.LOW_PROP_REACH <= r:
				low_ok = false
	check(low_ok, "eiffel r=%.1f: benches and planters outside the ring" % r)
	# Buildings stand on the hills: walls reaching BUILDING_SINK under every
	# corner (the margin for the coarser drawn ground), none buried.
	var buildings: Array = eiffel.placements["Buildings"]
	check(buildings.size() > 300, "eiffel r=%.1f: %d buildings" % [r, buildings.size()])
	var grounded := true
	var placed := true
	for xf: Transform3D in buildings:
		var size := xf.basis.get_scale()
		var rect := Rect2(xf.origin.x - size.x * 0.5, xf.origin.z - size.z * 0.5, size.x, size.z)
		if not EiffelTowerArena.is_buildable(rect.grow(-0.05), r):
			placed = false
		for corner: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
			var h := EiffelTowerArena.ground_height(corner.x, corner.y, r)
			if xf.origin.y > h - EiffelTowerArena.BUILDING_SINK + 0.01 \
					or xf.origin.y + size.y < h + Tuning.arena_eiffel_tower.building_min_height - 0.01:
				grounded = false
	check(placed, "eiffel r=%.1f: every building on a buildable lot" % r)
	check(grounded, "eiffel r=%.1f: every building stands on the ground at all its corners" % r)
	arena.queue_free()


func _test_taj_mahal_layout(r: float) -> void:
	var t := Tuning.arena_taj_mahal
	var cam := r + Tuning.camera.radius_margin
	var ph := TajMahalArena.platform_half(r)
	check(ph - 0.4 > cam, "taj r=%.1f: the balustrade is beyond the camera's limit (%.1f m)" % [r, cam])
	var low := TajMahalArena.low_prop_spots(r)
	check(low.size() >= 8, "taj r=%.1f: %d low prop spots" % [r, low.size()])
	var low_ok := true
	for p in low:
		if p.length() - TajMahalArena.LOW_PROP_REACH <= r + 0.3 \
				or maxf(absf(p.x), absf(p.y)) + TajMahalArena.LOW_PROP_REACH >= ph - 0.4:
			low_ok = false
	check(low_ok, "taj r=%.1f: urns and oil lamps between the chain and the balustrade" % r)
	var lamps := TajMahalArena.lamp_spots(r)
	check(lamps.size() >= 8, "taj r=%.1f: %d lamp posts" % [r, lamps.size()])
	var lamps_ok := true
	for p in lamps:
		if p.length() <= cam or maxf(absf(p.x), absf(p.y)) >= ph:
			lamps_ok = false
		if minf(absf(p.x), absf(p.y)) < t.opening_width * 0.5:
			lamps_ok = false
	check(lamps_ok, "taj r=%.1f: lamp posts beyond the camera's limit, on the dais, out of the steps' way" % r)
	var kiosks_ok := true
	for p in TajMahalArena.kiosk_spots(r):
		if p.length() - t.kiosk_radius * 1.1 <= cam or maxf(absf(p.x), absf(p.y)) + t.kiosk_radius * 1.1 > ph:
			kiosks_ok = false
		for l in lamps:
			if l.distance_to(p) < t.kiosk_radius * 1.1 + 0.4:
				kiosks_ok = false
	check(kiosks_ok, "taj r=%.1f: corner kiosks beyond the camera's limit, on the dais, clear of the lamps" % r)
	var start := TajMahalArena.canal_start(r)
	check(start > ph + t.step_count * t.step_run, "taj r=%.1f: the canals start past the steps" % r)
	var jets := TajMahalArena.fountain_spots(r)
	var jets_ok := jets.size() >= 10
	for p in jets:
		if absf(p.x) > t.canal_width * 0.5 or absf(p.y) < start or absf(p.y) > t.garden_half - t.walk_width:
			jets_ok = false
	check(jets_ok, "taj r=%.1f: %d fountains, all in the Z canal's water" % [r, jets.size()])
	var trees_ok := true
	var cypresses := TajMahalArena.cypress_spots(r)
	for p in cypresses:
		if minf(absf(p.x), absf(p.y)) <= TajMahalArena.canal_band(r) or p.length() <= cam:
			trees_ok = false
		if maxf(absf(p.x), absf(p.y)) >= t.garden_half - t.walk_width:
			trees_ok = false
	check(trees_ok and cypresses.size() >= 16, "taj r=%.1f: %d cypresses off the canals and walks, inside the garden" % [r, cypresses.size()])
	check(TajMahalArena.gate_front() >= t.garden_half - t.walk_width, "taj r=%.1f: the gate stands past the canal's end" % r)
	check(-TajMahalArena.plinth_front() > t.garden_half, "taj r=%.1f: the plinth stands on the terrace, past the garden" % r)
	var back := TajMahalArena.plinth_center_z() - t.plinth_size * 0.5
	check(-back < Tuning.camera.far and t.gate_size.z + TajMahalArena.gate_front() < Tuning.camera.far,
			"taj r=%.1f: the mausoleum and the gate stand inside the far plane" % r)
	check(TajMahalArena.mausoleum_top() > 60.0, "taj: the dome towers over the garden (%.0f m)" % TajMahalArena.mausoleum_top())


func _test_taj_mahal_build(play_radius: float) -> void:
	var arena := Arena.create(ArenaCatalog.TAJ_MAHAL)
	arena.radius = play_radius
	add_child(arena)
	await get_tree().process_frame
	var props := arena.get_node("Props")
	for node_name: String in ["Posts", "Chain", "DaisBody", "Kiosks", "Urns", "Diyas", "Lamps", "Fountains",
			"Cypresses", "Trees", "Walls", "Gate", "Terrace", "Mausoleum", "Mosques"]:
		check(props.has_node(node_name), "Taj Mahal has its %s" % node_name)
	for node_name: String in ["Dais", "Garden", "FloorBody", "Sun", "WorldEnvironment"]:
		check(arena.has_node(node_name), "Taj Mahal has its %s" % node_name)
	var taj := arena as TajMahalArena
	var r := arena.radius
	var posts: Array = taj.placements["Posts"]
	var ring_ok := posts.size() > 20
	for xf: Transform3D in posts:
		if Vector2(xf.origin.x, xf.origin.z).length() <= r:
			ring_ok = false
	check(ring_ok, "%d chain posts ring the play circle" % posts.size())
	var trees: Array = taj.placements["Trees"]
	check(trees.size() > Tuning.arena_taj_mahal.garden_tree_count, "the garden and its surroundings are wooded (%d trees)" % trees.size())
	var trees_ok := true
	var cam := r + Tuning.camera.radius_margin
	# The camera can stand at the far side of its reach.
	var reach := Tuning.camera.far - cam
	var dais := TajMahalArena.canal_start(r)
	for xf: Transform3D in trees:
		var o := xf.origin
		if Vector2(o.x, o.z).length() > reach:
			trees_ok = false
		if maxf(absf(o.x), absf(o.z)) < dais:
			trees_ok = false  # on the dais, its steps or its landings
		var in_garden := maxf(absf(o.x), absf(o.z)) < Tuning.arena_taj_mahal.garden_half
		if in_garden and minf(absf(o.x), absf(o.z)) < TajMahalArena.canal_band(r):
			trees_ok = false  # on a canal or its walks
		if TajMahalArena.gate_covers(o.x, o.z, 0.0):
			trees_ok = false
	check(trees_ok, "r=%.1f: trees inside the far plane, none on the dais, the canals, their walks or the gate" % r)
	check(props.get_child_count() < 40, "few nodes: repeated props are batched (%d)" % props.get_child_count())
	arena.queue_free()


func _test_giza_layout(r: float) -> void:
	var g := Tuning.arena_giza
	var cam := r + Tuning.camera.radius_margin
	var edge := GizaArena.court_half(r)
	check(edge > cam, "giza r=%.1f: the court's edge is beyond the camera's limit (%.1f m)" % [r, cam])
	var low := GizaArena.low_prop_spots(r)
	check(low.size() >= 8, "giza r=%.1f: %d low prop spots" % [r, low.size()])
	var low_ok := true
	for p in low:
		if p.length() - GizaArena.LOW_PROP_REACH <= r + 0.3 or maxf(absf(p.x), absf(p.y)) + GizaArena.LOW_PROP_REACH >= edge:
			low_ok = false
	check(low_ok, "giza r=%.1f: low props between the rope and the court's edge" % r)
	var braziers := GizaArena.brazier_spots(r)
	var braziers_ok := braziers.size() >= 8
	for p in braziers:
		if p.length() - GizaArena.BRAZIER_REACH <= cam or maxf(absf(p.x), absf(p.y)) + GizaArena.BRAZIER_REACH >= edge:
			braziers_ok = false
	check(braziers_ok, "giza r=%.1f: %d braziers on the court, beyond the camera's limit" % [r, braziers.size()])
	var camels_ok := true
	for c in GizaArena.camel_spots(r):
		var at := Vector2(c.x, c.y)
		if at.length() - 2.0 <= cam or maxf(absf(at.x), absf(at.y)) - 2.0 <= edge:
			camels_ok = false
	check(camels_ok, "giza r=%.1f: the camels walk off the court, beyond the camera's limit" % r)
	check(GizaArena.sphinx_front_z(r) < -edge - 4.0, "giza r=%.1f: the Sphinx lies beyond the court" % r)

	var sand_ok := true
	var reach := edge + g.dune_start
	for i in 13:
		for k in 13:
			var x := -reach + reach * 2.0 * i / 12.0
			var z := -reach + reach * 2.0 * k / 12.0
			if GizaArena.ground_height(x, z, r) > -g.kerb_height * 0.5:
				sand_ok = false
	check(sand_ok, "giza r=%.1f: the sand stays below the court around it" % r)
	var sphinx_flat := 0.0
	for z: float in [GizaArena.sphinx_front_z(r), GizaArena.sphinx_back_z(r)]:
		for x: float in [-12.0, 0.0, 12.0]:
			sphinx_flat = maxf(sphinx_flat, absf(GizaArena.ground_height(x, z, r) + g.kerb_height))
	check(sphinx_flat < 0.2, "giza r=%.1f: the Sphinx lies on flat sand below the plateau (%.2f m off)" % [r, sphinx_flat])

	var flat := 0.0
	var on_top := true
	var inside := true
	for i in GizaArena.pyramid_count():
		var p := GizaArena.pyramid(i)
		var base := GizaArena.pyramid_base_y(i, r)
		var hb := p.z * 0.5
		if p.y + hb > GizaArena.plateau_top_z(r):
			on_top = false
		for u: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			for v: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				flat = maxf(flat, absf(GizaArena.ground_height(p.x + u * hb, p.y + v * hb, r) - base))
		if Vector2(absf(p.x) + hb, absf(p.y) + hb).length() > Tuning.camera.far - GizaArena.FAR_MARGIN * 0.5:
			inside = false
	check(on_top, "giza r=%.1f: every pyramid stands on the plateau's top, past its escarpment" % r)
	check(flat < 0.2, "giza r=%.1f: the ground is flat under every pyramid (%.2f m off)" % [r, flat])
	check(inside, "giza r=%.1f: every pyramid is inside the far plane" % r)
	check(GizaArena.pyramid_base_y(0, r) > -g.kerb_height + g.plateau_height * 0.9, "giza r=%.1f: the plateau rises above the court's sand" % r)


func _test_giza_build() -> void:
	var arena := Arena.create(ArenaCatalog.GIZA)
	arena.radius = Tuning.match_rules.arena_radius
	add_child(arena)
	await get_tree().process_frame
	var props := arena.get_node("Props")
	for node_name: String in ["Stakes", "Rope", "Kerb", "Pyramids", "Sphinx", "FallenBlocks", "Amphorae",
			"Braziers", "Flames", "Palms", "Camels"]:
		check(props.has_node(node_name), "Giza has its %s" % node_name)
	for node_name: String in ["Court", "Terrain", "FloorBody", "Sun", "WorldEnvironment"]:
		check(arena.has_node(node_name), "Giza has its %s" % node_name)
	var giza := arena as GizaArena
	var r := arena.radius
	var stakes_ok := true
	for xf: Transform3D in giza.placements["Stakes"]:
		if Vector2(xf.origin.x, xf.origin.z).length() <= r:
			stakes_ok = false
	check(stakes_ok and giza.placements["Stakes"].size() > 20, "%d stakes ring the play circle" % giza.placements["Stakes"].size())
	var palms: Array = []
	for c in props.get_children():
		if c.name.begins_with("Palms"):
			palms.append_array(giza.placements[c.name])
	check(palms.size() >= Tuning.arena_giza.grove_count * 2, "the groves have palms (%d)" % palms.size())
	# Each placed palm, its crown at its own scale: beyond the camera's limit,
	# off the court, not toward the Sphinx.
	var cam := r + Tuning.camera.radius_margin
	var edge := GizaArena.court_half(r)
	var palms_ok := true
	for xf: Transform3D in palms:
		var at := Vector2(xf.origin.x, xf.origin.z)
		if at.length() - GizaArena.PALM_REACH * xf.basis.get_scale().x <= cam \
				or maxf(absf(at.x), absf(at.y)) <= edge or at.y <= -edge:
			palms_ok = false
	check(palms_ok, "palm crowns beyond the camera's limit, off the court, not toward the Sphinx")
	var sphinx := props.get_node("Sphinx") as Node3D
	var sand := giza._mesh_height(0.0, GizaArena.sphinx_front_z(r))
	check(absf(sphinx.position.y - sand) < 0.05, "the Sphinx lies on the drawn sand (%.2f m off)" % (sphinx.position.y - sand))
	# The drawn terrain (coarser than ground_height) under each pyramid: below
	# its base, above the foot of its bottom course.
	var g := Tuning.arena_giza
	var worst_high := -INF
	var worst_low := -INF
	for i in GizaArena.pyramid_count():
		var p := GizaArena.pyramid(i)
		var base := GizaArena.pyramid_base_y(i, r)
		for u: float in [-1.0, 0.0, 1.0]:
			for v: float in [-1.0, 0.0, 1.0]:
				var h := giza._mesh_height(p.x + u * p.z * 0.5, p.y + v * p.z * 0.5)
				worst_high = maxf(worst_high, h - base)
				worst_low = maxf(worst_low, (base - g.pyramid_footing) - h)
	check(worst_high < 0.5, "the drawn sand stays at the pyramids' bases (%.2f m above)" % worst_high)
	check(worst_low < 0.0, "the pyramids' footings are buried in the drawn sand (%.2f m)" % worst_low)
	check(props.get_child_count() < 40, "few nodes: repeated props are batched (%d)" % props.get_child_count())
	arena.queue_free()
