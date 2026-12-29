extends Node
## Story fighters waiting outside the ring and the general's entrance
## (docs/SPEC_story.md §6.1): the roster matches who really enters (and who
## would without a ringside), each fighter lands in front of its seat, the
## general comes in alone after every minion is down, team 0 has no control
## and nothing hurts or runs out meanwhile, a rollback in the middle replays
## the same; the match scene draws exactly who is still waiting, the leap
## starts at the seat and ends on the sim's spot, the boss has the fixed bar
## and no pip; the crowd watches, fidgets and reacts to the fight. Run as a scene:
##   godot --headless res://tests/story_ringside_test.tscn

const Util := preload("res://tests/story_stage_util.gd")
const MAX_STEPS := 6000

var _failures := 0


func _ready() -> void:
	var tests: Array[Callable] = [
		_test_config, _test_roster, _test_seats, _test_general_last, _test_entrance_rules, _test_entrance_shield, _test_short_entry,
		_test_rollback, _test_leap_path, _test_view_blocking, _test_paths, _test_stage_seats, _test_full_field, _test_scene, _test_crowd, _test_scene_elsewhere,
	]
	for t in tests:
		await t.call()
	# The crowd's loop fades out, its last shout ends and the audio server lets
	# go of them (sfx_test).
	for i in 10:
		await get_tree().create_timer(Tuning.sfx.loop_fade_out + 0.5).timeout
		if not Sfx.get_children().any(func(n: Node) -> bool: return n is AudioStreamPlayer and n.playing):
			break
	await get_tree().create_timer(0.5).timeout
	print("STORY RINGSIDE TESTS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> bool:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1
	return cond


static func _set_ringside(cfg: MatchConfig, on: bool) -> void:
	cfg.story.ringside = on


func _director(ringside := true, stage := 0, run_seed := 21) -> MatchDirector:
	for c in get_children():
		c.queue_free()
	var chars: Array[StringName] = [&"brawler"]
	return Util.director(self, run_seed, chars, stage, _set_ringside.bind(ringside))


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


func _boss(d: MatchDirector) -> Fighter:
	for f in d.fighters:
		if f.boss:
			return f
	return null


func _test_config() -> void:
	var chars: Array[StringName] = [&"brawler"]
	var cfg := StoryRun.create(3, chars).stage_config()
	_check(cfg.story.ringside == (cfg.arena_id in Tuning.story.ringside_arenas), "a stage is ringside by its arena")
	cfg.story.ringside = true
	var d := cfg.to_dict()
	_check(MatchConfig.from_dict(d).story.ringside, "ringside survives the wire")
	(d["story"] as Dictionary).erase("ringside")
	_check(not MatchConfig.from_dict(d).story.ringside, "an older replay has none")
	(d["story"] as Dictionary)["ringside"] = 3
	_check(MatchConfig.from_dict(d) == null, "a wrong type is rejected")


## Slot -> character of every enemy that comes in.
func _entrants(d: MatchDirector) -> Dictionary:
	var out := {}
	_play(d, func() -> bool:
		for f in Util.enemies(d):
			out[f.slot] = f.def.id
		return _boss(d) != null)
	return out


func _test_roster() -> void:
	var with := _entrants(_director())
	var without := _entrants(_director(false))
	_check(with == without and with.size() > 1, "the same enemies come in the same order with a ringside (%s)" % [with])
	var d := _director()
	var ok := true
	for slot: int in with:
		var seat := d.coop.seat_of_slot(slot)
		if seat >= 0:
			ok = ok and d.coop.roster_character(seat) == with[slot]
	_check(ok and d.coop.roster_boss() in with.values(), "the roster names them from the start")


func _test_seats() -> void:
	var d := _director()
	var coop := d.coop
	var clear := deg_to_rad(Tuning.story.general_seat_clear_degrees)
	var boss_at := coop.seat_direction(CoopRun.BOSS_SEAT)
	var apart := INF
	var spread := 0.0
	var ok := true
	for i in coop.planned_minions():
		var a := coop.seat_direction(i)
		ok = ok and a.angle_to(boss_at) > clear
		spread = maxf(spread, a.angle_to(boss_at))
		for k in i:
			if coop.minion_wave(k) == coop.minion_wave(i):
				apart = minf(apart, a.angle_to(coop.seat_direction(k)))
	_check(ok, "nobody stands on the general")
	_check(apart * coop.director.arena_radius > 2.0 * Tuning.fighter.body_radius,
			"a wave's places are apart (%.1f deg)" % rad_to_deg(apart))
	_check(spread < deg_to_rad(Tuning.arena_beach.table_arc_deg * 0.5),
			"everyone is together, in front of the tables (%.1f deg)" % rad_to_deg(spread))
	d = _director()
	var fronts: Array[int] = []
	var in_line := true
	_play(d, func() -> bool:
		var front := d.coop.front_wave()
		if fronts.is_empty() or fronts[-1] != front:
			fronts.append(front)
		if d.coop._queue == 0:
			in_line = in_line and front == d.coop.wave + 1
		return _boss(d) != null)
	_check(fronts == [1, 2, 3] and in_line, "the wave after the one in the ring is next in line (%s)" % [fronts])
	d = _director()
	ok = true
	var seen := 0
	for f in Util.enemies(d):
		var seat := d.coop.seat_of_slot(f.slot)
		# Entered during the intro, not moved by the fight yet.
		var flat := Vector3(f.global_position.x, 0.0, f.global_position.z)
		ok = ok and seat >= 0 and flat.normalized().dot(d.coop.seat_direction(seat)) > 0.9
		seen += 1
	_check(ok and seen > 0, "the first wave lands in front of its seats")


func _test_general_last() -> void:
	var d := _director()
	var early := false
	var waiting_ok := true
	var came := _play(d, func() -> bool:
		var b := _boss(d)
		waiting_ok = waiting_ok and d.coop.boss_waiting() == (b == null)
		if b != null:
			for f in Util.enemies(d):
				early = early or (f != b and not f.is_ko())
		return b != null)
	_check(came and not early and d.coop.is_last_wave() and d.coop.enemies_left() == 1,
			"the general comes in last, once every minion is down")
	_check(waiting_ok, "it waits until it enters")
	var none := true
	for i in d.coop.planned_minions():
		none = none and not d.coop.minion_waiting(i)
	_check(none, "no minion is left waiting")
	_check(_boss(d).health_ratio() == 1.0, "at full health")


func _test_entrance_rules() -> void:
	var d := _director()
	_play(d, func() -> bool: return _boss(d) != null)
	var player := d.fighters[0]
	_check(d.coop.in_entrance() and not player.is_control_enabled(), "team 0 has no control during the entrance")
	var p := Pickup.new()
	d.spawn_entity(p)
	p.drop(Pickup.Kind.GOLD, 1, Vector3(8.0, 0.5, 0.0), Vector3.ZERO)
	var age := p.age
	var n := 1
	while d.coop.in_entrance() and n < MAX_STEPS:
		d.step()
		n += 1
	_check(absi(n - Tuning.story.general_entrance_frames) <= 2, "it lasts general_entrance_frames (%d)" % n)
	_check(p.age - age <= 1, "a coin doesn't run out meanwhile")
	_check(player.is_control_enabled() and not _boss(d).is_entering(), "then the fight is on")
	_boss(d).health = 0.0
	for i in MAX_STEPS:
		if d.phase == MatchDirector.Phase.MATCH_OVER:
			break
		d.step()
	_check(d.phase == MatchDirector.Phase.MATCH_OVER, "beating it clears the stage")


## A player's Warden shield off its arm isn't a shot: the entrance leaves it.
func _test_entrance_shield() -> void:
	for dropped: bool in [false, true]:
		for c in get_children():
			c.queue_free()
		var chars: Array[StringName] = [&"dragon_warden"]
		var d := Util.director(self, 21, chars, 0, _set_ringside.bind(true))
		_play(d, func() -> bool: return (d.coop.is_last_wave() and d.coop._queue == 0
				and d.coop._alive(CoopRun.ENEMY_TEAM) == 0))
		for i in Tuning.story.general_entry_delay_frames - 10:
			d.step()
		var w := d.fighters[0]
		w._throw_shield(w.def.move(w.def.super1))
		if dropped:
			w.drop_shield()
		_check(w._shield_bodies().size() == 1 and _boss(d) == null, "the shield is off the arm as the general comes")
		_play(d, func() -> bool: return _boss(d) != null and not d.coop.in_entrance())
		_check(w.shield_place() == Fighter.Shield.HELD or w._shield_bodies().size() == 1,
				"a %s shield can still come back after the entrance" % ["dropped" if dropped else "flying"])


## Beside a minion it gets the short way in; that minion falling meanwhile
## doesn't turn the rest of it into an entrance.
func _test_short_entry() -> void:
	Tuning.story.general_entry_ratio = 0.5
	var d := _director()
	for i in MAX_STEPS:
		if _boss(d) != null:
			break
		Util.shield_team(d)
		var kept := false
		for f in Util.enemies(d):
			if f.is_ko() or f.is_entering() or f.boss:
				continue
			if d.coop.is_last_wave() and not kept:
				kept = true
			else:
				f.health = 0.0
		d.step()
	Tuning.story.general_entry_ratio = 1.0
	for f in Util.enemies(d):
		if not f.boss:
			f.health = 0.0
	for i in 5:
		d.step()
	_check(_boss(d).is_entering() and d.coop.enemies_left() == 1 and not d.coop.in_entrance()
			and d.fighters[0].is_control_enabled(), "a short way in never becomes an entrance")


func _test_rollback() -> void:
	var d := _director()
	_play(d, func() -> bool: return _boss(d) != null)
	for from_entry: bool in [true, false]:
		if not from_entry:
			for i in 60:
				d.step()
		var snap := d.save_state().duplicate(true)
		for i in 240:
			d.step()
		var first := StateHash.of(d)
		d.load_state(snap)
		for i in 240:
			d.step()
		var second := StateHash.of(d)
		_check(first == second, "a rollback %s the entrance replays the same" % ["to the start of" if from_entry else "into"])
		d.load_state(snap)
	# Before the general exists: the load drops it and it waits again.
	d = _director()
	var before := d.save_state().duplicate(true)
	_play(d, func() -> bool: return _boss(d) != null)
	d.load_state(before)
	_check(d.coop.boss_waiting() and d.coop.minion_waiting(d.coop.planned_minions() - 1),
			"rolled back before it, everyone waits again")


func _test_leap_path() -> void:
	var from := Vector3(0, 0, 10)
	var to := Vector3(0, 0, 8)
	for general: bool in [false, true]:
		var mid := (EntryLeap.takeoff(general) + EntryLeap.touchdown(general)) * 0.5
		_check(EntryLeap.position_at(from, to, 0.0, general).is_equal_approx(from)
				and EntryLeap.position_at(from, to, 1.0, general).is_equal_approx(to)
				and EntryLeap.position_at(from, to, mid, general).y > 1.0, "the leap goes seat -> ring over the rope")


func _test_view_blocking() -> void:
	var cam := Vector3(0, 2, 26)
	var framed := Vector3(0, 0, 20)
	_check(StorySpectators.blocks(cam, framed, Vector3(0.3, 0, 23), 1.0), "a body on the line of sight blocks it")
	_check(not StorySpectators.blocks(cam, framed, Vector3(4, 0, 23), 1.0), "one beside it doesn't")
	_check(not StorySpectators.blocks(cam, framed, Vector3(0, 0, -23), 1.0), "nor one behind the fight")


## On the Beach Bar: every way from a chair to the rope goes around the
## tables, the chairs and whoever stands at the rope.
func _test_paths() -> void:
	var coop := _director(true, 3).coop
	var spots: Array[Vector3] = [coop.seat_direction(CoopRun.BOSS_SEAT)]
	for i in coop.planned_minions():
		if coop.minion_wave(i) == 2:
			spots.append(coop.seat_direction(i))
	for radius: float in [21.0, 22.5, 24.0, 27.0]:
		var arena := Arena.create(ArenaCatalog.BEACH_BAR)
		arena.radius = radius
		add_child(arena)
		var tables := BeachArena.table_spots(radius)
		var chairs := arena.ringside_chairs()
		var nearest := INF
		var by_chair := INF
		var by_body := INF
		var outside := true
		for chair in chairs:
			# Up from it, as StorySpectators does.
			var from := Transform3D(chair.basis.rotated(Vector3.UP, PI), chair.origin) \
					.translated_local(Vector3.FORWARD * Tuning.anim.spectator_rise_step)
			for s in range(1, spots.size()):
				var path := arena.ringside_path(from, arena.ringside_spot(spots[s]))
				for i in path.size() - 1:
					for u in 11:
						var p := path[i].lerp(path[i + 1], u / 10.0)
						outside = outside and Vector2(p.x, p.z).length() > radius + 0.5
						for t in tables:
							nearest = minf(nearest, t.distance_to(Vector2(p.x, p.z)))
						for c in chairs:
							if i > 0:  # past the first step, out of its own
								by_chair = minf(by_chair, c.origin.distance_to(p))
						for k in spots.size():
							if k != s:
								by_body = minf(by_body, arena.ringside_spot(spots[k]).distance_to(p))
		_check(chairs.size() >= 10 and nearest > BeachArena.TABLE_SIZE * 0.5 and by_chair > 0.4 and by_body > 0.7 and outside,
				"radius %.1f: %d chairs, the way clear of tables (%.2f m), chairs (%.2f), the others (%.2f), the ring" % [
				radius, chairs.size(), nearest, by_chair, by_body])
		arena.queue_free()


## Every other stage has rows of its own seats: enough for the waves that
## sit, clear of its props, the way to the rope clear of the other seats and
## of whoever stands there.
func _test_stage_seats() -> void:
	var most := 0
	for i in Tuning.story.stage_waves.size():
		most = maxi(most, (Tuning.story.stage_waves[i] - 1) * Tuning.story.stage_enemies_per_wave[i])
	var stands: Array[Vector3] = [Vector3(0, 0, -1)]
	var coop := _director(true, 3).coop
	for i in coop.planned_minions():
		if coop.minion_wave(i) == 2:
			stands.append(coop.seat_direction(i))
	for id in ArenaCatalog.IDS:
		_check(id in Tuning.story.ringside_arenas, "%s is a ringside stage" % id)
		if id == ArenaCatalog.BEACH_BAR:
			continue  # its tables: _test_paths
		for radius: float in [18.0, 27.0]:
			var arena := Arena.create(id)
			arena.radius = radius
			add_child(arena)
			var seats := arena.ringside_chairs()
			var by_seat := INF
			var by_body := INF
			var outside := true
			for k in seats.size():
				var from := Transform3D(seats[k].basis.rotated(Vector3.UP, PI), seats[k].origin) \
						.translated_local(Vector3.FORWARD * Tuning.anim.spectator_rise_step)
				for s in range(1, stands.size()):
					var path := arena.ringside_path(from, arena.ringside_spot(stands[s]))
					for i in path.size() - 1:
						for u in 11:
							var p := path[i].lerp(path[i + 1], u / 10.0)
							outside = outside and p.length() > radius + 0.5
							for c in seats.size():
								if c != k:
									by_seat = minf(by_seat, seats[c].origin.distance_to(p))
							for o in stands.size():
								if o != s:
									by_body = minf(by_body, arena.ringside_spot(stands[o]).distance_to(p))
			_check(seats.size() >= most and arena.has_node("RingsideSeats") and by_seat > 0.6 and by_body > 0.7 and outside,
					"%s r=%.0f: %d seats (%d needed), the way clear of the others (%.2f m) and of who stands (%.2f)" % [
					id, radius, seats.size(), most, by_seat, by_body])
			var by_prop := _nearest_prop(arena, seats)
			_check(by_prop > 0.9 and by_prop < INF, "%s r=%.0f: no prop among the seats (%.2f m)" % [id, radius, by_prop])
			arena.queue_free()


## Gap (m) between the seats and the closest prop or rock (its edge).
func _nearest_prop(arena: Arena, seats: Array[Transform3D]) -> float:
	var out := INF
	for seat in seats:
		if "placements" in arena:
			for placed: Array in (arena.get("placements") as Dictionary).values():
				for xf: Transform3D in placed:
					out = minf(out, Vector2(xf.origin.x - seat.origin.x, xf.origin.z - seat.origin.z).length())
		elif arena.has_node("Scenery"):
			for rock: MeshInstance3D in arena.get_node("Scenery").get_children():
				var box := rock.mesh.get_aabb().size * rock.scale
				out = minf(out, Vector2(rock.position.x - seat.origin.x, rock.position.z - seat.origin.z).length()
						- maxf(box.x, box.z) * 0.5)
	return out


## No room for all of the first wave: the rest of it is next in line, and the
## second sits meanwhile.
func _test_full_field() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame
	var was := Tuning.coop.field_cap
	Tuning.coop.field_cap = 3
	var scene := _scene(21)
	Tuning.coop.field_cap = was
	var sp := scene.spectators
	var ok := scene.director.coop.front_wave() == 0
	for b: StorySpectators.Body in sp._bodies:
		if b.wave > 0:
			ok = ok and b.phase == StorySpectators.Phase.SEATED
	_check(ok, "with part of the first wave still waiting, the second sits")
	_check(sp._bodies.all(func(b: StorySpectators.Body) -> bool:
		return b.visual.preview_henchman == (b.index != CoopRun.BOSS_SEAT)),
		"the waiting minions are drawn as henchmen, the general isn't")
	Game.current_config = null
	scene.queue_free()
	await get_tree().process_frame


func _scene(run_seed: int, arena_id := ArenaCatalog.BEACH_BAR) -> MatchScene:
	var chars: Array[StringName] = [&"brawler"]
	var cfg := StoryRun.create(run_seed, chars).stage_config()
	cfg.arena_id = arena_id
	cfg.story.ringside = true
	Game.current_config = cfg
	var scene: MatchScene = load("res://scenes/match/match.tscn").instantiate()
	add_child(scene)
	scene.director.auto_step = false
	return scene


## The later waves sit on real chairs, get up when they are next and walk to
## the rope; a restart sits them down again.
func _test_scene_seats(scene: MatchScene) -> void:
	var d := scene.director
	var sp := scene.spectators
	var free := scene.arena.ringside_chairs().duplicate()
	var ok := true
	var hips := true
	var seated := 0
	for b: StorySpectators.Body in sp._bodies:
		if b.wave < 2:
			ok = ok and b.phase == StorySpectators.Phase.STANDING
			continue
		seated += 1
		ok = ok and b.phase == StorySpectators.Phase.SEATED
		var at := free.find_custom(func(c: Transform3D) -> bool:
			return Vector2(c.origin.x, c.origin.z).distance_to(Vector2(b.chair.origin.x, b.chair.origin.z)) < 0.01)
		ok = ok and at >= 0
		if at >= 0:
			free.remove_at(at)
		var hip := (b.visual._joints[&"hip_l"] as Node3D).global_position.y - scene.arena.ringside_seat_height()
		hips = hips and hip > 0.05 and hip < 0.25
	_check(ok and seated > 0, "the next wave stands, the later ones each have a chair (%d)" % seated)
	_check(hips, "with the hips on it")
	_play(d, func() -> bool: return d.coop.front_wave() == 2)
	var last := d.coop.planned_minions() - 1
	var seen := {}
	var smooth := true
	var was := sp.position_of(last)
	for i in 60 * 15:
		sp._update(1.0 / 60.0)
		seen[sp.phase_of(last)] = true
		var shadow := (sp._body(last).visual._shadow as Node3D).global_position
		smooth = smooth and sp.position_of(last).distance_to(was) < 0.1
		if sp._body(last).mask != 0 and sp._on_screen(sp.position_of(last) + Vector3.UP):
			smooth = smooth and Vector2(shadow.x, shadow.z).distance_to(Vector2(sp.position_of(last).x, sp.position_of(last).z)) < 0.3
		was = sp.position_of(last)
	_check(seen.size() == 3 and not seen.has(StorySpectators.Phase.SEATED) and smooth,"the third gets up, walks and stands once the second is in")
	_check(was.distance_to(sp.spot(last)) < 0.01, "at its place at the rope")
	var snap := d.save_state().duplicate(true)
	scene.restart()
	sp._update(0.0)
	_check(sp.phase_of(last) == StorySpectators.Phase.SEATED, "a restart sits it down again")
	d.load_state(snap)
	sp._update(0.0)
	scene.restart()


func _test_scene() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame
	var scene := _scene(21)
	var d := scene.director
	var sp := scene.spectators
	var wave := d.coop._enemies_for_wave(0)
	_check(sp.seat_count() == d.coop.planned_minions() + 1, "a body for every minion and the general")
	_test_scene_seats(scene)
	var waiting := func() -> int:
		var n := 0
		for i in d.coop.planned_minions():
			n += int(sp.is_waiting(i))
		return n + int(sp.is_waiting(CoopRun.BOSS_SEAT))
	_check(waiting.call() == d.coop.planned_minions() + 1 - wave, "the first wave has left its seats")
	sp._update(0.0)
	_check(sp.shown_count() <= waiting.call() and sp.shown_count() > 0, "only those waiting are drawn (%d)" % sp.shown_count())
	var f := Util.enemies(d)[0]
	var v := SmoothedVisual.of(f) as FighterVisual
	var seat := sp.spot(d.coop.seat_of_slot(f.slot))
	_check(v.transform_at(0.0).origin.distance_to(seat) < 0.05, "an entering fighter is drawn at its seat first")
	var landed := [0]
	v.entry_landed.connect(func() -> void: landed[0] += 1)
	while f.is_entering():
		d.step()
		v._process(1.0 / 60.0)
	v.record()
	v.record()
	v._process(1.0 / 60.0)
	_check(v.render_transform().origin.distance_to(f.global_position) < 0.05 and landed[0] == 1,
			"it lands once, where the sim has it")
	_play(d, func() -> bool: return _boss(d) != null)
	var boss := _boss(d)
	for i in 20:
		d.step()
	scene.hud._sync_boss()
	_check(not scene.hud.boss_bar.visible and scene.hud.entrance_bands[0].visible, "the entrance opens with the bands, no bar yet")
	while d.coop.in_entrance():
		d.step()
	scene.hud._sync_boss()
	_check(scene.hud.boss_bar.visible and scene.hud.boss_bar.health.ratio == 1.0
			and not scene.hud.entrance_bands[0].visible, "then the fixed bar is up and full, the bands gone")
	var ch: CoopViewHud = scene.coop_huds[0]
	_check(ch.has_fixed_bar(boss), "no pip over the general's head")
	boss.health = boss.tuning.max_health * 0.5
	scene.hud._sync_boss()
	_check(is_equal_approx(scene.hud.boss_bar.health.ratio, 0.5), "the bar follows its health")
	scene.crowd._idle_in = 0.0
	scene.crowd._cooldown[CrowdSfx.CHEER] = 1.0
	scene.restart()
	_check(scene.crowd._idle_in >= Tuning.sfx.crowd_idle_gap.x and scene.crowd._cooldown.is_empty(),
			"a restart starts the crowd's sounds over")
	scene.hud._sync_boss()
	sp._update(0.0)
	_check(waiting.call() == d.coop.planned_minions() + 1 - wave and not scene.hud.boss_bar.visible,
			"a restart in place seats everyone again")
	Game.current_config = null
	scene.queue_free()
	await get_tree().process_frame


## What the crowd does: watches the players, fidgets, reacts to the fight, each
## body from its own stance; drops what nobody sees, and gets up when it is
## its turn whatever it was doing.
func _test_crowd() -> void:
	var scene := _scene(21)
	var d := scene.director
	var sp := scene.spectators
	sp.set_process(false)
	sp._cameras.clear()  # always in view
	var player := d.fighter_for_slot(0)
	var enemy := Util.enemies(d)[0]
	var bodies: Array[StorySpectators.Body] = sp._bodies.filter(func(b: StorySpectators.Body) -> bool:
		return sp.is_waiting(b.index))
	var general := sp._body(CoopRun.BOSS_SEAT)
	var run := func(seconds: float, fidgets := false) -> void:
		for i in int(seconds * 60.0):
			if not fidgets:
				for b in bodies:
					b.act = 99.0
			sp._update(1.0 / 60.0)
	var tracks := func() -> Array:
		return bodies.map(func(b: StorySpectators.Body) -> StringName:
			return b.visual.preview_track() if b.visual.preview_is_playing() else &"")
	var still := func() -> bool:
		return tracks.call().all(func(t: StringName) -> bool: return t == &"")
	run.call(0.1)
	sp.reset()

	scene.hub.fighter_event.emit(enemy, &"downed", {})
	scene.hub.fighter_event.emit(player, &"hit", {})
	run.call(0.6)
	_check(still.call(), "nothing to see: nobody moves")
	scene.hub.fighter_event.emit(player, &"downed", {})
	run.call(0.6)
	var now: Array = tracks.call()
	var fits := true
	for i in bodies.size():
		var b := bodies[i]
		var want := &"crowd_sit_roar" if b.phase == StorySpectators.Phase.SEATED else &"crowd_stand_roar"
		fits = fits and now[i] == (&"" if b == general else want)
	_check(fits and now.has(&"crowd_sit_roar") and now.has(&"crowd_stand_roar"),
			"a player down brings every minion to its feet, not the general (%s)" % [now])
	var hop := -INF
	for i in 60:
		run.call(1.0 / 60.0)
		for b in bodies:
			if b.phase == StorySpectators.Phase.SEATED:
				hop = maxf(hop, (b.visual._springs.value(FighterVisual.ROOT) as Vector3).y)
	_check(hop > 0.0, "the seated ones leave their chairs (%.2f)" % hop)
	scene.hub.fighter_event.emit(enemy, &"ko", {})
	run.call(0.4)
	_check(not tracks.call().has(&"crowd_sit_groan"), "a small reaction doesn't cut a big one short")
	run.call(4.0)
	var hips := true
	for b in bodies:
		if b.phase == StorySpectators.Phase.SEATED:
			var hip := (b.visual._joints[&"hip_l"] as Node3D).global_position.y - scene.arena.ringside_seat_height()
			hips = hips and hip > 0.05 and hip < 0.25
	_check(still.call() and hips, "then they are back on their seats")

	d.wave_cleared.emit(0)
	run.call(0.6)
	now = tracks.call()
	_check(now[bodies.find(general)] == &"crowd_general_scoff" and now.count(&"crowd_sit_groan") > 0
			and now.count(&"crowd_stand_groan") > 0, "a lost wave: the general scoffs, the minions groan (%s)" % [now])
	sp.reset()
	_check(still.call(), "a restart settles them")
	for i in 2:
		scene.hub.fighter_event.emit(player, &"knockdown", {})
	var due := bodies.filter(func(b: StorySpectators.Body) -> bool: return b.due != &"").size()
	_check(due < bodies.size(), "a knockdown is cheered by part of them (%d)" % due)
	sp.reset()
	sp.react(StorySpectators.React.WELCOME)
	run.call(0.6)
	_check(tracks.call().has(&"crowd_sit_clap") and tracks.call().has(&"crowd_stand_clap"), "a new wave is applauded")

	sp.reset()
	sp.react(StorySpectators.React.ROAR)
	for i in 30:
		for b in bodies:
			sp._act(b, 1.0 / 60.0, false)
	_check(bodies.all(func(b: StorySpectators.Body) -> bool: return b.due == &"" and b.rank == 0),
			"what no view shows is dropped, not kept for later")

	# One of a later wave without a chair isn't there: nothing kept for its turn.
	sp.reset()
	var last := bodies.filter(func(b: StorySpectators.Body) -> bool: return b.wave == 2)[0] as StorySpectators.Body
	last.has_chair = false
	sp.react(StorySpectators.React.ROAR)
	_check(last.due == &"", "who isn't drawn yet doesn't react")
	last.has_chair = true
	sp.reset()

	var idly := {}
	for b in bodies:
		b.act = sp._next_fidget()
	for i in 60 * 12:
		run.call(1.0 / 60.0, true)
		for t: StringName in tracks.call():
			idly[t] = true
	_check(idly.has(&"crowd_sit_watch") and idly.has(&"crowd_sit_clap") and idly.has(&"crowd_stand_clap")
			and idly.size() == 4, "left alone they lean in and clap (%s)" % [idly.keys()])

	# Heads follow the player: the general's, 45 degrees to its left and right.
	sp.reset()
	for side: float in [-1.0, 1.0]:
		player.global_position = general.anchor.global_transform * Vector3(side * 6.0, 0.0, -6.0)
		SmoothedVisual.of(player).snap()
		run.call(2.0)
		_check(absf(general.visual.preview_look + side * 45.0) < 2.0,
				"it turns its head to the player (%.0f deg)" % general.visual.preview_look)

	# Its turn comes in the middle of a cheer: that first, then up.
	var next := bodies.filter(func(b: StorySpectators.Body) -> bool: return b.wave == 2)
	sp.react(StorySpectators.React.WELCOME)
	run.call(0.6)
	_play(d, func() -> bool: return d.coop.front_wave() == 2)
	run.call(0.1)
	var clapping := func(b: StorySpectators.Body) -> bool:
		return b.phase == StorySpectators.Phase.RISING and b.visual.preview_is_playing()
	_check(not next.is_empty() and next.all(clapping), "they finish their applause")
	run.call(15.0)
	var up := func(b: StorySpectators.Body) -> bool:
		return b.phase == StorySpectators.Phase.STANDING and b.visual.preview_stance == StorySpectators.STAND_STANCE
	_check(next.all(up), "then get up and stand at the rope")
	Game.current_config = null
	scene.queue_free()
	await get_tree().process_frame


## A stage with rows of seats: the same crowd on them, and its sounds:
## somebody now and then while minions wait, a cheer against a player, a groan for one of
## theirs, not twice in a row, silence once the last wave is in.
func _test_scene_elsewhere() -> void:
	var scene := _scene(21, ArenaCatalog.GIZA)
	var d := scene.director
	_test_scene_seats(scene)
	var crowd := scene.get_node("CrowdSfx") as CrowdSfx
	var heard: Array[StringName] = []
	crowd.played.connect(func(id: StringName) -> void: heard.append(id))
	crowd._cooldown.clear()
	crowd._idle_in = Tuning.sfx.crowd_idle_gap.x
	crowd._process(0.0)
	_check(crowd.is_idling() and heard.is_empty(), "quiet at first")
	crowd._process(Tuning.sfx.crowd_idle_gap.x)
	crowd._process(0.0)
	_check(heard.size() == 1 and heard[0] in CrowdSfx.IDLE, "somebody waiting makes one sound (%s)" % [heard])
	heard.clear()
	crowd._idle_in = 0.0
	var player := d.fighter_for_slot(0)
	var enemy := Util.enemies(d)[0]
	for i in 2:
		scene.hub.fighter_event.emit(player, &"knockdown", {})
	scene.hub.fighter_event.emit(enemy, &"knockdown", {})
	scene.hub.fighter_event.emit(enemy, &"guard_break", {})
	scene.hub.fighter_event.emit(player, &"downed", {})
	_check(heard == ([CrowdSfx.CHEER, CrowdSfx.GROAN, CrowdSfx.ROAR] as Array[StringName]),
			"it cheers a player's fall once, groans at its own, roars at a player down (%s)" % [heard])
	_check(crowd._idle_in >= Tuning.sfx.crowd_idle_gap.x, "nobody mumbles over a reaction")
	crowd._process(Tuning.sfx.crowd_react_gap)
	scene.hub.fighter_event.emit(player, &"knockdown", {})
	_check(heard.size() == 3, "a crowd that just cheered doesn't again")
	scene.spectators._update(Tuning.anim.spectator_react_gap)
	scene.hub.fighter_event.emit(player, &"knockdown", {})
	_check(heard.size() == 4, "and cheers again after the gap")
	scene.spectators.react(StorySpectators.React.WELCOME)
	_check(heard.back() == CrowdSfx.APPLAUSE, "it applauds a new wave")
	scene.spectators._update(Tuning.anim.spectator_react_gap)
	_play(d, func() -> bool: return not crowd.has_crowd())
	crowd._process(Tuning.sfx.crowd_react_gap)
	scene.spectators._update(Tuning.anim.spectator_react_gap)
	heard.clear()
	crowd._idle_in = 0.0
	crowd._process(0.0)
	scene.hub.fighter_event.emit(player, &"knockdown", {})
	_check(d.coop.boss_waiting() and not crowd.is_idling() and heard.is_empty(),
			"silence once only the general waits")
	Game.current_config = null
	scene.queue_free()
	await get_tree().process_frame
