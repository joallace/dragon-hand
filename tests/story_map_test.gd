extends Node
## Story mode build step 6, the world map (docs/SPEC_story.md §8): the
## StoryMap shape rules, the world map's data, generals per fight node from
## the seed (a fork offers two the run hasn't met), walking (move_to /
## can_move: no leaving a fight still to win), shop nodes as the only shop,
## give nodes (given_gold), the path in the suspend round trip and its
## checks, a whole run walked to the HQ, the globe's geometry and land mask,
## the map's music (from starting a run to abandoning it),
## and the map screen (Go -> walk -> Fight, a fork's two Go buttons, Give).
## Run as a scene:
##   godot --headless res://tests/story_map_test.tscn

var _failures := 0
var _save_path := ""


func _ready() -> void:
	_save_path = OS.get_cache_dir().path_join("dragon_hand_story_map_test_%d.dat" % OS.get_process_id())
	StorySave.path = _save_path
	var tests: Array[Callable] = [
		_test_validate, _test_world_map, _test_node_generals, _test_walk, _test_fork, _test_give,
		_test_round_trip, _test_whole_run, _test_globe,
	]
	for t in tests:
		t.call()
	await _test_walk_feet()
	await _test_face_off()
	await _test_screen()
	await _test_music()
	await _test_card_and_spin()
	await _test_intro()
	await _test_labels()
	StorySave.clear()
	StorySave.path = StorySave.DEFAULT_PATH
	Game.story_run = null
	print("STORY MAP TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


func _run(seed_value := 7) -> StoryRun:
	return StoryRun.create(seed_value, [&"brawler"] as Array[StringName])


func _node(kind: StoryMapNode.Kind, next: Array, arena := &"giza") -> StoryMapNode:
	var n := StoryMapNode.new()
	n.kind = kind
	n.arena_id = arena
	n.next = PackedInt32Array(next)
	return n


func _map(nodes: Array) -> StoryMap:
	var m := StoryMap.new()
	for n: StoryMapNode in nodes:
		m.nodes.append(n)
	return m


func _test_validate() -> void:
	var K := StoryMapNode.Kind
	var good := _map([_node(K.START, [1]), _node(K.STAGE, [2, 3]), _node(K.STAGE, [4]), _node(K.STAGE, [4]),
			_node(K.SHOP, [5]), _node(K.HQ, [])])
	_check(good.validate() == "", "a fork that rejoins is a valid map (%s)" % good.validate())
	_check(good.fight_count() == 3 and good.stage_index(2) == 1 and good.stage_index(3) == 1
			and good.stage_index(4) == -1 and good.fights_at(1) == PackedInt32Array([2, 3]),
			"stage indices count the fights before a node, the same on both branches")
	var fight_first := _map([_node(K.STAGE, [1]), _node(K.SHOP, [2]), _node(K.HQ, [])])
	_check(fight_first.validate() == "" and fight_first.stage_index(0) == 0 and fight_first.fight_count() == 2,
			"node 0 may be the first fight (%s)" % fight_first.validate())
	var cases := {
		"a shop first": _map([_node(K.SHOP, [1]), _node(K.HQ, [])]),
		"the HQ first": _map([_node(K.HQ, [])]),
		"an edge back": _map([_node(K.START, [1]), _node(K.STAGE, [0]), _node(K.HQ, [])]),
		"a dead end": _map([_node(K.START, [1, 2]), _node(K.SHOP, []), _node(K.HQ, [])]),
		"no HQ": _map([_node(K.START, [1]), _node(K.STAGE, [])]),
		"two HQs": _map([_node(K.START, [1, 2]), _node(K.HQ, []), _node(K.HQ, [])]),
		"an unreachable node": _map([_node(K.START, [2]), _node(K.SHOP, [2]), _node(K.HQ, [])]),
		"branches with different fight counts": _map([_node(K.START, [1, 2]), _node(K.STAGE, [3]),
				_node(K.SHOP, [3]), _node(K.HQ, [])]),
		"an unknown arena": _map([_node(K.START, [1]), _node(K.STAGE, [2], &"moon"), _node(K.HQ, [])]),
	}
	for label: String in cases:
		_check((cases[label] as StoryMap).validate() != "", "validate refuses %s" % label)


func _test_world_map() -> void:
	var m := StoryMap.load_map(Tuning.story.map_id)
	if not _check(m != null and m.validate() == "", "the world map loads and is valid"):
		return
	_check(m.fight_count() == Tuning.story.generals_per_run + 1, "its fights: the generals' stages plus the HQ")
	var fights := 0
	var forks := 0
	var arenas := {}
	var shops_before := true
	for i in m.size():
		var n := m.node(i)
		if n.kind == StoryMapNode.Kind.STAGE:
			fights += 1
			arenas[n.arena_id] = true
		if n.next.size() > 1:
			forks += 1
		# Every stage after the first is reached through a shop.
		if n.is_fight() and m.stage_index(i) > 0:
			for p in m.size():
				if m.next_of(p).has(i) and m.node(p).kind != StoryMapNode.Kind.SHOP:
					shops_before = false
	_check(arenas.size() == fights, "every general's fight has its own arena")
	_check(forks >= 1 and fights <= Tuning.story.general_pool.size(),
			"forks, and enough generals in the pool for every fight node")
	_check(shops_before, "a shop before every stage after the first")
	var gives := 0
	for n in m.nodes:
		if n.kind == StoryMapNode.Kind.GIVE:
			gives += 1
	_check(gives >= 1, "give nodes on the way")
	_check(ContentHash.data_paths().has(StoryMap.DIR + "world.tres"), "the content hash covers the maps")


func _test_node_generals() -> void:
	var r := _run(11)
	var m := r.map()
	var seen := {}
	for i in m.size():
		if m.node(i).kind == StoryMapNode.Kind.STAGE:
			var g := r.node_general(i)
			_check(g in Tuning.story.general_pool, "fight node %d gets a general from the pool" % i)
			seen[g] = true
	_check(seen.size() == m.fight_count() - 1 + _forks(m), "every fight node has its own general (no repeats)")
	var hq := m.size() - 1
	_check(r.node_general(hq) == Tuning.story.final_boss and r.node_general(m.next_of(0)[0]) == &"",
			"HQ: the clan leader; non-fights none")
	_check(_run(11).node_general(3) == r.node_general(3), "same seed, same generals")
	var differs := false
	for s in range(12, 30):
		if _run(s).node_general(0) != r.node_general(0):
			differs = true
	_check(differs, "other seeds, other generals")
	for k in r.generals.size():
		_check(r.generals[k] == r.node_general(m.first_path_fight(0, k)), "stage %d's general: the first branch's" % k)


## Extra fight nodes the forks add (branches past the first).
func _forks(m: StoryMap) -> int:
	var extra := 0
	for k in m.fight_count() - 1:
		extra += m.fights_at(k).size() - 1
	return extra


func _test_walk() -> void:
	var r := _run()
	var first := 0
	_check(r.map().node(0).kind == StoryMapNode.Kind.STAGE, "the world map has no START stop: node 0 is the first stage")
	_check(r.node == first and r.path == PackedInt32Array([0]) and r.at_fight() and not r.shop_open(),
			"a run starts on the first fight, no shop")
	_check(r.generals[0] == r.node_general(first), "its general is stage 0's")
	var g0 := _run()
	g0.goto_stage(0)
	_check(g0.node == first and g0.at_fight(), "goto_stage(0) stays on the first fight")
	var after := r.map().next_of(first)[0]
	_check(r.exits().is_empty() and r.can_move(after) == "fight first" and not r.move_to(after),
			"no walking on past a fight still to win")
	r.begin_stage()
	_check(r.can_move(after) == "in stage", "nor during the stage")
	r.apply_result({"stage": 0, "cleared": true, "slots": {}})
	_check(not r.at_fight() and r.can_leave() and r.exits() == PackedInt32Array([after]), "beaten: the path opens")
	_check(r.can_move(after + 1) == "not next", "only the next node")
	_check(r.move_to(after) and r.shop_open(), "the shop node opens the shop")
	_check(r.can_buy(0, &"drink") != "closed", "and buying works there")
	var lost := _run()
	lost.begin_stage()
	lost.apply_result({"stage": 0, "cleared": false, "slots": {}})
	_check(lost.is_over() and lost.can_move(after) == "over", "an ended run doesn't walk")


func _test_fork() -> void:
	var r := _run(21)
	r.goto_stage(1)
	var m := r.map()
	var branches := r.exits()
	_check(r.shop_open() and branches.size() == 2, "goto_stage(1): the shop at the first fork, two ways on")
	if branches.size() != 2:
		return
	var ga := r.node_general(branches[0])
	var gb := r.node_general(branches[1])
	_check(ga != gb and not ga in r.generals.slice(0, 1) and not gb in r.generals.slice(0, 1),
			"the fork offers two generals the run hasn't met")
	_check(r.generals[1] == ga, "until it picks, stage 1's general is the first branch's")
	_check(r.move_to(branches[1]) and r.generals[1] == gb, "taking the second branch makes its general stage 1's")
	var c := r.stage_config()
	_check(c.arena_id == m.node(branches[1]).arena_id and c.story.general == gb and c.coop.waves.back().boss == gb,
			"the stage plays on that branch's arena against its general")
	r.apply_result({"stage": 1, "cleared": true, "slots": {}})
	var join := r.exits()
	_check(join.size() == 1 and m.node(join[0]).kind == StoryMapNode.Kind.GIVE, "both branches meet again")


func _test_give() -> void:
	var r := _run()
	r.players[0]["gold"] = 100
	_check(r.can_give(0, 10) == "closed", "no giving away from a give node")
	var g := _at_give(_run())
	if not _check(g != null, "a give node on the way to stage 2"):
		return
	g.players[0]["gold"] = 100
	_check(g.can_give(0, 0) == "nothing" and g.can_give(0, 101) == "not enough gold", "only gold you hold")
	_check(g.give(0, 25) and int(g.players[0]["gold"]) == 75 and g.given_gold == 25, "giving counts toward given_gold")
	_check(g.give(0, 75) and int(g.players[0]["gold"]) == 0 and g.given_gold == 100, "down to nothing")
	_check(not g.shop_open() and not g.at_fight() and not g.exits().is_empty(), "a give node only gives, then walks on")


## `r` standing on the give node met on the first exits before stage 2
## (two fights beaten), or null.
func _at_give(r: StoryRun) -> StoryRun:
	r.goto_stage(2)
	var at := -1
	for i in r.path:
		if r.map().node(i).kind == StoryMapNode.Kind.GIVE:
			at = i
	if at < 0:
		return null
	r.path = r.path.slice(0, r.path.find(at) + 1)
	r.node = at
	return StoryRun.from_dict(r.to_dict())  # checks the position is a real one


func _test_round_trip() -> void:
	var r := _run(31)
	r.goto_stage(1)
	r.move_to(r.exits()[1])
	var d := r.to_dict()
	var back := StoryRun.from_dict(d)
	_check(back != null and back.to_dict() == d and back.node == r.node and back.path == r.path,
			"the node and path survive the suspend round trip")
	_check(StoryRun.from_dict(bytes_to_var(var_to_bytes(d))) != null, "and the file form")
	var cases := {
		"an unknown map": func(x: Dictionary) -> void: x["map"] = "nowhere",
		"a path off the edges": func(x: Dictionary) -> void: x["path"] = [0, 2],
		"a path not from the START": func(x: Dictionary) -> void: x["path"] = (x["path"] as Array).slice(1),
		"a node off its path": func(x: Dictionary) -> void: x["node"] = 0,
		"a stage the path doesn't agree with": func(x: Dictionary) -> void: x["stage"] = 3,
		"no path": func(x: Dictionary) -> void: x.erase("path"),
		"a node past the map": func(x: Dictionary) -> void: x["path"] = [0, 99],
		"a general off its fight node": func(x: Dictionary) -> void: x["generals"][1] = r.node_general(r.exits()[0]
				if not r.exits().is_empty() else r.map().fights_at(1)[0]),
	}
	for label: String in cases:
		var x: Dictionary = d.duplicate(true)
		(cases[label] as Callable).call(x)
		_check(StoryRun.from_dict(x) == null, "from_dict refuses %s" % label)
	StorySave.save(r)
	var loaded := StorySave.load_run()
	_check(loaded["status"] == StorySave.Status.OK and (loaded["run"] as StoryRun).path == r.path,
			"a saved run comes back on its node")


## Walk the whole map, always the last exit, beating every fight.
func _test_whole_run() -> void:
	var r := _run(41)
	var fought: Array[StringName] = []
	var steps := 0
	while not r.is_over() and steps < 64:
		steps += 1
		if r.at_fight():
			fought.append(r.stage_config().story.general)
			r.begin_stage()
			r.apply_result({"stage": r.stage, "cleared": true, "slots": {}})
			StorySave.save(r)
			continue
		var ex := r.exits()
		if not _check(not ex.is_empty(), "the path always leads on (node %d)" % r.node):
			return
		r.move_to(ex[ex.size() - 1])
		var mid := StoryRun.from_dict(r.to_dict())
		if mid == null or mid.to_dict() != r.to_dict():
			_check(false, "every node round-trips (node %d)" % r.node)
			return
	_check(r.result == StoryRun.CLEARED and r.current_kind() == StoryMapNode.Kind.HQ,
			"walking every fight to the HQ clears the run")
	var unique := {}
	for g in fought.slice(0, fought.size() - 1):
		unique[g] = true
	_check(fought.size() == r.stage_count() and unique.size() == r.stage_count() - 1
			and fought.back() == Tuning.story.final_boss, "five fights: four different generals, then the leader")


func _test_globe() -> void:
	_check(StoryMapView.lat_lon_dir(Vector2(0, 0)).is_equal_approx(Vector3(0, 0, 1))
			and StoryMapView.lat_lon_dir(Vector2(90, 0)).is_equal_approx(Vector3(0, 1, 0))
			and StoryMapView.lat_lon_dir(Vector2(0, 90)).is_equal_approx(Vector3(1, 0, 0)),
			"lat/lon on the globe: (0,0) at +Z, north +Y, east +X")
	var n := StoryMapView.lat_lon_dir(Vector2(30, 40))
	var b := StoryMapView.surface_basis(n, StoryMapView.north_at(n))
	_check(b.y.is_equal_approx(n) and (-b.z).dot(StoryMapView.north_at(n)) > 0.999 and absf(b.determinant() - 1.0) < 1e-4,
			"surface basis: up off the globe, facing the given tangent, no mirror")
	_check(StoryGlobeLand.is_land(48.86, 2.29) and StoryGlobeLand.is_land(-25, 135) and StoryGlobeLand.is_land(0, 20)
			and not StoryGlobeLand.is_land(30, -40) and not StoryGlobeLand.is_land(-10, -120)
			and not StoryGlobeLand.is_land(43, 34), "land mask: Paris, Australia, Congo on land; oceans, Black Sea not")
	var m := StoryMap.load_map(Tuning.story.map_id)
	var on_land := true
	for i in m.size():
		var ll := m.node(i).map_lat_lon()
		if not StoryGlobeLand.is_land(ll.x, ll.y):
			on_land = false
			print("  off the land mask: node %d %s %s" % [i, m.node(i).place_name, ll])
	_check(on_land, "every map node stands on land")
	_test_globe_map(m)
	_check(m.node(0).arena_id == ArenaCatalog.BEACH_BAR and m.node(0).place_name == "João Pessoa"
			and m.node(1).kind == StoryMapNode.Kind.SHOP and m.node(1).place_name == "Shopping Terceirão"
			and m.node(0).lat_lon.distance_to(m.node(1).lat_lon) < 0.1,
			"the Beach Bar and the first shop are both in João Pessoa")
	# Two stops in one city: drawn apart, at least a dot of path between.
	var u := UiTheme.tuning()
	var room := u.story_map_node_radius * 1.15 * (u.story_map_face_off_plinth.x + 1.0) + u.story_map_path_dot
	var apart := StoryMapView.lat_lon_dir(m.node(0).map_lat_lon()).angle_to(
			StoryMapView.lat_lon_dir(m.node(1).map_lat_lon())) * u.story_map_globe_radius
	_check(apart >= room, "and their plinths don't touch (%.2f m apart, %.2f needed)" % [apart, room])


## The baked map the globe is drawn from (tools/generate_story_globe.tscn)
## still agrees with the outlines and the route: a stale bake would draw a
## stop at sea or a mountain over the path.
func _test_globe_map(m: StoryMap) -> void:
	var img := (load(StoryMapView.GLOBE_MAP) as Texture2D).get_image()
	var at := func(lat: float, lon: float) -> Color:
		return img.get_pixel(posmod(int((lon + 180.0) / 360.0 * img.get_width()), img.get_width()),
				clampi(int((90.0 - lat) / 180.0 * img.get_height()), 0, img.get_height() - 1))
	var wrong := 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			var lat := 90.0 - (y + 0.5) * 180.0 / img.get_height()
			var lon := (x + 0.5) * 360.0 / img.get_width() - 180.0
			var coast := img.get_pixel(x, y).r - 0.5
			# On the coast itself 8 bits can round to either side.
			if absf(coast) > 0.01 and (coast > 0.0) != StoryGlobeLand.is_land(lat, lon):
				wrong += 1
	_check(wrong == 0, "the baked globe map has the outlines' land and sea (%d texels off)" % wrong)
	var highest := 0.0
	for i in m.size():
		for j in m.next_of(i):
			for k in 33:
				var d := StoryMapView.lat_lon_dir(m.node(i).map_lat_lon()).slerp(
						StoryMapView.lat_lon_dir(m.node(j).map_lat_lon()), k / 32.0)
				var c: Color = at.call(rad_to_deg(asin(d.y)), rad_to_deg(atan2(d.x, d.z)))
				highest = maxf(highest, c.g)
	_check(highest <= 0.01, "no relief under the route (%.3f)" % highest)


## The miniature walks on the globe, not on world y = 0: all along the walk
## each ankle stays in reach of its own floor (fighter space, m), one boot is
## always near it, and the two alternate; stopping, the legs ease back to
## the stance instead of snapping to it.
func _test_walk_feet() -> void:
	var r := _run(61)
	r.apply_result({"stage": 0, "cleared": true, "slots": {}})
	var view := StoryMapView.new()
	view.size = Vector2(640, 360)
	add_child(view)
	view.setup(r)
	var to := r.exits()[0]
	r.move_to(to)
	for i in 5:
		await get_tree().process_frame
	view.walk_to(to)
	var v := view.miniature()
	var worst_low := INF
	var worst_high := -INF
	var worst_out := 0.0
	var lead_min := INF
	var lead_max := -INF
	var jump := 0.0
	var last: Array[Vector3] = []
	var t := 0.0
	while t < 4.0:
		# The signal comes before the frame's _process: what is measured was
		# drawn with the last frame's delta.
		var dt := get_process_delta_time()
		await get_tree().process_frame
		t += dt
		var a := _ankles(v)
		worst_low = minf(worst_low, minf(a[0].y, a[1].y))
		worst_high = maxf(worst_high, minf(a[0].y, a[1].y))
		for p: Vector3 in a:
			worst_out = maxf(worst_out, Vector2(p.x, p.z).length())
		lead_min = minf(lead_min, a[0].z - a[1].z)
		lead_max = maxf(lead_max, a[0].z - a[1].z)
		if not last.is_empty():
			# Per 60 Hz frame: a slow frame moves a foot farther.
			jump = maxf(jump, maxf(a[0].distance_to(last[0]), a[1].distance_to(last[1])) / maxf(dt * 60.0, 1.0))
		last = a
	_check(not view.is_walking(), "the walk ended")
	_check(worst_low > 0.0 and worst_high < 0.3, "walking the globe: a boot near its floor (ankle %.2f..%.2f m)" % [worst_low, worst_high])
	_check(worst_out < 1.0, "and the feet under the body (%.2f m out)" % worst_out)
	_check(lead_min < -0.2 and lead_max > 0.2, "the feet take turns in front (%.2f..%.2f)" % [lead_min, lead_max])
	_check(jump < 0.35, "no foot jumps between frames (%.2f m)" % jump)
	_check(v.preview_live and v.gait().weight <= 0.0, "standing again, it breathes")
	view.queue_free()
	await get_tree().process_frame


## At every fight still to win the miniature and the general stand apart
## across the node, each facing the other: on setup, and after walking in.
func _test_face_off() -> void:
	var gap := UiTheme.tuning().story_map_face_off_gap
	for last_exit: bool in [false, true]:
		var r := _run(71)
		var view := StoryMapView.new()
		view.size = Vector2(640, 360)
		add_child(view)
		view.setup(r)
		var fights := 0
		for step in 40:
			if r.at_fight():
				fights += 1
				for rebuilt: bool in [false, true]:
					if rebuilt:
						view.setup(r)
					else:
						for i in 40:  # it turns to the general on arriving
							await get_tree().physics_frame
					var me := (view.miniature().get_parent() as Node3D).global_transform
					var foe := (view.silhouette_at(r.node).get_parent() as Node3D).global_transform
					var to := (foe.origin - me.origin).normalized()
					var apart := me.origin.distance_to(foe.origin)
					_check(absf(apart - gap) < 0.05 and (-me.basis.z).normalized().dot(to) > 0.98
							and foe.basis.z.normalized().dot(to) > 0.98,
							"node %d, %s: face to face, %.2f m apart" % [r.node, "set up" if rebuilt else "arrived", apart])
				r.begin_stage()
				r.apply_result({"stage": r.stage, "cleared": true, "slots": {}})
				if r.is_over():
					break
				view.setup(r)
				continue
			var ex := r.exits()
			var to_node := ex[ex.size() - 1 if last_exit else 0]
			r.move_to(to_node)
			view.refresh()
			view.walk_to(to_node)
			await get_tree().physics_frame
			view.finish_walk()
		_check(fights == r.stage_count(), "a face-off at every fight (%d)" % fights)
		view.queue_free()
		await get_tree().process_frame


## Both ankles in the visual's own space (left, right).
func _ankles(v: FighterVisual) -> Array[Vector3]:
	var inv := v.global_transform.affine_inverse()
	var out: Array[Vector3] = []
	for j: StringName in [&"an_l", &"an_r"]:
		out.append(inv * (v._joints[j] as Node3D).global_position)
	return out


func _spawn_screen() -> StoryScreen:
	for c in get_children():
		c.queue_free()
	var s := (load(Game.SCENE_STORY) as PackedScene).instantiate() as StoryScreen
	s.navigate = func(_p: String) -> void: pass
	add_child(s)
	return s


## The map has a track of its own while there is a run; picking a fighter
## keeps the menus'.
func _test_music() -> void:
	Game.story_run = null
	StorySave.clear()
	var t := Tuning.music
	_check(Music.track_path(t.story_map_track) != "", "the story map's track exists")
	var s := _spawn_screen()
	await get_tree().process_frame
	_check(s.music_track() == &"", "picking a fighter: no track of its own (the menus')")
	if not Music.available():
		return
	# Music follows the current scene: make the screen that one.
	remove_child(s)
	get_tree().root.add_child(s)
	get_tree().current_scene = s
	Music.auto_play = true
	Music.follow_scene()
	_check(Music.current_track == &"menu", "picking a fighter plays the menu track (%s)" % Music.current_track)
	s._on_start_run()
	_check(Game.story_run != null and Music.current_track == t.story_map_track,
			"starting a run brings in the map's track (%s)" % Music.current_track)
	s._on_abandon_resolved(true)
	_check(Game.story_run == null and Music.current_track == &"menu",
			"abandoning it goes back to the menu track (%s)" % Music.current_track)
	Music.auto_play = false
	Music.stop()
	get_tree().current_scene = self
	s.queue_free()


func _btn(s: Node, name: String) -> Button:
	return s.find_child(name, true, false) as Button


func _test_screen() -> void:
	StorySave.clear()
	var r := _run(51)
	r.players[0]["gold"] = 90
	Game.story_run = r
	var s := _spawn_screen()
	await get_tree().process_frame
	var view := s.find_child("Map", true, false) as StoryMapView
	var fight := _btn(s, "FightButton")
	_check(view != null and view.miniature() != null and fight != null and not fight.disabled
			and fight.text.contains(MenuHelpers.character_name(r.generals[0])) and _btn(s, "Go%d" % 1) == null,
			"a new run: the globe with the miniature on the first stage, Fight naming its general, no Go")
	_check(view != null and view.miniature() != null
			and view.miniature().preview_tint.is_equal_approx(CharacterRegistry.load_def(&"brawler").color),
			"the map miniature wears the character's default colour")
	if view == null:
		return
	r.apply_result({"stage": 0, "cleared": true, "slots": {}})
	r.take_boon(0, r.boon_offers(0)[0])  # the general's power comes before the map
	s._build()
	await get_tree().process_frame
	view = s.find_child("Map", true, false) as StoryMapView
	var shop := r.exits()[0]
	var go := _btn(s, "Go%d" % shop)
	_check(go != null and _btn(s, "FightButton") == null, "beaten: a Go button, no Fight")
	if go == null:
		return
	go.grab_focus()
	_check(view.picked() == shop, "focusing Go rings its node")
	go.pressed.emit()
	_check(r.node == shop and view.is_walking() and _btn(s, "Go%d" % shop) == null
			and StorySave.load_run()["run"].node == shop, "Go walks the run there (saved), the miniature walking")
	var all_disabled := true
	for b in s.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and not (b as Button).disabled and s.find_child("MapPanel", true, false).is_ancestor_of(b):
			all_disabled = false
	_check(all_disabled, "the panel waits while it walks")
	for i in 5:
		await get_tree().physics_frame
	var moved := view.miniature_position().distance_to(view.node_point(0)) > 0.001
	view.finish_walk()
	_check(moved and not view.is_walking() and view.miniature_position().is_equal_approx(view.node_point(shop)),
			"the miniature walks the arc and arrives on the node")
	var ahead := r.exits()[0]
	var go_fight := _btn(s, "Go%d" % ahead)
	_check(go_fight != null and go_fight.text.contains(MenuHelpers.character_name(r.node_general(ahead))),
			"Go names the general ahead")
	_check(view.silhouette_at(ahead) != null, "the general waits there as a silhouette")
	# Turning the screen mid-walk rebuilds the globe: the walk ends there.
	go_fight.pressed.emit()
	_check(s._walking, "walking again")
	s._portrait = not s._portrait
	s._build()
	await get_tree().process_frame
	fight = _btn(s, "FightButton")
	_check(not s._walking and fight != null and not fight.disabled,
			"a rotation mid-walk lands the miniature and frees the panel")
	# A fork: two Go buttons, one per general.
	r.goto_stage(1)
	var s2 := _spawn_screen()
	await get_tree().process_frame
	var ex := r.exits()
	var b0 := _btn(s2, "Go%d" % ex[0])
	var b1 := _btn(s2, "Go%d" % ex[1])
	_check(b0 != null and b1 != null and _btn(s2, "ShopButton") != null
			and b0.text.contains(MenuHelpers.character_name(r.node_general(ex[0])))
			and b1.text.contains(MenuHelpers.character_name(r.node_general(ex[1]))),
			"a fork at a shop: Shop and two Go buttons, each naming its general")
	# Give.
	var g := _at_give(_run(52))
	if not _check(g != null, "a run on a give node"):
		return
	g.players[0]["gold"] = 90
	Game.story_run = g
	var s3 := _spawn_screen()
	await get_tree().process_frame
	var give := _btn(s3, "GiveButton")
	_check(give != null and not give.disabled and give.text == "Give %d" % Tuning.story.give_step
			and give.icon != null, "a give node: Give %d and a coin" % Tuning.story.give_step)
	if give != null:
		give.pressed.emit()
		_check(g.given_gold == Tuning.story.give_step and int(g.players[0]["gold"]) == 90 - Tuning.story.give_step
				and s3.find_child("Given", true, false) != null, "Give hands the gold over and shows the total")
	Game.story_run = null
	for c in get_children():
		c.queue_free()


## Wait until `done` holds (10 s at most).
func _until(done: Callable) -> void:
	var t := 0.0
	while t < 10.0 and not done.call():
		await get_tree().process_frame
		t += get_process_delta_time()


func _mouse(view: StoryMapView, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	view._gui_input(e)


func _drag(view: StoryMapView, by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = by
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	view._gui_input(e)


func _test_card_and_spin() -> void:
	var r := _run(71)
	r.goto_stage(1)
	r.players[0]["gold"] = 135
	r.players[0]["health_permille"] = 640
	Game.story_run = r
	var s := _spawn_screen()
	await get_tree().process_frame
	var card := s.find_child("Card", true, false) as StoryCard
	if not _check(card != null, "the panel has its card"):
		return
	var bar := card.find_child("HealthBar", true, false) as HudHealthBar
	_check(bar != null and is_equal_approx(bar.ratio, 0.64), "a health bar at the carried health")
	_check((card.find_child("Gold", true, false) as Label).text == "135" and card.find_child("Coin", true, false) != null,
			"the gold: a coin and a number")
	_check(card.find_child("Portrait", true, false) != null, "the fighter's portrait")
	_check(card.stage_picture() == null, "a shop has no stage picture")
	var ex := r.exits()
	for j in ex:
		_btn(s, "Go%d" % j).grab_focus()
		_check(card.shown_node() == j and card.stage_picture() == ArenaCatalog.preview(r.map().node(j).arena_id),
				"the cursor on Go %d: its stage's picture" % j)
	_btn(s, "ShopButton").grab_focus()
	_btn(s, "Go%d" % ex[0]).mouse_entered.emit()
	var hovered := card.shown_node() == ex[0]
	_btn(s, "Go%d" % ex[0]).mouse_exited.emit()
	_check(hovered and card.shown_node() == r.node, "the mouse over a Go shows its stage, until it leaves")
	_check(card.shown_node() == r.node, "off the exits: where the run stands")
	# Spin.
	var view := s.find_child("Map", true, false) as StoryMapView
	_drag(view, Vector2(50, 0))
	_check(view.spin() == Vector2.ZERO, "moving without a press doesn't spin")
	_mouse(view, true)
	_drag(view, Vector2(100, 40))
	var at := view.spin()
	_check(at.x < 0.0 and at.y > 0.0, "dragging right / down turns the view west / north")
	_drag(view, Vector2(0, 100000))
	var lat := asin(view._cam_dir.y) + view.spin().y
	_check(absf(lat) <= deg_to_rad(UiTheme.tuning().story_map_spin_max_lat) + 0.001, "never over the pole")
	_mouse(view, false)
	view.recenter()
	await _until(func() -> bool: return view.spin() == Vector2.ZERO)
	_check(view.spin() == Vector2.ZERO, "recenter comes back to the miniature")
	s.open_shop()
	_mouse(view, true)
	_drag(view, Vector2(100, 0))
	_check(view.spin() == Vector2.ZERO, "no spinning under the shop")
	await get_tree().process_frame
	_check(view.dimmed and view.label_rects().is_empty(), "the map steps back under the shop, no labels")
	s._on_shop_closed()
	await get_tree().process_frame
	_check(not view.dimmed and not view.label_rects().is_empty(), "and returns after it")
	Game.story_run = null


func _test_intro() -> void:
	for skip: bool in [false, true]:
		StorySave.clear()
		Game.story_run = null
		var s := _spawn_screen()
		await get_tree().process_frame
		s._on_start_run()
		var view := s.find_child("Map", true, false) as StoryMapView
		var panel := s.find_child("MapPanel", true, false) as Control
		_check(view.is_intro() and not panel.visible, "a new run opens on the globe, no panel yet")
		var far := view._camera.position.length()
		if skip:
			var e := InputEventAction.new()
			e.action = &"ui_accept"
			e.pressed = true
			s._input(e)
		else:
			await _until(func() -> bool: return not view.is_intro())
		await get_tree().process_frame  # the focus is deferred
		_check(not view.is_intro() and panel.visible and view._camera.position.length() < far * 0.7
				and get_viewport().gui_get_focus_owner() == _btn(s, "FightButton"),
				"%s: the camera is in, the panel up with Fight focused" % ("skipped" if skip else "played out"))
	Game.story_run = null
	StorySave.clear()
	for c in get_children():
		c.queue_free()


## At every stop of the map no two labels on show overlap, nor cover the
## miniature; where the run stands and its exits in view keep theirs.
func _test_labels() -> void:
	var clash := PackedStringArray()
	var missing := PackedStringArray()
	for portrait: bool in [false, true]:
		var r := _run(81)
		var view := StoryMapView.new()
		view.size = Vector2(648, 576) if portrait else Vector2(1152, 648)
		add_child(view)
		for step in 40:
			view.setup(r, portrait)
			await get_tree().process_frame
			await get_tree().process_frame
			var rects := view.label_rects()
			if not rects.has(r.node):
				missing.append(str(r.node))
			var ids := rects.keys()
			for a in ids.size():
				for b in range(a + 1, ids.size()):
					var over := (rects[ids[a]] as Rect2).intersection(rects[ids[b]])
					if over.get_area() > 1.0:
						clash.append("%d/%d at %d" % [ids[a], ids[b], r.node])
			if r.at_fight():
				r.begin_stage()
				r.apply_result({"stage": r.stage, "cleared": true, "slots": {}})
				if r.is_over():
					break
				continue
			var ex := r.exits()
			r.move_to(ex[ex.size() - 1 if portrait else 0])
		view.queue_free()
		await get_tree().process_frame
	_check(clash.is_empty(), "no two labels overlap at any stop (%s)" % ", ".join(clash))
	_check(missing.is_empty(), "the stop the run is on is always named (%s)" % ", ".join(missing))
