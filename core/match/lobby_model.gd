class_name LobbyModel
extends RefCounted
## The lobby's data and rules (docs/SPEC_online.md §10.2), without UI or input
## devices: slots, the per-player rows, the shared match / co-op rules, the
## start condition, and the MatchConfig they build. Three kinds of rows:
##   a player's own (`rows_for`: fighter, colour, team; `command` moves that
##   player's cursor over them), the shared rules (`rule_rows`, changed with
##   `change_rule`; the mode is Row.MODE) and the rows of another seat
##   (`seat_rows`, changed with `change_seat`: a CPU in an empty slot, its
##   fighter / level / team, the co-op ally). Rules and seats belong to
##   whoever runs the lobby: anyone offline, the host online.
## The Lobby screen drives one directly offline; online the host's OnlineRoom owns the real one and
## guests mirror it from `to_dict()` (apply_dict), sending their commands to
## the host instead of applying them.
##
## Modes: `mode` picks the slot layout (configure_for_mode):
##   LOCAL_VERSUS and ONLINE (versus over the network): Tuning.net.max_fighters
##   HUMAN slots (team versus, docs/SPEC_online.md §15 milestone 5; CPUs are
##   seated in empty slots); COOP min(max_humans, max_fighters)
##   optional HUMAN slots (docs/SPEC_coop_and_teams.md §9 rows).
## `change_rule(Row.MODE, dir)` switches between `modes()` (offline:
## LOCAL_VERSUS and COOP; online: ONLINE and COOP). A mode the lobby doesn't
## list (VERSUS_CPU, still built by tools and tests) opens as the first one.
##
## Team versus (LOCAL_VERSUS / ONLINE, `team_mode()`): every slot has a team,
## TEAM_FFA (its own team) or a named team (TEAM_NAMES: A, B); each player
## picks theirs on the TEAM row. The seat rows edit another slot: turn an
## empty slot into a CPU and back (SEAT_TYPE), set its team (SEAT_TEAM: CPUs,
## and online the players) and a CPU's fighter / level. LOCK_TEAMS (online)
## keeps guests off their TEAM row. A match needs every joined human ready, two fighters and two teams
## (`teams_ok`); build_config leaves empty slots out (slots keep their lobby
## index) and numbers the teams (`config_teams`).
##
## Stage select (`picking_stage`): once everyone is ready and the start
## countdown ran out, the lobby shows the stage picker (Lobby / StagePicker);
## `stage_index` is the picker's cursor (an ArenaCatalog choice: a stage or
## Random) and the match starts when the lobby's owner confirms it. It is
## open only while `all_ready()` (`stage_pick_open`); anyone un-readying,
## leaving or joining closes it (back to character select).
##
## Online: a slot's `owner_peer` is the peer that joined it (0 = free).
## A rule or seat change un-readies everyone (offline too).
## Online co-op (docs/SPEC_online.md §15 milestone 3) has
## min(Tuning.net.max_humans, max_fighters) optional HUMAN slots; the CPU
## ally takes one of the Tuning.net.max_fighters places (human_capacity), so
## it can't be switched on with every place taken. The ally is shown in, and
## edited through, the last empty slot (`ally_place`). Switching modes online
## packs the joined humans into the new layout's human slots in slot order
## (a peer whose slot no longer exists is left without one).
##
## CPU levels: `cpu_level_all` (the CPU_LEVEL_ALL rule) is the level of every
## CPU (seated CPUs, co-op enemies, the co-op ally) that keeps LEVEL_ALL;
## each one's own level row overrides it (`_step_level`: stepping from the
## shared level makes an override, stepping back onto it follows it again).
## `level_of` resolves a level for the MatchConfig.
##
## Story (Mode.STORY, offline only: SPEC_story §12): the lobby gathers a
## party of MIN_PARTY..max_humans, with no enemy rules and no stage picker;
## the screen then takes `party_run` / `party_devices` to the world map. With
## a party's run saved (`story_saved`) the tab opens on continuing it
## (`story_resume`, the STORY_RUN rule switches to a new run): one slot per
## player of that run with their fighter and colour locked, LEFT / RIGHT hops
## to another free one (`_claim`), and a CPU stands in for those nobody took.
##
## Memory (offline, `remember` / `restore`): the rules, picks and CPU seats
## of the last visit per mode come back on the next one; with
## `with_players` (back from a match: Change Setup) the joined players are
## seated again too, un-readied, on the same devices.

enum SlotType { HUMAN, CPU }
enum SlotState { EMPTY, JOINED, READY }
enum Cmd { UP, DOWN, LEFT, RIGHT, CONFIRM, BACK }
enum Row {
	CHARACTER, CPU_CHARACTER, CPU_LEVEL, ROUNDS, TIMER,
	COOP_STRUCTURE, ENEMY_COUNT, WAVES, ENEMY_LEVEL, ENEMY_ROSTER,
	ALLY, ALLY_LEVEL, ALLY_CHARACTER, FRIENDLY_FIRE, MODE,
	TEAM, SEAT, SEAT_TYPE, SEAT_TEAM, LOCK_TEAMS, COLOR, STAGE, CPU_LEVEL_ALL,
	ENEMY_SPECIALS, ENEMY_HEALTH, BOSS_STATS, STORY_RUN,
}  # SEAT and STAGE are unused (they keep the other rows' wire values; the
   # stage is picked on the stage picker, `set_stage`)

## What a command did (the screen plays sounds / punches panels for it).
const EV_NONE := &""
const EV_MOVE := &"move"
const EV_READY := &"ready"
const EV_UNREADY := &"unready"
const EV_LEAVE := &"leave"
const EV_JOIN := &"join"
## A lone ready player's CONFIRM seated a CPU opponent and un-readied them
## (`_seat_lone_opponent`).
const EV_SEAT := &"seat"

## Offline modes, in MODE row order.
const LOCAL_MODES: Array[MatchConfig.Mode] = [MatchConfig.Mode.LOCAL_VERSUS, MatchConfig.Mode.COOP,
	MatchConfig.Mode.STORY]
## Fewest players of a new story party (alone: the story screen's solo run).
const MIN_PARTY := 2
const ONLINE_MODES: Array[MatchConfig.Mode] = [MatchConfig.Mode.ONLINE, MatchConfig.Mode.COOP]
const MIN_ROUNDS := 1
const MAX_ROUNDS := 5
## Slot.team: its own team (free for all), or an index into TEAM_NAMES.
const TEAM_FFA := -1
const TEAM_NAMES: PackedStringArray = ["A", "B"]
## A CPU level that follows `cpu_level_all` (see the header).
const LEVEL_ALL := -1

## Settings/characters remembered across visits (offline; Change Setup).
static var _memory: Dictionary = {}
## Co-op run setup remembered across visits (separate from versus).
static var _coop_memory: Dictionary = {}
## The story party's picks and players.
static var _story_memory: Dictionary = {}
## The CPU level rule, remembered for both modes (-1: not set yet).
static var _memory_level_all: int = -1

class Slot:
	var type: int = SlotType.HUMAN
	var state: int = SlotState.EMPTY
	var device_kind: int = Bindings.Kind.PAD
	var device_id: int = -1
	var char_index: int = 0
	var cursor: int = Row.CHARACTER
	## Online: the peer that joined this slot (0 = free / offline).
	var owner_peer: int = 0
	var display_name: String = ""
	var join_order: int = 0
	## CPU slots: difficulty, an index into Tuning.cpu.level_names, or
	## LEVEL_ALL (the CPU level rule).
	var cpu_level: int = LEVEL_ALL
	## Team versus: TEAM_FFA or an index into TEAM_NAMES.
	var team: int = TEAM_FFA
	## Index into Tuning.colors.palette, or -1 until the player picks one
	## (resolved_colors gives it a free colour meanwhile). A remembered pick
	## on an empty or CPU slot waits for a player and reserves nothing.
	var color_index: int = -1

var mode: MatchConfig.Mode = MatchConfig.Mode.LOCAL_VERSUS
## Networked lobby (ONLINE modes, owner peers, host-only rules).
var online := false
var slots: Array[Slot] = []
var rounds_to_win: int = 2
var time_index: int = 0
var time_options: PackedInt32Array
## ArenaCatalog choice: an index into ArenaCatalog.IDS, or
## ArenaCatalog.random_choice(). Picked on the stage picker.
var stage_index: int = 0
## The stage picker is up (see the header; read it through stage_pick_open).
var picking_stage := false

# Story party (STORY mode only).
## The party's run in the suspend file, or null.
var story_saved: StoryRun
## Going on with story_saved (its players' slots) instead of a new run.
var story_resume := false
## What happened to a saved run that can't go on ("" = nothing; the screen
## shows it once).
var story_note := ""

# Co-op run setup (COOP mode only).
var coop_structure: int = Tuning.coop.default_structure
var coop_enemy_count: int = Tuning.coop.default_enemy_count
## 1..max_wave_count, or max_wave_count + 1 = endless.
var coop_waves: int = Tuning.coop.default_wave_count
## A level or LEVEL_ALL, like the ally's.
var coop_enemy_level: int = LEVEL_ALL
## 0 = random, else 1 + index into MenuHelpers.character_ids().
var coop_roster: int = 0
var coop_ally: bool = false
var coop_ally_level: int = LEVEL_ALL
var coop_ally_char: int = 0
var friendly_fire: bool = false
## Enemies may use supers (CoopConfig.enemy_specials).
var coop_enemy_specials: bool = Tuning.coop.default_enemy_specials
## Enemy max health, percent (CoopConfig.enemy_health_percent), in steps of
## Tuning.coop.enemy_health_step_percent.
var coop_enemy_health: int = Tuning.coop.default_enemy_health_percent
## Online team versus: guests can't change their team.
var lock_teams: bool = false
## Level of every CPU left on LEVEL_ALL (the CPU_LEVEL_ALL rule).
var cpu_level_all: int = Tuning.cpu.clamp_level(-1)
## Playable dragon generals' stat mode: true = Boss (full story-boss stats),
## false = Balanced (scaled to the main roster). Defaults to true offline,
## false online.
var boss_stats: bool = true
## Roster synced from the host online (empty offline -> MenuHelpers.character_ids()).
var _roster: Array[StringName] = []

var _join_counter := 0


func _init(p_mode: MatchConfig.Mode = MatchConfig.Mode.LOCAL_VERSUS, p_online := false) -> void:
	var rules: MatchTuning = Tuning.match_rules
	time_options = rules.round_time_options
	if time_options.is_empty():
		time_options = PackedInt32Array([rules.round_time_seconds])
	rounds_to_win = clampi(rules.rounds_to_win, MIN_ROUNDS, MAX_ROUNDS)
	time_index = maxi(time_options.find(rules.round_time_seconds), 0)
	online = p_online
	boss_stats = not online
	set_mode(p_mode if p_mode in modes() else modes()[0])


## Selectable character ids in this lobby: the host's synced list online
## (when set), else this machine's playable roster.
func roster() -> Array[StringName]:
	return _roster if not _roster.is_empty() else MenuHelpers.character_ids()


## Switch mode: rebuild the slot layout, keeping joined humans (and their
## picks) where the new layout still has a human slot.
func set_mode(m: MatchConfig.Mode) -> void:
	if m == MatchConfig.Mode.STORY:
		_load_story()
	mode = m
	_relayout()


## Build the mode's slots anew around who is there (see set_mode).
func _relayout() -> void:
	var old := slots.duplicate()
	configure_for_mode()
	# Offline players keep their slot number where the new layout has it.
	var keep_index := not online
	for i in old.size():
		if old[i].type == SlotType.HUMAN and old[i].state != SlotState.EMPTY \
				and (i >= slots.size() or slots[i].type != SlotType.HUMAN):
			keep_index = false
	if not keep_index:
		_pack_humans(old)
	else:
		for i in mini(old.size(), slots.size()):
			if old[i].type == SlotType.HUMAN and slots[i].type == SlotType.HUMAN:
				slots[i] = old[i]
				if slots[i].state == SlotState.READY:
					slots[i].state = SlotState.JOINED
			elif slots[i].type == SlotType.HUMAN or old[i].type == SlotType.HUMAN:
				slots[i].char_index = old[i].char_index
	if is_coop() and time_options.find(0) >= 0:
		time_index = time_options.find(0)  # co-op runs default to no time limit
	fix_cursors()


## Slot layout per mode.
func configure_for_mode() -> void:
	var types: Array[int] = []
	match mode:
		MatchConfig.Mode.COOP:
			for i in mini(Tuning.net.max_humans, Tuning.net.max_fighters):
				types.append(SlotType.HUMAN)
		MatchConfig.Mode.STORY:
			for i in story_saved.players.size() if story_resume else _party_places():
				types.append(SlotType.HUMAN)
		_:
			for i in Tuning.net.max_fighters:
				types.append(SlotType.HUMAN)
	slots.clear()
	for t in types:
		var s := Slot.new()
		s.type = t
		if t == SlotType.CPU:
			s.state = SlotState.READY
		slots.append(s)


## Joined humans keep their picks in the new layout's human slots, in slot
## order, un-readied; picks of empty slots carry over by index.
func _pack_humans(old: Array) -> void:
	var joined: Array = old.filter(func(s: Slot) -> bool:
		return s.type == SlotType.HUMAN and s.state != SlotState.EMPTY)
	for i in slots.size():
		if i < old.size():
			slots[i].char_index = old[i].char_index
		if slots[i].type != SlotType.HUMAN or joined.is_empty():
			continue
		slots[i] = joined.pop_front()
		if slots[i].state == SlotState.READY:
			slots[i].state = SlotState.JOINED


func modes() -> Array[MatchConfig.Mode]:
	return ONLINE_MODES if online else LOCAL_MODES


## Mode `m` has a human slot for everyone who joined (a switch to it drops
## nobody).
func mode_fits(m: MatchConfig.Mode) -> bool:
	var places := Tuning.net.max_fighters
	match m:
		MatchConfig.Mode.COOP:
			places = mini(Tuning.net.max_humans, Tuning.net.max_fighters)
		MatchConfig.Mode.STORY:
			places = _party_places()
	return joined_humans() <= places


static func mode_name(m: MatchConfig.Mode) -> String:
	match m:
		MatchConfig.Mode.COOP:
			return "Co-op"
		MatchConfig.Mode.STORY:
			return "Story"
	return "Versus"


func is_coop() -> bool:
	return mode == MatchConfig.Mode.COOP


func is_story() -> bool:
	return mode == MatchConfig.Mode.STORY


# --- story party ----------------------------------------------------------------

static func _party_places() -> int:
	return mini(mini(Tuning.net.max_humans, Tuning.net.max_fighters), StoryRun.MAX_PLAYERS)


## Read the party's saved run; continue it when everyone here fits in it. One
## that can't go on (quit mid-stage, another version) is left out, with a
## story_note; its file stays until a new run replaces it (looking at the tab
## deletes nothing).
func _load_story() -> void:
	var loaded := StorySave.load_run(true)
	story_saved = loaded["run"]
	story_note = ""
	if loaded["status"] in [StorySave.Status.OTHER_VERSION, StorySave.Status.BROKEN]:
		story_note = "The saved run is from another version: it can't go on"
	elif story_saved != null and story_saved.is_over():
		story_note = "The last run was quit mid-stage: it is lost"
		story_saved = null
	story_resume = story_saved != null and joined_humans() <= story_saved.players.size()


## Slot `i`'s fighter, an index into roster(): the player's pick, or the
## saved run's.
func fighter_index(i: int) -> int:
	if is_story() and story_resume:
		return maxi(roster().find(StringName(story_saved.players[i]["character"])), 0)
	return clampi(slots[i].char_index, 0, maxi(roster().size() - 1, 0))


## The player in slot `idx` takes the next fighter of the saved run nobody
## has, `dir` ways along.
func _claim(idx: int, dir: int) -> void:
	for k in range(1, slots.size()):
		var j := posmod(idx + dir * k, slots.size())
		if slots[j].state == SlotState.EMPTY:
			var before := _keyboard_layouts()
			_swap_slots(idx, j)
			if _keyboard_layouts() == before:
				return
			_swap_slots(idx, j)  # would hand someone other keys: not that one


func _swap_slots(a: int, b: int) -> void:
	var s := slots[a]
	slots[a] = slots[b]
	slots[b] = s


## Layout of each keyboard player here (Slot -> Bindings profile): it
## goes by their place among the players.
func _keyboard_layouts() -> Dictionary:
	var here := slots.filter(func(s: Slot) -> bool: return s.state != SlotState.EMPTY)
	var kinds := here.map(func(s: Slot) -> int: return s.device_kind)
	var out := {}
	for i in here.size():
		if kinds[i] == Bindings.Kind.KEYBOARD:
			out[here[i]] = Bindings.profile_for(kinds, i, Bindings.keyboard_layouts())
	return out


## The run this party sets off on: the saved one, or a new one from
## `run_seed` with a player per joined slot, in slot order.
func party_run(run_seed: int) -> StoryRun:
	if story_resume:
		return story_saved
	var ids := roster()
	var colors := resolved_colors()
	var characters: Array[StringName] = []
	var picks := PackedInt32Array()
	for i in slots.size():
		if slots[i].state != SlotState.EMPTY:
			characters.append(ids[fighter_index(i)])
			picks.append(colors[i])
	return StoryRun.create(run_seed, characters, false, picks)


## Game.story_devices for party_run(): who plays each of its players.
func party_devices() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in slots:
		if s.state != SlotState.EMPTY:
			out.append({"device_kind": s.device_kind, "device_id": s.device_id})
		elif story_resume:
			out.append({"cpu": true})
	return out


## Team versus: players pick teams and any slot can hold a CPU.
func team_mode() -> bool:
	return mode == MatchConfig.Mode.LOCAL_VERSUS or mode == MatchConfig.Mode.ONLINE


static func team_name(team: int) -> String:
	return "Team %s" % TEAM_NAMES[team] if team >= 0 and team < TEAM_NAMES.size() else "Free for all"


func coop_endless() -> bool:
	return coop_waves > Tuning.coop.max_wave_count


# --- slots ---------------------------------------------------------------------

func first_free_slot() -> int:
	if joined_humans() >= human_capacity():
		return -1
	for i in slots.size():
		if slots[i].type == SlotType.HUMAN and slots[i].state == SlotState.EMPTY:
			return i
	return -1


func joined_humans() -> int:
	var n := 0
	for s in slots:
		if s.type == SlotType.HUMAN and s.state != SlotState.EMPTY:
			n += 1
	return n


## Humans that can join: every HUMAN slot, minus the CPU ally's place
## online (Tuning.net.max_fighters fighters in all).
func human_capacity() -> int:
	var n := 0
	for s in slots:
		if s.type == SlotType.HUMAN:
			n += 1
	if online and is_coop() and coop_ally:
		n = mini(n, Tuning.net.max_fighters - 1)
	return n


func nobody_joined() -> bool:
	for s in slots:
		if s.type == SlotType.HUMAN and s.state != SlotState.EMPTY:
			return false
	return true


func cpu_slot() -> int:
	for i in slots.size():
		if slots[i].type == SlotType.CPU:
			return i
	return -1


## Joined human slots owned by `peer`, in slot order.
func slots_of(peer: int) -> Array[int]:
	var out: Array[int] = []
	for i in slots.size():
		var s := slots[i]
		if s.type == SlotType.HUMAN and s.state != SlotState.EMPTY and s.owner_peer == peer:
			out.append(i)
	return out


## Claim the next free HUMAN slot. Returns the slot or -1.
func join(kind: int, device: int, owner: int = 0, player_name: String = "") -> int:
	var idx := first_free_slot()
	if idx < 0:
		return -1
	var s := slots[idx]
	s.state = SlotState.JOINED
	s.device_kind = kind
	s.device_id = device if kind == Bindings.Kind.PAD else -1
	s.cursor = Row.CHARACTER
	s.owner_peer = owner
	s.display_name = player_name
	_join_counter += 1
	s.join_order = _join_counter
	picking_stage = false
	return idx


func leave(idx: int) -> void:
	if idx < 0 or idx >= slots.size() or slots[idx].type != SlotType.HUMAN:
		return
	var s := slots[idx]
	if s.state != SlotState.EMPTY:
		picking_stage = false  # back to character select
	s.state = SlotState.EMPTY
	s.device_id = -1
	s.owner_peer = 0
	s.display_name = ""
	s.color_index = -1


## Every slot owned by `peer` freed (a guest left the room).
func remove_peer(peer: int) -> void:
	for i in slots_of(peer):
		leave(i)


## Every ready human back to JOINED (online: a rule change, back to lobby).
func unready_all(except: int = -1) -> void:
	picking_stage = false
	for i in slots.size():
		var s := slots[i]
		if i != except and s.type == SlotType.HUMAN and s.state == SlotState.READY:
			s.state = SlotState.JOINED


## Apply a player's menu command to slot `idx`. Returns what happened (EV_*).
func command(idx: int, cmd: int) -> StringName:
	if idx < 0 or idx >= slots.size():
		return EV_NONE
	var s := slots[idx]
	match s.state:
		SlotState.READY:
			if cmd == Cmd.BACK:
				s.state = SlotState.JOINED
				picking_stage = false
				return EV_UNREADY
			if cmd == Cmd.CONFIRM and _seat_lone_opponent(idx):
				return EV_SEAT
		SlotState.JOINED:
			match cmd:
				Cmd.UP:
					_move_cursor(idx, -1)
					return EV_MOVE
				Cmd.DOWN:
					_move_cursor(idx, 1)
					return EV_MOVE
				Cmd.LEFT:
					_change_row(idx, -1)
					return EV_MOVE
				Cmd.RIGHT:
					_change_row(idx, 1)
					return EV_MOVE
				Cmd.CONFIRM:
					s.state = SlotState.READY
					return EV_READY
				Cmd.BACK:
					leave(idx)
					return EV_LEAVE
	return EV_NONE


## Rows of the player in slot `idx`, top to bottom: their fighter and
## colour, and their team in team versus (not for guests once the host
## locked the teams).
func rows_for(idx: int) -> Array[int]:
	var r: Array[int] = [Row.CHARACTER, Row.COLOR]
	if is_story() and story_resume:
		return [Row.CHARACTER]
	var guest := online and idx >= 0 and idx < slots.size() and slots[idx].owner_peer != Transport.HOST_PEER
	if team_mode() and not (guest and lock_teams):
		r.append(Row.TEAM)
	return r


## The shared rules this mode has, top to bottom (the mode itself, Row.MODE,
## is not listed: change_rule takes it whenever modes() has a choice).
## Co-op lists them grouped as the lobby's options pages show them: the run,
## the enemies, the ally.
func rule_rows() -> Array[int]:
	var r: Array[int] = []
	if is_story():
		if story_saved != null:
			r.append(Row.STORY_RUN)
		return r
	if is_coop():
		r.append_array([Row.COOP_STRUCTURE, Row.ENEMY_COUNT])
		if coop_structure == CoopConfig.Structure.WAVES:
			r.append(Row.WAVES)
		r.append_array([Row.TIMER, Row.FRIENDLY_FIRE, Row.BOSS_STATS])
		r.append_array([Row.CPU_LEVEL_ALL, Row.ENEMY_LEVEL, Row.ENEMY_ROSTER, Row.ENEMY_SPECIALS, Row.ENEMY_HEALTH])
		r.append(Row.ALLY)
		if coop_ally:
			r.append_array([Row.ALLY_CHARACTER, Row.ALLY_LEVEL])
		return r
	if team_mode() and online:
		r.append(Row.LOCK_TEAMS)
	r.append_array([Row.ROUNDS, Row.CPU_LEVEL_ALL, Row.TIMER, Row.BOSS_STATS])  # RULE_ROWS order (Lobby)
	return r


## Rows the lobby's owner can change on slot `idx`, top to bottom. Team
## versus: an empty slot can become a CPU (SEAT_TYPE), a CPU has its fighter,
## level and team, and online a joined player has their team. Co-op: the ally's place (ally_place) switches
## the ally on and off and picks its fighter and level.
func seat_rows(idx: int) -> Array[int]:
	var r: Array[int] = []
	if idx < 0 or idx >= slots.size():
		return r
	var s := slots[idx]
	if is_coop():
		if idx == ally_place():
			r.append(Row.ALLY)
			if coop_ally:
				r.append_array([Row.ALLY_CHARACTER, Row.ALLY_LEVEL])
	elif s.type == SlotType.CPU:
		if team_mode():
			r.append(Row.SEAT_TYPE)
		r.append_array([Row.CPU_CHARACTER, Row.CPU_LEVEL])
		if team_mode():
			r.append(Row.SEAT_TEAM)
	elif team_mode():
		if s.state == SlotState.EMPTY:
			r.append(Row.SEAT_TYPE)
		elif online:
			r.append(Row.SEAT_TEAM)
	return r


## Slots with seat rows, in slot order.
func seat_targets() -> Array[int]:
	var out: Array[int] = []
	for i in slots.size():
		if not seat_rows(i).is_empty():
			out.append(i)
	return out


## Co-op: the slot that stands for the CPU ally (the last empty one; -1 when
## every slot has a player, or outside co-op). The ally is switched on there.
func ally_place() -> int:
	if not is_coop():
		return -1
	for i in range(slots.size() - 1, -1, -1):
		if slots[i].type == SlotType.HUMAN and slots[i].state == SlotState.EMPTY:
			return i
	return -1


func _move_cursor(idx: int, dir: int) -> void:
	var r := rows_for(idx)
	var s := slots[idx]
	s.cursor = r[posmod(maxi(r.find(s.cursor), 0) + dir, r.size())]


## LEFT / RIGHT on the player's own row.
func _change_row(idx: int, dir: int) -> void:
	var s := slots[idx]
	if not s.cursor in rows_for(idx):
		s.cursor = Row.CHARACTER
	match s.cursor:
		Row.CHARACTER:
			if is_story() and story_resume:
				_claim(idx, dir)
			else:
				s.char_index = posmod(s.char_index + dir, maxi(roster().size(), 1))
		Row.COLOR:
			_step_color(idx, dir)
		Row.TEAM:
			s.team = _next_team(s.team, dir)
			# Teams decide who fights whom: online, the others confirm again.
			if online:
				unready_all(idx)


## Change a shared rule by `dir` steps (-1 / 1; Row.MODE takes any number of
## steps). Returns false when the mode doesn't have that row or the change
## isn't possible. Everyone has to confirm the new rules. A mode without a
## slot for every joined human (mode_fits) is skipped by a single step and
## refused as the target of a longer one.
func change_rule(row: int, dir: int) -> bool:
	if row == Row.MODE:
		var ms := modes()
		var at := maxi(ms.find(mode), 0)
		var to := posmod(at + dir, ms.size())
		while absi(dir) == 1 and to != at and not mode_fits(ms[to]):
			to = posmod(to + dir, ms.size())
		if to == at or not mode_fits(ms[to]):
			return false
		set_mode(ms[to])
		return true
	if not row in rule_rows():
		return false
	dir = signi(dir)
	var n := roster().size()
	match row:
		Row.LOCK_TEAMS:
			lock_teams = not lock_teams
		Row.ROUNDS:
			rounds_to_win = clampi(rounds_to_win + dir, MIN_ROUNDS, MAX_ROUNDS)
		Row.TIMER:
			time_index = posmod(time_index + dir, time_options.size())
		Row.COOP_STRUCTURE:
			coop_structure = posmod(coop_structure + dir, CoopConfig.Structure.size())
		Row.ENEMY_COUNT:
			coop_enemy_count = clampi(coop_enemy_count + dir, 1, Tuning.coop.max_enemy_count)
		Row.WAVES:
			coop_waves = posmod(coop_waves - 1 + dir, Tuning.coop.max_wave_count + 1) + 1
		Row.ENEMY_LEVEL:
			coop_enemy_level = _step_level(coop_enemy_level, dir)
		Row.ENEMY_ROSTER:
			coop_roster = posmod(coop_roster + dir, n + 1)
		Row.ALLY:
			if not _toggle_ally():
				return false
		Row.ALLY_LEVEL:
			coop_ally_level = _step_level(coop_ally_level, dir)
		Row.ALLY_CHARACTER:
			coop_ally_char = posmod(coop_ally_char + dir, maxi(n, 1))
		Row.FRIENDLY_FIRE:
			friendly_fire = not friendly_fire
		Row.ENEMY_SPECIALS:
			coop_enemy_specials = not coop_enemy_specials
		Row.ENEMY_HEALTH:
			coop_enemy_health = clampi(coop_enemy_health + dir * Tuning.coop.enemy_health_step_percent, 0,
					CoopConfig.FULL_HEALTH_PERCENT)
		Row.CPU_LEVEL_ALL:
			cpu_level_all = clampi(cpu_level_all + dir, 0, Tuning.cpu.level_count() - 1)
		Row.BOSS_STATS:
			boss_stats = not boss_stats
		Row.STORY_RUN:
			if not story_resume and joined_humans() > story_saved.players.size():
				return false  # more players than that run has
			story_resume = not story_resume
			_relayout()
	unready_all()
	fix_cursors()
	return true


## The level a CPU plays at: its own, or cpu_level_all for LEVEL_ALL.
func level_of(level: int) -> int:
	return cpu_level_all if level == LEVEL_ALL else Tuning.cpu.clamp_level(level)


## A CPU's level row stepped by `dir`: from the shared level to an override
## next to it, and back to LEVEL_ALL when it lands on the shared level.
func _step_level(level: int, dir: int) -> int:
	var to := clampi(level_of(level) + dir, 0, Tuning.cpu.level_count() - 1)
	return LEVEL_ALL if to == cpu_level_all else to


## A CPU's level from untrusted data: LEVEL_ALL or a valid level.
static func clamp_seat_level(level: int) -> int:
	return LEVEL_ALL if level < 0 else Tuning.cpu.clamp_level(level)


## Change one of slot `idx`'s seat rows by `dir` (-1 / 1). Returns false
## when the slot doesn't have that row or the change isn't possible.
func change_seat(idx: int, row: int, dir: int) -> bool:
	if not row in seat_rows(idx):
		return false
	dir = signi(dir)
	var s := slots[idx]
	var n := maxi(roster().size(), 1)
	match row:
		Row.SEAT_TYPE:
			_toggle_cpu_seat(idx)
		Row.SEAT_TEAM:
			s.team = _next_team(s.team, dir)
		Row.CPU_CHARACTER:
			s.char_index = posmod(s.char_index + dir, n)
		Row.CPU_LEVEL:
			s.cpu_level = _step_level(s.cpu_level, dir)
		Row.ALLY:
			if not _toggle_ally():
				return false
		Row.ALLY_CHARACTER:
			coop_ally_char = posmod(coop_ally_char + dir, n)
		Row.ALLY_LEVEL:
			coop_ally_level = _step_level(coop_ally_level, dir)
	unready_all()
	fix_cursors()
	return true


## Co-op ally on / off. Online it needs one of the max_fighters places.
func _toggle_ally() -> bool:
	if not coop_ally and online and joined_humans() >= Tuning.net.max_fighters:
		return false
	coop_ally = not coop_ally
	return true


## Palette index of every slot: its pick, else the first free colour from the
## slot's own default on. Picks are unique (_step_color), so slots only share
## a colour when the palette is smaller than the field.
func resolved_colors() -> PackedInt32Array:
	if is_story() and story_resume:
		var run_colors := PackedInt32Array()
		for p in story_saved.players:
			run_colors.append(int(p["color"]) if int(p["color"]) >= 0 else int(p["slot"]))
		return run_colors
	var taken := PackedInt32Array()
	for i in slots.size():
		if _picked_color(i) >= 0:
			taken.append(_picked_color(i))
	var out := PackedInt32Array()
	for i in slots.size():
		var c := _picked_color(i)
		if c < 0:
			c = _free_color(i, taken)
			taken.append(c)
		out.append(c)
	return out


## The colour player `i` picked, or -1 (no pick, or no player there).
func _picked_color(i: int) -> int:
	var s := slots[i]
	return s.color_index if s.type == SlotType.HUMAN and s.state != SlotState.EMPTY else -1


## Colour of the CPU ally: that of the last empty human slot (the place the
## lobby shows it in), or a free one when every slot has a player.
func ally_color() -> int:
	var colors := resolved_colors()
	for i in range(slots.size() - 1, -1, -1):
		if slots[i].type == SlotType.HUMAN and slots[i].state == SlotState.EMPTY:
			return colors[i]
	return _free_color(slots.size(), colors)


static func _free_color(start: int, taken: PackedInt32Array) -> int:
	var n := Tuning.colors.count()
	for k in n:
		var c := posmod(start + k, n)
		if not c in taken:
			return c
	return posmod(start, n)


## Next palette colour in direction `dir` that no other slot has picked.
func _step_color(idx: int, dir: int) -> void:
	var taken := PackedInt32Array()
	for i in slots.size():
		if i != idx and _picked_color(i) >= 0:
			taken.append(_picked_color(i))
	var n := Tuning.colors.count()
	var c := resolved_colors()[idx]
	for k in n:
		c = posmod(c + dir, n)
		if not c in taken:
			slots[idx].color_index = c
			for s in slots:  # a remembered pick waiting on a free slot
				if s != slots[idx] and s.color_index == c:
					s.color_index = -1
			return


static func _next_team(team: int, dir: int) -> int:
	return posmod(team + 1 + dir, TEAM_NAMES.size() + 1) - 1


## Local versus, slot `idx` the only fighter seated: the empty slot its
## CONFIRM seats a CPU opponent in (-1: none). Online a guest may be on the
## way, so the host seats CPUs only through the seat rows.
func lone_opponent_place(idx: int) -> int:
	if online or not team_mode() or idx < 0 or idx >= slots.size():
		return -1
	var free := -1
	for i in slots.size():
		if i == idx:
			continue
		if slots[i].state != SlotState.EMPTY:
			return -1
		if free < 0 and Row.SEAT_TYPE in seat_rows(i):
			free = i
	return free


## A lone ready player's CONFIRM: seat a CPU (lone_opponent_place) on
## another team than theirs. The player goes back to JOINED so nothing
## starts before they set the CPU up (the lobby puts their cursor on its
## seat rows; their next CONFIRM readies them).
func _seat_lone_opponent(idx: int) -> bool:
	var free := lone_opponent_place(idx)
	if free < 0:
		return false
	_toggle_cpu_seat(free)
	if slots[free].team != TEAM_FFA and slots[free].team == slots[idx].team:
		slots[free].team = TEAM_FFA
	slots[idx].state = SlotState.JOINED
	picking_stage = false
	return true


## SEAT_TYPE: an empty human slot becomes a ready CPU, a CPU slot an empty
## human one (joined humans are never replaced).
func _toggle_cpu_seat(idx: int) -> void:
	var s := slots[idx]
	if s.type == SlotType.CPU:
		s.type = SlotType.HUMAN
		s.state = SlotState.EMPTY
	elif s.state == SlotState.EMPTY:
		s.type = SlotType.CPU
		s.state = SlotState.READY
		s.owner_peer = 0
		s.display_name = ""
		s.device_id = -1


## A cursor on a row its player no longer has (a locked TEAM row, another
## mode's rows) goes back to the fighter row.
func fix_cursors() -> void:
	for i in slots.size():
		if not slots[i].cursor in rows_for(i):
			slots[i].cursor = Row.CHARACTER


## The match can start: one joined human, every joined one ready; versus
## also needs two fighters on two teams (teams_ok), a new story run MIN_PARTY
## players.
func all_ready() -> bool:
	if nobody_joined() or not slots.all(func(s: Slot) -> bool: return s.state != SlotState.JOINED):
		return false
	if is_story():
		return story_resume or joined_humans() >= MIN_PARTY
	return is_coop() or teams_ok()


## Versus: at least two fighters (humans + CPUs) on at least two teams.
func teams_ok() -> bool:
	var fighters := 0
	for s in slots:
		if s.state != SlotState.EMPTY:
			fighters += 1
	var teams := {}
	var ct := config_teams()
	for slot: int in ct:
		teams[ct[slot] if ct[slot] >= 0 else slot] = true  # -1 = own team
	return fighters >= 2 and teams.size() >= 2


## Versus: config team of every non-empty slot (slot -> team). Free-for-all
## slots are their own team; ids count up from 0 in slot order. With no
## named team at all every value is -1 (= own team, as a plain 1v1 config).
func config_teams() -> Dictionary:
	var out := {}
	var named := false
	for s in slots:
		named = named or (s.state != SlotState.EMPTY and s.team != TEAM_FFA)
	var ids := {}  # group key -> team id
	for i in slots.size():
		var s := slots[i]
		if s.state == SlotState.EMPTY:
			continue
		if not named:
			out[i] = -1
			continue
		var key := "t%d" % s.team if s.team != TEAM_FFA else "s%d" % i
		if not ids.has(key):
			ids[key] = ids.size()
		out[i] = ids[key]
	return out


# --- stage select ----------------------------------------------------------------

## The stage picker is showing (everyone still ready).
func stage_pick_open() -> bool:
	return picking_stage and all_ready()


## Everyone is ready (and the countdown ran out): show the stage picker.
func open_stage_pick() -> bool:
	if not all_ready() or is_story():  # the world map picks a story's stages
		return false
	picking_stage = true
	return true


## Back to character select: the picker closes and everyone un-readies.
func leave_stage_pick() -> void:
	unready_all()


## Close a picker whose players stopped being ready (a pad unplugged, a
## peer left) so it doesn't reopen without the countdown.
func sync_stage_pick() -> void:
	if picking_stage and not all_ready():
		picking_stage = false


## Move the picker's cursor to ArenaCatalog choice `choice`. Returns whether it moved.
func set_stage(choice: int) -> bool:
	if choice < 0 or choice >= ArenaCatalog.choice_count() or choice == stage_index:
		return false
	stage_index = choice
	return true


# --- config ----------------------------------------------------------------------

## The MatchConfig these settings describe (rng_seed = `seed_value`).
## Online slots carry owner_peer / display_name and input kind LOCAL (each
## peer localizes it, MatchConfig.localize_for_peer).
func build_config(seed_value: int) -> MatchConfig:
	if is_coop():
		return build_coop_config(seed_value)
	var cfg := MatchConfig.from_defaults(mode)
	cfg.rounds_to_win = rounds_to_win
	cfg.round_time_seconds = time_options[time_index]
	cfg.rng_seed = seed_value
	cfg.boss_stats = boss_stats
	cfg.arena_id = ArenaCatalog.resolve(stage_index, seed_value)
	var ids := roster()
	var teams := config_teams()
	var colors := resolved_colors()
	for i in slots.size():
		var s := slots[i]
		if s.state == SlotState.EMPTY:
			continue
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.team = teams[i]
		p.color_index = colors[i]
		p.character_id = ids[s.char_index] if s.char_index < ids.size() else ids[0]
		match s.type:
			SlotType.CPU:
				p.input_kind = PlayerSlotConfig.InputKind.CPU
				p.cpu_level = level_of(s.cpu_level)
			_:
				p.input_kind = PlayerSlotConfig.InputKind.LOCAL
				p.device_kind = s.device_kind
				p.device_id = s.device_id
				p.owner_peer = s.owner_peer
				p.display_name = s.display_name
		cfg.players.append(p)
	return cfg


## COOP: joined humans (in slot order, renumbered from 0) and the optional
## CPU ally on team 0; the run itself in cfg.coop.
func build_coop_config(seed_value: int) -> MatchConfig:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	cfg.round_time_seconds = time_options[time_index]
	cfg.rng_seed = seed_value
	cfg.friendly_fire = friendly_fire
	cfg.boss_stats = boss_stats
	cfg.arena_id = ArenaCatalog.resolve(stage_index, seed_value)
	var ids := roster()
	var colors := resolved_colors()
	for i in slots.size():
		var s := slots[i]
		if s.type != SlotType.HUMAN or s.state == SlotState.EMPTY:
			continue
		var p := PlayerSlotConfig.new()
		p.slot = cfg.players.size()
		p.team = 0
		p.color_index = colors[i]
		p.character_id = ids[clampi(s.char_index, 0, ids.size() - 1)]
		p.input_kind = PlayerSlotConfig.InputKind.LOCAL
		p.device_kind = s.device_kind
		p.device_id = s.device_id
		p.owner_peer = s.owner_peer
		p.display_name = s.display_name
		cfg.players.append(p)
	var c := CoopConfig.new()
	c.structure = coop_structure
	c.enemy_count = coop_enemy_count
	c.endless = coop_structure == CoopConfig.Structure.WAVES and coop_endless()
	if coop_structure == CoopConfig.Structure.WAVES and not c.endless:
		for i in coop_waves:
			c.waves.append(WaveConfig.new())  # count 0 = c.enemy_count
	c.enemy_level = level_of(coop_enemy_level)
	c.enemy_character = ids[coop_roster - 1] if coop_roster > 0 and coop_roster <= ids.size() else &""
	c.ally_enabled = coop_ally
	c.ally_level = level_of(coop_ally_level)
	c.ally_character = ids[clampi(coop_ally_char, 0, ids.size() - 1)]
	c.enemy_specials = coop_enemy_specials
	c.enemy_health_percent = coop_enemy_health
	if coop_ally:
		var a := PlayerSlotConfig.new()
		a.slot = cfg.players.size()
		a.team = 0
		a.color_index = ally_color()
		a.character_id = c.ally_character
		a.input_kind = PlayerSlotConfig.InputKind.CPU
		a.cpu_level = c.ally_level
		cfg.players.append(a)
	cfg.coop = c
	return cfg


## A new room takes a local lobby's rules: co-op stays co-op (with its run
## setup), any versus becomes online versus.
func carry_rules_from(local: LobbyModel) -> void:
	rounds_to_win = local.rounds_to_win
	stage_index = local.stage_index
	coop_structure = local.coop_structure
	coop_enemy_count = local.coop_enemy_count
	coop_waves = local.coop_waves
	coop_enemy_level = local.coop_enemy_level
	coop_roster = local.coop_roster
	coop_ally = local.coop_ally
	coop_ally_level = local.coop_ally_level
	coop_ally_char = local.coop_ally_char
	cpu_level_all = local.cpu_level_all
	friendly_fire = local.friendly_fire
	coop_enemy_specials = local.coop_enemy_specials
	coop_enemy_health = local.coop_enemy_health
	# Online rooms always start balanced by default even when opened from a
	# local lobby; offline copies keep the source's pick.
	if not online:
		boss_stats = local.boss_stats
	set_mode(MatchConfig.Mode.COOP if local.is_coop() and MatchConfig.Mode.COOP in modes() else MatchConfig.Mode.ONLINE)
	time_index = local.time_index


# --- wire form (host -> guests) ---------------------------------------------------

## Plain data for LOBBY_STATE (no device ids: they only mean something on
## the machine that owns the slot).
func to_dict() -> Dictionary:
	var ss: Array = []
	for s in slots:
		ss.append({"type": s.type, "state": s.state, "char": s.char_index, "cursor": s.cursor,
			"owner": s.owner_peer, "name": s.display_name, "order": s.join_order, "cpu_level": s.cpu_level,
			"team": s.team, "color": s.color_index})
	var rs: Array = []
	for id in roster():
		rs.append(String(id))
	return {
		"mode": mode, "online": online, "slots": ss, "rounds": rounds_to_win, "time": time_index, "stage": stage_index,
		"pick": picking_stage,
		"coop": [coop_structure, coop_enemy_count, coop_waves, coop_enemy_level, coop_roster,
			coop_ally, coop_ally_level, coop_ally_char],
		"ff": friendly_fire, "lock": lock_teams, "cpu_all": cpu_level_all,
		"especials": coop_enemy_specials, "ehealth": coop_enemy_health,
		"boss_stats": boss_stats, "roster": rs,
	}


## Mirror the host's to_dict(). Untrusted network data: wrong types are
## skipped, numbers clamped. Returns false if it isn't a lobby at all.
func apply_dict(d: Dictionary) -> bool:
	var ss: Variant = d.get("slots")
	var m: Variant = d.get("mode")
	if not ss is Array or not m is int or m < 0 or m > MatchConfig.Mode.COOP \
			or (ss as Array).size() > Tuning.net.max_fighters:
		return false
	mode = m
	online = d.get("online", online) == true
	var rs: Variant = d.get("roster")
	var max_roster := CharacterRegistry.all_ids().size()
	if rs is Array and not (rs as Array).is_empty() and (rs as Array).size() <= max_roster:
		var parsed: Array[StringName] = []
		for entry: Variant in rs:
			if (entry is String or entry is StringName) and String(entry).length() <= MatchConfig.MAX_ID_LENGTH:
				var cid := StringName(entry)
				if CharacterRegistry.is_known(cid) and not cid in parsed:
					parsed.append(cid)
		if not parsed.is_empty():
			_roster = parsed
	var n := maxi(roster().size(), 1)
	slots.clear()
	for sd: Variant in ss:
		var s := Slot.new()
		if sd is Dictionary:
			s.type = clampi(_int(sd, "type", s.type), 0, SlotType.size() - 1)
			s.state = clampi(_int(sd, "state", s.state), 0, SlotState.size() - 1)
			s.char_index = clampi(_int(sd, "char", 0), 0, n - 1)
			s.cursor = clampi(_int(sd, "cursor", Row.CHARACTER), 0, Row.size() - 1)
			s.owner_peer = clampi(_int(sd, "owner", 0), 0, Transport.MAX_PEER_ID)
			s.display_name = PlayerSlotConfig.sanitize_name(str(sd.get("name", "")))
			s.join_order = _int(sd, "order", 0)
			s.cpu_level = clamp_seat_level(_int(sd, "cpu_level", -1))
			s.team = clampi(_int(sd, "team", TEAM_FFA), TEAM_FFA, TEAM_NAMES.size() - 1)
			s.color_index = clampi(_int(sd, "color", -1), -1, Tuning.colors.count() - 1)
		s.device_id = -1
		slots.append(s)
	rounds_to_win = clampi(_int(d, "rounds", rounds_to_win), MIN_ROUNDS, MAX_ROUNDS)
	time_index = clampi(_int(d, "time", time_index), 0, time_options.size() - 1)
	stage_index = clampi(_int(d, "stage", stage_index), 0, ArenaCatalog.choice_count() - 1)
	var pick: Variant = d.get("pick", false)
	picking_stage = pick is bool and pick
	var c: Variant = d.get("coop")
	if c is Array and (c as Array).size() == 8:
		coop_structure = clampi(_int_at(c, 0, coop_structure), 0, CoopConfig.Structure.size() - 1)
		coop_enemy_count = clampi(_int_at(c, 1, coop_enemy_count), 1, Tuning.coop.max_enemy_count)
		coop_waves = clampi(_int_at(c, 2, coop_waves), 1, Tuning.coop.max_wave_count + 1)
		coop_enemy_level = clamp_seat_level(_int_at(c, 3, coop_enemy_level))
		coop_roster = clampi(_int_at(c, 4, coop_roster), 0, n)
		coop_ally = c[5] == true
		coop_ally_level = clamp_seat_level(_int_at(c, 6, coop_ally_level))
		coop_ally_char = clampi(_int_at(c, 7, coop_ally_char), 0, n - 1)
	friendly_fire = d.get("ff", friendly_fire) == true
	lock_teams = d.get("lock", lock_teams) == true
	cpu_level_all = Tuning.cpu.clamp_level(_int(d, "cpu_all", cpu_level_all))
	coop_enemy_specials = d.get("especials", coop_enemy_specials) == true
	coop_enemy_health = clampi(_int(d, "ehealth", coop_enemy_health), 0, CoopConfig.FULL_HEALTH_PERCENT)
	boss_stats = d.get("boss_stats", boss_stats) == true
	return true


static func _int(d: Dictionary, key: String, fallback: int) -> int:
	var v: Variant = d.get(key, fallback)
	return v if v is int else fallback


static func _int_at(a: Array, i: int, fallback: int) -> int:
	return a[i] if a[i] is int else fallback


# --- memory (offline, across visits) ---------------------------------------------

func remember() -> void:
	var chars: Array[int] = []
	var teams: Array[int] = []
	var colors: Array[int] = []
	var seats: Array[Dictionary] = []
	var order := slots.duplicate()
	if is_story() and not story_resume:
		# As party_run numbers its players, so each comes back to their fighter.
		order = slots.filter(func(s: Slot) -> bool: return s.state != SlotState.EMPTY)
		order.append_array(slots.filter(func(s: Slot) -> bool: return s.state == SlotState.EMPTY))
	for s: Slot in order:
		chars.append(s.char_index)
		teams.append(s.team)
		colors.append(s.color_index)
		seats.append({"cpu": s.type == SlotType.CPU, "level": s.cpu_level,
			"joined": s.type == SlotType.HUMAN and s.state != SlotState.EMPTY,
			"kind": s.device_kind, "device": s.device_id})
	_memory_level_all = cpu_level_all
	if is_story():
		_story_memory = {"chars": chars, "colors": colors, "seats": seats}
		return
	if is_coop():
		_coop_memory = {
			"chars": chars, "colors": colors, "time": time_options[time_index], "structure": coop_structure,
			"enemies": coop_enemy_count, "waves": coop_waves, "enemy_level": coop_enemy_level,
			"roster": coop_roster, "ally": coop_ally, "ally_level": coop_ally_level,
			"ally_char": coop_ally_char, "friendly_fire": friendly_fire, "stage": stage_index,
			"seats": seats, "enemy_specials": coop_enemy_specials, "enemy_health": coop_enemy_health,
			"boss_stats": boss_stats,
		}
		return
	_memory = {"rounds": rounds_to_win, "time": time_options[time_index], "chars": chars, "colors": colors,
		"teams": teams, "stage": stage_index, "seats": seats, "boss_stats": boss_stats}


## Bring back the last visit's setup (see the header). `with_players`: seat
## the joined players again (back from a match); a pad's player only when
## the pad is in `pads` (still connected).
func restore(with_players := false, pads: PackedInt32Array = PackedInt32Array()) -> void:
	if _memory_level_all >= 0:
		cpu_level_all = Tuning.cpu.clamp_level(_memory_level_all)
	var m := _story_memory if is_story() else (_coop_memory if is_coop() else _memory)
	if m.is_empty():
		return
	_restore_seats(m.get("seats", []), with_players, pads)
	var t := time_options.find(int(m.get("time", -999)))
	if t >= 0:
		time_index = t
	stage_index = clampi(int(m.get("stage", stage_index)), 0, ArenaCatalog.choice_count() - 1)
	var n := roster().size()
	var chars: Array = m.get("chars", [])
	for i in mini(chars.size(), slots.size()):
		slots[i].char_index = clampi(int(chars[i]), 0, n - 1)
	var colors: Array = m.get("colors", [])
	for i in mini(colors.size(), slots.size()):
		slots[i].color_index = clampi(int(colors[i]), -1, Tuning.colors.count() - 1)
	if is_story():
		return
	if m.has("boss_stats"):
		boss_stats = bool(m["boss_stats"])
	if not is_coop():
		var teams: Array = m.get("teams", [])
		for i in mini(teams.size(), slots.size()):
			slots[i].team = clampi(int(teams[i]), TEAM_FFA, TEAM_NAMES.size() - 1)
		rounds_to_win = clampi(int(m.get("rounds", rounds_to_win)), MIN_ROUNDS, MAX_ROUNDS)
		return
	coop_structure = clampi(int(m.get("structure", coop_structure)), 0, CoopConfig.Structure.size() - 1)
	coop_enemy_count = clampi(int(m.get("enemies", coop_enemy_count)), 1, Tuning.coop.max_enemy_count)
	coop_waves = clampi(int(m.get("waves", coop_waves)), 1, Tuning.coop.max_wave_count + 1)
	coop_enemy_level = clamp_seat_level(int(m.get("enemy_level", coop_enemy_level)))
	coop_roster = clampi(int(m.get("roster", coop_roster)), 0, n)
	coop_ally = bool(m.get("ally", coop_ally))
	coop_ally_level = clamp_seat_level(int(m.get("ally_level", coop_ally_level)))
	coop_ally_char = clampi(int(m.get("ally_char", coop_ally_char)), 0, n - 1)
	friendly_fire = bool(m.get("friendly_fire", friendly_fire))
	coop_enemy_specials = bool(m.get("enemy_specials", coop_enemy_specials))
	coop_enemy_health = clampi(int(m.get("enemy_health", coop_enemy_health)), 0, CoopConfig.FULL_HEALTH_PERCENT)


## CPU seats (and their levels) come back; joined players with
## `with_players`, un-readied, in their old slots and join order.
func _restore_seats(seats: Array, with_players: bool, pads: PackedInt32Array) -> void:
	var keyboards := 0
	var touches := 0
	for i in mini(seats.size(), slots.size()):
		var seat: Variant = seats[i]
		var s := slots[i]
		if not seat is Dictionary or s.type != SlotType.HUMAN or s.state != SlotState.EMPTY:
			continue
		s.cpu_level = clamp_seat_level(int(seat.get("level", LEVEL_ALL)))
		if seat.get("cpu", false) == true:
			if not is_coop():
				_toggle_cpu_seat(i)
			continue
		if not with_players or seat.get("joined", false) != true:
			continue
		var kind := int(seat.get("kind", Bindings.Kind.PAD))
		var device := int(seat.get("device", -1))
		if kind == Bindings.Kind.KEYBOARD:
			keyboards += 1
			if keyboards > Bindings.keyboard_layouts():
				continue
		elif kind == Bindings.Kind.TOUCH:
			touches += 1
			if touches > 1:
				continue  # one touch screen
		elif kind != Bindings.Kind.PAD or not device in pads:
			continue
		if joined_humans() >= human_capacity():
			break
		s.state = SlotState.JOINED
		s.device_kind = kind
		s.device_id = device if kind == Bindings.Kind.PAD else -1
		s.cursor = Row.CHARACTER
		_join_counter += 1
		s.join_order = _join_counter
	fix_cursors()
