extends Node
## Lobby character preview: CharacterSheet's derived stat pips (ordered as
## the roster's data says), every character's lobby info, a live
## FighterVisual preview animating on its own, and the Lobby wiring: the
## lineup follows joins, fighter changes (show-off move), ready (ki charge),
## colour, leaving, the slot count and the co-op ally; the card shows the
## tagline, stat bars and traits.
## Run as a scene:  godot --headless res://tests/lobby_preview_test.tscn

const Stat := CharacterSheet.Stat

var _fails := 0


func _ready() -> void:
	_test_sheet()
	_test_info()
	await _test_visual()
	await _test_lobby()
	await _test_coop_ally()
	print("LOBBY_PREVIEW %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


# --- derived stats ------------------------------------------------------------

func _test_sheet() -> void:
	var top := Tuning.ui.lobby_stat_pips
	var ids := CharacterRegistry.ids()
	var in_range := true
	for id in ids:
		var p := CharacterSheet.pips(id)
		in_range = in_range and p.size() == Stat.size()
		for v in p:
			in_range = in_range and v >= 1 and v <= top
	check(in_range, "every stat is 1..%d pips" % top)
	for s in Stat.size():
		var lit := false
		var dim := false
		for id in ids:
			lit = lit or CharacterSheet.pips(id)[s] == top
			dim = dim or CharacterSheet.pips(id)[s] == 1
		check(lit and dim, "%s spans the roster (someone has 1 pip, someone %d)" % [CharacterSheet.NAMES[s], top])
	# What the profiles in tools/generate_moves.gd say about each body.
	check(_best(Stat.SPEED) == &"sprite", "Sprite is the fastest")
	check(_best(Stat.REACH) == &"titan", "Titan reaches farthest")
	check(_best(Stat.POWER) == &"titan", "Titan hits hardest")
	check(_best(Stat.TOUGHNESS) == &"bulk", "Bulk is the toughest")
	check(_best(Stat.KI) == &"sprite", "Sprite charges ki fastest")
	check(_worst(Stat.TOUGHNESS) == &"sprite" and _worst(Stat.SPEED) == &"bulk",
			"Sprite is the most fragile, Bulk the slowest")
	var raw := CharacterSheet.raw(CharacterRegistry.load_def(&"titan"), Tuning.fighter)
	var titan := CharacterRegistry.load_def(&"titan").build_tuning(Tuning.fighter)
	check(is_equal_approx(raw[Stat.KI], titan.ki_charge_per_frame), "stats read the character's own tuning")


func _best(s: int) -> StringName:
	var out := &""
	var hi := -INF
	for id in CharacterRegistry.ids():
		var v: float = CharacterSheet.raw(CharacterRegistry.load_def(id), Tuning.fighter)[s]
		if v > hi:
			hi = v
			out = id
	return out


func _worst(s: int) -> StringName:
	var out := &""
	var lo := INF
	for id in CharacterRegistry.ids():
		var v: float = CharacterSheet.raw(CharacterRegistry.load_def(id), Tuning.fighter)[s]
		if v < lo:
			lo = v
			out = id
	return out


func _test_info() -> void:
	var ok := true
	var tracked := true
	for id in CharacterRegistry.ids():
		var d := CharacterRegistry.load_def(id)
		ok = ok and d.tagline != "" and d.traits.size() == 2 \
				and d.difficulty >= 1 and d.difficulty <= Tuning.ui.lobby_difficulty_max
		var m := LobbyLineup.showcase_move(d)
		tracked = tracked and m != null and MoveTracks.has_track(m.pose)
	check(ok, "every character has a tagline, a difficulty and a strength + weakness")
	check(tracked, "every character shows off a move with an animated track")


# --- the preview visual -------------------------------------------------------

func _test_visual() -> void:
	var anchor := Node3D.new()
	add_child(anchor)
	var d := CharacterRegistry.load_def(&"bulk")
	var v := FighterVisual.new()
	v.preview_def = d
	v.preview_live = true
	anchor.add_child(v)
	var torso: Node3D = v._joints[&"torso"]
	var rest: Vector3 = FighterVisual.rest_pose()[&"torso"]
	v.preview_play(LobbyLineup.showcase_move(d))
	check(v.preview_is_playing(), "a show-off move plays")
	var moved := false
	for i in 20:
		await frames(1)
		moved = moved or torso.rotation_degrees.distance_to(rest) > 5.0
	check(moved, "the preview animates without a Fighter")
	var m := LobbyLineup.showcase_move(d)
	var secs := float(m.startup + m.active + m.recovery) / Engine.physics_ticks_per_second
	await get_tree().create_timer(secs + 0.2).timeout
	check(not v.preview_is_playing(), "then goes back to idle")
	v.preview_set_charging(true)
	await get_tree().create_timer(0.3).timeout
	check(v._aura.visible, "charging lights the ki aura")
	v.preview_set_charging(false)
	anchor.queue_free()


# --- the lobby ----------------------------------------------------------------

func _spawn(mode: MatchConfig.Mode) -> Lobby:
	Lobby.pending_mode = mode
	var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	j.auto_start = false
	add_child(j)
	await frames(2)
	return j


func _test_lobby() -> void:
	var j := await _spawn(MatchConfig.Mode.LOCAL_VERSUS)
	var lineup := j._lineup
	check(lineup != null and lineup.slot_count() == j.slots.size(), "one lineup column per slot")
	check(lineup.visual_of(0) == null, "nobody stands over an empty seat")
	var a := j.join(Bindings.Kind.PAD, 0)
	await frames(2)
	var ids := MenuHelpers.character_ids()
	var v := lineup.visual_of(a)
	check(v != null and v.preview_def.id == ids[j.slots[a].char_index], "joining puts the player's fighter up")
	check(v != null and v.preview_is_playing(), "a newly shown fighter shows off")
	check(v != null and v.preview_tint == j._ui[a]["color"], "in the card's colour")
	var ui: Dictionary = j._ui[a]
	var d := CharacterRegistry.load_def(ids[j.slots[a].char_index])
	check((ui["tagline"] as Label).visible and (ui["tagline"] as Label).text == d.tagline.to_upper(),
			"the card shows the tagline")
	var stats: StatBars = ui["stats"]
	check(stats.visible and stats.rows.size() == Stat.size() + 1, "the card shows the stat bars and difficulty")
	check(stats.rows[-1]["value"] == d.difficulty, "difficulty is the character's")
	check(((ui["traits"] as Array)[0] as Label).text == d.traits[0], "the card shows the strength line")

	j._command(a, LobbyModel.Cmd.RIGHT)
	await frames(2)
	var v2 := lineup.visual_of(a)
	check(v2 != null and v2 != v and v2.preview_def.id == ids[j.slots[a].char_index],
			"a new fighter replaces the old one")
	var id2 := ids[j.slots[a].char_index]
	check(stats.rows[0]["value"] == CharacterSheet.pips(id2)[Stat.POWER], "the bars follow the pick")

	j._command(a, LobbyModel.Cmd.DOWN)  # colour row
	j._command(a, LobbyModel.Cmd.RIGHT)
	await frames(2)
	var v3 := lineup.visual_of(a)
	check(v3 != null and v3.preview_def.id == id2 and v3.preview_tint == j._ui[a]["color"]
			and not v3.preview_is_playing(), "a colour change rebuilds the same fighter in it, no show-off")
	v2 = v3

	j._command(a, LobbyModel.Cmd.CONFIRM)
	await frames(2)
	check(j.slots[a].state == LobbyModel.SlotState.READY and v2._preview_charging, "ready powers up")
	j._command(a, LobbyModel.Cmd.BACK)
	await frames(2)
	check(not v2._preview_charging, "un-ready stops")

	var b := j.join(Bindings.Kind.PAD, 1)
	await frames(2)
	check(lineup.visual_of(b) != null, "a second player stands up too")
	# Equal columns over the strip's visible width (the cards share the row
	# the same way), the left half turned toward the right one.
	var n := lineup.slot_count()
	var width := Tuning.ui.lineup_view_height * lineup.size.x / lineup.size.y
	var columns := true
	var facing := true
	for i in n:
		var at := lineup.anchor_of(i)
		columns = columns and is_equal_approx(at.position.x, ((i + 0.5) / n - 0.5) * width)
		var left := i < n / 2.0 - 0.5
		var right := i > n / 2.0 - 0.5
		facing = facing and (not left or at.rotation_degrees.y > 180.0) and (not right or at.rotation_degrees.y < 180.0)
	check(columns, "each fighter stands over the centre of its own card")
	check(facing, "the two halves face each other")
	j._command(b, LobbyModel.Cmd.BACK)
	await frames(2)
	check(lineup.visual_of(b) == null and not (j._ui[b]["stats"] as Control).visible,
			"leaving empties the column and the card's info")
	j.queue_free()
	await frames(2)


func _test_coop_ally() -> void:
	var j := await _spawn(MatchConfig.Mode.COOP)
	var a := j.join(Bindings.Kind.PAD, 0)
	await frames(2)
	check(j._lineup.slot_count() == j.slots.size(), "co-op: one column per slot")
	var ally := j.ally_slots()
	if not ally.is_empty():
		var v := j._lineup.visual_of(ally[0])
		var ids := MenuHelpers.character_ids()
		check(v != null and v.preview_def.id == ids[j.model.coop_ally_char] and not v._preview_charging,
				"the CPU ally stands in its place, idling")
	else:
		check(j._lineup.visual_of(a) != null, "co-op: the player's fighter is up")
	j.queue_free()
	await frames(2)
