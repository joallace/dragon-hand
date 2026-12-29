extends Node
## The Dragon Clan HQ stage: its layout against the play circle and the
## camera at every arena size (nothing inside the chain, nothing tall where
## the camera can go, the ringside crowd's place clear), the throne and the
## mountain of gold behind it, the island (flat rock under what is built, sea
## all around, inside the far plane), the build, and the story's last stage on
## it: the boss sits on the throne, stands up for the last minion and
## leaps from there; a restart sits it down again.
## Run as a scene:  godot --headless res://tests/dragon_hq_arena_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const MAX_STEPS := 4000
const COAST_SAMPLES := 48

var _fails := 0


func _ready() -> void:
	_test_catalog()
	var biggest := Tuning.match_rules.arena_radius \
			+ Tuning.coop.arena_radius_per_extra_fighter * (Tuning.coop.field_cap - 2)
	for r: float in [Tuning.match_rules.arena_radius, biggest]:
		_test_layout(r)
		_test_throne_and_hoard(r)
		_test_island(r)
		await _test_build(r)
	await _test_boss_on_throne()
	print("DRAGON_HQ_ARENA %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


func _test_catalog() -> void:
	check(ArenaCatalog.DRAGON_HQ in ArenaCatalog.IDS and ArenaCatalog.blurb(ArenaCatalog.DRAGON_HQ) != "",
			"the HQ is in the stage list, with its blurb")
	var arena := Arena.create(ArenaCatalog.DRAGON_HQ)
	check(arena is DragonHqArena, "dragon_hq id builds the HQ")
	arena.free()
	var plain := Arena.create(ArenaCatalog.GIZA)
	check(plain.throne_chair() == null, "other stages have no throne")
	plain.free()


func _test_layout(r: float) -> void:
	var t := Tuning.arena_dragon_hq
	var cam := r + Tuning.camera.radius_margin
	var court := DragonHqArena.court_radius(r)
	check(court > cam, "r=%.1f: the court's edge is beyond the camera's limit (%.1f m)" % [r, cam])
	var low_ok := true
	for p in DragonHqArena.low_prop_spots(r):
		low_ok = low_ok and p.length() - DragonHqArena.LOW_PROP_REACH > r + 0.3 \
				and p.length() + DragonHqArena.LOW_PROP_REACH < court
	check(low_ok, "r=%.1f: low treasure between the chain and the court's edge" % r)
	var columns_ok := true
	var count := 0
	var half := t.column_radius * DragonHqArena.PLINTH_REACH * sqrt(2.0)
	for side: float in [-1.0, 1.0]:
		for p in DragonHqArena.column_spots(r, side):
			count += 1
			columns_ok = columns_ok and p.length() - half > cam and p.length() + half < court
			columns_ok = columns_ok and (absf(p.x) - half > t.arch_size.x * 0.5 if p.y > 0.0 else true)
			for d in DragonHqArena.dragon_spots(r):
				columns_ok = columns_ok and p.distance_to(d) > half + DragonHqArena.DRAGON_PLINTH.z * 0.5
	check(columns_ok and count >= 16, "r=%.1f: %d columns beyond the camera, on the court, clear of the arch and dragons" % [r, count])
	var braziers := DragonHqArena.brazier_spots(r)
	var braziers_ok := true
	for p in braziers:
		braziers_ok = braziers_ok and p.length() - DragonHqArena.BRAZIER_REACH > cam
	check(braziers_ok and braziers.size() >= 8, "r=%.1f: %d braziers beyond the camera's limit" % [r, braziers.size()])
	check(DragonHqArena.arch_z(r) - t.arch_size.z * 0.5 - 0.4 > cam, "r=%.1f: the arch is beyond the camera's limit" % r)
	check(-DragonHqArena.stairs_z(r) > cam, "r=%.1f: so are the stairs" % r)
	var dragons_ok := true
	for d in DragonHqArena.dragon_spots(r):
		var near := Vector2(absf(d.x) - DragonHqArena.DRAGON_PLINTH.x * 0.5, d.y + DragonHqArena.DRAGON_PLINTH.z * 0.5)
		dragons_ok = dragons_ok and near.length() > cam
	check(dragons_ok, "r=%.1f: and the dragons beside them" % r)
	check(-DragonHqArena.stairs_z(r) > r + t.ringside_row_gaps[-1] + 1.0, "r=%.1f: the ringside seats fit before the stairs" % r)


func _test_throne_and_hoard(r: float) -> void:
	var t := Tuning.arena_dragon_hq
	var throne := DragonHqArena.throne_transform(r)
	check(throne.basis.z.dot(Vector3.BACK) > 0.99 and is_zero_approx(throne.origin.x)
			and throne.origin.z < DragonHqArena.dais_front_z(r) - 2.0
			and throne.origin.z > DragonHqArena.dais_back_z(r) + 2.0,
			"r=%.1f: the throne stands on the dais, facing the ring" % r)
	var buried := -INF
	for x: float in [-2.7, 0.0, 2.7]:
		buried = maxf(buried, DragonHqArena.hoard_surface(x, throne.origin.z - 2.3, r) - DragonHqArena.dais_height())
	check(buried < 0.0, "r=%.1f: no gold over the throne's base (%.2f m)" % [r, buried])
	var peak := DragonHqArena.hoard_peak(r)
	check(peak.z < throne.origin.z and peak.y > t.hoard_height * 0.7,
			"r=%.1f: the mountain of gold rises behind it (%.1f m)" % [r, peak.y])
	# Seen from the middle of the ring over the throne's top.
	var eye := Vector3(0.0, 2.0, 0.0)
	var throne_top := throne.origin + Vector3.UP * (t.throne_back_height + 1.5)
	check((peak.y - eye.y) / -peak.z > (throne_top.y - eye.y) / -throne_top.z, "r=%.1f: and is seen over it" % r)


func _test_island(r: float) -> void:
	var t := Tuning.arena_dragon_hq
	var sea := DragonHqArena.sea_y()
	var worst := -INF
	for i in 64:
		var a := TAU * i / 64.0
		for share: float in [0.3, 0.7, 1.0]:
			var p := Vector2(cos(a), sin(a)) * DragonHqArena.court_radius(r) * share
			worst = maxf(worst, DragonHqArena.ground_height(p.x, p.y, r))
	check(worst < -0.05, "r=%.1f: the rock stays below the court (%.2f m)" % [r, worst])
	var under := INF
	var c := DragonHqArena.hoard_centre(r)
	for i in 32:
		var p := c + Vector2.from_angle(TAU * i / 32.0) * t.hoard_radius * 0.95
		under = minf(under, DragonHqArena.ground_height(p.x, p.y, r))
	check(under > -t.kerb_height - t.front_drop * 0.5, "r=%.1f: the mountain of gold stands on the island (%.2f m)" % [r, under])
	var all_sea := true
	var reach := (r + t.island_margin) * (1.0 + t.coast_wobble) * 1.1
	for i in COAST_SAMPLES:
		var p := DragonHqArena.island_centre() + Vector2.from_angle(TAU * i / COAST_SAMPLES) * reach
		if p.y > 0.0 and absf(p.x) < t.causeway_width + 10.0:
			continue
		all_sea = all_sea and DragonHqArena.ground_height(p.x, p.y, r) < sea
	check(all_sea, "r=%.1f: sea all around it" % r)
	for spot in DragonHqArena.temple_spots(r):
		var h := DragonHqArena.ground_height(spot.x, spot.y, r)
		check(absf(h - (t.temple_rise - t.kerb_height)) < 0.05 and spot.length() > DragonHqArena.court_radius(r) + 12.0,
				"r=%.1f: a temple on its own flat rock" % r)
	var far := maxf(-DragonHqArena.hoard_centre(r).y + t.hoard_radius, reach + t.island_shift)
	check(far + r < Tuning.camera.far, "r=%.1f: the island is inside the far plane (%.0f m)" % [r, far])


func _test_build(r: float) -> void:
	var arena := Arena.create(ArenaCatalog.DRAGON_HQ) as DragonHqArena
	arena.radius = r
	add_child(arena)
	await get_tree().process_frame
	var props := arena.get_node("Props")
	for node_name: String in ["Posts", "Chain", "Dais", "Throne", "GoldDragons", "Obelisks", "Hoard", "HoardCoins",
			"HoardCrowns", "Columns", "Entablature", "Hangings", "Arch", "Causeway", "Temples", "Braziers", "Flames",
			"CoinHeaps", "Boulders", "SeaStacks"]:
		check(props.has_node(node_name), "r=%.1f: the HQ has its %s" % [r, node_name])
	for node_name: String in ["Court", "Island", "Sea", "FloorBody", "Sun", "WorldEnvironment", "RingsideSeats"]:
		check(arena.has_node(node_name), "r=%.1f: the HQ has its %s" % [r, node_name])
	var posts_ok := true
	for xf: Transform3D in arena.placements["Posts"]:
		posts_ok = posts_ok and Vector2(xf.origin.x, xf.origin.z).length() - 0.17 > r
	check(posts_ok and arena.placements["Posts"].size() > 20, "r=%.1f: posts ring the play circle" % r)
	# Nothing placed stands inside the chain or where the camera can go, but
	# for the low treasure.
	var clear := true
	var low := [&"Posts", &"CoinHeaps", &"Chests", &"Urns", &"Ingots"]
	for batch: String in arena.placements:
		for xf: Transform3D in arena.placements[batch]:
			var d := Vector2(xf.origin.x, xf.origin.z).length()
			clear = clear and d > r and (StringName(batch) in low or d > r + Tuning.camera.radius_margin)
	check(clear, "r=%.1f: everything placed keeps out of the ring and the camera's way" % r)
	var sunk := 0
	for xf: Transform3D in arena.placements["Boulders"]:
		sunk += int(not DragonHqArena.boulder_spot_ok(Vector2(xf.origin.x, xf.origin.z), 0.0, r))
	check(sunk == 0, "r=%.1f: no boulder on what is built" % r)
	check(arena.throne_chair() == DragonHqArena.throne_transform(r)
			and (props.get_node("Throne") as Node3D).transform.is_equal_approx(DragonHqArena.throne_transform(r)),
			"r=%.1f: the throne is drawn where it is sat on" % r)
	check(props.get_child_count() < 45, "r=%.1f: few nodes (%d)" % [r, props.get_child_count()])
	arena.queue_free()
	await get_tree().process_frame


## Step, downing every minion that is in, until `until` says stop.
func _play(d: MatchDirector, until: Callable) -> bool:
	for i in MAX_STEPS:
		if until.call():
			return true
		Util.shield_team(d)
		for f in Util.enemies(d):
			if not f.boss and not f.is_entering() and not f.is_ko():
				f.health = 0.0
		d.step()
	return false


func _test_boss_on_throne() -> void:
	var chars: Array[StringName] = [&"brawler"]
	var run := StoryRun.create(21, chars)
	run.goto_stage(run.stage_count() - 1)
	var cfg := run.stage_config()
	check(cfg.arena_id == ArenaCatalog.DRAGON_HQ and cfg.story.ringside, "the story's last stage is fought here, with a ringside")
	Game.current_config = cfg
	var scene: MatchScene = load("res://scenes/match/match.tscn").instantiate()
	add_child(scene)
	scene.director.auto_step = false
	var d := scene.director
	var sp := scene.spectators
	var throne := DragonHqArena.throne_transform(scene.arena.radius)
	var boss := CoopRun.BOSS_SEAT
	sp._cameras.clear()  # posed whatever the players see
	sp._update(0.0)
	check(sp.phase_of(boss) == StorySpectators.Phase.SEATED and sp.position_of(boss).is_equal_approx(throne.origin),
			"the boss sits on the throne")
	var body := sp._body(boss)
	check((-body.anchor.global_basis.z).dot(Vector3.BACK) > 0.99, "facing the ring")
	var hip := (body.visual._joints[&"hip_l"] as Node3D).global_position.y - throne.origin.y - DragonHqArena.THRONE_SEAT
	check(hip > 0.0 and hip < 0.35, "its hips on the seat (%.2f m)" % hip)
	sp.react(StorySpectators.React.WAVE_LOST)
	check(body.due == &"", "seated, it doesn't play its standing scoff")
	# Down the minions one at a time: it sits through all but the last.
	var down_one := func() -> void:
		for i in 600:
			var up := Util.enemies(d).filter(func(f: Fighter) -> bool: return not f.is_ko() and not f.is_entering())
			if not up.is_empty():
				(up[0] as Fighter).health = 0.0
				break
			d.step()
	while d.coop.enemies_left() > 3:
		var left := d.coop.enemies_left()
		down_one.call()
		for i in 600:
			if d.coop.enemies_left() < left:
				break
			Util.shield_team(d)
			d.step()
		if d.coop.enemies_left() >= left:
			break
	for i in 60:
		sp._update(1.0 / 60.0)
	check(d.coop.enemies_left() == 3 and sp.phase_of(boss) == StorySpectators.Phase.SEATED,
			"it still sits with two minions left (%d enemies)" % d.coop.enemies_left())
	down_one.call()
	for i in 600:
		if d.coop.enemies_left() <= 2:
			break
		Util.shield_team(d)
		d.step()
	check(d.coop.enemies_left() == 2 and d.coop.boss_waiting(), "one minion left, the boss still waits")
	for i in 60 * 5:
		sp._update(1.0 / 60.0)
	var front := sp.position_of(boss)
	check(sp.phase_of(boss) == StorySpectators.Phase.STANDING and front.z > throne.origin.z + 0.75
			and front.distance_to(throne.origin) < 1.5 and is_equal_approx(front.y, throne.origin.y)
			and body.visual.preview_stance == StorySpectators.GENERAL_STANCE,
			"then it stands clear of the throne's seat, arms crossed")
	_play(d, func() -> bool: return not d.coop.boss_waiting())
	for f in Util.enemies(d):
		if f.boss:
			var v := SmoothedVisual.of(f) as FighterVisual
			check(v.transform_at(0.0).origin.distance_to(front) < 0.1, "it leaps into the ring from there")
	scene.restart()
	sp._update(0.0)
	check(sp.phase_of(boss) == StorySpectators.Phase.SEATED and sp.position_of(boss).is_equal_approx(throne.origin),
			"a restart sits it down again")
	Game.current_config = null
	scene.queue_free()
	await get_tree().process_frame
