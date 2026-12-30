extends Node
## Unified lobby (docs/SPEC_online.md §10.2, §16 lobby_test): LobbyModel rules and
## wire form, and two OnlineRooms (host + guest) over LoopbackTransport:
## joins, guest commands applied by the host, host-only rules, un-ready on a
## rule change, countdown -> MATCH_START on both, rematch, back to lobby, a
## guest leaving. Then the Lobby scene hosting through Net with a guest.
## Run as a scene:  godot --headless res://tests/lobby_test.tscn

const MAX_PUMP := 300

var _fails := 0
var _net: LoopbackNetwork


func _ready() -> void:
	# Never the player's saved run (the Story tab reads it).
	StorySave.party_path = OS.get_cache_dir().path_join("dragon_hand_lobby_test_%d.dat" % OS.get_process_id())
	_test_model_modes()
	_test_model_wire()
	_test_model_online_coop()
	_test_model_online_mode_switch()
	_test_model_teams()
	_test_model_lone_confirm()
	_test_binding_profiles()
	_test_model_carry_coop()
	_test_model_enemy_rules()
	_test_model_cpu_levels()
	_test_model_seat_memory()
	_test_model_stage()
	_test_pause_change_setup()
	_test_rooms()
	await _test_scene_hosting()
	print("LOBBY %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


## The offline pause menu's Change Setup does what the results screen's does:
## back to the lobby in the match's mode, the same players seated again.
func _test_pause_change_setup() -> void:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.VERSUS_CPU)
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	d.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(d)
	var pm := PauseMenu.new()
	add_child(pm)
	pm.setup(d)
	d.setup(cfg)
	var names: Array[String] = []
	for b in pm._buttons:
		names.append(String(b.name))
	check(names == (["Resume", "RestartMatch", "Settings", "ChangeSetup", "QuittoMenu"] as Array[String]),
			"offline pause items: Resume, Restart Match, Settings, Change Setup, Quit (%s)" % str(names))
	var went: Array[String] = []
	pm.navigate = func(path: String) -> void: went.append(path)
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	Lobby.pending_players = false
	(pm.find_child("ChangeSetup", true, false) as Button).pressed.emit()
	check(went == ([Game.SCENE_LOBBY] as Array[String]) and pm.went_to == Game.SCENE_LOBBY,
			"pause Change Setup opens the lobby")
	check(Lobby.pending_mode == MatchConfig.Mode.VERSUS_CPU and Lobby.pending_players,
			"in the match's mode with the same players seated (like the results screen)")
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	Lobby.pending_players = false
	for n: Node in [pm, d]:
		remove_child(n)
		n.free()


# --- model --------------------------------------------------------------------

func _test_model_stage() -> void:
	var m := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	var a := m.join(Bindings.Kind.PAD, 0)
	var b := m.join(Bindings.Kind.PAD, 1)
	check(not m.rule_rows().has(LobbyModel.Row.STAGE) and not m.change_rule(LobbyModel.Row.STAGE, 1),
			"the stage is not a rule any more (the stage picker picks it)")
	check(m.build_config(1).arena_id == ArenaCatalog.DEFAULT, "the default stage is unchanged")
	check(not m.open_stage_pick() and not m.stage_pick_open(), "no stage picker before everyone is ready")
	m.command(a, LobbyModel.Cmd.CONFIRM)
	m.command(b, LobbyModel.Cmd.CONFIRM)
	check(m.open_stage_pick() and m.stage_pick_open(), "everyone ready: the stage picker opens")
	check(m.set_stage(1) and m.build_config(1).arena_id == ArenaCatalog.BEACH_BAR and m.stage_pick_open(),
			"picking the beach bar: a versus config on it, nobody un-readied")
	check(not m.set_stage(1) and not m.set_stage(-1) and not m.set_stage(ArenaCatalog.choice_count()),
			"set_stage refuses the same / an unknown choice")
	check(MatchConfig.from_dict(m.build_config(1).to_dict()).arena_id == ArenaCatalog.BEACH_BAR,
			"the stage survives the config's wire form")

	var mirror := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	check(mirror.apply_dict(m.to_dict()) and mirror.stage_index == m.stage_index and mirror.picking_stage,
			"the stage and the open picker are in LOBBY_STATE")
	var bad := m.to_dict()
	bad["stage"] = 99
	bad["pick"] = "yes"
	check(mirror.apply_dict(bad) and mirror.stage_index == ArenaCatalog.choice_count() - 1 and not mirror.picking_stage,
			"a bad stage choice is clamped, a bad picker flag is off")

	# Random: every seed lands on a real stage, the same one for the same seed.
	check(m.set_stage(ArenaCatalog.random_choice()), "Random is a choice")
	var seen := {}
	var all_real := true
	for sd in 64:
		var id := m.build_config(sd).arena_id
		seen[id] = true
		all_real = all_real and id in ArenaCatalog.IDS and id == m.build_config(sd).arena_id
	check(all_real, "Random always lands on a real stage, the same one for the same seed")
	check(seen.size() == ArenaCatalog.IDS.size(), "Random reaches every stage over many seeds")

	# Anyone un-readying (or joining) closes it; it doesn't reopen by itself.
	m.command(b, LobbyModel.Cmd.BACK)
	check(not m.picking_stage and not m.stage_pick_open(), "an un-ready closes the stage picker")
	m.command(b, LobbyModel.Cmd.CONFIRM)
	check(m.all_ready() and not m.stage_pick_open(), "re-readying doesn't reopen it (the countdown does)")
	m.open_stage_pick()
	m.join(Bindings.Kind.PAD, 2)
	check(not m.stage_pick_open() and not m.picking_stage, "a join closes it")
	m.command(2, LobbyModel.Cmd.CONFIRM)
	check(m.open_stage_pick(), "three ready: the picker again")
	m.leave(2)
	check(m.all_ready() and not m.stage_pick_open(), "a player leaving closes it too (the rest stay ready)")
	m.open_stage_pick()
	m.leave_stage_pick()
	check(not m.picking_stage and m.slots[a].state == LobbyModel.SlotState.JOINED
			and m.slots[b].state == LobbyModel.SlotState.JOINED, "back out of the picker: everyone un-ready")
	m.remember()
	var again := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	again.restore()
	check(again.stage_index == ArenaCatalog.random_choice(), "the stage choice (Random too) is remembered")
	m.set_stage(0)
	m.remember()  # the memory is static: leave the default stage for the other tests

	var room := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	room.carry_rules_from(m)
	check(room.stage_index == m.stage_index, "a new room takes the local lobby's stage")

	var c := LobbyModel.new(MatchConfig.Mode.COOP)
	c.join(Bindings.Kind.PAD, 0)
	check(not c.rule_rows().has(LobbyModel.Row.STAGE), "co-op has no Stage rule either (the stage picker)")
	c.set_stage(1)
	check(c.build_config(1).arena_id == ArenaCatalog.BEACH_BAR, "co-op configs carry the picked stage too")

	var o := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	var host := o.join(Bindings.Kind.PAD, 0, Transport.HOST_PEER, "H")
	var guest := o.join(Bindings.Kind.PAD, 1, 2, "G")
	check(o.rows_for(host) == o.rows_for(guest) and not o.rows_for(guest).has(LobbyModel.Row.STAGE),
			"online, host and guest have the same own rows (rules go through change_rule, host only)")


func _test_model_modes() -> void:
	var m := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	check(m.modes() == ([MatchConfig.Mode.LOCAL_VERSUS, MatchConfig.Mode.COOP, MatchConfig.Mode.STORY] as Array[MatchConfig.Mode]),
			"local lobby's modes: Versus / Co-op / Story (CPUs are seated in versus, no Versus CPU tab)")
	check(LobbyModel.new(MatchConfig.Mode.VERSUS_CPU).mode == MatchConfig.Mode.LOCAL_VERSUS,
			"a lobby asked for Versus CPU (an old match's mode) opens on Versus")
	var a := m.join(Bindings.Kind.PAD, 0)
	m.slots[a].char_index = 1
	check(m.change_rule(LobbyModel.Row.MODE, 1) and m.is_coop() and m.rule_rows().has(LobbyModel.Row.ENEMY_COUNT),
			"next mode -> Co-op has the run rules")
	check(m.slots[a].state == LobbyModel.SlotState.JOINED and m.slots[a].char_index == 1
			and m.slots[a].device_id == 0, "joined human keeps slot, device and pick across a mode switch")
	m.change_rule(LobbyModel.Row.MODE, 1)
	check(m.is_story() and m.change_rule(LobbyModel.Row.MODE, 1)
			and m.mode == MatchConfig.Mode.LOCAL_VERSUS and m.cpu_slot() < 0, "then Story, and the modes wrap back to Versus")
	check(m.change_rule(LobbyModel.Row.MODE, -1) and m.is_story() and m.change_rule(LobbyModel.Row.MODE, 1)
			and m.mode == MatchConfig.Mode.LOCAL_VERSUS and not m.change_rule(LobbyModel.Row.MODE, 3),
			"the previous mode wraps too, and a full turn changes nothing")
	check(not m.change_rule(LobbyModel.Row.ENEMY_COUNT, 1) and not m.change_rule(LobbyModel.Row.CHARACTER, 1),
			"a rule the mode doesn't have can't be changed")
	# A mode switch never drops a joined player.
	var b := m.join(Bindings.Kind.PAD, 1)
	m.command(b, LobbyModel.Cmd.CONFIRM)
	check(m.change_rule(LobbyModel.Row.MODE, 1) and m.is_coop() and m.joined_humans() == 2,
			"two players: both kept in Co-op")
	check(m.slots[b].state == LobbyModel.SlotState.JOINED, "a mode switch un-readies")
	check(m.change_rule(LobbyModel.Row.MODE, -1) and m.mode == MatchConfig.Mode.LOCAL_VERSUS and m.joined_humans() == 2,
			"and back in Versus")
	var cpu := m.first_free_slot()
	m.command(a, LobbyModel.Cmd.CONFIRM)
	check(m.change_seat(cpu, LobbyModel.Row.SEAT_TYPE, 1) and m.cpu_slot() == cpu
			and m.slots[a].state == LobbyModel.SlotState.JOINED,
			"versus seats a CPU in an empty slot; offline too, a seat change un-readies the players")
	m.command(a, LobbyModel.Cmd.CONFIRM)
	check(m.change_seat(cpu, LobbyModel.Row.CPU_LEVEL, -1) and m.slots[a].state == LobbyModel.SlotState.JOINED,
			"so does the CPU's level")
	m.command(a, LobbyModel.Cmd.CONFIRM)
	check(m.change_rule(LobbyModel.Row.ROUNDS, 1) and m.slots[a].state == LobbyModel.SlotState.JOINED,
			"and so does a rule change")
	var o := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	check(o.modes() == LobbyModel.ONLINE_MODES
			and LobbyModel.ONLINE_MODES.has(MatchConfig.Mode.COOP), "online lobby's modes: Versus / Co-op")
	var h := o.join(Bindings.Kind.PAD, 0, Transport.HOST_PEER, "Host")
	var g := o.join(Bindings.Kind.PAD, -1, 2, "Guest")
	check(o.rows_for(g) == ([LobbyModel.Row.CHARACTER, LobbyModel.Row.COLOR, LobbyModel.Row.TEAM] as Array[int])
			and o.rows_for(h) == o.rows_for(g), "every player picks their fighter, colour and team")
	check(o.rule_rows() == ([LobbyModel.Row.LOCK_TEAMS, LobbyModel.Row.ROUNDS, LobbyModel.Row.CPU_LEVEL_ALL,
			LobbyModel.Row.TIMER, LobbyModel.Row.BOSS_STATS] as Array[int]),
			"online versus rules: lock teams, rounds, CPU level, timer, boss stats (drawn order)")
	o.command(g, LobbyModel.Cmd.CONFIRM)
	o.command(h, LobbyModel.Cmd.CONFIRM)
	o.change_rule(LobbyModel.Row.ROUNDS, 1)
	check(o.slots[g].state == LobbyModel.SlotState.JOINED and o.slots[h].state == LobbyModel.SlotState.JOINED,
			"a rule change un-readies everyone")
	var cfg := o.build_config(5)
	check(cfg.mode == MatchConfig.Mode.ONLINE and cfg.players[1].owner_peer == 2 and cfg.players[1].display_name == "Guest"
			and cfg.is_online() and cfg.rng_seed == 5, "online config carries owners, names and the seed")


func _test_model_wire() -> void:
	var m := LobbyModel.new(MatchConfig.Mode.COOP)
	m.join(Bindings.Kind.KEYBOARD, -1)
	m.coop_ally = true
	m.coop_waves = 3
	m.coop_structure = CoopConfig.Structure.WAVES
	var copy := LobbyModel.new()
	check(copy.apply_dict(m.to_dict()), "apply_dict accepts to_dict")
	check(copy.to_dict() == m.to_dict(), "wire form round-trips")
	check(not copy.apply_dict({"slots": "x", "mode": 1}) and not copy.apply_dict({}), "malformed lobby refused")
	check(copy.apply_dict({"mode": 0, "slots": [{"type": 9, "char": -4, "cursor": 99, "name": 5}, 3]})
			and copy.slots.size() == 2, "junk slot fields are clamped, not fatal")


## An online lobby switched to Co-op by its host (Game row).
func _online_coop_lobby() -> LobbyModel:
	var o := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	o.join(Bindings.Kind.KEYBOARD, -1, Transport.HOST_PEER, "Host")
	o.change_rule(LobbyModel.Row.MODE, 1)
	return o


func _test_model_online_coop() -> void:
	var o := _online_coop_lobby()
	var places := mini(Tuning.net.max_humans, Tuning.net.max_fighters)
	check(o.is_coop() and o.slots.size() == places and o.cpu_slot() < 0
			and o.slots.all(func(s: LobbyModel.Slot) -> bool: return s.type == LobbyModel.SlotType.HUMAN),
			"online co-op: %d human slots, no CPU slot" % places)
	var guests: Array[int] = []
	for i in places - 1:
		guests.append(o.join(Bindings.Kind.PAD, -1, Transport.HOST_PEER + 1 + i, "G%d" % i))
	check(not guests.has(-1) and o.joined_humans() == places and o.first_free_slot() < 0,
			"every place can take a human with the ally off")
	check(o.rule_rows().has(LobbyModel.Row.ALLY) and not o.rule_rows().has(LobbyModel.Row.ROUNDS),
			"online co-op: the run rules")
	check(o.rows_for(guests[0]) == ([LobbyModel.Row.CHARACTER, LobbyModel.Row.COLOR] as Array[int]), "online co-op: players pick their fighter and colour")
	check(not o.change_rule(LobbyModel.Row.ALLY, 1) and not o.coop_ally and o.ally_place() < 0 and o.seat_targets().is_empty(),
			"the ally can't be switched on with every place taken by a human")
	o.leave(guests[0])  # a gap at slot 1
	check(o.ally_place() == 1 and o.seat_rows(1) == ([LobbyModel.Row.ALLY] as Array[int]),
			"the free place offers the ally")
	check(o.change_seat(1, LobbyModel.Row.ALLY, 1) and o.coop_ally and o.human_capacity() == Tuning.net.max_fighters - 1,
			"ally on (from its place) once a place is free")
	var ally_char := o.coop_ally_char
	check(o.seat_rows(1) == ([LobbyModel.Row.ALLY, LobbyModel.Row.ALLY_CHARACTER, LobbyModel.Row.ALLY_LEVEL] as Array[int])
			and o.change_seat(1, LobbyModel.Row.ALLY_CHARACTER, 1) and o.coop_ally_char != ally_char
			and o.change_seat(1, LobbyModel.Row.ALLY_CHARACTER, -1), "the ally's place picks its fighter and level")
	check(o.first_free_slot() < 0 and o.join(Bindings.Kind.PAD, -1, Transport.HOST_PEER + places, "Late") < 0,
			"ally on: only %d humans can join" % (Tuning.net.max_fighters - 1))

	var cfg := o.build_config(9)
	var owners: Array[int] = []
	var slots_ok := true
	for i in cfg.players.size():
		var p := cfg.players[i]
		slots_ok = slots_ok and p.slot == i and p.team == 0
		if p.input_kind != PlayerSlotConfig.InputKind.CPU:
			owners.append(p.owner_peer)
	var expected: Array[int] = [Transport.HOST_PEER]
	for i in range(1, guests.size()):
		expected.append(o.slots[guests[i]].owner_peer)
	check(cfg.mode == MatchConfig.Mode.COOP and cfg.is_online() and cfg.rng_seed == 9 and cfg.coop != null,
			"online co-op config is online, with its run")
	check(slots_ok and owners == expected and cfg.players.size() == expected.size() + 1,
			"joined humans renumbered from 0 in slot order, all on team 0 (owners %s)" % str(owners))
	check(cfg.players[1].display_name == o.slots[guests[1]].display_name and cfg.player_tag(1) == "G1",
			"renumbered slots keep their names")
	var ally := cfg.players[cfg.players.size() - 1]
	check(ally.input_kind == PlayerSlotConfig.InputKind.CPU and ally.owner_peer == 0 and ally.cpu_level == o.level_of(o.coop_ally_level)
			and cfg.coop.ally_enabled, "the CPU ally comes last, owned by nobody")

	var copy := LobbyModel.new()
	check(copy.apply_dict(o.to_dict()) and copy.to_dict() == o.to_dict(), "online co-op lobby round-trips its wire form")
	check(copy.online and copy.is_coop() and copy.coop_ally and copy.slots.size() == places
			and copy.slots[1].state == LobbyModel.SlotState.EMPTY and copy.slots_of(o.slots[guests[1]].owner_peer) == [guests[1]],
			"the mirror keeps the gap, the owners and the ally")
	var mine := cfg.to_dict()
	var mirrored := copy.build_config(9).to_dict()
	for d: Dictionary in [mine, mirrored]:
		for p: Dictionary in d["players"]:
			p["device_kind"] = 0  # devices stay on the machine that owns the slot
			p["device_id"] = -1
	check(mine == mirrored, "a mirror builds the same config apart from devices")


func _test_model_online_mode_switch() -> void:
	var o := _online_coop_lobby()
	var a := o.join(Bindings.Kind.PAD, -1, 2, "Ann")
	var b := o.join(Bindings.Kind.PAD, -1, 3, "Bob")
	o.slots[a].char_index = 1
	o.command(a, LobbyModel.Cmd.CONFIRM)
	o.command(b, LobbyModel.Cmd.CONFIRM)
	o.change_rule(LobbyModel.Row.MODE, 1)
	check(o.mode == MatchConfig.Mode.ONLINE and o.slots.size() == Tuning.net.max_fighters, "co-op -> versus: max_fighters slots")
	check(o.slots[0].owner_peer == Transport.HOST_PEER and o.slots[1].owner_peer == 2 and o.slots[1].char_index == 1
			and o.slots_of(3) == ([2] as Array[int]), "every human keeps a versus slot (and their pick), in order")
	check(o.slots.all(func(s: LobbyModel.Slot) -> bool: return s.state != LobbyModel.SlotState.READY),
			"a mode switch un-readies everyone")
	o.change_rule(LobbyModel.Row.MODE, 1)
	check(o.is_coop() and o.joined_humans() == 3 and o.slots[1].owner_peer == 2 and o.slots[1].display_name == "Ann",
			"versus -> co-op keeps the joined humans")
	check(o.first_free_slot() == 3, "the free co-op slots follow the joined ones")


## Team versus: TEAM rows, seats (CPUs), the start rule, config teams.
func _test_model_teams() -> void:
	var m := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	check(m.team_mode() and m.slots.size() == Tuning.net.max_fighters, "local versus has max_fighters slots")
	var a := m.join(Bindings.Kind.PAD, 0)
	m.command(a, LobbyModel.Cmd.CONFIRM)
	check(not m.all_ready() and not m.teams_ok(), "one fighter can't start")
	var cfg1v1 := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	cfg1v1.join(Bindings.Kind.PAD, 0)
	cfg1v1.join(Bindings.Kind.PAD, 1)
	for i in 2:
		cfg1v1.command(i, LobbyModel.Cmd.CONFIRM)
	var c := cfg1v1.build_config(1)
	check(cfg1v1.all_ready() and c.players.size() == 2 and c.players.all(func(p: PlayerSlotConfig) -> bool: return p.team == -1),
			"a plain 1v1 builds two own-team slots (empty slots left out)")
	# Host seats a CPU in slot 2 and puts it with player 1 on team A; slot 1 joins team B.
	m.command(a, LobbyModel.Cmd.BACK)
	check(m.seat_targets() == ([1, 2, 3] as Array[int]) and m.seat_rows(a).is_empty()
			and m.seat_rows(2) == ([LobbyModel.Row.SEAT_TYPE] as Array[int]),
			"empty slots are seats (Open / CPU, no team); offline a player's own slot has no seat rows")
	check(m.change_seat(2, LobbyModel.Row.SEAT_TYPE, 1) and m.slots[2].type == LobbyModel.SlotType.CPU
			and m.slots[2].state == LobbyModel.SlotState.READY
			and m.seat_rows(2) == ([LobbyModel.Row.SEAT_TYPE, LobbyModel.Row.CPU_CHARACTER, LobbyModel.Row.CPU_LEVEL, LobbyModel.Row.SEAT_TEAM] as Array[int]),
			"an empty seat becomes a ready CPU with CPU rows")
	var lvl := m.slots[2].cpu_level
	m.change_seat(2, LobbyModel.Row.CPU_LEVEL, -1 if lvl > 0 else 1)
	check(m.slots[2].cpu_level != lvl, "CPU level row edits the seated CPU")
	check(not m.change_seat(1, LobbyModel.Row.CPU_LEVEL, 1) and not m.change_seat(9, LobbyModel.Row.SEAT_TYPE, 1),
			"a seat row the slot doesn't have can't be changed")
	m.change_seat(2, LobbyModel.Row.SEAT_TEAM, 1)
	m.slots[a].cursor = LobbyModel.Row.TEAM
	m.command(a, LobbyModel.Cmd.RIGHT)
	check(m.slots[2].team == 0 and m.slots[a].team == 0, "seat team and own team set to A")
	m.command(a, LobbyModel.Cmd.CONFIRM)
	check(not m.all_ready(), "player + CPU on one team: no opponent")
	var b := m.join(Bindings.Kind.PAD, 1)
	check(b == 1, "the next human takes the free slot before the CPU's")
	m.slots[b].cursor = LobbyModel.Row.TEAM
	m.command(b, LobbyModel.Cmd.RIGHT)
	m.command(b, LobbyModel.Cmd.RIGHT)
	m.command(b, LobbyModel.Cmd.CONFIRM)
	check(m.slots[b].team == 1 and m.all_ready(), "a second team: the match can start")
	var cfg := m.build_config(3)
	var teams := {}
	for p in cfg.players:
		teams[p.slot] = p.team
	check(cfg.players.size() == 3 and teams == {0: 0, 1: 1, 2: 0}
			and cfg.players[2].input_kind == PlayerSlotConfig.InputKind.CPU, "config: A = team 0, B = team 1, CPU on A")
	m.slots[b].team = LobbyModel.TEAM_FFA
	m.slots[0].team = LobbyModel.TEAM_FFA
	m.slots[2].team = 1
	var t2 := m.config_teams()
	check(t2 == {0: 0, 1: 1, 2: 2}, "FFA slots get their own team ids next to a named team")
	m.change_seat(2, LobbyModel.Row.SEAT_TYPE, 1)
	check(m.slots[2].type == LobbyModel.SlotType.HUMAN and m.slots[2].state == LobbyModel.SlotState.EMPTY,
			"the seat switch again removes the CPU")
	check(not m.change_seat(1, LobbyModel.Row.SEAT_TYPE, 1) and m.slots[1].type == LobbyModel.SlotType.HUMAN
			and m.slots[1].state != LobbyModel.SlotState.EMPTY, "a joined human's seat can't become a CPU")
	var o := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	o.join(Bindings.Kind.PAD, 0, Transport.HOST_PEER, "Host")
	var og := o.join(Bindings.Kind.PAD, 0, 2, "Guest")
	check(o.seat_rows(og) == ([LobbyModel.Row.SEAT_TEAM] as Array[int]) and o.change_seat(og, LobbyModel.Row.SEAT_TEAM, 1)
			and o.slots[og].team == 0, "online, a player's seat row is their team (the host moves them)")
	o.slots[0].team = 1
	o.lock_teams = true
	var copy := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	check(copy.apply_dict(o.to_dict()) and copy.slots[0].team == 1 and copy.lock_teams,
			"teams and the lock go over the wire")
	check(not o.rows_for(og).has(LobbyModel.Row.TEAM) and o.rows_for(0).has(LobbyModel.Row.TEAM),
			"locked teams: guests lose their Team row, the host keeps theirs")


## Four local players (pads + keyboards, a slot gap) read the Bindings
## profiles the lobby showed them, and a real local match runs with them.
## Local versus: a lone ready player's A / ENTER seats a CPU opponent and
## un-readies them, so they can set the CPU up before the match starts (the
## lobby puts their cursor on its card); never once anyone else is seated.
func _test_model_lone_confirm() -> void:
	var m := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	var a := m.join(Bindings.Kind.PAD, 0)
	check(m.command(a, LobbyModel.Cmd.CONFIRM) == LobbyModel.EV_READY and m.cpu_slot() < 0,
			"the first A readies, no CPU yet")
	var ev := m.command(a, LobbyModel.Cmd.CONFIRM)
	var cpu := m.cpu_slot()
	check(ev == LobbyModel.EV_SEAT and cpu >= 0 and cpu != a and m.slots[a].state == LobbyModel.SlotState.JOINED,
			"A again while alone seats a CPU and un-readies the player (time to set it up)")
	check(not m.all_ready(), "nothing starts while the player sets the CPU up")
	check(m.command(a, LobbyModel.Cmd.CONFIRM) == LobbyModel.EV_READY and m.all_ready(),
			"A again readies: player + CPU can start")
	check(m.command(a, LobbyModel.Cmd.CONFIRM) == LobbyModel.EV_NONE and m.slots.filter(
			func(s: LobbyModel.Slot) -> bool: return s.type == LobbyModel.SlotType.CPU).size() == 1,
			"A with a CPU seated adds no other")
	# On a named team, the CPU fights for another side (the empty slot may remember team A).
	var t := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	var p := t.join(Bindings.Kind.PAD, 0)
	t.slots[p].team = 0
	for s in t.slots:
		s.team = 0
	t.command(p, LobbyModel.Cmd.CONFIRM)
	check(t.command(p, LobbyModel.Cmd.CONFIRM) == LobbyModel.EV_SEAT and t.teams_ok(),
			"a CPU seated for a team-A player is on another team")
	# Another human joined: A does nothing more.
	var h := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	var h1 := h.join(Bindings.Kind.PAD, 0)
	h.join(Bindings.Kind.PAD, 1)
	h.command(h1, LobbyModel.Cmd.CONFIRM)
	check(h.command(h1, LobbyModel.Cmd.CONFIRM) == LobbyModel.EV_NONE and h.cpu_slot() < 0,
			"with another player joined, A while ready seats no CPU")
	# Co-op and online keep A as it was.
	var co := LobbyModel.new(MatchConfig.Mode.COOP)
	var c1 := co.join(Bindings.Kind.PAD, 0)
	co.command(c1, LobbyModel.Cmd.CONFIRM)
	check(co.command(c1, LobbyModel.Cmd.CONFIRM) == LobbyModel.EV_NONE and co.cpu_slot() < 0,
			"co-op: A while ready seats nothing")
	var on := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	var o1 := on.join(Bindings.Kind.PAD, 0, Transport.HOST_PEER)
	on.command(o1, LobbyModel.Cmd.CONFIRM)
	check(on.command(o1, LobbyModel.Cmd.CONFIRM) == LobbyModel.EV_NONE and on.cpu_slot() < 0,
			"online: a lone host's A while ready seats nothing (a guest may be on the way)")


func _test_binding_profiles() -> void:
	var kinds := [Bindings.Kind.PAD, Bindings.Kind.KEYBOARD, Bindings.Kind.PAD, Bindings.Kind.KEYBOARD]
	check(Bindings.profile_for(kinds, 1) == 1 and Bindings.profile_for(kinds, 3) == 0
			and Bindings.profile_for([Bindings.Kind.PAD, Bindings.Kind.PAD, Bindings.Kind.PAD], 2) == Bindings.SLOT_COUNT - 1,
			"P2 keeps its profile; a later keyboard player takes the free layout, later pads the last profile")
	check(Bindings.profile_for(kinds, 1, 1) == 0 and Bindings.profile_for(kinds, 0, 1) == 0
			and Bindings.profile_for(kinds, 2, 1) == 1,
			"one keyboard layout (second keyboard off): keyboard players are layout A, pads unchanged")
	var m := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	m.join(Bindings.Kind.PAD, 0)
	m.join(Bindings.Kind.KEYBOARD, -1)
	m.join(Bindings.Kind.PAD, 1)
	m.join(Bindings.Kind.KEYBOARD, -1)
	m.slots[2].team = 0
	m.slots[3].team = 0
	m.leave(1)
	var cfg := m.build_config(9)
	var profiles: Array[int] = []
	for p in cfg.players:
		profiles.append(cfg.binding_profile(p.slot))
	check(profiles == ([0, 1, 0] as Array[int]), "config profiles by local order: pad P1, pad P3, keyboard A (%s)" % str(profiles))
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 30:
		d.step()
	check(d.tick == 30 and d.fighters.size() == 3, "a local match with players in slots 0, 2 and 3 runs")
	remove_child(d)
	d.free()
	# Online 2 local vs 2 local, seen from the machine owning slots 2 and 3:
	# the pause menu reads their Pause keys through profiles 0 / 1.
	var o := MatchConfig.from_defaults(MatchConfig.Mode.ONLINE)
	for slot in 4:
		var p := PlayerSlotConfig.new()
		p.slot = slot
		p.team = slot / 2
		p.owner_peer = 1 if slot < 2 else 2
		p.device_kind = Bindings.Kind.PAD
		o.players.append(p)
	o.localize_for_peer(2)
	check(o.binding_profile(2) == 0 and o.binding_profile(3) == 1, "the guest's slots 2 / 3 use profiles 0 / 1")
	var od := MatchDirector.new()
	od.auto_step = false
	od.source_factory = func(_p: PlayerSlotConfig) -> InputSource: return ScriptedInput.new()
	add_child(od)
	var pm := PauseMenu.new()
	add_child(pm)
	pm.setup(od)
	od.setup(o)
	var held := pm._sample_pause_buttons()
	check(held.keys() == [2, 3], "pause menu samples the Pause binding of local slots 2 and 3 without an error")
	for n: Node in [pm, od]:
		remove_child(n)
		n.free()


## The CPU level rule sets every CPU that hasn't its own level; a CPU's own
## row overrides it and goes back to it when stepped onto the shared level.
func _test_model_cpu_levels() -> void:
	var top := Tuning.cpu.level_count() - 1
	var m := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	m.join(Bindings.Kind.PAD, 0)
	m.change_seat(1, LobbyModel.Row.SEAT_TYPE, 1)
	m.change_seat(2, LobbyModel.Row.SEAT_TYPE, 1)
	check(LobbyModel.Row.CPU_LEVEL_ALL in m.rule_rows(), "versus has the CPU level rule")
	check(m.slots[1].cpu_level == LobbyModel.LEVEL_ALL and m.slots[2].cpu_level == LobbyModel.LEVEL_ALL,
			"new CPUs follow it")
	m.cpu_level_all = 1
	check(m.change_rule(LobbyModel.Row.CPU_LEVEL_ALL, 1) and m.cpu_level_all == 2, "the rule steps")
	var cfg := m.build_config(1)
	check(cfg.players[1].cpu_level == 2 and cfg.players[2].cpu_level == 2, "every following CPU plays at it")
	m.change_seat(2, LobbyModel.Row.CPU_LEVEL, 1)
	check(m.slots[2].cpu_level == 3, "a CPU's own row overrides it from the shared level")
	m.change_rule(LobbyModel.Row.CPU_LEVEL_ALL, 1)
	cfg = m.build_config(1)
	check(cfg.players[1].cpu_level == 3 and m.slots[2].cpu_level == 3 and cfg.players[2].cpu_level == 3,
			"changing the rule moves the followers, not the override")
	m.change_seat(2, LobbyModel.Row.CPU_LEVEL, 1)
	m.change_seat(2, LobbyModel.Row.CPU_LEVEL, -1)
	check(m.slots[2].cpu_level == LobbyModel.LEVEL_ALL, "stepping onto the shared level follows it again")
	for i in top + 2:
		m.change_rule(LobbyModel.Row.CPU_LEVEL_ALL, 1)
	check(m.cpu_level_all == top, "the rule clamps at the top")
	var copy := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	m.change_seat(1, LobbyModel.Row.CPU_LEVEL, -1)
	check(copy.apply_dict(m.to_dict()) and copy.cpu_level_all == top and copy.slots[2].cpu_level == LobbyModel.LEVEL_ALL
			and copy.slots[1].cpu_level == top - 1 and copy.to_dict() == m.to_dict(), "the wire form keeps rule and overrides")

	var co := LobbyModel.new(MatchConfig.Mode.COOP)
	co.join(Bindings.Kind.KEYBOARD, -1)
	co.coop_ally = true
	co.cpu_level_all = 0
	co.change_rule(LobbyModel.Row.ALLY_LEVEL, 1)
	var cc := co.build_config(1)
	check(LobbyModel.Row.CPU_LEVEL_ALL in co.rule_rows() and cc.coop.enemy_level == 0 and cc.coop.ally_level == 1
			and cc.players[cc.players.size() - 1].cpu_level == 1, "co-op: enemies follow the rule, the ally overrides it")


## Back from a match (Change Setup) the lobby seats the same CPUs and,
## with_players, the same players (pads only while connected), un-readied.
func _test_model_seat_memory() -> void:
	var saved := [LobbyModel._memory, LobbyModel._coop_memory, LobbyModel._memory_level_all]
	var m := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	m.join(Bindings.Kind.PAD, 5)
	m.join(Bindings.Kind.KEYBOARD, -1)
	m.change_seat(2, LobbyModel.Row.SEAT_TYPE, 1)
	m.change_seat(2, LobbyModel.Row.CPU_LEVEL, -1)
	m.change_seat(3, LobbyModel.Row.SEAT_TYPE, 1)
	m.change_rule(LobbyModel.Row.CPU_LEVEL_ALL, 1)
	m.command(0, LobbyModel.Cmd.CONFIRM)
	m.remember()

	var plain := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	plain.restore()
	check(plain.nobody_joined() and plain.slots[2].type == LobbyModel.SlotType.CPU
			and plain.slots[3].type == LobbyModel.SlotType.CPU, "a plain visit brings the CPU seats back, no players")
	check(plain.slots[2].cpu_level == m.slots[2].cpu_level and plain.slots[3].cpu_level == LobbyModel.LEVEL_ALL
			and plain.cpu_level_all == m.cpu_level_all, "with their levels and the CPU level rule")

	var back := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	back.restore(true, PackedInt32Array([5]))
	check(back.slots[0].state == LobbyModel.SlotState.JOINED and back.slots[0].device_id == 5
			and back.slots[1].state == LobbyModel.SlotState.JOINED and back.slots[1].device_kind == Bindings.Kind.KEYBOARD,
			"with_players: the pad and keyboard players are seated again, un-readied")
	check(back.slots[0].join_order < back.slots[1].join_order and back.build_config(1).players.size() == 4,
			"in their join order, ready to build the same match")
	var unplugged := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	unplugged.restore(true, PackedInt32Array())
	check(unplugged.slots[0].state == LobbyModel.SlotState.EMPTY and unplugged.slots[1].state == LobbyModel.SlotState.JOINED,
			"a pad that isn't connected any more leaves its slot open")

	# Two keyboard players (second keyboard on), then the setting turned off:
	# only the first comes back (one keyboard layout).
	var kb2_saved := Bindings.second_keyboard
	Bindings.set_second_keyboard(true)
	var two := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	two.join(Bindings.Kind.KEYBOARD, -1)
	two.join(Bindings.Kind.KEYBOARD, -1)
	two.remember()
	Bindings.set_second_keyboard(false)
	var one := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	one.restore(true, PackedInt32Array())
	check(one.joined_humans() == 1 and one.slots[0].device_kind == Bindings.Kind.KEYBOARD,
			"second keyboard off: seat memory brings back one keyboard player, not two")
	Bindings.set_second_keyboard(true)
	var both := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	both.restore(true, PackedInt32Array())
	check(both.joined_humans() == 2, "second keyboard on: both come back")
	Bindings.set_second_keyboard(kb2_saved)

	var co := LobbyModel.new(MatchConfig.Mode.COOP)
	co.join(Bindings.Kind.PAD, 5)
	co.join(Bindings.Kind.PAD, 6)
	co.remember()
	var co_back := LobbyModel.new(MatchConfig.Mode.COOP)
	co_back.restore(true, PackedInt32Array([5, 6]))
	check(co_back.joined_humans() == 2 and co_back.cpu_slot() < 0, "co-op: the players come back too")
	LobbyModel._memory = saved[0]
	LobbyModel._coop_memory = saved[1]
	LobbyModel._memory_level_all = saved[2]


func _test_model_carry_coop() -> void:
	var local := LobbyModel.new(MatchConfig.Mode.COOP)
	local.join(Bindings.Kind.KEYBOARD, -1)
	local.coop_structure = CoopConfig.Structure.WAVES
	local.coop_waves = 2
	local.coop_enemy_count = 7
	local.coop_enemy_level = 1
	local.coop_roster = 1
	local.coop_ally = true
	local.coop_ally_level = 2
	local.friendly_fire = true
	var room := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	room.carry_rules_from(local)
	check(room.online and room.is_coop() and room.slots.size() == mini(Tuning.net.max_humans, Tuning.net.max_fighters)
			and room.nobody_joined(), "opening a room from local co-op gives an online co-op lobby")
	var a := local.build_config(4)
	var b := room.build_config(4)
	check(a.coop.to_dict() == b.coop.to_dict() and a.friendly_fire == b.friendly_fire
			and a.round_time_seconds == b.round_time_seconds, "the room keeps the run setup")
	var versus := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	var room2 := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	room2.carry_rules_from(versus)
	check(room2.mode == MatchConfig.Mode.ONLINE, "opening a room from local versus gives online versus")


## Co-op Enemy specials / Enemy health rules: co-op only, stepping and
## clamping, into the CoopConfig, the wire form, the memory and a new room.
func _test_model_enemy_rules() -> void:
	const R := LobbyModel.Row
	var vs := LobbyModel.new(MatchConfig.Mode.LOCAL_VERSUS)
	check(not R.ENEMY_SPECIALS in vs.rule_rows() and not vs.change_rule(R.ENEMY_HEALTH, -1), "versus has no enemy rules")
	var m := LobbyModel.new(MatchConfig.Mode.COOP)
	m.join(Bindings.Kind.PAD, 5)
	check(R.ENEMY_SPECIALS in m.rule_rows() and R.ENEMY_HEALTH in m.rule_rows(), "co-op lists enemy specials and health")
	check(m.coop_enemy_specials == Tuning.coop.default_enemy_specials
			and m.coop_enemy_health == Tuning.coop.default_enemy_health_percent, "defaults from Tuning.coop")
	var step := Tuning.coop.enemy_health_step_percent
	m.coop_enemy_health = CoopConfig.FULL_HEALTH_PERCENT - step
	m.change_rule(R.ENEMY_HEALTH, 1)
	check(m.coop_enemy_health == CoopConfig.FULL_HEALTH_PERCENT, "right steps health up")
	m.change_rule(R.ENEMY_HEALTH, 1)
	check(m.coop_enemy_health == CoopConfig.FULL_HEALTH_PERCENT, "health can't go past 100%")
	m.change_rule(R.ENEMY_HEALTH, -1)
	check(m.coop_enemy_health == CoopConfig.FULL_HEALTH_PERCENT - step, "left steps health down")
	for i in 20:
		m.change_rule(R.ENEMY_HEALTH, -1)
	check(m.coop_enemy_health == 0, "down to 0%, no further")
	m.change_rule(R.ENEMY_HEALTH, 1)
	m.change_rule(R.ENEMY_HEALTH, 1)
	m.change_rule(R.ENEMY_SPECIALS, 1)
	check(not m.coop_enemy_specials, "the specials row toggles")
	var cfg := m.build_config(3)
	check(cfg.coop.enemy_health_percent == 2 * step and not cfg.coop.enemy_specials, "both reach the CoopConfig")
	var copy := LobbyModel.new(MatchConfig.Mode.COOP)
	check(copy.apply_dict(m.to_dict()) and copy.coop_enemy_health == 2 * step and not copy.coop_enemy_specials,
			"both go over the wire")
	var bad := m.to_dict()
	bad["ehealth"] = 400
	check(copy.apply_dict(bad) and copy.coop_enemy_health == CoopConfig.FULL_HEALTH_PERCENT, "wire health is clamped")
	var room := LobbyModel.new(MatchConfig.Mode.ONLINE, true)
	room.carry_rules_from(m)
	check(room.coop_enemy_health == 2 * step and not room.coop_enemy_specials, "a new room keeps them")
	var saved := [LobbyModel._coop_memory, LobbyModel._memory_level_all]
	m.remember()
	var back := LobbyModel.new(MatchConfig.Mode.COOP)
	back.restore()
	check(back.coop_enemy_health == 2 * step and not back.coop_enemy_specials, "remembered for the next visit")
	LobbyModel._coop_memory = saved[0]
	LobbyModel._memory_level_all = saved[1]


# --- rooms over loopback ---------------------------------------------------------

func _pump(sessions: Array, rooms: Array, frames: int = 1) -> void:
	for i in frames:
		_net.advance_frame()
		for s: Session in sessions:
			s.update()
		for r: OnlineRoom in rooms:
			r.tick()


func _test_rooms() -> void:
	_net = LoopbackNetwork.new(3)
	var ht := _net.create_host()
	var gt := _net.create_client()
	var hs := Session.create_host(ht, "Host")
	var gs := Session.create_guest(gt, "Guest")
	_net.connect_client(gt, ht)
	for s in [hs, gs]:
		s.clock = _net.now_ms
	var host := OnlineRoom.new(hs)
	var guest := OnlineRoom.new(gs)
	var all_s := [hs, gs]
	var all_r := [host, guest]
	for i in MAX_PUMP:
		_pump(all_s, all_r)
		if gs.state == Session.State.CONNECTED:
			break
	_pump(all_s, all_r, 5)
	check(guest.welcomed and guest.model.online and guest.model.slots.size() == Tuning.net.max_fighters,
			"guest mirrors the host's lobby")

	host.join_local(Bindings.Kind.PAD, 0)
	guest.join_local(Bindings.Kind.KEYBOARD, -1)
	_pump(all_s, all_r, 10)
	check(host.my_slots() == ([0] as Array[int]) and host.local_devices.get(0) == [Bindings.Kind.PAD, 0], "host joined slot 0 with pad 0")
	check(guest.my_slots() == ([1] as Array[int]) and guest.local_devices.get(1) == [Bindings.Kind.KEYBOARD, -1],
			"guest got slot 1 and keeps its keyboard locally")
	check(host.model.slots[1].display_name == "Guest" and guest.model.slots[0].display_name == "Host", "names in both lobbies")
	# Couch + online: a second local device takes a second slot, then leaves.
	guest.join_local(Bindings.Kind.PAD, 3)
	guest.join_local(Bindings.Kind.PAD, 3)
	_pump(all_s, all_r, 10)
	check(host.model.slots_of(2) == ([1, 2] as Array[int]) and guest.local_devices.get(2) == [Bindings.Kind.PAD, 3]
			and guest.slot_of_device(Bindings.Kind.PAD, 3) == 2, "a guest's second device gets its own slot (once)")
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 2, "cmd": LobbyModel.Cmd.BACK})
	_pump(all_s, all_r, 10)
	check(host.model.slots_of(2) == ([1] as Array[int]) and not guest.local_devices.has(2)
			and guest.local_devices.get(1) == [Bindings.Kind.KEYBOARD, -1], "the second local player leaves; the first keeps its device")

	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.CONFIRM})
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 0, "cmd": LobbyModel.Cmd.CONFIRM})
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.BACK})
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.DOWN})
	_pump(all_s, all_r, 10)
	check(host.model.slots[1].state == LobbyModel.SlotState.JOINED and guest.model.slots[1].state == LobbyModel.SlotState.JOINED,
			"guest's ready / un-ready applied by the host and mirrored back")
	check(host.model.slots[0].state == LobbyModel.SlotState.JOINED, "guest can't steer the host's slot")
	check(host.model.slots[1].cursor == LobbyModel.Row.COLOR, "guest cursor goes from its fighter to its colour row")
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.DOWN})
	_pump(all_s, all_r, 10)
	check(host.model.slots[1].cursor == LobbyModel.Row.TEAM, "then its team row")
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.DOWN})
	_pump(all_s, all_r, 10)
	check(host.model.slots[1].cursor == LobbyModel.Row.CHARACTER, "and wraps there: the cursor stays on the player's own rows")
	var rounds_before := host.model.rounds_to_win
	guest.request({"op": OnlineRoom.OP_RULE, "row": LobbyModel.Row.ROUNDS, "dir": 1})
	guest.request({"op": OnlineRoom.OP_RULE, "row": LobbyModel.Row.MODE, "dir": 1})
	guest.request({"op": OnlineRoom.OP_SEAT, "slot": 3, "row": LobbyModel.Row.SEAT_TYPE, "dir": 1})
	_pump(all_s, all_r, 10)
	check(host.model.rounds_to_win == rounds_before and host.model.mode == MatchConfig.Mode.ONLINE
			and host.model.slots[3].type == LobbyModel.SlotType.HUMAN, "a guest can't change the rules, the mode or a seat")
	host.request({"op": OnlineRoom.OP_SEAT, "slot": 3, "row": LobbyModel.Row.SEAT_TYPE, "dir": 1})
	_pump(all_s, all_r, 10)
	check(guest.model.slots[3].type == LobbyModel.SlotType.CPU, "the host seats a CPU; guests see it")
	host.request({"op": OnlineRoom.OP_SEAT, "slot": 3, "row": LobbyModel.Row.SEAT_TYPE, "dir": 1})
	host.request({"op": OnlineRoom.OP_RULE, "row": "x", "dir": 1})
	host.request({"op": OnlineRoom.OP_SEAT, "slot": 99, "row": LobbyModel.Row.SEAT_TYPE, "dir": 1})
	_pump(all_s, all_r, 10)
	check(guest.model.slots[3].type == LobbyModel.SlotType.HUMAN, "and takes it out again (junk requests ignored)")
	host.model.lock_teams = true
	host.model.fix_cursors()
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.DOWN})
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.DOWN})
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.RIGHT})
	_pump(all_s, all_r, 10)
	check(host.model.slots[1].cursor == LobbyModel.Row.CHARACTER and host.model.slots[1].team == LobbyModel.TEAM_FFA,
			"locked teams: the guest can't reach its team row")
	host.model.lock_teams = false
	host.publish()

	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.CONFIRM})
	_pump(all_s, all_r, 10)
	host.request({"op": OnlineRoom.OP_RULE, "row": LobbyModel.Row.TIMER, "dir": 1})
	_pump(all_s, all_r, 10)
	check(guest.model.slots[1].state == LobbyModel.SlotState.JOINED and guest.model.time_index == host.model.time_index,
			"host rule change reaches the guest and un-readies it")

	var started: Array = [[], []]
	host.match_starting.connect(func(c: MatchConfig) -> void: started[0].append(c))
	guest.match_starting.connect(func(c: MatchConfig) -> void: started[1].append(c))
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.CONFIRM})
	host.request({"op": OnlineRoom.OP_CMD, "slot": 0, "cmd": LobbyModel.Cmd.CONFIRM})
	_pump(all_s, all_r, 10)
	check(host.countdown > 0 and guest.countdown > 0 and absi(host.countdown - guest.countdown) <= 10,
			"countdown runs on host and guest")
	check(not hs.accepting_joins or host.phase == OnlineRoom.Phase.LOBBY, "joins open while in the lobby")
	_pump(all_s, all_r, Tuning.net.lobby_countdown_frames + 10)
	check(started[0].is_empty() and started[1].is_empty() and host.phase == OnlineRoom.Phase.LOBBY,
			"the countdown doesn't start the match by itself")
	check(host.model.stage_pick_open() and guest.model.stage_pick_open() and host.countdown == OnlineRoom.NO_COUNTDOWN,
			"the countdown opens the stage picker on both peers")
	var cursor := host.model.stage_index
	guest.request({"op": OnlineRoom.OP_STAGE, "stage": posmod(cursor + 1, ArenaCatalog.choice_count())})
	guest.request({"op": OnlineRoom.OP_STAGE, "go": true})
	_pump(all_s, all_r, 10)
	check(host.model.stage_index == cursor and started[0].is_empty(), "a guest can't move the cursor or start")
	var before_join := host.model.slots.map(func(s: LobbyModel.Slot) -> int: return s.state)
	guest.join_local(Bindings.Kind.PAD, 7)
	_pump(all_s, all_r, 10)
	check(host.model.slots.map(func(s: LobbyModel.Slot) -> int: return s.state) == before_join
			and host.model.stage_pick_open(), "no joining while the stage picker is up")
	host.request({"op": OnlineRoom.OP_STAGE, "stage": ArenaCatalog.IDS.find(ArenaCatalog.GREAT_WALL)})
	_pump(all_s, all_r, 10)
	check(guest.model.stage_index == ArenaCatalog.IDS.find(ArenaCatalog.GREAT_WALL),
			"the host's cursor reaches the guest")
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.BACK})
	_pump(all_s, all_r, 10)
	check(not host.model.stage_pick_open() and not guest.model.stage_pick_open() and host.countdown == OnlineRoom.NO_COUNTDOWN,
			"a guest un-readying closes the picker everywhere")
	guest.request({"op": OnlineRoom.OP_CMD, "slot": 1, "cmd": LobbyModel.Cmd.CONFIRM})
	_pump(all_s, all_r, Tuning.net.lobby_countdown_frames + 10)
	check(host.model.stage_pick_open(), "ready again: countdown, then the picker again")
	host.request({"op": OnlineRoom.OP_STAGE, "go": true})
	_pump(all_s, all_r, 10)
	check(started[0].size() == 1 and started[1].size() == 1, "the host's go starts the match on both peers")
	if started[0].size() == 1 and started[1].size() == 1:
		var hc: MatchConfig = started[0][0]
		var gc: MatchConfig = started[1][0]
		check(hc.rng_seed == gc.rng_seed and hc.players.size() == 2 and gc.players[1].owner_peer == 2,
				"both peers got the same match (seed, owners)")
		check(hc.arena_id == ArenaCatalog.GREAT_WALL and gc.arena_id == ArenaCatalog.GREAT_WALL,
				"both play on the stage the host picked")
		check(gc.players[1].device_kind == Bindings.Kind.KEYBOARD and hc.players[0].device_id == 0,
				"each peer filled in its own device")
		var a := hc.to_dict()
		var b := gc.to_dict()
		for d: Dictionary in [a, b]:
			for p: Dictionary in d["players"]:
				p["device_kind"] = 0
				p["device_id"] = -1
		check(a == b, "configs equal apart from local devices")
	check(host.phase == OnlineRoom.Phase.MATCH and guest.phase == OnlineRoom.Phase.MATCH and not hs.accepting_joins,
			"room in match phase, joins closed")

	# Results: rematch needs both votes.
	host.match_finished()
	guest.match_finished()
	_pump(all_s, all_r, 5)
	host.request({"op": OnlineRoom.OP_REMATCH, "on": true})
	_pump(all_s, all_r, 5)
	check(started[0].size() == 1 and guest.rematch_votes == ([1] as Array[int]), "one vote: no rematch yet, guest sees it")
	guest.request({"op": OnlineRoom.OP_REMATCH, "on": true})
	_pump(all_s, all_r, 10)
	check(started[0].size() == 2 and started[1].size() == 2, "both votes: rematch starts everywhere")

	host.match_finished()
	guest.match_finished()
	guest.request({"op": OnlineRoom.OP_TO_LOBBY})
	_pump(all_s, all_r, 5)
	check(host.phase == OnlineRoom.Phase.RESULTS, "only the host can go back to the lobby")
	host.request({"op": OnlineRoom.OP_TO_LOBBY})
	_pump(all_s, all_r, 5)
	check(guest.phase == OnlineRoom.Phase.LOBBY and hs.accepting_joins
			and host.model.slots[1].state == LobbyModel.SlotState.JOINED, "back to the lobby: everyone un-readied")

	gs.close()
	_pump([hs], [host], 10)
	check(host.model.slots[1].state == LobbyModel.SlotState.EMPTY and host.departed.has(2),
			"a guest leaving frees its slot")
	host.detach()
	guest.detach()
	hs.close()


# --- scene ----------------------------------------------------------------------

func _test_scene_hosting() -> void:
	_net = LoopbackNetwork.new(4)
	Net.auto_pump = false
	var ht := _net.create_host()
	Net.start_host(ht)
	var gt := _net.create_client()
	var gs := Session.create_guest(gt, "Rival", {"content_hash": ContentHash.compute()})
	var guest := OnlineRoom.new(gs)
	_net.connect_client(gt, ht)
	var lobby := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	lobby.auto_start = false
	add_child(lobby)
	for i in MAX_PUMP:
		_net.advance_frame()
		Net.update()
		gs.update()
		if gs.state == Session.State.CONNECTED:
			break
	check(gs.state == Session.State.CONNECTED, "guest gets into the hosted room")
	check(lobby.is_online() and lobby.model == Net.room.model, "lobby scene draws the room's model")
	lobby.join(Bindings.Kind.PAD, 0)
	guest.join_local(Bindings.Kind.PAD, 0)
	for i in 10:
		_net.advance_frame()
		Net.update()
		gs.update()
	await get_tree().process_frame
	var header: Label = lobby._ui[1]["header"]
	var device: Label = lobby._ui[1]["device"]
	check(header.text == "RIVAL" and device.text.begins_with("Online"), "remote slot shows the guest's name and Online")
	check(lobby._room_label.text.begins_with("Hosting"), "top bar says Hosting")
	var time_before := Net.room.model.time_index
	lobby.change_rule(LobbyModel.Row.TIMER, 1)
	for i in 5:
		_net.advance_frame()
		Net.update()
		gs.update()
	check(guest.model.time_index == Net.room.model.time_index and Net.room.model.time_index != time_before,
			"host's rule change in the scene reaches the guest")
	lobby.close_room()
	check(not lobby.is_online() and lobby.model != null and not Net.is_online(), "Close room returns to the local lobby")
	lobby.queue_free()
	guest.detach()
	gs.close()
	Net.leave()
	Net.auto_pump = true
	await get_tree().process_frame
