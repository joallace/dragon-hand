class_name Lobby
extends Control
## Unified lobby (docs/SPEC_online.md §10.2), local and online: the game mode on
## tabs at the top, one card per slot, and the match rules on their own
## options screen. The data and rules live in a LobbyModel (`model`); this
## screen maps devices to commands and draws it.
##
## Input is read per *device* in _input (event.device), not through global
## ui_* actions, so two pads never steer the same card.
##
## Any device, joined or not (the lobby's owner: anyone offline, the host
## online):
##   LB / RB (Q / E, PageUp / PageDown): game mode, the tabs at the top.
##   Y (TAB): the options screen (`open_options`), in pages (`option_pages`,
##     LB / RB or Q / E or a click on a tab while it is open; co-op: Run,
##     Enemies, Ally, versus: Match, then Room): the mode's rules, one per
##     row (up/down row, left/right value), the room actions on Room (open an
##     online room, by room code where PlatformCaps.room_codes() and / or by
##     direct IP; copy what to share; close / leave the room), Done on every
##     page. While it is
##     open every device steers it and nobody can ready up (opening it
##     un-readies this machine's players); guests see the host's rules
##     read-only. B / Y closes it.
## Gamepad (unjoined): START or A joins the next free slot. B with nobody
##   joined -> main menu (leaving the room online).
## Gamepad (joined): the cursor stays in the player's own card: D-pad / left
##   stick up-down picks fighter / colour / team, left-right changes it;
##   A/START = ready; B = un-ready, then leave. Local versus, alone and
##   ready: A again seats a CPU opponent (LobbyModel.lone_opponent_place),
##   un-readies the player and puts their cursor on the CPU's fighter row
##   (`_focus_new_cpu`) to set it up; A there readies them (B: back to their
##   own card, not ready).
##   X (`cycle_seat`, the lobby's owner): the cursor hops to the next card
##   with seat rows (LobbyModel.seat_rows): an empty slot ("+ CPU": A or
##   left/right seats a CPU), a CPU (remove it, fighter, level, team), online
##   a player's team, in co-op the CPU ally's place. X again = next card,
##   after the last one (or B) back to the player's own card.
## Keyboard: ENTER joins a keyboard player into the next free slot; that
##   player's number on this machine picks the Bindings keyboard layout
##   (first = A/WASD, second = B/arrows+numpad). A second keyboard player
##   only with Bindings.second_keyboard (Controls settings, off by default):
##   otherwise the one keyboard player is layout A and ENTER is their LIGHT
##   (ready) instead of a join. Joined keyboard players
##   navigate with their layout's MOVE keys, ready with their LIGHT or JUMP key
##   (or ENTER once all slots are filled), hop to other seats with their HEAVY
##   key and back out with their PAUSE key (or ESC). While only one keyboard
##   player is joined, arrow keys also navigate.
## Mouse / touch: the tabs, the Options button, the options rows ("<" / ">"
##   and the action buttons) and the room bar's buttons; a tap on an empty
##   card seats a CPU there (again: removes it).
## Touch screen (Bindings.Kind.TOUCH, one player per screen): with nobody
##   on it, a tap on a free card joins it instead; the touch player taps a
##   row of their card (fighter, colour, team) or of a seat they manage
##   (CPU / ally fighter, level, team) to step it (left third back,
##   `touch_row_for`), and has Ready / Leave (ready and alone: Add CPU /
##   Cancel) under their card; TouchUi's Back sends ui_cancel =
##   `touch_back()`: the picker / options first, then un-ready, leave, the
##   menu.
##
## Room bar: "Local", or hosting by code "Opening room…", then "Room code:
##   XXXXXX", and any signaling problem; LAN / UPnP details only for direct
##   IP. Without online play (Net.online_available() false) the room bar and
##   the room actions are gone.
##
## Local: `model` is this screen's own; the tabs switch Versus / Co-op (see
##   LobbyModel; CPUs are seated in empty versus slots). After UiTheme
##   join_start_delay seconds of everyone ready the stage picker opens (see
##   Stage select); picking a stage starts the match.
## Online: `model` is Net.room.model. The host applies commands directly; a
##   guest's commands go to the host (OnlineRoom.request) and the screen
##   redraws on every state broadcast. The host's countdown
##   (Tuning.net.lobby_countdown_frames) opens the stage picker on every
##   peer; the host's pick starts the match.
## Stage select: once everyone is ready and the countdown ran out (online:
##   the host's), the StagePicker covers the lobby (LobbyModel.picking_stage).
##   Like the options screen every device of the lobby's owner steers it
##   (direction = cursor, A / ENTER / a click on the focused card = fight);
##   guests watch the host's cursor. B / ESC from anyone goes back to
##   character select: the owner un-readies everyone, a guest its own
##   players (a guest with none leaves the room). No joining while it is up.
## Story (offline): the party's lobby (LobbyModel "Story"): no rules, room or
##   stage picker; everyone ready -> the world map (StoryScreen) with
##   Game.story_run and Game.story_devices set. A saved party run is continued
##   unless the options' Run row says New: its fighters stand over the cards,
##   each player joins as one of them and left / right hops to another free
##   one.
## More than two slots (team versus, co-op) use compact cards. In co-op the
##   CPU ally is shown in the last empty slot (model.ally_place()).
## Couch + online: every local device joins its own slot (up to
##   Tuning.net.max_local_players_online), each sending its own request.

## Emitted with the finished config right before a local match starts.
signal match_requested(config: MatchConfig)

const Cmd := LobbyModel.Cmd
const Row := LobbyModel.Row
const SlotType := LobbyModel.SlotType
const SlotState := LobbyModel.SlotState
## Screen commands next to LobbyModel.Cmd (never sent to the model).
const CMD_SEAT := 100
const CMD_OPTIONS := 101
const CMD_MODE_PREV := 102
const CMD_MODE_NEXT := 103
## Every rule row (a control each on the options screen; a page lists its
## rows in LobbyModel.rule_rows() order).
const RULE_ROWS: Array[int] = [
	Row.LOCK_TEAMS, Row.ROUNDS, Row.COOP_STRUCTURE, Row.ENEMY_COUNT, Row.WAVES, Row.CPU_LEVEL_ALL, Row.ENEMY_LEVEL,
	Row.ENEMY_ROSTER, Row.ENEMY_SPECIALS, Row.ENEMY_HEALTH, Row.ALLY, Row.ALLY_LEVEL, Row.ALLY_CHARACTER,
	Row.FRIENDLY_FIRE, Row.TIMER, Row.BOSS_STATS, Row.STORY_RUN]
## The options screen's pages (tabs, LB / RB while it is open): a name and
## the rule rows it may hold. A mode's page with none of its rows is left
## out; the room actions get a page of their own (ROOM_PAGE).
const COOP_PAGES: Array = [
	["Run", [Row.COOP_STRUCTURE, Row.ENEMY_COUNT, Row.WAVES, Row.TIMER, Row.FRIENDLY_FIRE, Row.BOSS_STATS]],
	["Enemies", [Row.CPU_LEVEL_ALL, Row.ENEMY_LEVEL, Row.ENEMY_ROSTER, Row.ENEMY_SPECIALS, Row.ENEMY_HEALTH]],
	["Ally", [Row.ALLY, Row.ALLY_CHARACTER, Row.ALLY_LEVEL]],
]
const VERSUS_PAGES: Array = [
	["Match", [Row.LOCK_TEAMS, Row.ROUNDS, Row.CPU_LEVEL_ALL, Row.TIMER, Row.BOSS_STATS]],
]
const STORY_PAGES: Array = [["Story", [Row.STORY_RUN]]]
const ROOM_PAGE := "Room"
## Action items of the options screen (after the rule rows; negative, so an
## item is either a Row or one of these).
const ACT_COPY := -1
const ACT_ROOM := -2
const ACT_DIRECT := -3
const ACT_DONE := -4
const ACTIONS: Array[int] = [ACT_COPY, ACT_ROOM, ACT_DIRECT, ACT_DONE]

## Set before Game.goto(Game.SCENE_LOBBY) to choose the local mode.
static var pending_mode: MatchConfig.Mode = MatchConfig.Mode.LOCAL_VERSUS
## Set with pending_mode when coming back from a match (Change Setup): the
## players who were joined are seated again (LobbyModel.restore).
static var pending_players := false


## Change Setup (results screen, pause menu): the next lobby opens on `cfg`'s
## mode with the same players seated again. Call before going to SCENE_LOBBY.
static func prepare_return(cfg: MatchConfig) -> void:
	if cfg != null:
		pending_mode = cfg.mode
	pending_players = true

var model: LobbyModel
## Tests set this false to inspect match_requested without changing scene.
var auto_start: bool = true
## Tests set this false: leaving for the main menu (`_back_to_menu`) leaves
## the room but doesn't change scene.
var auto_exit: bool = true
## The cards' slot list (model.slots).
var slots: Array[LobbyModel.Slot]:
	get:
		return model.slots

var _local_model: LobbyModel
var _countdown := 0.0
var _started := false
var _stick_dir: Dictionary = {}  # device -> Vector2i
var _blink := 0.0
## Text shown in the room bar for UiTuning.join_notice_seconds (port in use,
## copied...).
var _notice := "":
	set(v):
		_notice = v
		_notice_left = UiTheme.tuning().join_notice_seconds
var _notice_left := 0.0
## Local players editing another seat: their slot -> {"target": slot, "row": Row}.
var _focus: Dictionary = {}
var _options_open := false
## The options screen's cursor: a Row or an ACT_* (see option_items).
var _options_item: int = ACT_DONE
## The options screen's page: an index into option_pages().
var _options_page: int = 0

# UI refs
var _ui: Array[Dictionary] = []
var _tab_wrap: MarginContainer
var _tab_bar: HBoxContainer
var _tab_buttons: Array[Button] = []
var _tab_modes: Array[MatchConfig.Mode] = []
## The cards: one row sideways, two columns upright (_layout_cards).
var _panel_row: GridContainer
## The top bar (room status, rules, buttons): one line, or stacked upright.
var _room_bar: BoxContainer
## Laid out upright (MenuHelpers.is_portrait; _apply_orientation).
var _portrait := false
## The fighters standing over the cards (character preview).
var _lineup: LobbyLineup
var _root: VBoxContainer
var _stage_picker: StagePicker
## The match was started from the stage picker: it stays up until the scene goes.
var _stage_final := false
var _rules_label: Label
var _status_label: PromptLabel
var _hint_label: PromptLabel
var _room_label: Label
var _room_button: Button
var _copy_button: Button
var _direct_button: Button
var _options: Control
var _options_panel: PanelContainer
var _options_header: Label
## The options pages' tabs (LB / RB glyphs around a button per page).
var _page_bar: HBoxContainer
var _page_buttons: Array[Button] = []
var _page_names: PackedStringArray = []
## The rows' column (reordered to the page's order on refresh).
var _options_col: VBoxContainer
var _options_hint: PromptLabel
var _options_scroll: ScrollContainer
## Rule Row -> its Label on the options screen.
var _row_labels: Dictionary = {}
## Rule Row / ACT_* -> the options screen control of that item.
var _option_controls: Dictionary = {}


func _ready() -> void:
	MenuHelpers.setup_screen(self)
	_local_model = LobbyModel.new(pending_mode)
	_local_model.restore(pending_players, PackedInt32Array(Input.get_connected_joypads()))
	pending_players = false
	model = Net.room.model if Net.room != null else _local_model
	_build_ui()
	_take_story_note()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	Net.room_code_changed.connect(_on_room_code_changed)
	Net.signaling_problem.connect(_on_signaling_problem)
	_watch_room()
	_refresh()


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	if Net.room_code_changed.is_connected(_on_room_code_changed):
		Net.room_code_changed.disconnect(_on_room_code_changed)
	if Net.signaling_problem.is_connected(_on_signaling_problem):
		Net.signaling_problem.disconnect(_on_signaling_problem)


func is_online() -> bool:
	return Net.room != null


func is_coop() -> bool:
	return model.is_coop()


func is_story() -> bool:
	return model.is_story()


## The options pages of the mode.
func _mode_pages() -> Array:
	return STORY_PAGES if is_story() else (COOP_PAGES if is_coop() else VERSUS_PAGES)


## Say once what happened to a saved party run (LobbyModel.story_note).
func _take_story_note() -> void:
	if is_story() and model.story_note != "":
		_notice = model.story_note
		model.story_note = ""


## This machine runs the lobby: its players change the mode, the rules and
## the other seats (anyone offline, the host online).
func can_manage() -> bool:
	return not is_online() or Net.is_host()


func cpu_slot() -> int:
	return model.cpu_slot()


func all_ready() -> bool:
	return model.all_ready()


func nobody_joined() -> bool:
	return model.nobody_joined()


## The stage picker is up (everyone ready, the countdown ran out).
func picking_stage() -> bool:
	return model.stage_pick_open()


func build_config() -> MatchConfig:
	return model.build_config(randi())


## The slot drawn as the CPU ally (co-op with the ally on; empty when every
## slot has a player).
func ally_slots() -> Array[int]:
	var out: Array[int] = []
	if model.coop_ally and model.ally_place() >= 0:
		out.append(model.ally_place())
	return out


# --- Room ------------------------------------------------------------------------

func _watch_room() -> void:
	if Net.room == null:
		return
	if not Net.room.changed.is_connected(_on_room_changed):
		Net.room.changed.connect(_on_room_changed)


func _on_room_changed() -> void:
	if Net.room == null:
		return
	if Net.room.phase != OnlineRoom.Phase.LOBBY:
		# Started from the stage picker: it stays up on every peer.
		_stage_final = _stage_final or (_stage_picker != null and _stage_picker.visible)
		_started = true
	_refresh()


func _on_room_code_changed(_code: String) -> void:
	_refresh()


func _on_signaling_problem(_text: String) -> void:
	_refresh()


## Both ways to open a room exist here (desktop with room codes): by room
## code and by direct IP.
static func two_room_kinds() -> bool:
	return Net.room_codes_ready() and PlatformCaps.direct_ip()


## The room button / options item: open a room (local; by room code where
## available, else direct IP), close it (host) or leave it (guest).
func room_action() -> void:
	if not Net.online_available():
		return
	if not is_online():
		open_online()
	elif Net.is_host():
		close_room()
	else:
		_back_to_menu()


## Host a room (room code unless `direct` or there are no room codes; the
## code arrives later); the first local player keeps their slot and pick.
func open_online(direct: bool = false) -> Error:
	direct = direct or not Net.room_codes_ready()
	var err := Net.host() if direct else Net.host_room()
	if err != OK:
		_notice = "Port %d is in use" % Net.settings.host_port() if direct and err == ERR_CANT_CREATE \
			else "Could not open the room (%s)" % error_string(err)
		Sfx.play(&"ui_back")
		_refresh()
		return err
	var keep: LobbyModel.Slot = null
	for s in _local_model.slots:
		if s.type == SlotType.HUMAN and s.state != SlotState.EMPTY \
				and (keep == null or s.join_order < keep.join_order):
			keep = s
	model = Net.room.model
	model.carry_rules_from(_local_model)
	_watch_room()
	if keep != null:
		Net.room.join_local(keep.device_kind, keep.device_id)
		var mine := Net.room.my_slots()
		if not mine.is_empty():
			model.slots[mine[0]].char_index = keep.char_index
			model.slots[mine[0]].color_index = keep.color_index
	Net.room.publish()
	_notice = ""
	_focus.clear()
	Sfx.play(&"ui_confirm")
	_rebuild_panels()
	_refresh()
	return OK


## Host: close the room and go back to the local lobby.
func close_room() -> void:
	Net.leave()
	model = _local_model
	for s in model.slots:
		if s.state == SlotState.READY and s.type == SlotType.HUMAN:
			s.state = SlotState.JOINED
	_started = false
	_focus.clear()
	Sfx.play(&"ui_back")
	_rebuild_panels()
	_refresh()


## Host: copy what guests need. Room code: the code (desktop) or the invite
## link (web, Net.invite_text). Direct IP: the best address. Call from an
## input handler (browsers allow clipboard writes only in a user gesture).
func copy_address() -> void:
	if Net.is_host() and Net.backend == PlatformCaps.NetBackend.WEBRTC:
		var invite := Net.invite_text()
		if invite.is_empty():
			return
		WebPage.copy_text(invite)
		_notice = "Copied the invite link" if invite != Net.room_code else "Copied %s" % invite
		_refresh()
		return
	var a := _host_addresses()
	if a.is_empty():
		return
	WebPage.copy_text(a[0])
	_notice = "Copied %s" % a[0]
	_refresh()


## "ip:port" strings worth sharing: the UPnP public address first (direct
## IP rooms only).
func _host_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	if not Net.is_host() or Net.backend == PlatformCaps.NetBackend.WEBRTC:
		return out
	var port := Net.settings.host_port()
	if Net.upnp.status == UpnpHelper.Status.MAPPED and Net.upnp.external_ip != "":
		out.append(_with_port(Net.upnp.external_ip, port))
	for a in UpnpHelper.local_addresses():
		out.append(_with_port(a, port))
	return out


static func _with_port(ip: String, port: int) -> String:
	return ("[%s]:%d" if ip.contains(":") else "%s:%d") % [ip, port]


# --- Mode, rules, seats -------------------------------------------------------------

## LB / RB: the next game mode (the lobby's owner).
func cycle_mode(dir: int) -> void:
	if model.modes().size() < 2:
		return
	if not can_manage():
		_notice = "The host picks the game"
		Sfx.play(&"ui_back")
		_refresh()
		return
	change_rule(Row.MODE, dir)


## A tab: switch to mode `m` (not one with fewer places than joined players).
func select_mode(m: MatchConfig.Mode) -> void:
	var ms := model.modes()
	if not can_manage() or not m in ms or m == model.mode:
		return
	if not change_rule(Row.MODE, ms.find(m) - ms.find(model.mode)):
		_notice = "Too many players for %s" % LobbyModel.mode_name(m)
		_refresh()


## Change a shared rule (LobbyModel.change_rule; the lobby's owner). Returns
## whether anything changed.
func change_rule(row: int, dir: int) -> bool:
	return _owner_change({"op": OnlineRoom.OP_RULE, "row": row, "dir": dir},
			func() -> bool: return model.change_rule(row, dir))


## Change a seat row of slot `idx` (LobbyModel.change_seat; the lobby's owner).
func change_seat(idx: int, row: int, dir: int) -> bool:
	return _owner_change({"op": OnlineRoom.OP_SEAT, "slot": idx, "row": row, "dir": dir},
			func() -> bool: return model.change_seat(idx, row, dir))


## Apply an owner's change: `local` offline, the room request `req` online
## (the host applies its own at once). A refused change sounds like one.
func _owner_change(req: Dictionary, local: Callable) -> bool:
	if not can_manage():
		return false
	var ok := false
	if is_online():
		var before := model.to_dict()
		Net.room.request(req)
		ok = model.to_dict() != before
	else:
		ok = local.call()
	if ok:
		_countdown = UiTheme.tuning().join_start_delay
		_take_story_note()
	Sfx.play(&"ui_move" if ok else &"ui_back")
	_refresh()
	return ok


## Seats the player in slot `idx` can edit, in slot order.
func seat_targets_for(idx: int) -> Array[int]:
	var out: Array[int] = []
	if can_manage():
		for t in model.seat_targets():
			if t != idx:
				out.append(t)
	return out


## The seat the player in slot `idx` is editing, or -1 (their own card).
func focus_of(idx: int) -> int:
	return _focus[idx]["target"] if _focus.has(idx) else -1


## X: this player's cursor hops to the next seat they can edit, and from the
## last one back to their own card.
func cycle_seat(idx: int) -> void:
	if slots[idx].state != SlotState.JOINED:
		return
	var next := -1
	for t in seat_targets_for(idx):
		if t > focus_of(idx):
			next = t
			break
	if next < 0 and not _focus.has(idx):
		Sfx.play(&"ui_back")
		return
	if next < 0:
		_focus.erase(idx)
	else:
		_focus[idx] = {"target": next, "row": model.seat_rows(next)[0]}
	Sfx.play(&"ui_move")
	_refresh()


## A command of a player whose cursor is on another seat.
func _seat_command(idx: int, cmd: int) -> void:
	var f: Dictionary = _focus[idx]
	var target: int = f["target"]
	var rows := model.seat_rows(target)
	match cmd:
		Cmd.UP, Cmd.DOWN:
			f["row"] = rows[posmod(rows.find(f["row"]) + (1 if cmd == Cmd.DOWN else -1), rows.size())]
			Sfx.play(&"ui_move")
		Cmd.LEFT:
			change_seat(target, f["row"], -1)
		Cmd.RIGHT:
			change_seat(target, f["row"], 1)
		Cmd.CONFIRM:
			# A on "+ CPU" seats it; anywhere else the player is done here
			# (done setting up the CPU they just seated: they're ready too).
			if _seat_off(target, f["row"]):
				change_seat(target, f["row"], 1)
			elif f.get("ready_when_done", false):
				_focus.erase(idx)
				_play_for(_apply_cmd(idx, Cmd.CONFIRM), idx)
			else:
				_focus.erase(idx)
				Sfx.play(&"ui_confirm")
		Cmd.BACK:
			_focus.erase(idx)
			Sfx.play(&"ui_back")


## `row` of slot `idx` is a switch that is off (no CPU / no ally there yet).
func _seat_off(idx: int, row: int) -> bool:
	return (row == Row.SEAT_TYPE and slots[idx].type != SlotType.CPU) or (row == Row.ALLY and not model.coop_ally)


## Seat cursors whose player left / readied, or whose seat lost its rows.
func _validate_focus() -> void:
	var mine := local_slots()
	for idx: int in _focus.keys():
		var f: Dictionary = _focus[idx]
		var rows := model.seat_rows(f["target"]) if can_manage() else ([] as Array[int])
		if not idx in mine or slots[idx].state != SlotState.JOINED or rows.is_empty() or f["target"] == idx:
			_focus.erase(idx)
		elif not f["row"] in rows:
			f["row"] = rows[0]


## A tap on a card: seat a CPU in an empty slot / take it out (the co-op
## ally in its place). A tap on an empty seat while the touch screen has no
## player joins it instead (the touch player's own card has its rows and
## buttons: _on_row_input, _build_card).
func _on_card_gui_input(event: InputEvent, idx: int) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _started or _options_open or idx >= slots.size():
		return
	if is_tap(event) and touch_slot() < 0 and slots[idx].type == SlotType.HUMAN \
			and slots[idx].state == SlotState.EMPTY and not idx in ally_slots():
		join(Bindings.Kind.TOUCH, -1)
		return
	var rows := model.seat_rows(idx) if can_manage() else ([] as Array[int])
	for r: int in [Row.SEAT_TYPE, Row.ALLY]:
		if r in rows:
			change_seat(idx, r, 1)
			_punch_panel(idx)
			return


# --- Options screen -------------------------------------------------------------------

## Everything the options screen has, page after page: the mode's rule
## rows, then the room actions this machine has, then Done.
func option_items() -> Array[int]:
	var items: Array[int] = []
	for page in option_pages():
		var page_items: Array[int] = page["items"]
		items.append_array(page_items.slice(0, -1))  # each page ends with Done
	items.append(ACT_DONE)
	return items


## The options screen's pages, in tab order: {"name": String, "items":
## Array[int]}, the items top to bottom, each page ending with Done. Rule
## rows follow LobbyModel.rule_rows() order; a row no page names goes on
## the first page.
func option_pages() -> Array[Dictionary]:
	var pages: Array[Dictionary] = []
	var rules := model.rule_rows()
	var placed: Array[int] = []
	for def: Array in _mode_pages():
		var rows: Array[int] = []
		for r in rules:
			if r in def[1]:
				rows.append(r)
		placed.append_array(rows)
		if not rows.is_empty():
			pages.append({"name": def[0], "items": rows})
	var loose: Array[int] = []
	for r in rules:
		if not r in placed:
			loose.append(r)
	if not loose.is_empty():
		if pages.is_empty():
			pages.append({"name": _mode_pages()[0][0], "items": loose})
		else:
			(pages[0]["items"] as Array[int]).append_array(loose)
	var actions := _room_actions()
	if not actions.is_empty():
		pages.append({"name": ROOM_PAGE, "items": actions})
	if pages.is_empty():
		pages.append({"name": ROOM_PAGE, "items": [] as Array[int]})
	for page in pages:
		(page["items"] as Array[int]).append(ACT_DONE)
	return pages


## The items of the page on screen (see option_pages).
func page_items() -> Array[int]:
	var pages := option_pages()
	return pages[clampi(_options_page, 0, pages.size() - 1)]["items"]


## LB / RB (Q / E) while the options screen is open: the next / previous
## page, its cursor on the page's first item.
func cycle_options_page(dir: int) -> void:
	select_options_page(posmod(_options_page + dir, option_pages().size()))


## A page's tab: show page `i` (an index into option_pages()).
func select_options_page(i: int) -> void:
	var pages := option_pages()
	if i < 0 or i >= pages.size():
		return
	if i != _options_page:
		Sfx.play(&"ui_move")
	_options_page = i
	_options_item = pages[i]["items"][0]
	_refresh()


## The room actions this machine has (open / direct IP, copy, close / leave).
func _room_actions() -> Array[int]:
	var items: Array[int] = []
	if Net.online_available() and not is_story():  # a party is this machine's (for now)
		if not is_online():
			items.append(ACT_ROOM)
			if two_room_kinds():
				items.append(ACT_DIRECT)
		else:
			if _can_copy():
				items.append(ACT_COPY)
			items.append(ACT_ROOM)
	return items


func options_open() -> bool:
	return _options_open


## Y / TAB: open the options screen. This machine's ready players are
## un-readied, so the match can't start under it.
func open_options() -> void:
	if _options_open or _started or picking_stage():
		return
	if is_story() and model.rule_rows().is_empty():
		_notice = "No party run to continue: a new one starts"
		Sfx.play(&"ui_back")
		_refresh()
		return
	_options_open = true
	_options_page = 0
	_options_item = page_items()[0]
	_focus.clear()
	for i in local_slots():
		if slots[i].state == SlotState.READY:
			_apply_cmd(i, Cmd.BACK)
	Sfx.play(&"ui_confirm")
	_refresh()


func close_options() -> void:
	if not _options_open:
		return
	_options_open = false
	Sfx.play(&"ui_back")
	_refresh()


func toggle_options() -> void:
	if _options_open:
		close_options()
	else:
		open_options()


func _options_command(cmd: int) -> void:
	var items := page_items()
	var at := maxi(items.find(_options_item), 0)
	match cmd:
		CMD_MODE_PREV, CMD_MODE_NEXT:
			cycle_options_page(-1 if cmd == CMD_MODE_PREV else 1)
		Cmd.UP, Cmd.DOWN:
			_options_item = items[posmod(at + (1 if cmd == Cmd.DOWN else -1), items.size())]
			Sfx.play(&"ui_move")
			_refresh()
		Cmd.LEFT:
			_option_step(items[at], -1)
		Cmd.RIGHT:
			_option_step(items[at], 1)
		Cmd.CONFIRM:
			_option_activate(items[at])
		Cmd.BACK, CMD_OPTIONS:
			close_options()


## Left / right on an item (a rule row; the "<" / ">" buttons).
func _option_step(item: int, dir: int) -> void:
	if item < 0:
		return
	_options_item = item
	if can_manage():
		change_rule(item, dir)
	else:
		Sfx.play(&"ui_back")
		_refresh()


## A / click on an item: a rule row steps forward, an action runs.
func _option_activate(item: int) -> void:
	if item >= 0:
		_option_step(item, 1)
		return
	_options_item = item
	match item:
		ACT_DONE:
			close_options()
		ACT_COPY:
			copy_address()
		ACT_ROOM:
			# Back to the cards: the room bar there shows the code, or why not.
			_options_open = false
			room_action()
			_refresh()
		ACT_DIRECT:
			_options_open = false
			open_online(true)
			_refresh()


func _can_copy() -> bool:
	return Net.is_host() and (Net.backend != PlatformCaps.NetBackend.WEBRTC or not Net.room_code.is_empty())


# --- Input ---------------------------------------------------------------------

const _PAD_CMDS := {
	JOY_BUTTON_A: Cmd.CONFIRM, JOY_BUTTON_START: Cmd.CONFIRM,
	JOY_BUTTON_B: Cmd.BACK, JOY_BUTTON_BACK: Cmd.BACK,
	JOY_BUTTON_DPAD_UP: Cmd.UP, JOY_BUTTON_DPAD_DOWN: Cmd.DOWN,
	JOY_BUTTON_DPAD_LEFT: Cmd.LEFT, JOY_BUTTON_DPAD_RIGHT: Cmd.RIGHT,
	JOY_BUTTON_X: CMD_SEAT, JOY_BUTTON_Y: CMD_OPTIONS,
	JOY_BUTTON_LEFT_SHOULDER: CMD_MODE_PREV, JOY_BUTTON_RIGHT_SHOULDER: CMD_MODE_NEXT,
}

## Keys of a joined keyboard player's layout (Bindings action -> command).
const _KEY_LAYOUT_CMDS := {
	"MOVE_FORWARD": Cmd.UP, "MOVE_BACK": Cmd.DOWN,
	"MOVE_LEFT": Cmd.LEFT, "MOVE_RIGHT": Cmd.RIGHT,
	"LIGHT": Cmd.CONFIRM, "JUMP": Cmd.CONFIRM, "PAUSE": Cmd.BACK, "HEAVY": CMD_SEAT,
}

## Keys that mean the same for everyone (screen commands and the options screen).
const _KEY_CMDS := {
	KEY_TAB: CMD_OPTIONS, KEY_Q: CMD_MODE_PREV, KEY_PAGEUP: CMD_MODE_PREV,
	KEY_E: CMD_MODE_NEXT, KEY_PAGEDOWN: CMD_MODE_NEXT,
	KEY_UP: Cmd.UP, KEY_DOWN: Cmd.DOWN, KEY_LEFT: Cmd.LEFT, KEY_RIGHT: Cmd.RIGHT,
	KEY_ENTER: Cmd.CONFIRM, KEY_KP_ENTER: Cmd.CONFIRM, KEY_SPACE: Cmd.CONFIRM,
	KEY_ESCAPE: Cmd.BACK, KEY_BACKSPACE: Cmd.BACK,
}


func _input(event: InputEvent) -> void:
	if _started:
		return
	if event is InputEventJoypadButton:
		if event.pressed and _PAD_CMDS.has(event.button_index):
			_pad_command(event.device, _PAD_CMDS[event.button_index])
	elif event is InputEventJoypadMotion:
		_on_pad_motion(event)
	elif event is InputEventKey:
		if event.pressed and not event.echo:
			_on_key(event)
	elif event is InputEventAction and event.action == &"ui_cancel":
		# TouchUi's Back button (keys and pads arrive as their own events).
		if event.pressed:
			touch_back()
	else:
		return
	get_viewport().set_input_as_handled()


## The touch screen's Back (TouchUi): what a pad's B does for the touch
## player: close the options / leave the stage picker, else un-ready, then
## leave; with nobody of this machine joined, back to the main menu.
func touch_back() -> void:
	if _screen_command(Cmd.BACK):
		return
	var idx := touch_slot()
	if idx >= 0:
		_command(idx, Cmd.BACK)
	elif local_slots().is_empty():
		_back_to_menu()


## Slot of this machine's touch screen player (-1: none joined).
func touch_slot() -> int:
	for i in local_slots():
		if _device_kind(i) == Bindings.Kind.TOUCH:
			return i
	return -1


## A click the engine made from a tap (not a real mouse).
static func is_tap(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT and event.device == InputEvent.DEVICE_ID_EMULATION


## Commands that don't belong to a slot: the mode tabs, and everything
## while the options screen is open. Returns true when `cmd` was one.
func _screen_command(cmd: int) -> bool:
	if picking_stage():
		_stage_command(cmd)
		return true
	if _options_open:  # LB / RB turn the options' pages here, not the mode
		_options_command(cmd)
		return true
	match cmd:
		CMD_MODE_PREV:
			cycle_mode(-1)
			return true
		CMD_MODE_NEXT:
			cycle_mode(1)
			return true
	if cmd == CMD_OPTIONS:
		open_options()
		return true
	return false


func _pad_command(device: int, cmd: int) -> void:
	if _screen_command(cmd):
		return
	var idx := slot_for_device(Bindings.Kind.PAD, device)
	if idx >= 0:
		_command(idx, cmd)
	elif cmd == Cmd.CONFIRM:
		join(Bindings.Kind.PAD, device)
	elif cmd == Cmd.BACK and local_slots().is_empty():
		_back_to_menu()


func _on_pad_motion(e: InputEventJoypadMotion) -> void:
	if e.axis != JOY_AXIS_LEFT_X and e.axis != JOY_AXIS_LEFT_Y:
		return
	var th := UiTheme.tuning().stick_nav_threshold
	var v := Vector2(Input.get_joy_axis(e.device, JOY_AXIS_LEFT_X), Input.get_joy_axis(e.device, JOY_AXIS_LEFT_Y))
	if e.axis == JOY_AXIS_LEFT_X:
		v.x = e.axis_value
	else:
		v.y = e.axis_value
	var dir := Vector2i.ZERO
	if absf(v.x) >= th and absf(v.x) >= absf(v.y):
		dir.x = signi(roundi(signf(v.x)))
	elif absf(v.y) >= th:
		dir.y = signi(roundi(signf(v.y)))
	var prev: Vector2i = _stick_dir.get(e.device, Vector2i.ZERO)
	if dir == prev:
		return
	_stick_dir[e.device] = dir
	if dir.x < 0:
		_pad_command(e.device, Cmd.LEFT)
	elif dir.x > 0:
		_pad_command(e.device, Cmd.RIGHT)
	elif dir.y < 0:
		_pad_command(e.device, Cmd.UP)
	elif dir.y > 0:
		_pad_command(e.device, Cmd.DOWN)


func _on_key(e: InputEventKey) -> void:
	var b := Bindings.binding_from_event(e, Bindings.Kind.KEYBOARD)
	if b.is_empty():
		return
	var code: int = b["i"]
	var kb := keyboard_slots()
	if _options_open or picking_stage():
		# Everyone steers the options / stage picker: the shared keys, then any layout's.
		var cmd: int = _KEY_CMDS.get(code, -1)
		for profile in Bindings.SLOT_COUNT:
			for action: String in _KEY_LAYOUT_CMDS:
				if cmd < 0 and Bindings.get_binding(profile, Bindings.Kind.KEYBOARD, action) == b:
					cmd = _KEY_LAYOUT_CMDS[action]
		if cmd >= 0 and cmd != CMD_SEAT:
			_screen_command(cmd)
		return
	# 1) Per-layout keys of each joined keyboard player.
	for idx in kb:
		for action: String in _KEY_LAYOUT_CMDS:
			if Bindings.get_binding(binding_slot(idx), Bindings.Kind.KEYBOARD, action) == b:
				_command(idx, _KEY_LAYOUT_CMDS[action])
				return
	# 2) Shared keys.
	var shared: int = _KEY_CMDS.get(code, -1)
	if shared < 0 or _screen_command(shared):
		return
	match shared:
		Cmd.CONFIRM:
			if _can_join_more() and _keyboard_can_join():
				join(Bindings.Kind.KEYBOARD, -1)
			elif kb.size() == 1:
				_command(kb[0], Cmd.CONFIRM)  # the one keyboard player's LIGHT
			else:
				for idx in kb:
					if slots[idx].state == SlotState.JOINED:
						_command(idx, Cmd.CONFIRM)
						return
		Cmd.BACK:
			if not kb.is_empty():
				var last := kb[0]
				for idx in kb:
					if slots[idx].join_order > slots[last].join_order:
						last = idx
				_command(last, Cmd.BACK)
			elif local_slots().is_empty():
				_back_to_menu()
		_:  # arrows
			if kb.size() == 1:
				_command(kb[0], shared)


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if not connected:
		var idx := slot_for_device(Bindings.Kind.PAD, device)
		if idx >= 0:
			leave(idx)
	_stick_dir.erase(device)
	_refresh()


# --- Slot logic ----------------------------------------------------------------

## Slot of a joined pad on this machine (-1: none; the keyboard may own
## several slots, so it always gets -1).
func slot_for_device(kind: int, device: int) -> int:
	if kind == Bindings.Kind.KEYBOARD:
		return -1
	if is_online():
		return Net.room.slot_of_device(kind, device)
	for i in slots.size():
		var s := slots[i]
		if s.type == SlotType.HUMAN and s.state != SlotState.EMPTY \
				and s.device_kind == kind and s.device_id == device:
			return i
	return -1


## Joined slots played on this machine.
func local_slots() -> Array[int]:
	if is_online():
		var out: Array[int] = []
		for slot: int in Net.room.local_devices:
			if slot in Net.room.my_slots():
				out.append(slot)
		out.sort()
		return out
	var all: Array[int] = []
	for i in slots.size():
		if slots[i].type == SlotType.HUMAN and slots[i].state != SlotState.EMPTY:
			all.append(i)
	return all


func keyboard_slots() -> Array[int]:
	var out: Array[int] = []
	for i in local_slots():
		if _device_kind(i) == Bindings.Kind.KEYBOARD:
			out.append(i)
	return out


## Keyboard layout / bindings profile of a local slot, as the match will
## use it (MatchConfig.binding_profile): keyboard players by their order on
## this machine, pads by player number (a guest in slot 2 uses layout A).
func binding_slot(idx: int) -> int:
	var mine := local_slots()
	var at := mine.find(idx)
	if at < 0:
		return 0
	return Bindings.profile_for(mine.map(func(i: int) -> int: return _device_kind(i)), at,
			Bindings.keyboard_layouts())


func _device_kind(idx: int) -> int:
	if is_online():
		var d: Array = Net.room.local_devices.get(idx, [Bindings.Kind.PAD, -1])
		return d[0]
	return slots[idx].device_kind


func _device_id(idx: int) -> int:
	if is_online():
		var d: Array = Net.room.local_devices.get(idx, [Bindings.Kind.PAD, -1])
		return d[1]
	return slots[idx].device_id


## Another keyboard player may join on this machine (Bindings.second_keyboard
## off: only one, so ENTER then readies that player like their LIGHT key).
## Online, keyboard joins still waiting for the host count too (a quick
## double ENTER must not claim two slots).
func _keyboard_can_join() -> bool:
	var n := keyboard_slots().size()
	if is_online():
		n += Net.room.pending_count(Bindings.Kind.KEYBOARD)
	return n < Bindings.keyboard_layouts()


func first_free_slot() -> int:
	return model.first_free_slot()


func _can_join_more() -> bool:
	if model.first_free_slot() < 0:
		return false
	return not is_online() or local_slots().size() < Tuning.net.max_local_players_online


## Claim the next free HUMAN slot for a device. Returns the slot (online: -1,
## the host answers with the next state) or -1.
func join(kind: int, device: int) -> int:
	if kind != Bindings.Kind.KEYBOARD and (slot_for_device(kind, device) >= 0
			or (is_online() and Net.room.is_pending(kind, device))):
		return -1  # a pad / the touch screen plays one slot
	if not _can_join_more() or picking_stage() \
			or (kind == Bindings.Kind.KEYBOARD and not _keyboard_can_join()):
		return -1
	Sfx.play(&"ui_confirm")
	if is_online():
		Net.room.join_local(kind, device)
		var mine := slot_for_device(kind, device) if kind != Bindings.Kind.KEYBOARD else _last(local_slots())
		_punch_panel(mine)
		_refresh()
		return mine
	var idx := model.join(kind, device)
	_punch_panel(idx)
	_refresh()
	return idx


static func _last(a: Array[int]) -> int:
	return a[-1] if not a.is_empty() else -1


func leave(idx: int) -> void:
	if is_online():
		if slots[idx].state == SlotState.READY:
			_send(idx, Cmd.BACK)
		_send(idx, Cmd.BACK)
	else:
		model.leave(idx)
	Sfx.play(&"ui_back")
	_refresh()


func _command(idx: int, cmd: int) -> void:
	if idx < 0 or idx >= slots.size():
		return
	if cmd == CMD_SEAT:
		cycle_seat(idx)
		return
	if cmd >= CMD_SEAT:
		return
	if _focus.has(idx):
		_seat_command(idx, cmd)
	else:
		var ev := _apply_cmd(idx, cmd)
		_play_for(ev, idx)
		# A touch player sets the new CPU up by tapping its card's rows.
		if ev == LobbyModel.EV_SEAT and _device_kind(idx) != Bindings.Kind.TOUCH:
			_focus_new_cpu(idx)
	_refresh()


## The lone player just seated a CPU opponent: their cursor goes to its
## fighter row, and A there (done setting it up) readies them.
func _focus_new_cpu(idx: int) -> void:
	var cpu := model.cpu_slot()
	var rows := model.seat_rows(cpu)
	if cpu < 0 or rows.is_empty() or slots[idx].state != SlotState.JOINED:
		return
	var row := Row.CPU_CHARACTER if Row.CPU_CHARACTER in rows else rows[0]
	_focus[idx] = {"target": cpu, "row": row, "ready_when_done": true}


## Apply a LobbyModel.Cmd to a slot of this machine (online: ask the host).
## Returns what it did (online: what it should do).
func _apply_cmd(idx: int, cmd: int) -> StringName:
	if not is_online():
		return model.command(idx, cmd)
	var ev := _predict(idx, cmd)
	_send(idx, cmd)
	return ev


func _send(idx: int, cmd: int) -> void:
	Net.room.request({"op": OnlineRoom.OP_CMD, "slot": idx, "cmd": cmd})


## Online: the event a command will cause (for instant feedback sounds).
func _predict(idx: int, cmd: int) -> StringName:
	var s := slots[idx]
	if s.state == SlotState.READY:
		return LobbyModel.EV_UNREADY if cmd == Cmd.BACK else LobbyModel.EV_NONE
	match cmd:
		Cmd.CONFIRM:
			return LobbyModel.EV_READY
		Cmd.BACK:
			return LobbyModel.EV_LEAVE
	return LobbyModel.EV_MOVE


func _play_for(ev: StringName, idx: int) -> void:
	match ev:
		LobbyModel.EV_MOVE:
			Sfx.play(&"ui_move")
		LobbyModel.EV_READY:
			_punch_panel(idx)
			Sfx.play(&"ui_confirm")
		LobbyModel.EV_SEAT:  # the lone player's CPU opponent: its card pops in
			if model.cpu_slot() >= 0:
				_punch_panel(model.cpu_slot())
			Sfx.play(&"ui_confirm")
		LobbyModel.EV_UNREADY, LobbyModel.EV_LEAVE:
			Sfx.play(&"ui_back")


func _process(delta: float) -> void:
	_blink += delta
	if _started:
		return
	if not is_online():
		model.sync_stage_pick()
		if picking_stage():
			_countdown = UiTheme.tuning().join_start_delay
		elif all_ready() and not _options_open:
			_countdown -= delta
			if _countdown <= 0.0 and is_story():
				_start_story()
			elif _countdown <= 0.0:
				_open_stage_pick()
		else:
			_countdown = UiTheme.tuning().join_start_delay
	if _notice != "":
		_notice_left -= delta
		if _notice_left <= 0.0:
			_notice = ""
			_refresh_room()
	_refresh_status()
	var u := UiTheme.tuning()
	for i in mini(_ui.size(), slots.size()):
		var prompt := slots[i].state == SlotState.EMPTY and not i in ally_slots()
		(_ui[i]["state"] as Control).modulate.a = \
			lerpf(u.join_blink_min_alpha, 1.0, absf(sin(_blink * u.join_blink_speed))) if prompt else 1.0


func _start() -> void:
	_started = true
	model.remember()
	var cfg := build_config()
	match_requested.emit(cfg)
	if auto_start:
		Game.start_match(cfg)


## The party sets off: its run (saved from here on) and who plays whom, then
## the world map (a new run's swings in).
func _start_story() -> void:
	_started = true
	model.remember()
	Game.story_run = model.party_run(randi() & 0x7FFFFFFF)
	Game.story_devices = model.party_devices()
	StoryScreen.pending_intro = not model.story_resume
	StorySave.save(Game.story_run)
	Sfx.play(&"ui_confirm")
	if auto_start:
		Game.goto(Game.SCENE_STORY)


# --- Stage select ------------------------------------------------------------------

## Local: the countdown ran out, show the stage picker (online the host's
## OnlineRoom does it).
func _open_stage_pick() -> void:
	if model.open_stage_pick():
		Sfx.play(&"ui_confirm")
		_refresh()


## A command while the stage picker is up (any device).
func _stage_command(cmd: int) -> void:
	match cmd:
		Cmd.UP, Cmd.DOWN, Cmd.LEFT, Cmd.RIGHT:
			if not can_manage():
				_host_picks()
				return
			# One strip of cards: left / right move, up / down stay put.
			set_stage(StagePicker.step(model.stage_index, cmd, ArenaCatalog.choice_count(),
					ArenaCatalog.choice_count()))
		Cmd.CONFIRM:
			confirm_stage()
		Cmd.BACK:
			leave_stage_pick()


## Move the picker's cursor to ArenaCatalog choice `choice` (the lobby's owner).
func set_stage(choice: int) -> bool:
	return _owner_change({"op": OnlineRoom.OP_STAGE, "stage": choice},
			func() -> bool: return model.set_stage(choice))


## Fight on the focused stage (the lobby's owner).
func confirm_stage() -> void:
	if not picking_stage() or _started:
		return
	if not can_manage():
		_host_picks()
		return
	Sfx.play(&"ui_confirm")
	if is_online():
		# The host applies its own request at once: started or refused.
		Net.room.request({"op": OnlineRoom.OP_STAGE, "go": true})
		_stage_final = Net.room.phase != OnlineRoom.Phase.LOBBY
	else:
		_stage_final = true
		_start()
	_refresh()


## Back to character select: the owner un-readies everyone, a guest its own players.
func leave_stage_pick() -> void:
	if not picking_stage() or _started:
		return
	if not can_manage():
		var mine := local_slots().filter(func(i: int) -> bool: return slots[i].state == SlotState.READY)
		if mine.is_empty():
			# Nothing of ours to un-ready (watching the room): leave it.
			_back_to_menu()
			return
		Sfx.play(&"ui_back")
		for i: int in mine:
			_send(i, Cmd.BACK)
		_countdown = UiTheme.tuning().join_start_delay
		_refresh()
		return
	Sfx.play(&"ui_back")
	if is_online():
		Net.room.request({"op": OnlineRoom.OP_STAGE, "back": true})
	else:
		model.leave_stage_pick()
	_countdown = UiTheme.tuning().join_start_delay
	_refresh()


## A click / tap on a stage card: focus it, on the focused one fight.
func _on_stage_clicked(choice: int) -> void:
	if _started or not picking_stage():
		return
	if not can_manage():
		_host_picks()
	elif choice == model.stage_index:
		confirm_stage()
	else:
		set_stage(choice)


## A guest tried to steer the picker: only the host does.
func _host_picks() -> void:
	Sfx.play(&"ui_back")


func _refresh_stage() -> void:
	if _stage_picker == null:
		return
	var on := picking_stage() or (_started and _stage_final)
	_stage_picker.visible = on
	_root.visible = not on
	if not on:
		return
	var status := ""
	if _started:
		status = "FIGHT!"
	elif is_online() and not can_manage():
		status = "%s is picking..." % Net.session.peer_name(Transport.HOST_PEER)
	_stage_picker.show_choice(model.stage_index, can_manage(), status)


func _back_to_menu() -> void:
	Sfx.play(&"ui_back")
	_started = true
	if is_online():
		Net.leave()
	else:
		model.remember()
	if auto_exit:
		Game.goto(Game.SCENE_MAIN_MENU)


# --- UI ----------------------------------------------------------------------

func _build_ui() -> void:
	add_child(AnimatedBackground.new())
	var u := UiTheme.tuning()
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = u.join_margin.x
	root.offset_right = -u.join_margin.x
	root.offset_top = u.join_margin.y
	root.offset_bottom = -u.join_margin.y
	root.add_theme_constant_override("separation", u.join_root_separation)
	add_child(root)
	_root = root

	_tab_wrap = MarginContainer.new()
	_tab_bar = HBoxContainer.new()
	_tab_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_tab_bar.add_theme_constant_override("separation", u.join_tab_separation)
	_tab_bar.minimum_size_changed.connect(_fit_portrait_chrome)
	_tab_wrap.add_child(_tab_bar)
	root.add_child(_tab_wrap)
	root.add_child(_build_room_bar())
	# The fighters over their cards: as wide as the card row, so each one
	# stands over its own card.
	_lineup = LobbyLineup.new()
	root.add_child(_lineup)
	resized.connect(_size_lineup)
	# One card per slot, sharing the width (no minimum widths: long values
	# are cut with an ellipsis, never pushed off-screen); upright two to a
	# row (_apply_orientation).
	_panel_row = GridContainer.new()
	_panel_row.add_theme_constant_override("h_separation", u.join_column_separation)
	_panel_row.add_theme_constant_override("v_separation", u.join_column_separation)
	root.add_child(_panel_row)
	_rebuild_panels()

	_status_label = MenuHelpers.prompt("", &"HeaderPrompt")
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status_label)
	_hint_label = MenuHelpers.prompt("")
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_hint_label)
	_build_options()
	_stage_picker = StagePicker.new()
	_stage_picker.visible = false
	_stage_picker.choice_clicked.connect(_on_stage_clicked)
	add_child(_stage_picker)
	resized.connect(_fit_portrait_chrome)
	MenuHelpers.follow_orientation(self, _apply_orientation)


## Sideways: the top bar on one line, the cards side by side filling the
## height under a strip of fighters. Upright (a phone held upright, 648
## across): the top bar stacks (room, rules, buttons), the cards go two to a
## row and keep to their content, and the fighters take the height left.
func _apply_orientation(portrait: bool) -> void:
	_portrait = portrait
	var u := UiTheme.tuning()
	_room_bar.vertical = portrait
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if portrait else HORIZONTAL_ALIGNMENT_LEFT
	_rules_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if portrait else HORIZONTAL_ALIGNMENT_RIGHT
	_room_bar.add_theme_constant_override("separation", u.join_bar_stack_separation if portrait else u.join_column_separation)
	var bar_btns := _room_bar.get_child(2) as HBoxContainer
	bar_btns.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if portrait else Control.SIZE_FILL
	bar_btns.add_theme_constant_override("separation", u.join_touch_button_gap if portrait else u.join_column_separation)
	_tab_bar.add_theme_constant_override("separation", u.join_tab_separation_portrait if portrait else u.join_tab_separation)
	for b in _tab_buttons:
		b.add_theme_font_size_override("font_size", u.join_tab_font_portrait if portrait else u.join_tab_font)
		MenuHelpers.set_slim_tab(b, portrait)
	_lineup.size_flags_vertical = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL
	_lineup.max_height_per_column = u.lineup_portrait_height_per_column if portrait else 0.0
	_panel_row.size_flags_vertical = Control.SIZE_FILL if portrait else Control.SIZE_EXPAND_FILL
	# The status line wraps on the narrow screen: a size down.
	if portrait:
		_status_label.add_theme_font_size_override(&"normal_font_size", u.join_status_font_portrait)
	else:
		_status_label.remove_theme_font_size_override(&"normal_font_size")
	_layout_cards()
	_size_lineup()
	# The options panel: a fixed width centred sideways, the screen's width
	# (less the margins) upright, its page tabs slim and below Back.
	_options_panel.anchor_left = 0.0 if portrait else 0.5
	_options_panel.anchor_right = 1.0 if portrait else 0.5
	for b in _page_buttons:
		MenuHelpers.set_slim_tab(b, portrait)
	_fit_portrait_chrome()
	# Turned with fighters standing (not the first layout): their columns
	# follow the cards' (lineup_columns).
	if _lineup.slot_count() > 0:
		_refresh()


## Keep the mode tabs, room bar and options overlay clear of TouchUi's Back
## button upright, and fit narrower (scaled) portrait canvases.
func _fit_portrait_chrome() -> void:
	if _root == null:
		return
	var u := UiTheme.tuning()
	var narrow := _portrait and size.x > 0.0 and size.x < u.portrait_narrow_width
	var mx := u.settings_margin_portrait.x if narrow else u.join_margin.x
	_root.offset_left = mx
	_root.offset_right = -mx
	var back := MenuHelpers.back_button_rect()
	if _portrait:
		var back_right := back.end.x + u.back_clearance_gap
		var tabs_w := _fit_mode_tabs(size.x - mx - back_right)
		var fits_centered := size.x > 0.0 and (size.x - tabs_w) * 0.5 >= back_right
		var fits_beside := size.x > 0.0 and size.x - mx - back_right >= tabs_w
		if fits_centered or fits_beside:
			_root.offset_top = u.join_margin.y
			_tab_bar.custom_minimum_size.y = MenuHelpers.back_clearance_y(u.join_margin.y)
			_tab_wrap.add_theme_constant_override("margin_left",
					0 if fits_centered else ceili(maxf(back_right - mx, 0.0)))
		else:
			_root.offset_top = back.end.y + u.back_clearance_gap
			_tab_bar.custom_minimum_size.y = 0.0
			_tab_wrap.add_theme_constant_override("margin_left", 0)
		_options_panel.offset_top = back.end.y + u.back_clearance_gap
		_options_panel.offset_left = u.settings_margin_portrait.x
		_options_panel.offset_right = -u.settings_margin_portrait.x
	else:
		_root.offset_top = u.join_margin.y
		_tab_bar.custom_minimum_size.y = 0.0
		_tab_wrap.add_theme_constant_override("margin_left", 0)
		_options_panel.offset_top = u.join_margin.y
		_options_panel.offset_left = -u.join_options_width * 0.5
		_options_panel.offset_right = u.join_options_width * 0.5
	_fit_options_tabs()
	if _options_open:
		_refresh_options()
	_layout_cards()
	_size_lineup()


## Upright: the mode tabs at the largest font that fits `room` (beside Back);
## at full size when even the smallest doesn't. Returns the bar's width.
func _fit_mode_tabs(room: float) -> float:
	var u := UiTheme.tuning()
	var sizes: Array = range(u.join_tab_font_portrait, u.join_tab_min_font_portrait - 1, -1) if room > 0.0 else []
	for fs: int in sizes + [u.join_tab_font_portrait]:
		for b in _tab_buttons:
			b.add_theme_font_size_override("font_size", fs)
		if _tab_bar.get_combined_minimum_size().x <= room:
			break
	return _tab_bar.get_combined_minimum_size().x


## Step the options page tabs down on narrow portrait screens so they never
## push the options panel past the viewport width.
func _fit_options_tabs() -> void:
	if _page_bar == null or _page_buttons.is_empty():
		return
	var u := UiTheme.tuning()
	if not _portrait or size.x <= 0.0:
		_page_bar.add_theme_constant_override("separation", u.join_tab_separation)
		for b in _page_buttons:
			b.add_theme_font_size_override("font_size", u.join_options_row_font)
		return
	var panel_box := _options_panel.get_theme_stylebox("panel")
	var pad := (panel_box.content_margin_left + panel_box.content_margin_right) if panel_box != null else 40.0
	var room := maxf(size.x - 2.0 * u.settings_margin_portrait.x - pad, 0.0)
	var sep := u.settings_tab_separation_portrait
	_page_bar.add_theme_constant_override("separation", sep)
	var fs := u.join_options_row_font
	for b in _page_buttons:
		b.add_theme_font_size_override("font_size", fs)
	while fs > u.settings_tab_min_font and _page_bar.get_combined_minimum_size().x > room:
		if sep > u.join_touch_button_gap:
			sep = u.join_touch_button_gap
			_page_bar.add_theme_constant_override("separation", sep)
		else:
			fs -= 1
			for b in _page_buttons:
				b.add_theme_font_size_override("font_size", fs)


## The cards' grid for the orientation (also after the slot count changes):
## one row sideways, two to a row upright; each card's column and its touch
## buttons to match.
func _layout_cards() -> void:
	if _panel_row == null:
		return
	var u := UiTheme.tuning()
	var narrow := _portrait and size.x > 0.0 and size.x < u.portrait_narrow_width
	var sep := u.join_touch_button_gap if narrow else u.join_column_separation
	_panel_row.add_theme_constant_override("h_separation", sep)
	_panel_row.add_theme_constant_override("v_separation", sep)
	_panel_row.columns = maxi(mini(slots.size(), 2) if _portrait else slots.size(), 1)
	var arrow_size := Vector2(u.join_step_arrow_size_landscape.x, u.join_step_arrow_height_narrow) if narrow \
			else (u.join_step_arrow_size if _portrait else u.join_step_arrow_size_landscape)
	for ui in _ui:
		var panel: Control = ui["panel"]
		panel.size_flags_vertical = Control.SIZE_FILL if _portrait else Control.SIZE_EXPAND_FILL
		(ui["col"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_BEGIN if _portrait \
				else BoxContainer.ALIGNMENT_CENTER
		# The rows' arrows: thumb-sized upright (room to spare), narrower on
		# scaled portrait screens, the row's own height sideways.
		for key: String in ui["rows"]:
			for a in row_arrows(ui, key):
				a.custom_minimum_size = arrow_size
				a.size_flags_vertical = Control.SIZE_SHRINK_CENTER if _portrait else Control.SIZE_FILL
		# Ready / Leave: upright stacked, each as wide as the card; sideways
		# side by side, sharing the card's width (four cards across leave
		# no room for two buttons at their least, nor height to stack them).
		var bar: BoxContainer = ui["touch_bar"]
		bar.vertical = _portrait
		for b: Button in [ui["touch_ok"], ui["touch_back"]]:
			b.size_flags_horizontal = Control.SIZE_FILL if _portrait else Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.x = 0.0 if ui["compact"] or _portrait else Tuning.touch.back_min_size.x


## Top bar: the room status, the rules at a glance, the way to the options
## screen, and the room buttons (mouse / touch; pads and keys open rooms
## from the options screen). One line sideways; upright, stacked
## (_apply_orientation).
func _build_room_bar() -> Control:
	var u := UiTheme.tuning()
	var bar := BoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", u.join_column_separation)
	_room_bar = bar
	_room_label = _fit_label("", &"HintLabel", u.join_row_font)
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_room_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_room_label)
	_rules_label = _fit_label("", &"", u.join_row_font)
	_rules_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rules_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_rules_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", u.join_column_separation)
	bar.add_child(buttons)
	var options_prompt := MenuHelpers.prompt("{options}", &"PromptText")
	options_prompt.add_theme_font_size_override(&"normal_font_size", u.join_row_font)
	buttons.add_child(options_prompt)
	buttons.add_child(_bar_button("Options", toggle_options))
	# Text-wide buttons, so the address keeps the room.
	_copy_button = _bar_button("Copy", copy_address)
	buttons.add_child(_copy_button)
	_room_button = _bar_button("Open online", room_action)
	_room_button.visible = Net.online_available()
	buttons.add_child(_room_button)
	# Desktop with room codes: the room button opens a room-code room, this
	# one a direct-IP room (local only).
	_direct_button = _bar_button("Direct IP", func() -> void: open_online(true))
	_direct_button.visible = false
	buttons.add_child(_direct_button)
	return bar


## A small text-wide button of the top bar (mouse / touch only).
static func _bar_button(text: String, on_press: Callable) -> Button:
	var b := MenuHelpers.button(text, on_press)
	b.theme_type_variation = &"BarButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2.ZERO
	return b


## The mode tabs: one flat button per model.modes(), LB / RB glyphs around them.
func _rebuild_tabs() -> void:
	for c in _tab_bar.get_children():
		_tab_bar.remove_child(c)
		c.queue_free()
	_tab_buttons.clear()
	_tab_modes = model.modes().duplicate()
	var u := UiTheme.tuning()
	_tab_bar.add_child(MenuHelpers.prompt("{tab_prev}", &"PromptText"))
	for m in _tab_modes:
		var b := Button.new()
		b.text = LobbyModel.mode_name(m).to_upper()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", u.join_tab_font_portrait if _portrait else u.join_tab_font)
		MenuHelpers.set_slim_tab(b, _portrait)
		b.pressed.connect(select_mode.bind(m))
		_tab_bar.add_child(b)
		_tab_buttons.append(b)
	_tab_bar.add_child(MenuHelpers.prompt("{tab_next}", &"PromptText"))


func _refresh_tabs() -> void:
	if _tab_modes != model.modes():
		_rebuild_tabs()
	var u := UiTheme.tuning()
	var mine := can_manage()
	for i in _tab_buttons.size():
		var b := _tab_buttons[i]
		var on := _tab_modes[i] == model.mode
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, u.color_focus if on else u.color_text_dim)
		b.mouse_filter = Control.MOUSE_FILTER_STOP if mine else Control.MOUSE_FILTER_IGNORE
	# LB / RB only mean something to whoever picks the mode.
	(_tab_bar.get_child(0) as Control).visible = mine
	(_tab_bar.get_child(_tab_bar.get_child_count() - 1) as Control).visible = mine
	_fit_portrait_chrome()


## (Re)build one card per slot, side by side (compact from three slots up).
func _rebuild_panels() -> void:
	if _panel_row == null:
		return
	for c in _panel_row.get_children():
		_panel_row.remove_child(c)
		c.queue_free()
	_ui.clear()
	for i in slots.size():
		var ui := _build_card(i, slots.size() > 2)
		_ui.append(ui)
		_panel_row.add_child(ui["panel"])
	_layout_cards()


## Single-line label that shrinks with an ellipsis instead of widening its panel.
static func _fit_label(text: String, variation: StringName = &"", font_size := 0) -> Label:
	var l := MenuHelpers.label(text, variation, HORIZONTAL_ALIGNMENT_CENTER)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if font_size > 0:
		l.add_theme_font_size_override("font_size", font_size)
	return l


## A slot's card, top to bottom: who (header, device), the seat switch of an
## empty slot, the fighter and its tagline, a CPU's level, the colour, the
## team, the fighter's stat bars and traits, the state and a hint. _refresh_card shows the lines the slot has.
func _build_card(i: int, compact: bool) -> Dictionary:
	var u := UiTheme.tuning()
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := (UiTheme.get_theme().get_stylebox("panel", "PanelContainer") as LacquerBox).duplicate() as LacquerBox
	sb.border_width = u.join_panel_border
	if compact:
		sb.set_content_margin_all(u.join_compact_panel_margin)
	panel.add_theme_stylebox_override("panel", sb)
	panel.gui_input.connect(_on_card_gui_input.bind(i))
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", u.join_card_separation)
	panel.add_child(col)
	# The whole roster as portraits, the pick framed in the card's colour.
	var picker := CharacterStrip.new()
	var header := _fit_label("", &"HeaderLabel", u.join_compact_header_font if compact else 0)
	# Names in the condensed face: long online names fit a compact card.
	header.add_theme_font_override("font", UiTheme.button_font())
	var device := _fit_label("", &"HintLabel")
	var seat := _fit_label("", &"", u.join_row_font)
	var character := _fit_label("", &"", u.join_compact_character_font if compact else u.join_character_font)
	var info_font := u.lobby_compact_info_font if compact else u.lobby_info_font
	var tagline := _fit_label("", &"", info_font)
	tagline.add_theme_color_override("font_color", u.color_gold_light)
	tagline.add_theme_font_override("font", UiTheme.button_font())
	var stats := StatBars.new()
	stats.compact = compact
	# Strength in jade, weakness in ember (CharacterDef.traits order).
	var traits: Array[Label] = []
	for c: Color in [u.color_jade, u.color_ember]:
		var t := _fit_label("", &"", info_font)
		t.add_theme_color_override("font_color", c)
		traits.append(t)
	var level := _fit_label("", &"", u.join_row_font)
	var swatch := _fit_label("", &"", u.join_row_font)
	var team := _fit_label("", &"", u.join_row_font)
	var state := MenuHelpers.prompt("", &"HeaderPrompt")
	state.add_theme_font_size_override(&"normal_font_size", u.join_compact_state_font if compact else u.join_state_font)
	state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# The player's own glyphs (kind / device / profile: _refresh_card).
	var hint := MenuHelpers.prompt("")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Short lines stacked tight: the card keeps to the screen.
	for l: Label in [device, seat, character, level, swatch, team] + traits:
		l.add_theme_font_override("font", UiTheme.tight_font())
	# The value lines sit between their "<" / ">" StepArrows (_step_row).
	var lines := {"seat": seat, "character": character, "level": level, "swatch": swatch, "team": team}
	var rows := {}
	for key: String in lines:
		rows[key] = _step_row(lines[key], i, key)
	for l: Control in [header, device, rows["seat"], picker, rows["character"], tagline, rows["level"],
			rows["swatch"], rows["team"], stats]:
		col.add_child(l)
	for l in traits:
		col.add_child(l)
	col.add_child(state)
	col.add_child(hint)
	# Touch: a tap on a row's arrows steps it, on the row itself back on its
	# left third, elsewhere forward (_on_row_input); the touch player's card
	# gets its own buttons, side by side or (upright, narrow) stacked.
	for key: String in ["character", "level", "swatch", "team"]:
		var row_label: Label = lines[key]
		row_label.gui_input.connect(_on_row_input.bind(i, key, row_label))
	var touch_bar := BoxContainer.new()
	touch_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	touch_bar.add_theme_constant_override("separation", u.join_touch_button_gap)
	var touch_ok := _touch_button("Ready", _touch_card_button.bind(i, true))
	var touch_back := _touch_button("Leave", _touch_card_button.bind(i, false))
	touch_bar.add_child(touch_ok)
	touch_bar.add_child(touch_back)
	touch_bar.visible = false
	col.add_child(touch_bar)
	return {"panel": panel, "col": col, "header": header, "device": device, "seat": seat, "picker": picker,
		"character": character,
		"tagline": tagline, "stats": stats, "traits": traits,
		"level": level, "swatch": swatch, "team": team, "state": state, "hint": hint, "style": sb,
		"color": Color.WHITE, "compact": compact, "rows": rows, "cursors": {},
		"touch_bar": touch_bar, "touch_ok": touch_ok, "touch_back": touch_back}


## Card line `label` (key `key` of card `i`) between its "<" / ">"
## StepArrows. The arrows always keep their room (the card doesn't jump as
## a cursor moves); _refresh_rows shows them on a cursor's row (to look at)
## and on the rows the touch player steps (to tap).
func _step_row(label: Label, i: int, key: String) -> HBoxContainer:
	var u := UiTheme.tuning()
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for d: int in [-1, 1]:
		var a := StepArrow.new(d, u.join_step_arrow_size)  # sized per orientation: _layout_cards
		a.stepped.connect(_on_row_arrow.bind(i, key))
		row.add_child(a)
	row.add_child(label)
	row.move_child(label, 1)
	return row


## A row's [back, forward] StepArrows.
static func row_arrows(ui: Dictionary, key: String) -> Array[StepArrow]:
	var row: HBoxContainer = ui["rows"][key]
	return [row.get_child(0) as StepArrow, row.get_child(2) as StepArrow]


func _on_row_arrow(dir: int, i: int, key: String) -> void:
	if _started or _options_open or picking_stage():
		return
	var target := touch_row_for(i, key)
	if not target.is_empty():
		touch_step_row(i, target[1], dir)


## The row of card `i` that line `key` steps for the touch player:
## [true (their own row) / false (a seat row), Row], or [] (not theirs).
func touch_row_for(i: int, key: String) -> Array:
	var me := touch_slot()
	if me < 0 or i >= slots.size():
		return []
	if i == me:
		if slots[i].state != SlotState.JOINED or _focus.has(i):
			return []
		var own: int = {"character": Row.CHARACTER, "swatch": Row.COLOR, "team": Row.TEAM}.get(key, -1)
		return [true, own] if own in model.rows_for(i) else []
	if not can_manage():
		return []
	var ally := i in ally_slots()
	var seat: int = {"character": Row.ALLY_CHARACTER if ally else Row.CPU_CHARACTER,
		"level": Row.ALLY_LEVEL if ally else Row.CPU_LEVEL, "team": Row.SEAT_TEAM}.get(key, -1)
	return [false, seat] if seat in model.seat_rows(i) else []


func _on_row_input(event: InputEvent, i: int, key: String, label: Label) -> void:
	if not MenuHelpers.is_touch_click(event) or _started or _options_open or picking_stage():
		return
	var target := touch_row_for(i, key)
	if target.is_empty():
		return
	label.accept_event()  # the press too: the card under it would seat / join
	var dir := MenuHelpers.tap_step(event, label)
	if dir != 0:
		touch_step_row(i, target[1], dir)


## Step row `row` of card `i` by `dir` for the touch player: their own (the
## cursor moves there first, as a pad's up / down would) or a seat's.
func touch_step_row(i: int, row: int, dir: int) -> void:
	if i == touch_slot():
		var rows := model.rows_for(i)
		var at := rows.find(slots[i].cursor)
		var to := rows.find(row)
		if at < 0 or to < 0:
			return
		for k in absi(to - at):
			_apply_cmd(i, Cmd.DOWN if to > at else Cmd.UP)
		# Online the moves go to the host: predict where they leave the
		# cursor, or a second quick tap would count from the old row (the
		# host's next state overwrites this with the same row).
		slots[i].cursor = row
		_command(i, Cmd.LEFT if dir < 0 else Cmd.RIGHT)
		return
	if change_seat(i, row, dir):
		Sfx.play(&"ui_move")
	_refresh()


## A thumb-sized bar button; the command it runs plays the sound.
static func _touch_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = &"BarButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Tuning.touch.back_min_size
	b.pressed.connect(func() -> void:
		MenuHelpers.punch(b)
		on_press.call())
	return b


## The touch player's card buttons: Ready (or Add CPU, alone and ready) and
## Leave (Cancel once ready): a pad's A and B.
func _touch_card_button(i: int, ok: bool) -> void:
	if _started or i != touch_slot():
		return
	_command(i, Cmd.CONFIRM if ok else Cmd.BACK)


## The options screen: a dimmed overlay with a row per rule ("<" name: value
## ">") and a button per action, in a list that scrolls when it has to.
func _build_options() -> void:
	var u := UiTheme.tuning()
	_options = Control.new()
	_options.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_options.visible = false
	add_child(_options)
	var dim := ColorRect.new()
	dim.color = Tuning.hud.pause_dim_color
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_options.add_child(dim)
	var panel := PanelContainer.new()
	# Opaque, so the cards behind don't read through the rows.
	var box := (UiTheme.get_theme().get_stylebox("panel", "PanelBox") as LacquerBox).duplicate() as LacquerBox
	box.bg_color.a = 1.0
	panel.add_theme_stylebox_override("panel", box)
	panel.anchor_bottom = 1.0
	panel.offset_top = u.join_margin.y
	panel.offset_bottom = -u.join_margin.y
	_options.add_child(panel)
	_options_panel = panel
	var outer := VBoxContainer.new()
	panel.add_child(outer)
	_options_header = _fit_label("", &"HeaderLabel")
	outer.add_child(_options_header)
	_page_bar = HBoxContainer.new()
	_page_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_page_bar.add_theme_constant_override("separation", u.join_tab_separation)
	outer.add_child(_page_bar)
	_options_scroll = ScrollContainer.new()
	_options_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_options_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(_options_scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", u.join_row_separation)
	_options_scroll.add_child(col)
	_options_col = col
	for r in RULE_ROWS:
		var row := HBoxContainer.new()
		row.add_child(_arrow_button(r, -1))
		var l := _fit_label("", &"", u.join_options_row_font)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(_arrow_button(r, 1))
		col.add_child(row)
		_row_labels[r] = l
		_option_controls[r] = row
	for a in ACTIONS:
		var b := Button.new()
		b.theme_type_variation = &"RowButton"
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", u.join_options_row_font)
		b.pressed.connect(_option_activate.bind(a))
		col.add_child(b)
		_option_controls[a] = b
	_options_hint = MenuHelpers.prompt("")
	_options_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_options_hint)


## The options pages' tabs: a flat button per page, LB / RB glyphs around
## them (only with more than one page).
func _rebuild_page_tabs(names: PackedStringArray) -> void:
	for c in _page_bar.get_children():
		_page_bar.remove_child(c)
		c.queue_free()
	_page_buttons.clear()
	_page_names = names
	var u := UiTheme.tuning()
	_page_bar.add_child(MenuHelpers.prompt("{tab_prev}", &"PromptText"))
	for i in names.size():
		var b := Button.new()
		b.text = names[i].to_upper()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", u.join_options_row_font)
		b.pressed.connect(select_options_page.bind(i))
		MenuHelpers.set_slim_tab(b, _portrait)
		_page_bar.add_child(b)
		_page_buttons.append(b)
	_page_bar.add_child(MenuHelpers.prompt("{tab_next}", &"PromptText"))
	_fit_options_tabs()


## A rule row's "<" / ">" (StepArrow), centred in its column.
func _arrow_button(row: int, dir: int) -> Control:
	var u := UiTheme.tuning()
	var b := StepArrow.new(dir)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.stepped.connect(func(d: int) -> void: _option_step(row, d))
	var cell := CenterContainer.new()
	cell.custom_minimum_size.x = u.join_options_arrow_width
	cell.add_child(b)
	return cell


func _refresh() -> void:
	if _panel_row == null:
		return
	if _ui.size() != slots.size():
		_rebuild_panels()
	_validate_focus()
	_refresh_tabs()
	var colors := model.resolved_colors()
	var ally := ally_slots()
	for i in slots.size():
		_ui[i]["color"] = Tuning.colors.color(model.ally_color() if i in ally else colors[i])
	for i in slots.size():
		_refresh_card(i)
	_refresh_lineup()
	_refresh_rules()
	_refresh_options()
	_refresh_room()
	_refresh_status()
	_refresh_hint()
	_refresh_stage()


## Sideways the strip takes a share of the height; upright it takes what
## the cards leave (at least lineup_min_height_portrait).
func _size_lineup() -> void:
	var u := UiTheme.tuning()
	var min_portrait := 0.0 if (_portrait and size.x > 0.0 and size.x < u.portrait_narrow_width) \
			else u.lineup_min_height_portrait
	_lineup.custom_minimum_size.y = min_portrait if _portrait \
			else maxf(u.lineup_min_height, size.y * u.lineup_height_ratio)


## The lineup: every seated slot's fighter in the card's colour; a ready
## player powers up (CPUs and the ally are always "ready": they idle).
func _refresh_lineup() -> void:
	var ids := model.roster()
	var ally := ally_slots()
	_lineup.set_slot_count(lineup_columns())
	for c in lineup_columns():
		if lineup_slot_at(c) < 0:
			_lineup.hide_slot(c)
	for i in slots.size():
		var s := slots[i]
		var is_ally := i in ally
		var c := lineup_column_of(i)
		if s.state == SlotState.EMPTY and not is_ally and not _waits_for_player(i):
			_lineup.hide_slot(c)
			continue
		var char_index := model.coop_ally_char if is_ally else model.fighter_index(i)
		var ready := s.type == SlotType.HUMAN and s.state == SlotState.READY and not is_ally
		_lineup.show_slot(c, ids[clampi(char_index, 0, ids.size() - 1)], _ui[i]["color"], ready)


## Nobody took slot `i`, a fighter of the saved party run (their card and
## lineup place show them anyway).
func _waits_for_player(i: int) -> bool:
	return is_story() and model.story_resume and slots[i].state == SlotState.EMPTY


## The lineup's columns: one per card sideways; upright, where the cards go
## two to a row, two per row of cards in each half (left half: the left
## cards top to bottom), so every fighter stands over its card's half.
func lineup_columns() -> int:
	if not _portrait or slots.size() <= 2:
		return slots.size()
	return 2 * ceili(slots.size() / 2.0)


## Slot `i`'s lineup column (lineup_columns).
func lineup_column_of(i: int) -> int:
	if not _portrait or slots.size() <= 2:
		return i
	return (i % 2) * ceili(slots.size() / 2.0) + i / 2


## The slot standing in lineup column `c`, or -1 (an upright odd seat count
## leaves one empty).
func lineup_slot_at(c: int) -> int:
	for i in slots.size():
		if lineup_column_of(i) == c:
			return i
	return -1


## A card's character info: tagline under the name, then stat bars,
## difficulty and the strength / weakness lines.
func _refresh_info(ui: Dictionary, id: StringName, shown: bool) -> void:
	var u := UiTheme.tuning()
	var d := CharacterRegistry.load_def(id) if shown else null
	var tagline: Label = ui["tagline"]
	tagline.visible = d != null and d.tagline != ""
	var stats: StatBars = ui["stats"]
	stats.visible = d != null
	var traits: Array = ui["traits"]
	for k in traits.size():
		var l: Label = traits[k]
		l.visible = d != null and k < d.traits.size()
		if l.visible:
			l.text = d.traits[k]
	if d == null:
		return
	tagline.text = d.tagline.to_upper()
	var pips := CharacterSheet.pips(id, model.boss_stats and not is_story())  # a run is Balanced
	var rows: Array[Dictionary] = []
	for st in CharacterSheet.Stat.size():
		rows.append({"name": CharacterSheet.NAMES[st], "value": pips[st], "max": u.lobby_stat_pips,
			"color": ui["color"]})
	rows.append({"name": "DIFFICULTY", "value": clampi(d.difficulty, 1, u.lobby_difficulty_max),
		"max": u.lobby_difficulty_max, "color": u.color_gold})
	stats.rows = rows


## Draw slot `i`'s card: a player, a CPU, the co-op ally, or an empty seat.
func _refresh_card(i: int) -> void:
	var u := UiTheme.tuning()
	var s := slots[i]
	var ui := _ui[i]
	var ids := model.roster()
	var mine := i in local_slots()
	var is_ally := i in ally_slots()
	var is_cpu := s.type == SlotType.CPU
	var empty := s.state == SlotState.EMPTY and not is_ally
	var joined_human := s.type == SlotType.HUMAN and s.state != SlotState.EMPTY
	var color: Color = ui["color"]
	(ui["style"] as LacquerBox).border_color = color
	(ui["panel"] as Control).modulate.a = u.join_empty_card_alpha if empty else 1.0

	var header: Label = ui["header"]
	header.add_theme_color_override("font_color", color)
	if is_ally:
		header.text = "CPU ALLY"
	elif is_cpu:
		header.text = "CPU"
	elif is_online() and s.display_name != "":
		header.text = s.display_name.to_upper()
	else:
		header.text = "PLAYER %d" % (i + 1)

	var device: Label = ui["device"]
	if not joined_human:
		device.text = ""
	elif mine or not is_online():
		device.text = MenuHelpers.device_label(_device_kind(i), _device_id(i), binding_slot(i))
	else:
		device.text = _online_label(s.owner_peer)
	device.visible = device.text != ""

	# The switch of an empty seat ("+ CPU"), or of a seated CPU / the ally
	# while someone's cursor is on it.
	var seat: Label = ui["seat"]
	var seat_rows := model.seat_rows(i) if can_manage() else ([] as Array[int])
	var seat_row := Row.SEAT_TYPE if Row.SEAT_TYPE in seat_rows else (Row.ALLY if Row.ALLY in seat_rows else -1)
	var seat_cursor := _row_cursor(i, -1, seat_row)
	seat.visible = seat_row >= 0 and (empty or not seat_cursor.is_empty())
	if seat_row == Row.ALLY:
		_set_row(ui, "seat", ("CPU ally" if model.coop_ally else "No ally") if not seat_cursor.is_empty() else "+ CPU ally",
				seat_cursor, u.color_text_dim)
	else:
		_set_row(ui, "seat", ("CPU" if is_cpu else "Open") if not seat_cursor.is_empty() else "+ CPU",
				seat_cursor, u.color_text_dim)

	var character: Label = ui["character"]
	var shown := not empty or _waits_for_player(i)
	character.visible = shown
	var char_index := clampi(model.coop_ally_char if is_ally else model.fighter_index(i), 0, ids.size() - 1)
	var char_id := ids[char_index]
	var char_cursor := _row_cursor(i, Row.CHARACTER, Row.ALLY_CHARACTER if is_ally else Row.CPU_CHARACTER)
	_set_row(ui, "character", MenuHelpers.character_name(char_id), char_cursor, u.color_text)
	var picker: CharacterStrip = ui["picker"]
	picker.visible = shown
	picker.show_pick(ids, char_index, color, not char_cursor.is_empty(), ui["compact"])
	_refresh_info(ui, char_id, shown)

	var level: Label = ui["level"]
	level.visible = is_ally or is_cpu
	var level_cursor := _row_cursor(i, -1, Row.ALLY_LEVEL if is_ally else Row.CPU_LEVEL)
	var own_level := model.coop_ally_level if is_ally else s.cpu_level
	var cpu_level := model.level_of(own_level)
	_set_row(ui, "level", level_text(own_level), level_cursor, u.color_text_dim)

	var swatch: Label = ui["swatch"]
	swatch.visible = joined_human
	_set_row(ui, "swatch", Tuning.colors.color_name(model.resolved_colors()[i]), _row_cursor(i, Row.COLOR, -1), color)

	var team: Label = ui["team"]
	team.visible = model.team_mode() and not empty
	_set_row(ui, "team", LobbyModel.team_name(s.team), _row_cursor(i, Row.TEAM, Row.SEAT_TEAM), u.color_text_dim)

	var state: PromptLabel = ui["state"]
	var hint: PromptLabel = ui["hint"]
	# The touch screen joins by tapping an empty seat.
	state.touch_template = "TAP TO JOIN" if s.state == SlotState.EMPTY and not is_ally and _touch_can_join() else ""
	# Two-part hints share a line (and wrap only if a narrow card needs it).
	var br := "   "
	var gap := "\n" if ui["compact"] else " "
	var tip := ""
	if is_ally or is_cpu or s.state == SlotState.READY:
		state.template = "READY!"
		state.set_color(u.color_ready)
		if mine and not is_cpu:
			tip = "%s cancel" % _key_pair("back", i, "PAUSE")
			if model.lone_opponent_place(i) >= 0:
				tip = "%s add CPU%s%s" % [_key_pair("accept", i, "LIGHT"), br, tip]
		elif not level_cursor.is_empty():
			tip = Tuning.cpu.level_blurb(cpu_level)
	elif s.state == SlotState.EMPTY:
		# Both join buttons: whoever wants in may be on the other device.
		state.template = ("PRESS {pad:start} / {key:start}" if _keyboard_can_join() else "PRESS {pad:start}") \
			if _can_join_more() else "WAITING FOR%sA PLAYER..." % gap
		state.set_color(u.color_text)
		if _waits_for_player(i):
			tip = "or a CPU plays them"
	elif _focus.has(i):
		state.template = "AT SEAT %d" % (focus_of(i) + 1)
		state.set_color(color)
		tip = "%s next seat%s%s back" % [_key_pair("seat", i, "HEAVY"), br, _key_pair("back", i, "PAUSE")]
		if _focus[i].get("ready_when_done", false):
			tip = "%s ready%s%s" % [_key_pair("accept", i, "LIGHT"), br, tip]
	else:
		state.template = "CHOOSE!"
		state.set_color(color)
		if mine:
			tip = "%s ready" % _key_pair("accept", i, "LIGHT")
			if not seat_targets_for(i).is_empty():
				tip += "%s%s %s" % [br, _key_pair("seat", i, "HEAVY"), _seats_word()]
	# The card's player's own glyphs, whatever device the screen shows.
	hint.set_prompt(tip, "", _device_kind(i) if mine else -1, _device_id(i) if mine else -1, binding_slot(i))
	hint.visible = tip != ""
	_refresh_touch_card(i)


## The value rows' arrows: shown on a cursor's row (in its colour, to look
## at) and on the rows the touch player can step (to tap; the row takes taps
## too). Touch: their own card shows Ready / Leave (ready: Add CPU when
## alone, Cancel).
func _refresh_touch_card(i: int) -> void:
	var ui := _ui[i]
	var cursors: Dictionary = ui["cursors"]
	for key: String in ui["rows"]:
		var l: Label = ui[key]
		(ui["rows"][key] as Control).visible = l.visible
		var editable := l.visible and not touch_row_for(i, key).is_empty()
		l.mouse_filter = Control.MOUSE_FILTER_STOP if editable else Control.MOUSE_FILTER_IGNORE
		var cursor: Array = cursors.get(key, [])
		for a in row_arrows(ui, key):
			a.modulate.a = 1.0 if editable or not cursor.is_empty() else 0.0
			a.mouse_filter = Control.MOUSE_FILTER_STOP if editable else Control.MOUSE_FILTER_IGNORE
			a.tint = cursor[0] if not cursor.is_empty() else Color.TRANSPARENT
	var me := i == touch_slot() and not _focus.has(i)
	(ui["touch_bar"] as Control).visible = me
	if not me:
		return
	var is_ready := slots[i].state == SlotState.READY
	var ok: Button = ui["touch_ok"]
	ok.text = "Add CPU" if is_ready else "Ready"
	ok.visible = not is_ready or model.lone_opponent_place(i) >= 0
	(ui["touch_back"] as Button).text = "Cancel" if is_ready else "Leave"


## The touch screen may join a seat now (no touch player yet, room left).
func _touch_can_join() -> bool:
	return touch_slot() < 0 and _can_join_more() and not picking_stage() \
			and not (is_online() and Net.room.is_pending(Bindings.Kind.TOUCH, -1))


## The cursor on one of slot `i`'s lines: its player's own (`own_row`, a
## rows_for row) or a local player's seat cursor (`seat_row`). Returns the
## colour to draw it in, as [Color], or [] for no cursor.
func _row_cursor(i: int, own_row: int, seat_row: int) -> Array:
	var s := slots[i]
	if own_row >= 0 and s.type == SlotType.HUMAN and s.state == SlotState.JOINED and s.cursor == own_row \
			and not _focus.has(i):
		return [_ui[i]["color"]]
	if seat_row >= 0:
		for p: int in _focus:
			if _focus[p]["target"] == i and _focus[p]["row"] == seat_row:
				return [_ui[p]["color"]]
	return []


## Card `ui`'s line `key`: the value, in the cursor's colour (its arrows
## lit: _refresh_touch_card) or plain.
static func _set_row(ui: Dictionary, key: String, text: String, cursor: Array, plain: Color) -> void:
	var label: Label = ui[key]
	label.text = text
	label.add_theme_color_override("font_color", plain if cursor.is_empty() else cursor[0])
	ui["cursors"][key] = cursor


## Card `i`'s line `key` has a cursor on it (its arrows lit).
func row_has_cursor(i: int, key: String) -> bool:
	return not (_ui[i]["cursors"] as Dictionary).get(key, []).is_empty()


## What X does for the players of this mode.
func _seats_word() -> String:
	if is_coop():
		return "CPU ally"
	return "CPUs and teams" if is_online() and model.team_mode() else ("CPUs" if model.team_mode() else "CPU")


## The prompt token for what a lobby command is on slot `i`'s device: the
## shared pad button `pad_token` for a pad player, the key bound to `action`
## in a keyboard player's layout.
func _key_pair(pad_token: String, i: int, action: String) -> String:
	if _device_kind(i) != Bindings.Kind.KEYBOARD:
		return "{%s}" % pad_token
	return "{@%s}" % action


## The rules in one line, in the top bar.
func _refresh_rules() -> void:
	var parts: PackedStringArray = []
	var time: int = model.time_options[model.time_index]
	if is_story():
		if model.story_resume:
			parts.append(_story_run_text())
		elif model.story_saved != null:
			parts.append("New run: replaces the saved one (%d players)" % model.story_saved.players.size())
		else:
			parts.append("New run for 2 to %d players" % slots.size())
	elif is_coop():
		if model.coop_structure != CoopConfig.Structure.WAVES:
			parts.append("Brawl: %d enemies" % model.coop_enemy_count)
		elif model.coop_endless():
			parts.append("Endless waves from %d" % model.coop_enemy_count)
		else:
			parts.append("%d waves of %d" % [model.coop_waves, model.coop_enemy_count])
		parts.append(Tuning.cpu.level_name(model.level_of(model.coop_enemy_level)))
		if model.coop_enemy_health != Tuning.coop.default_enemy_health_percent:
			parts.append("Enemy health %d%%" % model.coop_enemy_health)
		if not model.coop_enemy_specials:
			parts.append("No enemy specials")
		if model.friendly_fire:
			parts.append("Friendly fire")
		if model.boss_stats != (not model.online):
			parts.append("Full boss stats" if model.boss_stats else "Balanced bosses")
		if time > 0:
			parts.append("%d s" % time)
		if model.coop_ally and model.ally_place() < 0:
			parts.append("+ CPU ally")  # every card has a player
	else:
		parts.append("First to %d" % model.rounds_to_win)
		parts.append("Timer %s" % MenuHelpers.round_time_label(time))
		if cpu_slot() >= 0:
			parts.append("CPUs %s" % Tuning.cpu.level_name(model.cpu_level_all))
		if model.boss_stats != (not model.online):
			parts.append("Full boss stats" if model.boss_stats else "Balanced bosses")
	_rules_label.text = "  -  ".join(parts)
	_balance_bar()


## The saved party run in a few words.
func _story_run_text() -> String:
	var run := model.story_saved
	return "Saved run: stage %d of %d" % [run.stage + 1, run.stage_count()]


## A CPU's level as its row shows it: the level name, marked "(all)" while it
## follows the CPU level rule (LobbyModel.LEVEL_ALL).
func level_text(level: int) -> String:
	var shown := Tuning.cpu.level_name(model.level_of(level))
	return "%s (all)" % shown if level == LobbyModel.LEVEL_ALL else shown


## Name and value of a rule row.
func _rule_text(r: int) -> Array:
	var ids := model.roster()
	var waves := model.coop_structure == CoopConfig.Structure.WAVES
	match r:
		Row.LOCK_TEAMS:
			return ["Lock teams", "On" if model.lock_teams else "Off"]
		Row.ROUNDS:
			return ["Rounds to win", str(model.rounds_to_win)]
		Row.TIMER:
			return ["Time limit" if is_coop() else "Timer", MenuHelpers.round_time_label(model.time_options[model.time_index])]
		Row.COOP_STRUCTURE:
			return ["Run", "Waves" if waves else "Brawl"]
		Row.ENEMY_COUNT:
			return [("First wave" if model.coop_endless() else "Enemies per wave") if waves else "Enemies",
					str(model.coop_enemy_count)]
		Row.WAVES:
			return ["Waves", "Endless" if model.coop_endless() else str(model.coop_waves)]
		Row.CPU_LEVEL_ALL:
			return ["CPU level (all)", Tuning.cpu.level_name(model.cpu_level_all)]
		Row.ENEMY_LEVEL:
			return ["Enemy level", level_text(model.coop_enemy_level)]
		Row.ENEMY_ROSTER:
			return ["Enemy roster", "Random" if model.coop_roster == 0
					else MenuHelpers.character_name(ids[clampi(model.coop_roster - 1, 0, ids.size() - 1)])]
		Row.ALLY:
			return ["Ally", "CPU" if model.coop_ally else "None"]
		Row.ALLY_LEVEL:
			return ["Ally level", level_text(model.coop_ally_level)]
		Row.ALLY_CHARACTER:
			return ["Ally fighter", MenuHelpers.character_name(ids[clampi(model.coop_ally_char, 0, ids.size() - 1)])]
		Row.FRIENDLY_FIRE:
			return ["Friendly fire", "On" if model.friendly_fire else "Off"]
		Row.ENEMY_SPECIALS:
			return ["Enemy specials", "On" if model.coop_enemy_specials else "Off"]
		Row.ENEMY_HEALTH:
			return ["Enemy health", "%d%%" % model.coop_enemy_health + (" (one hit)" if model.coop_enemy_health == 0 else "")]
		Row.BOSS_STATS:
			return ["Boss stats", "Boss" if model.boss_stats else "Balanced"]
		Row.STORY_RUN:
			return ["Run", "Continue" if model.story_resume else "New"]
	return ["", ""]


## A line under the options explaining the focused row ("" = none).
func _rule_blurb(item: int) -> String:
	match item:
		Row.CPU_LEVEL_ALL:
			return "Every CPU whose level reads (all): enemies, the ally, seated CPUs"
		Row.ENEMY_SPECIALS:
			return "Off: enemies never use rushes, beams or ultimates (ki blasts stay)"
		Row.ENEMY_HEALTH:
			return "Enemy max health, from a full bar down to one hit"
		Row.BOSS_STATS:
			return "Boss: full story-boss stats for playable generals; Balanced: scaled to the main roster"
		Row.STORY_RUN:
			if model.story_saved == null:
				return ""
			return "%s, %d players" % [_story_run_text(), model.story_saved.players.size()] if model.story_resume \
					else "Starting a new run erases the party's saved one"
	return ""


func _action_text(a: int) -> String:
	match a:
		ACT_COPY:
			return "Copy the invite link" if Net.invite_text() != Net.room_code else \
				("Copy the room code" if Net.backend == PlatformCaps.NetBackend.WEBRTC else "Copy the address")
		ACT_ROOM:
			if not is_online():
				return "Open an online room (room code)" if two_room_kinds() else "Open an online room"
			return "Close the room" if Net.is_host() else "Leave the room"
		ACT_DIRECT:
			return "Open an online room (direct IP)"
	return "Done"


func _refresh_options() -> void:
	_options.visible = _options_open
	if not _options_open:
		return
	var u := UiTheme.tuning()
	var pages := option_pages()
	var names := PackedStringArray()
	for page in pages:
		names.append(page["name"])
	if names != _page_names:
		# The pages changed (the host switched mode, a room opened): stay on
		# the same page by name, else the first.
		var shown := _page_names[_options_page] if _options_page >= 0 and _options_page < _page_names.size() else ""
		_options_page = maxi(names.find(shown), 0) if not _page_names.is_empty() else _options_page
		_rebuild_page_tabs(names)
	_options_page = clampi(_options_page, 0, pages.size() - 1)
	var items: Array[int] = pages[_options_page]["items"]
	if not _options_item in items:
		_options_item = items[0]
	_page_bar.visible = names.size() > 1
	for i in _page_buttons.size():
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			_page_buttons[i].add_theme_color_override(c, u.color_focus if i == _options_page else u.color_text_dim)
	# The page's items in its order (the column holds every item's control).
	for i in items.size():
		_options_col.move_child(_option_controls[items[i]], i)
	var mine := can_manage()
	var opt_panel_box := _options_panel.get_theme_stylebox("panel")
	var opt_pad := (opt_panel_box.content_margin_left + opt_panel_box.content_margin_right) if opt_panel_box != null else 40.0
	var opt_room := maxf(size.x - 2.0 * u.settings_margin_portrait.x - opt_pad \
			- 2.0 * u.join_options_arrow_width - 2.0 * u.list_separation, 0.0) if (_portrait and size.x > 0.0) else 0.0
	for item: int in _option_controls:
		var c: Control = _option_controls[item]
		var on := item == _options_item
		c.visible = item in items
		if item >= 0:
			var t := _rule_text(item)
			var l: Label = _row_labels[item]
			l.text = "%s:  %s" % [t[0], t[1]]
			MenuHelpers.fit_label_width(l, opt_room, u.join_options_row_font, u.step_row_min_font)
			l.add_theme_color_override("font_color", u.color_focus if on else (u.color_text if mine else u.color_text_dim))
			for arrow: int in [0, 2]:
				var b := c.get_child(arrow).get_child(0) as StepArrow
				b.modulate.a = 1.0 if mine else 0.0
				b.disabled = not mine
		else:
			var b := c as Button
			b.text = _action_text(item)
			var btn_fs := u.join_options_row_font
			if _portrait and size.x > 0.0:
				var btn_sb := b.get_theme_stylebox(&"normal")
				var btn_pad := (btn_sb.content_margin_left + btn_sb.content_margin_right) if btn_sb != null else 56.0
				var btn_room := maxf(size.x - 2.0 * u.settings_margin_portrait.x - opt_pad - btn_pad, 0.0)
				var font := b.get_theme_font(&"font")
				while btn_fs > u.step_row_min_font and font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, btn_fs).x > btn_room:
					btn_fs -= 1
			b.add_theme_font_size_override("font_size", btn_fs)
			for col in ["font_color", "font_hover_color"]:
				b.add_theme_color_override(col, u.color_focus if on else u.color_text)
	_options_header.text = ("STORY" if is_story() else ("CO-OP RUN" if is_coop() else "MATCH RULES")) + ("" if mine else "  (THE HOST'S)")
	var keys := "{up_down} row     {left_right} change     {accept} select     {back} back" if mine \
		else "The host sets the rules     {back} back"
	if names.size() > 1:
		keys = "{tab_prev}/{tab_next} page     " + keys
	var blurb := _rule_blurb(_options_item)
	_options_hint.template = keys if blurb == "" else "%s\n%s" % [blurb, keys]
	(func() -> void:
		if _options_open and _option_controls.has(_options_item):
			_options_scroll.ensure_control_visible(_option_controls[_options_item])).call_deferred()


func _refresh_hint() -> void:
	# Shared keys only: a keyboard player's own layout keys are on their card.
	var owner_keys := can_manage()
	_hint_label.template = "{start} join     {accept} ready     {back} back%s     {options} options" \
			% (("     {tab_prev}/{tab_next} game" + ("" if is_story() else "     {seat} seats")) if owner_keys else "")
	_hint_label.key_template = "{accept} %s     {back} back%s     {options} options" \
			% ["join" if _keyboard_can_join() else "ready",
				"     {tab_prev}/{tab_next} game" if owner_keys else ""]
	# Touch: what to tap (the rows' arrows show themselves), unless the
	# status line already says it.
	var tip := "Tap a free card to join" if _touch_can_join() else \
			("Tap an empty card for a CPU" + (" ally" if is_coop() else "") if owner_keys and not is_story() else "")
	_hint_label.touch_template = "" if tip.is_empty() or _status_label.touch_template.containsn(tip) else tip


func _online_label(peer: int) -> String:
	var ms := Net.room.ping_ms(peer) if Net.room != null else -1.0
	return "Online  -  %d ms" % roundi(ms) if ms >= 0.0 else "Online"


func _refresh_room() -> void:
	if _room_label == null:
		return
	var by_code := Net.backend == PlatformCaps.NetBackend.WEBRTC
	_copy_button.visible = _can_copy()
	_copy_button.text = "Copy link" if by_code and Net.invite_text() != Net.room_code else "Copy"
	_room_button.visible = Net.online_available() and not is_story()
	_direct_button.visible = not is_online() and two_room_kinds() and not is_story()
	var parts: PackedStringArray = []
	if not is_online():
		parts.append("Local")
		_room_button.text = "Room code" if two_room_kinds() else "Open online"
	elif Net.is_host() and by_code:
		parts.append("Hosting")
		parts.append("Room code: %s" % Net.room_code if not Net.room_code.is_empty()
				else ("Opening room…" if Net.signaling_error_text.is_empty() else "No room code"))
		if not Net.signaling_error_text.is_empty():
			parts.append(Net.signaling_error_text)
		_room_button.text = "Close room"
	elif Net.is_host():
		var port := Net.settings.host_port()
		var lan := UpnpHelper.local_addresses()
		parts.append("Hosting")
		if not lan.is_empty():
			parts.append(_with_port(lan[0], port))
		match Net.upnp.status:
			UpnpHelper.Status.MAPPED:
				parts.append("Public %s (UPnP)" % _with_port(Net.upnp.external_ip, port))
			UpnpHelper.Status.WORKING:
				parts.append("UPnP...")
			UpnpHelper.Status.FAILED:
				parts.append("UPnP failed - forward UDP %d or use LAN/VPN" % port)
		_room_button.text = "Close room"
	else:
		var host := Net.session.peer_name(Transport.HOST_PEER)
		parts.append("Connected to %s" % host)
		var ms := Net.room.ping_ms(Transport.HOST_PEER)
		if ms >= 0.0:
			parts.append("%d ms" % roundi(ms))
		_room_button.text = "Leave"
	if _notice != "":
		parts.append(_notice)
	_room_label.text = "  -  ".join(parts)
	_balance_bar()


## The room status and the rules share the top bar's free width in
## proportion to their text, so both fit whole whenever they can.
func _balance_bar() -> void:
	if _room_label == null or _rules_label == null:
		return
	for l: Label in [_room_label, _rules_label]:
		var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				l.get_theme_font_size("font_size")).x
		l.size_flags_stretch_ratio = maxf(w, 1.0)


func _refresh_status() -> void:
	if _status_label == null:
		return
	# {seat} on the keyboard: the first local keyboard player's layout key.
	var kb := keyboard_slots()
	var profile := binding_slot(kb[0]) if not kb.is_empty() else 0
	if _status_label.slot != profile:
		_status_label.slot = profile
		_status_label.refresh()
	if is_online():
		_refresh_room()
	# Touch: the lines that name a button say what to tap instead.
	_status_label.touch_template = ""
	if _started:
		_status_label.template = "FIGHT!"
	elif is_online() and Net.room.countdown != OnlineRoom.NO_COUNTDOWN:
		_status_label.template = "GET READY... %d" % Net.room.countdown_seconds()
	elif not is_online() and all_ready() and not _options_open:
		_status_label.template = "GET READY... %d" % ceili(maxf(_countdown, 0.0))
	elif local_slots().is_empty():
		_status_label.touch_template = "Tap a free card to join" if _touch_can_join() else ""
		_status_label.template = "{back} leave the room" if is_online() else "{back} back to menu"
	elif is_online() and is_coop():
		_status_label.template = _coop_online_status()
	elif is_story() and not model.story_resume and model.joined_humans() < LobbyModel.MIN_PARTY:
		_status_label.template = "Waiting for another player (alone: Story in the main menu)"
	elif model.team_mode() and not model.teams_ok():
		if not is_online() or Net.is_host():
			_status_label.touch_template = "Needs two teams: tap an empty card for a CPU"
		_status_label.template = ("Waiting for an opponent to join (or seat a CPU with {seat})..." if Net.is_host()
				else "Waiting for an opponent to join...") if is_online() \
			else "Needs two fighters on two teams (%s seats a CPU)" % ("{accept}" if local_slots().any(
				func(i: int) -> bool: return slots[i].state == SlotState.READY and model.lone_opponent_place(i) >= 0)
				else "{seat}")
	elif is_online():
		var waiting := local_slots().all(func(i: int) -> bool: return slots[i].state == SlotState.READY)
		_status_label.template = "Waiting for everyone to ready up..." if waiting else ""
	else:
		_status_label.template = ""
	# No empty line: the cards keep the room.
	_status_label.visible = _status_label.text != ""


## Online co-op starts once every joined player is ready, however many joined.
func _coop_online_status() -> String:
	var waiting := local_slots().all(func(i: int) -> bool: return slots[i].state == SlotState.READY)
	var text := "Waiting for everyone to ready up..." if waiting else "Ready up to start the run"
	if model.first_free_slot() >= 0:
		text += "  -  more players can still join"
	return text


func _punch_panel(idx: int) -> void:
	if idx >= 0 and idx < _ui.size():
		MenuHelpers.punch(_ui[idx]["panel"])
