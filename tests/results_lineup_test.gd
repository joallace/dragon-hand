extends Node
## Results screen fighters: who stands in the lineup, in which order and
## colour, and what each plays (ResultsScreen.lineup_entries +
## StateTracks.result_key) for versus, teams, a draw, a co-op run cleared or
## wiped and no contest; the animations wait for results_lineup_delay, play
## once and hold their last pose; the co-op fighters stand over their own
## stats columns (a too-wide stat included); a defeat played live (springs,
## grounded boots) never sinks into the floor, ends on its knees and keeps
## knees and hands still on the floor while it breathes; a frame hitch never
## skips half an animation.
##   godot --headless res://tests/results_lineup_test.tscn

const VIEW_SIZE := Vector2i(1152, 648)
## Max distance (px) between a co-op fighter's column centre and its stats
## column's centre.
const COLUMN_TOLERANCE := 3.0
## A held pose: arm joints within this of the track's last key (deg; idle
## breathing moves the shoulders a little).
const HOLD_TOLERANCE_DEG := 6.0
## Arm joints the hold check compares (the leg IK may re-aim the legs).
const HOLD_JOINTS: Array[StringName] = [&"sh_l", &"el_l", &"sh_r", &"el_r"]
## Live defeat: max sink (m) below idle's lowest point, and how close to the
## floor the held kneel rests.
const FLOOR_TOLERANCE := 0.03
## Seconds past a track's end before checking the hold (springs settle).
const SETTLE_SECONDS := 0.6
## One long frame (a shader-compile hitch).
const HITCH_SECONDS := 0.8
## A stat too wide for a stats column (the widest an int prints).
const WIDE_STAT := 9223372036854775807
## The defeat's held pose: the parts bearing the body, how long to watch
## them (over a breath, AnimTuning.breath_hz) and how far (m) they may move.
const HELD_CONTACTS: Array[StringName] = [&"kn_l", &"kn_r", &"el_l", &"el_r"]
const HOLD_SECONDS := 2.5
const CONTACT_DRIFT := 0.003
## An online name of Tuning.net.name_max_len: wider than a four-player plate.
const LONG_NAME := "Supercalifragili"

var _fails := 0
var _vp: SubViewport


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = VIEW_SIZE
	_vp.gui_disable_input = true  # real pads plugged into the machine
	add_child(_vp)
	var saved := Game.last_result
	_test_entries()
	await _test_versus_screen()
	await _test_plates()
	await _test_coop_screen()
	await _test_no_contest()
	await _test_live_defeat()
	await _test_hitch()
	await _test_cues()
	await _test_screen_sounds()
	Game.last_result = saved
	print("RESULTS_LINEUP %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func check(cond: bool, what: String) -> bool:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1
	return cond


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


# --- who stands where, playing what ------------------------------------------

func _test_entries() -> void:
	var vs := _versus([&"brawler", &"titan"])
	var e := ResultsScreen.lineup_entries({"winner_slot": 1, "config": vs})
	check(_slots(e) == [0, 1] and _won(e) == [false, true] and e[1]["id"] == &"titan",
			"1v1: both fighters in slot order, the winner wins (%s)" % [e])
	# Teams 0 (slots 0, 2) and 1 (slots 1, 3), team 1 wins.
	var teams := _versus([&"brawler", &"titan", &"bulk", &"sprite"], [0, 1, 0, 1])
	e = ResultsScreen.lineup_entries({"winner_slot": 3, "config": teams})
	check(_slots(e) == [0, 2, 1, 3] and _won(e) == [false, false, true, true],
			"teams: grouped as the tally lists them, the whole winning team wins (%s)" % [e])
	e = ResultsScreen.lineup_entries({"winner_slot": 2, "config": _versus([&"brawler", &"titan", &"bulk"])})
	check(_won(e) == [false, false, true], "free for all: only the winner wins")
	e = ResultsScreen.lineup_entries({"winner_slot": -1, "config": vs})
	check(_slots(e) == [0, 1] and _won(e) == [false, false], "draw: both stand, nobody wins")
	var coop := _coop([&"sprite", &"bulk", &"titan"])
	e = ResultsScreen.lineup_entries({"winner_slot": 0, "config": coop, "run": {"cleared": true}})
	check(_slots(e) == [0, 1, 2] and _won(e) == [true, true, true] and e[0]["id"] == &"sprite",
			"co-op cleared: every player (the stats columns' order) wins")
	e = ResultsScreen.lineup_entries({"winner_slot": -1, "config": coop, "run": {"cleared": false}})
	check(_won(e) == [false, false, false], "co-op wiped: nobody wins")
	check(ResultsScreen.lineup_entries({}).is_empty() and ResultsScreen.lineup_entries({"winner_slot": 0}).is_empty(),
			"no config: no fighters")


# --- the screen ---------------------------------------------------------------

func _test_versus_screen() -> void:
	var cfg := _versus([&"titan", &"sprite"])
	cfg.players[1].input_kind = PlayerSlotConfig.InputKind.CPU
	Game.last_result = {"winner_slot": 0, "wins": PackedInt32Array([2, 1]), "config": cfg}
	var r := await _open()
	var l := r._lineup
	if not check(l != null and l.slot_count() == 2, "versus: a lineup of both fighters"):
		await _close(r)
		return
	var v0 := l.visual_of(0)
	var v1 := l.visual_of(1)
	check(v0.preview_def.id == &"titan" and v1.preview_def.id == &"sprite", "each fighter in its own character")
	check(v0.preview_tint == cfg.color_of(0) and v1.preview_tint == cfg.color_of(1), "each in its slot's colour")
	check(l.get_parent().get_parent() == r._col and l.get_parent().get_index() == r._headline.get_index() + 1
			and r._plates != null and r._plates.get_parent() == l.get_parent()
			and r._plates.get_index() == l.get_index() + 1,
			"the strip sits under the headline, the plates right under it")
	check(l.size.y >= UiTheme.tuning().results_lineup_min_height, "the strip is at least its minimum height (%.0f)" % l.size.y)
	check(v0.preview_track() == &"" and not v0.preview_is_playing() and not v1.preview_is_playing(),
			"before the delay: standing, no show-off move")
	await wait(UiTheme.tuning().results_lineup_delay + 0.1)
	check(v0.preview_track() == StateTracks.result_key(true, &"titan") and v0.preview_track() == &"victory_titan",
			"the winner plays its own victory (%s)" % v0.preview_track())
	check(v1.preview_track() == StateTracks.DEFEAT, "the loser plays the defeat (%s)" % v1.preview_track())
	check(v0.preview_is_playing() and v1.preview_is_playing(), "both are animating")
	await wait(_track_seconds(maxi(Tuning.anim.victory_frames, Tuning.anim.defeat_frames)) + SETTLE_SECONDS)
	check(not v0.preview_is_playing() and not v1.preview_is_playing(), "then they stop playing")
	check(_holds(v0, &"victory_titan"), "the winner holds its victory's last pose")
	check(_holds(v1, StateTracks.DEFEAT), "the loser holds the defeat's last pose")
	await _close(r)


func _test_coop_screen() -> void:
	var cfg := _coop([&"brawler", &"titan", &"bulk"])
	cfg.players[2].input_kind = PlayerSlotConfig.InputKind.CPU
	# A stat wider than a column (the middle player's KOs, 226 px at the
	# table's font vs a 190 px column) must not widen its column off its
	# fighter.
	var stats := {1: {RunStats.KOS: WIDE_STAT}}
	Game.last_result = {"winner_slot": 0, "wins": PackedInt32Array([1, 0]), "config": cfg, "stats": stats,
			"run": {"cleared": true, "frames": 7380, "seconds": 123.0, "waves_cleared": 3}}
	var r := await _open()
	var l := r._lineup
	if not check(l != null and l.slot_count() == 3, "co-op: a lineup of every player"):
		await _close(r)
		return
	check(r._table_scroll.get_parent() == l.get_parent().get_parent(), "the fighters stand in the stats card")
	var aligned := true
	for i in 3:
		var cell := r._table.get_child(1 + i) as Control  # row 0: the player tags
		var want := cell.get_global_rect().get_center().x
		var got := l.global_position.x + (i + 0.5) / 3.0 * l.size.x
		aligned = aligned and absf(got - want) <= COLUMN_TOLERANCE
		print("    column %d: fighter %.1f, stats %.1f" % [i, got, want])
	check(aligned, "each fighter stands over its own stats column")
	await wait(UiTheme.tuning().results_lineup_delay + 0.1)
	var tracks: Array[StringName] = []
	for i in 3:
		tracks.append(l.visual_of(i).preview_track())
	check(tracks == [&"victory", &"victory_titan", &"victory_bulk"], "a cleared run: everyone celebrates (%s)" % [tracks])
	await _close(r)
	Game.last_result = {"winner_slot": -1, "wins": PackedInt32Array([0, 1]), "config": cfg, "stats": {},
			"run": {"cleared": false, "frames": 7380, "seconds": 123.0, "waves_cleared": 1}}
	r = await _open()
	await wait(UiTheme.tuning().results_lineup_delay + 0.1)
	tracks.clear()
	for i in 3:
		tracks.append(r._lineup.visual_of(i).preview_track())
	check(tracks == [StateTracks.DEFEAT, StateTracks.DEFEAT, StateTracks.DEFEAT],
			"a wiped run: everyone is defeated (%s)" % [tracks])
	await _close(r)


## Versus plates: one under each fighter (its column's centre, none
## overlapping, inside the screen), wins as pips of rounds_to_win; the
## winner's plate lit with the WINNER tab, the others dimmed; a draw dims
## and tabs nobody; long online names stay inside their plate; past
## results_plate_max_pips the wins are a number.
func _test_plates() -> void:
	var u := UiTheme.tuning()
	var ffa := _versus([&"brawler", &"titan", &"bulk", &"sprite"])
	ffa.rounds_to_win = 2
	for p in ffa.players:
		p.owner_peer = p.slot + 1
		p.display_name = LONG_NAME
	Game.last_result = {"winner_slot": 2, "wins": PackedInt32Array([1, 0, 2, 1]), "config": ffa}
	var r := await _open()
	var plates := r._plate_list
	if not check(plates.size() == 4 and r._lineup != null, "FFA: a plate per fighter"):
		await _close(r)
		return
	var l := r._lineup.get_global_rect()
	var prev_end := -INF
	var centred := true
	var apart := true
	var inside := true
	for i in plates.size():
		var pr := plates[i].get_global_rect()
		var col_x := l.position.x + (i + 0.5) * l.size.x / plates.size()
		centred = centred and absf(pr.get_center().x - col_x) <= COLUMN_TOLERANCE
		apart = apart and pr.position.x >= prev_end
		inside = inside and pr.position.x >= 0.0 and pr.end.x <= VIEW_SIZE.x and pr.end.y <= VIEW_SIZE.y
		prev_end = pr.end.x
	check(centred, "each plate centres under its fighter's column")
	check(apart, "no plate overlaps the next")
	check(inside, "every plate is inside the screen")
	check(plates.map(func(p: ResultsPlate) -> int: return p.wins) == [1, 0, 2, 1]
			and plates.all(func(p: ResultsPlate) -> bool: return p.shows_pips() and p.rounds == 2),
			"wins as pips of rounds_to_win")
	check(plates.map(func(p: ResultsPlate) -> bool: return p.shows_tab()) == [false, false, true, false]
			and plates[2].winner, "only the winner has the WINNER tab")
	check(plates.map(func(p: ResultsPlate) -> bool: return p.dimmed) == [true, true, false, true]
			and plates[0].modulate == u.results_plate_dim and plates[2].modulate == Color.WHITE,
			"the others are dimmed")
	var tag := plates[0].tag_label()
	var full_w := tag.get_theme_font("font").get_string_size(LONG_NAME, HORIZONTAL_ALIGNMENT_LEFT, -1,
			tag.get_theme_font_size("font_size")).x
	check(tag.text == LONG_NAME and full_w > tag.size.x and plates[0].size.x <= u.results_plate_width + 0.5,
			"a long online name is trimmed inside its plate (%.0f px of %.0f)" % [tag.size.x, full_w])
	var tops := plates.map(func(p: ResultsPlate) -> float: return p.get_global_rect().position.y)
	var heights := plates.map(func(p: ResultsPlate) -> float: return p.size.y)
	check(tops.all(func(y: float) -> bool: return is_equal_approx(y, tops[0]))
			and heights.all(func(h: float) -> bool: return is_equal_approx(h, heights[0])),
			"plates line up, the winner's as tall as the others")
	var centred_v := true
	for p in plates:
		var lines := p.get_child(0) as Control
		var top_gap := lines.position.y
		var bottom_gap := p.size.y - lines.position.y - lines.size.y
		centred_v = centred_v and absf(top_gap - bottom_gap) <= 1.0
	check(centred_v, "each plate's lines sit centred top to bottom (gaps %.0f / %.0f)" % [
			(plates[0].get_child(0) as Control).position.y,
			plates[0].size.y - (plates[0].get_child(0) as Control).get_rect().end.y])
	var tab := plates[2].tab_rect()
	check(tab.size.x > 0.0 and tab.position.y < 0.0 and tab.end.y > 0.0 and tab.size.x <= plates[2].size.x,
			"the WINNER tab sits on the plate's top edge, within its width")
	await _close(r)

	var vs := _versus([&"brawler", &"titan"])
	Game.last_result = {"winner_slot": -1, "wins": PackedInt32Array([1, 1]), "config": vs}
	r = await _open()
	check(r._plate_list.size() == 2 and r._plate_list.all(func(p: ResultsPlate) -> bool:
			return not p.winner and not p.dimmed and not p.shows_tab()), "draw: nobody lit, dimmed or tabbed")
	await _close(r)

	vs.rounds_to_win = u.results_plate_max_pips + 1
	Game.last_result = {"winner_slot": 0, "wins": PackedInt32Array([vs.rounds_to_win, 3]), "config": vs}
	r = await _open()
	check(r._plate_list.size() == 2 and not r._plate_list[0].shows_pips() and r._plate_list[0].count_label().text
			== str(vs.rounds_to_win), "past max pips: the wins as a number")
	await _close(r)


func _test_no_contest() -> void:
	Game.last_result = {}
	var r := await _open()
	check(r._lineup == null and r._headline.text == "NO CONTEST", "no contest: no fighters")
	await wait(UiTheme.tuning().results_lineup_delay + 0.1)
	check(r._lineup == null, "and nothing starts later")
	await _close(r)


# --- a defeat, live -----------------------------------------------------------

## The heaviest body (Bulk) plays the defeat as the screen does; no frame
## sinks under idle's floor and it ends resting on its knees and hands.
func _test_live_defeat() -> void:
	var anchor := Node3D.new()
	add_child(anchor)
	var v := FighterVisual.new()
	v.preview_def = CharacterRegistry.load_def(&"bulk")
	v.preview_live = true
	anchor.add_child(v)
	v.snap_to_pose(FighterVisual.POSES[&"idle"])
	var ref := _lowest(v)
	v.preview_play_track(StateTracks.DEFEAT)
	var lowest := INF
	var n := 0
	while v.preview_is_playing():
		await get_tree().process_frame
		lowest = minf(lowest, _lowest(v))
		n += 1
	await wait(SETTLE_SECONDS)
	var rest := _lowest(v)
	check(n > 10, "the defeat plays over frames (%d)" % n)
	check(lowest >= ref - FLOOR_TOLERANCE, "played live it never sinks into the floor (lowest %.3f, idle %.3f)" % [lowest, ref])
	check(absf(rest) <= FLOOR_TOLERANCE, "it ends resting on the floor (lowest %.3f)" % rest)
	check(v._body.position.y < FighterVisual.POSES[&"defeat_orz"][&"root"].y * v._body.scale.y * 0.5,
			"down on its knees (body at %.3f)" % v._body.position.y)
	# Held: the knees and hands bearing the body stay put on the floor
	# through a whole breath (stepped by hand: no waiting in real time).
	var lo := {}
	var hi := {}
	for j in HELD_CONTACTS:
		lo[j] = INF
		hi[j] = -INF
	for i in int(HOLD_SECONDS * Engine.physics_ticks_per_second):
		v._preview_process(1.0 / Engine.physics_ticks_per_second)
		for j in HELD_CONTACTS:
			var y := _lowest(v, j)
			lo[j] = minf(lo[j], y)
			hi[j] = maxf(hi[j], y)
	var drift := 0.0
	for j in HELD_CONTACTS:
		drift = maxf(drift, hi[j] - lo[j])
	check(drift <= CONTACT_DRIFT, "held, the knees and hands stay on the floor while it breathes (drift %.4f)" % drift)
	anchor.queue_free()
	await frames(1)


## A long frame (the lineup's first frames compile shaders, on web most of
## all) advances a track no more than the match's physics would catch up in
## one frame: the animation never opens halfway through.
func _test_hitch() -> void:
	var v := FighterVisual.new()
	v.preview_def = CharacterRegistry.load_def(&"brawler")
	v.preview_live = true
	add_child(v)
	v.preview_play_track(StateTracks.VICTORY)
	v._preview_process(HITCH_SECONDS)
	check(v._preview_track_frame <= Engine.max_physics_steps_per_frame,
			"a %.1f s frame advances the victory %.1f frames (at most %d)"
			% [HITCH_SECONDS, v._preview_track_frame, Engine.max_physics_steps_per_frame])
	v.preview_play(CharacterRegistry.load_def(&"brawler").moves[0])
	v._preview_process(HITCH_SECONDS)
	check(v._preview_frame <= Engine.max_physics_steps_per_frame,
			"and a showcase move %.1f frames" % v._preview_frame)
	v.queue_free()
	await frames(1)


# --- sounds -------------------------------------------------------------------

## Every result track's cues are well formed (t in [0, 1), in order, a
## loaded sound), and a preview playing it reports each once, in order.
func _test_cues() -> void:
	for key in StateTracks.result_tracks():
		var cues := StateTracks.cues_of(key)
		var ok := not cues.is_empty()
		var last := -1.0
		for c: Array in cues:
			ok = ok and float(c[0]) >= 0.0 and float(c[0]) < 1.0 and float(c[0]) > last and Sfx.has(c[1])
			last = c[0]
		check(ok, "%s: cues in order, each a loaded sound (%s)" % [key, cues])
		var v := FighterVisual.new()
		v.preview_def = CharacterRegistry.load_def(&"brawler")
		v.preview_live = true
		add_child(v)
		v.set_process(false)
		var heard: Array = []
		v.preview_cue.connect(func(s: StringName, p: float) -> void: heard.append([s, p]))
		v.preview_play_track(key)
		var ticks := StateTracks.frames_of(key, Tuning.fighter) + 10
		for i in ticks:
			v._preview_process(1.0 / Engine.physics_ticks_per_second)
		var want: Array = cues.map(func(c: Array) -> Array: return [c[1], c[2] if c.size() > 2 else 1.0])
		check(heard == want, "%s: played, each cue fires once, in order (%s)" % [key, heard])
		v.queue_free()
	await frames(1)


## The screen: one sting when the fighters start (victory if anyone won,
## else defeat); two fighters cueing the same sound on one frame play it once.
func _test_screen_sounds() -> void:
	var cfg := _versus([&"brawler", &"titan"])
	Game.last_result = {"winner_slot": 0, "wins": PackedInt32Array([2, 0]), "config": cfg}
	# Counted from here: earlier screens' stings may still be ringing.
	var wins_before := _voices(ResultsScreen.SOUND_VICTORY)
	var losses_before := _voices(ResultsScreen.SOUND_DEFEAT)
	var r := await _open()
	await wait(UiTheme.tuning().results_lineup_delay + 0.1)
	check(_voices(ResultsScreen.SOUND_VICTORY) == wins_before + 1
			and _voices(ResultsScreen.SOUND_DEFEAT) <= losses_before, "a win: the victory sting plays, once")
	var before := _voices(&"hit_heavy")
	r._on_lineup_cue(&"hit_heavy", 1.0)
	r._on_lineup_cue(&"hit_heavy", 1.0)
	check(_voices(&"hit_heavy") == before + 1, "the same cue twice on one frame plays once")
	await _close(r)
	Game.last_result = {"winner_slot": -1, "wins": PackedInt32Array([1, 1]), "config": cfg}
	r = await _open()
	await wait(UiTheme.tuning().results_lineup_delay + 0.1)
	check(_voices(ResultsScreen.SOUND_DEFEAT) >= 1, "a draw: the defeat sting plays")
	await _close(r)


## Sfx voices playing `id` now.
func _voices(id: StringName) -> int:
	var n := 0
	for p in Sfx.find_children("*", "AudioStreamPlayer", false, false):
		var a := p as AudioStreamPlayer
		if a.playing and a.stream == Sfx._streams.get(id):
			n += 1
	return n


# --- helpers ------------------------------------------------------------------

func _open() -> ResultsScreen:
	var r := (load(Game.SCENE_RESULTS) as PackedScene).instantiate() as ResultsScreen
	r.navigate = func(_path: String) -> void: pass
	_vp.add_child(r)
	await frames(3)
	return r


func _close(r: ResultsScreen) -> void:
	r.queue_free()
	await frames(2)


func _player(slot: int, id: StringName, team := -1) -> PlayerSlotConfig:
	var p := PlayerSlotConfig.new()
	p.slot = slot
	p.character_id = id
	p.team = team
	return p


func _versus(ids: Array, teams: Array = []) -> MatchConfig:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	for i in ids.size():
		cfg.players.append(_player(i, ids[i], teams[i] if i < teams.size() else -1))
	return cfg


func _coop(ids: Array) -> MatchConfig:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	cfg.coop = CoopConfig.new()
	cfg.coop.structure = CoopConfig.Structure.WAVES
	for i in ids.size():
		cfg.players.append(_player(i, ids[i]))
	return cfg


func _slots(entries: Array[Dictionary]) -> Array:
	return entries.map(func(e: Dictionary) -> int: return e["slot"])


func _won(entries: Array[Dictionary]) -> Array:
	return entries.map(func(e: Dictionary) -> bool: return e["won"])


func _track_seconds(track_frames: int) -> float:
	return float(track_frames) / Engine.physics_ticks_per_second


## `v`'s arms are on the last key of track `key` (held, settled).
func _holds(v: FighterVisual, key: StringName) -> bool:
	var keys: Array = StateTracks.TRACKS[key]["keys"]
	var target := FighterVisual.complete_pose(MoveTracks.pose_of(keys[-1][1]))
	var worst := 0.0
	for j in HOLD_JOINTS:
		worst = maxf(worst, ((v._joints[j] as Node3D).rotation_degrees - (target[j] as Vector3)).length())
	print("    %s held: worst arm joint %.1f deg off" % [key, worst])
	return worst <= HOLD_TOLERANCE_DEG


## Lowest world y of `v`'s posed body, or of the part under joint `part`.
func _lowest(v: FighterVisual, part: StringName = &"") -> float:
	var node: Node = v._joints[part] if part != &"" else null
	var bones := PackedInt32Array()
	for i in v._rig.size():
		if node == null or node == v._rig[i] or node.is_ancestor_of(v._rig[i]):
			bones.append(i)
	var lo := INF
	for p in FighterModel.posed_points(v._skeleton, bones):
		lo = minf(lo, p.y)
	return lo
