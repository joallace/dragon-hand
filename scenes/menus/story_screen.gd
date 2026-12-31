class_name StoryScreen
extends Control
## Story mode's screen (docs/SPEC_story.md §4, §8). Built in code.
##
## No run: pick a fighter and start one (StoryFighterSelect: big preview,
## stat card, portrait strip, the Difficulty button). A run: the world map
## (StoryMapView, a globe with the miniature on the run's node) behind a
## panel: a StoryCard (the picked stage's picture, the player's portrait,
## health bar and gold) with what can be done there: Fight (on the next fight's node:
## Game.start_story_stage), Shop (shop nodes: a StoryShopPanel until Done),
## Give (give nodes), a Go button per exit (two at a fork, each naming its
## general; focusing one rings its node), Abandon Run (confirmed), Main
## Menu (the run stays saved). A general just beaten: first the choice of one
## of its powers (StoryBoonPanel), then the map. Going is a run operation (StoryRun.move_to,
## saved: every node is a suspend point), then the miniature walks there
## while the panel waits. The globe spins by drag or right stick. A new run
## opens with the camera swinging in on the globe (any press skips it), the
## panel sliding in after it. A spent continue shows the retry. A run that just
## ended shows its outcome over the new-run setup.
##
## The run comes from Game.story_run, else the suspend file (StorySave). A
## run still marked in a stage when this screen opens was quit mid-stage:
## it is lost (no save inside a stage).
##
## Solo: the fighter plays on the device used last (Prompts.last_kind /
## last_pad).
##
## A party (StoryRun.is_party, gathered in the lobby's Story tab, on the
## devices in Game.story_devices) shares this one screen, so one player acts
## at a time (`acting`): the leader (the first one here) on the map, then
## each in turn picks their power, shops (Shop) and gives (Give); another
## player's pad or keyboard does nothing meanwhile (`may_act`). The mouse
## and devices nobody plays on always work, and so does everyone's while the
## acting player's pad is unplugged. Fight asks everyone here to confirm
## (`_readying`). A player who isn't here is a CPU in the fights; the leader
## picks their powers. A party's run that ended offers another one, in the
## lobby.

const TITLE := "THE DRAGON CLAN"

## Set before Game.goto(Game.SCENE_STORY) with a new run: the map swings in.
static var pending_intro := false

## Tests: replaces Game.goto(path) when valid.
var navigate: Callable
## Tests: replaces Game.start_story_stage(devices) when valid.
var start_stage: Callable
## The path of the last scene change asked for (tests).
var went_to: String = ""

var _col: VBoxContainer
## What _build put on screen (replaced by the next build).
var _root: Control
var _title: Label
var _notice_label: Label
var _prompt_label: PromptLabel
var _list: VBoxContainer
## The new-run setup (no run), else null.
var _select: StoryFighterSelect
## The setup's picks, kept across rebuilds (a rotation).
var _pick := 0
var _difficulty := -1
## Shown once: an ended run's outcome or a dropped save.
var _notice: String = ""
var _prompt: ConfirmPrompt
## The shop panel is open (in place of the ladder).
var _shopping := false
var _shop: StoryShopPanel
## The choice of a beaten general's power, before anything else of the run.
var _boon: StoryBoonPanel
## Upright screen (648 wide): the map panel goes under the globe.
var _portrait := false
## The world map behind the panel (a run), the run and orientation it was
## set up for, and the panel.
var _map_view: StoryMapView
var _map_run: StoryRun
var _map_portrait := false
var _panel: PanelContainer
var _card: StoryCard
## Exit whose Go button has the focus (-1 = none).
var _cursor_exit := -1
## The miniature is walking to the node just moved to: the panel waits.
var _walking := false
## Party: the give stop goes round the players, like the shop (_shopping).
var _giving := false
## Whose turn it is there (an index into the run's players).
var _turn_at := 0
## Party: Fight was pressed, everyone here confirms (player index -> true).
var _readying := false
var _confirmed: Dictionary = {}
## A party's run just ended: its outcome and the way to another one.
var _party_over := false
## Tests: the connected pads (Array of device ids) when set.
var pads_override: Variant = null


func _ready() -> void:
	MenuHelpers.setup_screen(self)
	add_child(AnimatedBackground.new())
	_restore_run()
	resized.connect(_fit)
	Settings.video_applied.connect(_fit)
	Input.joy_connection_changed.connect(_on_pad_changed)
	MenuHelpers.follow_orientation(self, func(portrait: bool) -> void:
		_portrait = portrait
		_build())
	if pending_intro and _panel != null:
		_play_intro()
	pending_intro = false


func _exit_tree() -> void:
	if Settings.video_applied.is_connected(_fit):
		Settings.video_applied.disconnect(_fit)


## Game.story_run, else the suspend file; a run left mid-stage is lost.
func _restore_run() -> void:
	if Game.story_run == null:
		var loaded := StorySave.load_run()
		match loaded["status"]:
			StorySave.Status.OK:
				Game.story_run = loaded["run"]
			StorySave.Status.OTHER_VERSION, StorySave.Status.BROKEN:
				_notice = "A saved run from another version was dropped."
				StorySave.clear()
	var run := Game.story_run
	if run == null:
		return
	if run.in_stage:
		run.abandon()
	if run.is_over():
		_end_run(run)


## `run` is over: its outcome goes over what comes next (the new-run setup,
## or a party's way back to the lobby).
func _end_run(run: StoryRun) -> void:
	_notice = outcome_text(run)
	_readying = false
	_party_over = run.is_party()
	StorySave.clear(run.is_party())
	Game.story_run = null


# --- party --------------------------------------------------------------------

func is_party() -> bool:
	return Game.story_run != null and Game.story_run.is_party()


## Input of player `k` (index into the run's players), {} when unknown.
func _device_of(k: int) -> Dictionary:
	return Game.story_devices[k] if k >= 0 and k < Game.story_devices.size() else {}


## The run's players on this machine (indices); the others are CPUs.
func players_here() -> Array[int]:
	var out: Array[int] = []
	for k in Game.story_run.players.size():
		if not bool(_device_of(k).get("cpu", false)):
			out.append(k)
	return out


## Who picks the route: the first player here.
func leader() -> int:
	var here := players_here()
	return here[0] if not here.is_empty() else 0


## Whose input counts now (an index into the run's players).
func acting() -> int:
	if _boon != null:
		for k in Game.story_run.players.size():
			if int(Game.story_run.players[k]["slot"]) == _boon.slot and k in players_here():
				return k
	elif _shopping or _giving:
		return _turn_at
	return leader()


## Player `k`'s device is there (a pad may have been unplugged).
func _is_connected(k: int) -> bool:
	var d := _device_of(k)
	if int(d.get("device_kind", Bindings.Kind.KEYBOARD)) != Bindings.Kind.PAD:
		return true
	var pads: Array = pads_override if pads_override is Array else Array(Input.get_connected_joypads())
	return int(d.get("device_id", -1)) in pads


## A pad nobody plays on takes the place of a party's missing one (it may
## come back under another id); one going away may leave everyone else ready.
func _on_pad_changed(device: int, connected: bool) -> void:
	if not is_party():
		return
	if connected:
		var missing := -1
		for k in players_here():
			var d := _device_of(k)
			if int(d.get("device_kind", -1)) != Bindings.Kind.PAD:
				continue
			if int(d["device_id"]) == device:
				return
			if missing < 0 and not _is_connected(k):
				missing = k
		if missing >= 0:
			Game.story_devices[missing]["device_id"] = device
	elif _readying and _all_confirmed():
		_start_fight()


## The players here on the device `event` came from (two keyboard players
## share one).
func _owners_of(event: InputEvent) -> Array[int]:
	var out: Array[int] = []
	var kind := -1
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		kind = Bindings.Kind.PAD
	elif event is InputEventKey:
		kind = Bindings.Kind.KEYBOARD
	if kind < 0:
		return out
	for k in players_here():
		var d := _device_of(k)
		if int(d.get("device_kind", -1)) == kind and (kind != Bindings.Kind.PAD or int(d["device_id"]) == event.device):
			out.append(k)
	return out


## `event` may steer the screen now: not from a player whose turn it isn't.
func may_act(event: InputEvent) -> bool:
	if not is_party():
		return true
	var owners := _owners_of(event)
	var k := acting()
	return owners.is_empty() or k in owners or not _is_connected(k)


## "P2" of player `k` of the run.
static func tag_of(run: StoryRun, k: int) -> String:
	return "P%d" % (int(run.players[k]["slot"]) + 1)


## Start going round the players here (shop, give stop).
func _first_turn() -> void:
	_turn_at = leader()


## The next player's turn, or back to the map after the last.
func _next_turn() -> void:
	if is_party():
		for k in players_here():
			if k > _turn_at:
				_turn_at = k
				_build()
				return
	_shopping = false
	_giving = false
	_build()


## Everyone here has to confirm the fight, but those whose pad is gone.
func _all_confirmed() -> bool:
	return players_here().all(func(k: int) -> bool: return _confirmed.has(k) or not _is_connected(k))


## Player `k` is ready to fight; the last one starts it.
func confirm(k: int) -> void:
	if not _readying or _confirmed.has(k):
		return
	_confirmed[k] = true
	Sfx.play(&"ui_confirm")
	if _all_confirmed():
		_start_fight()
	else:
		_build()


func _cancel_ready() -> void:
	_readying = false
	_confirmed.clear()
	Sfx.play(&"ui_back")
	_build()


## Keys and pads while everyone confirms: accept = that player is ready (two
## keyboard players: one press each), back = nobody is.
func _ready_input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion
			or event is InputEventAction):
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel"):
		_cancel_ready()
	elif event.is_action_pressed("ui_accept"):
		for k in _owners_of(event):
			if not _confirmed.has(k):
				confirm(k)
				return


# --- screen -------------------------------------------------------------------

## The world map's track while there is a run; "" (the menus' track) while
## picking a fighter. Music picks this up on the scene change, and when a
## run starts or ends here (follow_scene).
func music_track() -> StringName:
	return Tuning.music.story_map_track if Game.story_run != null else &""


static func outcome_text(run: StoryRun) -> String:
	if run.result == StoryRun.CLEARED:
		return "RUN CLEARED! The clan's leader has fallen."
	return "RUN OVER: you fell at stage %d of %d." % [run.stage + 1, run.stage_count()]


func _build() -> void:
	if _root != null:
		remove_child(_root)
		_root.queue_free()
	if _select != null:
		_pick = _select.pick
		_difficulty = _select.difficulty_index()
	_select = null
	var u := UiTheme.tuning()
	_col = VBoxContainer.new()
	_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_col.add_theme_constant_override("separation", u.list_separation)
	_title = MenuHelpers.title(TITLE)
	MenuHelpers.fit_title(_title, _portrait)
	_col.add_child(_title)
	_notice_label = null
	_prompt_label = null
	if not _notice.is_empty():
		var n := MenuHelpers.label(_notice, &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
		n.name = "Notice"
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_notice_label = n
		_col.add_child(n)
	_shop = null
	_boon = null
	_panel = null
	_card = null
	_cursor_exit = -1
	if Game.story_run == null:
		_shopping = false
		_giving = false
		_drop_map_view()
		if _party_over:
			_build_party_over()
		else:
			_build_setup()
		return
	if Game.story_run.boon_slot() >= 0:
		_col.queue_free()
		_col = null
		_build_boon(Game.story_run)
		return
	_ensure_map_view(Game.story_run)
	_map_view.spin_enabled = not (_shopping and Game.story_run.shop_open())
	_map_view.dimmed = not _map_view.spin_enabled
	_map_view.visible = _map_view.spin_enabled  # the shop has the screen to itself
	if _shopping and Game.story_run.shop_open():
		_build_shop(Game.story_run)
	else:
		_shopping = false
		_build_map_panel(Game.story_run)
		return
	_finish_column()


## The centred column's prompt, and the column on screen.
func _finish_column() -> void:
	_prompt_label = MenuHelpers.prompt("{accept} select     {back} back" if _shop == null
			else "{accept} buy     {back} done")
	if _shop != null:
		_prompt_label.touch_template = "Tap to look, tap again to buy"
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(_prompt_label)
	_root = MenuHelpers.centered(_col)
	add_child(_root)
	_fit()
	if _shop == null:
		MenuHelpers.focus_first(_list)


## A party's run ended: another one with the same players, or the menu.
func _build_party_over() -> void:
	var again := MenuHelpers.button("New Run", _on_play_together)
	again.name = "NewRun"
	var menu := MenuHelpers.button("Main Menu", _on_main_menu)
	menu.name = "MainMenuButton"
	_list = MenuHelpers.vlist([again, menu])
	_list.name = "Buttons"
	_col.add_child(_list)
	_finish_column()


func _fit() -> void:
	if _col == null or not is_inside_tree() or size.x <= 0.0:
		return
	var u := UiTheme.tuning()
	if _panel != null:
		_fit_panel()
		return
	var m := u.settings_margin_portrait if _portrait else u.settings_margin
	var avail_w := maxf(size.x - 2.0 * m.x, 0.0)
	var back := MenuHelpers.back_button_rect()
	var top_clearance := (back.end.y + u.back_clearance_gap) if _portrait else m.y
	if _col.get_parent() is CenterContainer:
		var cc := _col.get_parent() as CenterContainer
		cc.offset_left = m.x
		cc.offset_right = -m.x
		cc.offset_top = top_clearance
		cc.offset_bottom = -m.y
	MenuHelpers.fit_label_width(_title, avail_w, u.title_font_portrait if _portrait else u.font_title,
			u.main_menu_title_min_font)
	_title.custom_minimum_size.y = 0.0
	if _notice_label != null:
		_notice_label.custom_minimum_size.x = minf(avail_w, u.story_text_width)
	if _prompt_label != null:
		_prompt_label.custom_minimum_size.x = minf(avail_w, u.story_text_width)
	if _list != null:
		var btn_w := minf(u.button_min_size.x, avail_w)
		for c in _list.get_children():
			if c is Control:
				(c as Control).custom_minimum_size.x = btn_w
	if _shop != null:
		var avail_h := maxf(size.y - top_clearance - m.y - u.shop_prompt_height
				- _col.get_theme_constant("separation"), 0.0)
		_shop.fit_to(avail_w, avail_h)


## The map panel: a column down the left (landscape, under the back
## button's row) or a band along the bottom (upright), the globe showing
## around it.
func _fit_panel() -> void:
	var u := UiTheme.tuning()
	var m := u.story_map_panel_margin
	var back := MenuHelpers.back_button_rect()
	var top := back.end.y + u.back_clearance_gap
	if _portrait:
		_panel.anchor_left = 0.0
		_panel.anchor_right = 1.0
		_panel.anchor_top = 1.0 - u.story_map_panel_portrait_ratio
		_panel.anchor_bottom = 1.0
		_panel.offset_left = m.x
		_panel.offset_right = -m.x
		_panel.offset_top = 0.0
		_panel.offset_bottom = -m.y
	else:
		var w := minf(u.story_map_panel_width, maxf(size.x - 2.0 * m.x, 0.0))
		_panel.anchor_left = 0.0
		_panel.anchor_right = 0.0
		_panel.anchor_top = 0.0
		_panel.anchor_bottom = 1.0
		_panel.offset_left = m.x
		_panel.offset_right = m.x + w
		_panel.offset_top = top
		_panel.offset_bottom = -m.y
	if _list != null:
		for c in _list.get_children():
			if c is Control:
				(c as Control).custom_minimum_size.x = 0.0


func _build_shop(run: StoryRun) -> void:
	_shop = StoryShopPanel.create(run, int(run.players[_turn_at if is_party() else 0]["slot"]), _portrait)
	_shop.closed.connect(_on_shop_closed)
	_list = null
	_title.visible = false  # its room goes to the previews
	_col.add_child(_shop)


## A general just fell: pick one of its powers. Closing it goes on to the
## next player's pick, or the map.
func _build_boon(run: StoryRun) -> void:
	_drop_map_view()
	_boon = StoryBoonPanel.create(run, run.boon_slot(), _portrait)
	_boon.closed.connect(_build)
	_boon.left.connect(_on_main_menu)
	_root = _boon
	add_child(_root)


## Open the shop (the ladder's Shop button); a party goes in one by one.
func open_shop() -> void:
	_shopping = true
	_first_turn()
	_build()


func _on_shop_closed() -> void:
	_next_turn()


## The new-run setup fills the screen (title, notice, the fighter select,
## the prompt) instead of the centred column.
func _build_setup() -> void:
	var u := UiTheme.tuning()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := u.settings_margin_portrait if _portrait else u.story_select_margin
	margin.add_theme_constant_override("margin_left", int(m.x))
	margin.add_theme_constant_override("margin_right", int(m.x))
	margin.add_theme_constant_override("margin_top", int(m.y))
	margin.add_theme_constant_override("margin_bottom", int(m.y))
	_col.alignment = BoxContainer.ALIGNMENT_BEGIN
	_col.add_theme_constant_override("separation", u.story_select_separation)
	margin.add_child(_col)
	var difficulty := _difficulty if _difficulty >= 0 else u.story_difficulty_default
	_select = StoryFighterSelect.create(MenuHelpers.character_ids(), _pick, difficulty, _portrait)
	_select.start_requested.connect(_on_start_run)
	_select.party_requested.connect(_on_play_together)
	_select.main_menu_requested.connect(_on_main_menu)
	_col.add_child(_select)
	var hint := MenuHelpers.prompt("{left_right} fighter     {accept} select     {back} back")
	hint.touch_template = "Tap a fighter, then Start Run"
	_col.add_child(hint)
	_list = null
	_root = margin
	add_child(_root)
	_fit()
	_select.focus_default()


## The world map fills the screen behind the panel (kept across rebuilds,
## so a walk goes on through them); a new run sets it up again.
func _ensure_map_view(run: StoryRun) -> void:
	if _map_view != null and _map_run == run and _map_portrait == _portrait:
		_map_view.refresh()
		return
	if _map_view == null:
		_map_view = StoryMapView.new()
		_map_view.name = "Map"
		_map_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_map_view.arrived.connect(_on_arrived)
		_map_view.intro_finished.connect(_reveal_panel)
		add_child(_map_view)
		# Over the animated background, under the panel.
		move_child(_map_view, mini(1, get_child_count() - 1))
	_map_run = run
	_map_portrait = _portrait
	_map_view.setup(run, _portrait)
	if _walking:
		# The rebuilt globe stands the miniature on the run's node (the walk
		# it was on is gone): it has arrived.
		_on_arrived.call_deferred(run.node)


func _drop_map_view() -> void:
	if _map_view != null:
		_map_view.queue_free()
	_map_view = null
	_map_run = null
	_walking = false


## The map's panel: the card (stage picture, player), and what can be done
## here (fight, shop, give, walk on), then Abandon Run / Main Menu. Beside
## the map (landscape) or under it (upright).
func _build_map_panel(run: StoryRun) -> void:
	var u := UiTheme.tuning()
	_panel = PanelContainer.new()
	_panel.name = "MapPanel"
	_panel.add_theme_stylebox_override("panel", UiTheme.panel_box(u.color_gold, u))
	_col.alignment = BoxContainer.ALIGNMENT_BEGIN
	_panel.add_child(_col)
	_col.add_theme_constant_override("separation", u.story_map_card_separation)
	_title.queue_free()  # the globe and the stage's picture are the header
	_title = null
	_card = StoryCard.create(run, _portrait)
	_col.add_child(_card)
	if run.retrying:
		var r := MenuHelpers.label("Continue used: one more try at stage %d." % (run.stage + 1), &"",
				HORIZONTAL_ALIGNMENT_CENTER)
		r.name = "Retry"
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_col.add_child(r)
	if run.current_kind() == StoryMapNode.Kind.GIVE:
		var g := StoryCard.coin_label(run.given_gold, "GivenGold")
		g.name = "Given"
		var l := MenuHelpers.label("Given back so far")
		g.add_child(l)
		g.move_child(l, 0)
		_col.add_child(g)
	var buttons: Array = []
	if _readying:
		buttons = _ready_buttons(run)
	elif _giving:
		buttons = _give_buttons(run)
	elif run.at_fight():
		var who := MenuHelpers.character_name(run.boss_for(run.stage))
		var fight := MenuHelpers.button(("Retry: %s" if run.retrying else "Fight: %s") % who, _on_fight, _walking)
		fight.name = "FightButton"
		fight.icon = CharacterRegistry.portrait(run.boss_for(run.stage))
		buttons.append(fight)
	if run.shop_open():
		var shop := MenuHelpers.button("Shop", open_shop, _walking)
		shop.name = "ShopButton"
		buttons.append(shop)
	if run.current_kind() == StoryMapNode.Kind.GIVE and not _giving:
		if is_party():
			var give := MenuHelpers.button("Give gold", open_give, _walking)
			give.name = "GiveButton"
			give.icon = StoryCard.COIN
			buttons.append(give)
		else:
			buttons.append(_give_button(run, 0))
	for j in run.exits() if not _giving and not _readying else PackedInt32Array():
		var go := MenuHelpers.button(exit_text(run, j), _on_go.bind(j), _walking)
		go.name = "Go%d" % j
		go.icon = CharacterRegistry.portrait(run.node_general(j)) if run.map().node(j).is_fight() else StoryCard.COIN
		go.focus_entered.connect(_look_at_node.bind(j))
		go.mouse_entered.connect(_show_node.bind(j))
		go.mouse_exited.connect(func() -> void: _show_node(_cursor_exit))
		buttons.append(go)
	var abandon := MenuHelpers.button("Abandon", _on_abandon, _walking or _readying)
	abandon.name = "AbandonButton"
	var menu := MenuHelpers.button("Main Menu", _on_main_menu, _walking or _readying)
	menu.name = "MainMenuButton"
	for b: Button in buttons:
		b.add_theme_constant_override("icon_max_width", u.story_map_button_icon)
	for b: Button in buttons + [abandon, menu]:
		b.add_theme_constant_override("line_spacing", u.story_map_button_line_spacing)
		b.add_theme_font_size_override("font_size", u.story_map_button_font)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # the panel's width, not the text's
		if not String(b.name).begins_with("Go"):
			b.focus_entered.connect(_look_at_node.bind(-1))
	if _map_view != null:
		_map_view.pick(-1)
	# The node's actions scroll in the height left (a fork's two Go buttons
	# on a short screen); Abandon / Main Menu share the row under them.
	var scroll := ScrollContainer.new()
	scroll.name = "ActionScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = MenuHelpers.vlist(_two_to_a_row(buttons) if _readying else buttons, false)
	_list.name = "Buttons"
	_list.add_theme_constant_override("separation", u.story_map_button_separation)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_col.add_child(scroll)
	_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.name = "LeaveRow"
	for b: Button in [abandon, menu]:
		b.autowrap_mode = TextServer.AUTOWRAP_OFF  # short labels, one line each
		b.custom_minimum_size.x = 0.0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_col.add_child(row)
	if not buttons.is_empty():
		var last: Button = buttons.back()
		last.focus_neighbor_bottom = last.get_path_to(abandon)
		abandon.focus_neighbor_top = abandon.get_path_to(last)
		menu.focus_neighbor_top = menu.get_path_to(last)
	_prompt_label = MenuHelpers.prompt("{accept} select    {back} back    {rstick} spin")
	_prompt_label.key_template = "{accept} select    {back} back    Drag to spin"
	_prompt_label.touch_template = "Drag the globe to spin it"
	if _readying:
		_prompt_label.set_prompt("Everyone: {accept} ready    {back} cancel")
		_prompt_label.touch_template = "Tap your name when you are ready"
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(_prompt_label)
	_root = _panel
	add_child(_root)
	_fit()
	_panel.visible = not _map_view.is_intro()
	_map_view.cover = _panel
	if not _walking and _panel.visible:
		MenuHelpers.focus_first(_list)


## Gold one Give press of player `k` hands over: Tuning.story.give_step, or
## what they have left.
static func give_amount(run: StoryRun, k := 0) -> int:
	var gold := int(run.players[k]["gold"]) if k < run.players.size() else 0
	return clampi(gold, 1, Tuning.story.give_step)


func _give_button(run: StoryRun, k: int) -> Button:
	var amount := give_amount(run, k)
	var give := MenuHelpers.button(("%s gives %d" % [tag_of(run, k), amount]) if is_party() else "Give %d" % amount,
			_on_give, _walking or run.can_give(int(run.players[k]["slot"]), amount) != "")
	give.name = "GiveButton"
	give.icon = StoryCard.COIN
	return give


## A party's give stop: the player whose turn it is gives, then the next.
func _give_buttons(run: StoryRun) -> Array:
	var done := MenuHelpers.button("%s is done" % tag_of(run, _turn_at), _next_turn)
	done.name = "GiveDone"
	return [_give_button(run, _turn_at), done]


## Open the give stop to the party, one by one.
func open_give() -> void:
	_giving = true
	_first_turn()
	_build()


## Everyone confirms the fight: a row per player here (a click or a tap
## counts as theirs; keys and pads: _ready_input).
func _ready_buttons(run: StoryRun) -> Array:
	var out: Array = []
	for k in players_here():
		var on := _confirmed.has(k)
		var b := MenuHelpers.button("%s  %s" % [tag_of(run, k), "READY!" if on else "ready?"], confirm.bind(k), on)
		b.name = "Ready%d" % k
		out.append(b)
	return out


## Rows of two of `buttons`, so all four players' show without scrolling.
static func _two_to_a_row(buttons: Array) -> Array:
	var rows: Array = []
	for i in buttons.size():
		if i % 2 == 0:
			rows.append(HBoxContainer.new())
		var b := buttons[i] as Button
		b.custom_minimum_size.x = 0.0  # half the panel, not a menu button's width
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(rows[-1] as HBoxContainer).add_child(b)
	return rows


## Look at exit `j` (the cursor is on its button): its ring pulses and the
## card shows its stage; -1 = back to where the run stands.
func _look_at_node(j: int) -> void:
	if _walking or _map_view == null or _card == null or Game.story_run == null:
		return
	_cursor_exit = j
	_map_view.recenter()
	_show_node(j)


## Ring exit `j` and show its stage on the card (the mouse over its button:
## the view stays where the player spun it).
func _show_node(j: int) -> void:
	if _walking or _map_view == null or _card == null or Game.story_run == null:
		return
	_map_view.pick(j)
	_card.show_node(j if j >= 0 else Game.story_run.node)


## The new run's opening ended: the panel slides in from its edge.
func _reveal_panel() -> void:
	if _panel == null or _panel.visible:
		return
	var u := UiTheme.tuning()
	_panel.visible = true
	_fit()
	var at := _panel.position
	_panel.modulate.a = 0.0
	_panel.position += Vector2(0, u.story_map_panel_in_slide) if _portrait else Vector2(-u.story_map_panel_in_slide, 0)
	var tw := _panel.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, u.story_map_panel_in_seconds)
	tw.tween_property(_panel, "position", at, u.story_map_panel_in_seconds)
	tw.chain().tween_callback(_fit)  # the window may have been resized meanwhile
	MenuHelpers.focus_first(_list)


## An exit's button: "Go to Great Wall\nvs Furnace" (a fork offers two),
## "Go to Shopping Terceirão\nShop", "Go to Dragon Clan HQ\nClan leader".
static func exit_text(run: StoryRun, j: int) -> String:
	var m := run.map()
	var n := m.node(j)
	var name := StoryMapView.node_name(m, j)
	match n.kind:
		StoryMapNode.Kind.STAGE:
			return "Go to %s\nvs %s" % [name, MenuHelpers.character_name(run.node_general(j))]
		StoryMapNode.Kind.HQ:
			return "Go to %s\nClan leader" % name
		StoryMapNode.Kind.SHOP:
			return "Go to %s\nShop" % name
		StoryMapNode.Kind.GIVE:
			return "Go to %s\nGive gold back" % name
	return "Go to %s" % name


## The device this machine's player uses: the one used last.
static func local_device() -> Dictionary:
	var kind := Prompts.last_kind
	return {"device_kind": kind, "device_id": Prompts.last_pad if kind == Bindings.Kind.PAD else -1}


func _on_start_run() -> void:
	if _select == null or _select.picked_id() == &"":
		return
	var characters: Array[StringName] = [_select.picked_id()]
	# The Difficulty pick isn't used yet (no difficulty system).
	Game.story_run = StoryRun.create(randi() & 0x7FFFFFFF, characters)
	Game.story_devices = []
	StorySave.save(Game.story_run)
	_notice = ""
	_build()
	_play_intro()
	Music.follow_scene()


## A new run: the camera swings in on the globe, the panel comes after it.
func _play_intro() -> void:
	_panel.visible = false
	_map_view.play_intro()


## A party is gathered in the lobby's Story tab, the last one's players
## seated again.
func _on_play_together() -> void:
	Lobby.pending_mode = MatchConfig.Mode.STORY
	Lobby.pending_players = true
	_goto(Game.SCENE_LOBBY)


## Fight: a party confirms first.
func _on_fight() -> void:
	if is_party() and players_here().size() > 1:
		_readying = true
		_confirmed.clear()
		confirm(leader())
		return
	_start_fight()


func _start_fight() -> void:
	_readying = false
	var devices: Array = Game.story_devices if is_party() else [local_device()]
	if start_stage.is_valid():
		Game.story_run.begin_stage()
		StorySave.save(Game.story_run)
		start_stage.call(devices)
		return
	Game.start_story_stage(devices)


## Walk to exit `j`: a run operation (saved: every node is a suspend
## point), then the miniature walks there; the panel waits for it.
func _on_go(j: int) -> void:
	var run := Game.story_run
	if run == null or _walking or not run.move_to(j):
		return
	StorySave.save(run)
	_walking = true
	_build()
	if _map_view != null:
		_map_view.walk_to(j)
	else:
		_on_arrived(j)


func _on_arrived(_node: int) -> void:
	if not _walking:
		return
	_walking = false
	_build()


func _on_give() -> void:
	var run := Game.story_run
	if run == null or run.players.is_empty():
		return
	var k := _turn_at if _giving else 0
	if run.give(int(run.players[k]["slot"]), give_amount(run, k)):
		StorySave.save(run)
	_build()
	var b := find_child("GiveButton", true, false) as Button
	if b != null and not b.disabled:
		b.grab_focus()


func _on_abandon() -> void:
	_prompt = ConfirmPrompt.open(self, "Abandon this run?", "Abandon", "Keep")
	_prompt.resolved.connect(_on_abandon_resolved)


func _on_abandon_resolved(yes: bool) -> void:
	_prompt = null
	if not yes or Game.story_run == null:
		MenuHelpers.focus_first(_list)
		return
	Game.story_run.abandon()
	_end_run(Game.story_run)
	_build()
	Music.follow_scene()


func _on_main_menu() -> void:
	_goto(Game.SCENE_MAIN_MENU)


func _goto(path: String) -> void:
	went_to = path
	if navigate.is_valid():
		navigate.call(path)
	else:
		Game.goto(path)


## Any press skips a new run's opening (and does nothing else); a party's
## players only act on their turn (before the focused button sees it).
func _input(event: InputEvent) -> void:
	if _map_view == null or not _map_view.is_intro():
		if _readying:
			_ready_input(event)
		elif not may_act(event):
			get_viewport().set_input_as_handled()
		return
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventJoypadButton
			or event is InputEventMouseButton or event is InputEventAction):
		_map_view.skip_intro()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _prompt != null or _shop != null or _boon != null:
		return  # those panels handle their own back
	if event.is_action_pressed("ui_cancel"):
		if _giving:
			_next_turn()
		else:
			_on_main_menu()
		get_viewport().set_input_as_handled()
	elif get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed("ui_up")
			or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_accept")
			or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		if _select != null:
			_select.focus_default()
		else:
			MenuHelpers.focus_first(_list)
		get_viewport().set_input_as_handled()
