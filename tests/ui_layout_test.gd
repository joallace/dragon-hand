extends Node
## Headless layout test: every menu screen / overlay must fit the base
## viewport (1152x648, project.godot's default with canvas_items/expand), a
## wider one, and the upright ones (Settings swaps the base to 648x1152 on a
## portrait window: a phone's 648-wide canvas, an upright tablet's 864x1152),
## with the smooth and the pixel UI. Each screen is instantiated in a SubViewport of that size;
## after the containers sort, every visible Control's global rect must lie
## inside the viewport. Children of ScrollContainers are skipped (clipping
## there is intended); the ScrollContainer itself is checked.
##   godot --headless res://tests/ui_layout_test.tscn [-- size=648x1152]

const SIZES: Array[Vector2i] = [
	Vector2i(1152, 648), Vector2i(1600, 648), Vector2i(648, 1152), Vector2i(518, 1120), Vector2i(864, 1152),
]
## Pixel look off, then on (its UI swaps fonts).
const PIXEL_SIZES: Array[int] = [1, 3]
## A realistic long SDL pad name, to check device labels clip.
const LONG_PAD_NAME := "PS5 DualSense Wireless Controller (Bluetooth, Extended Report Mode)"
const TOLERANCE := 1.0
## The landscape canvas at 150% UI scale (1152x648 / 1.5).
const BIG_UI_SCALE_SIZE := Vector2i(768, 432)
## Online co-op: fake remote peers and a profile name of Tuning.net.name_max_len.
const REMOTE_PEERS: Array[int] = [7, 8, 9]
const LONG_PLAYER_NAME := "Supercalifragili"

var _fails := 0
var _vp: SubViewport


func _ready() -> void:
	# Desktop with room codes too: the widest room bar / hints / join screen.
	var real_webrtc := PlatformCaps.webrtc
	PlatformCaps.webrtc = true
	# Both skins, whatever the shared user://video.cfg says: the pixel look's
	# UI has its own (wider) faces. Never saved.
	var real_pixel := Settings.video.pixel_size
	# `-- size=648x1152`: one size only (quicker while fixing a layout).
	var sizes := SIZES
	for a in OS.get_cmdline_user_args():
		if a.begins_with("size="):
			var wh := a.trim_prefix("size=").split("x")
			sizes = [Vector2i(int(wh[0]), int(wh[1]))]
	for pixel: int in PIXEL_SIZES:
		Settings.video.set_pixel_size(pixel)
		Settings.video_applied.emit()
		for s in sizes:
			_vp = SubViewport.new()
			_vp.size = s
			_vp.gui_disable_input = true
			add_child(_vp)
			await _run_all("%s%s" % [s, " pixel" if pixel > 1 else ""])
			_vp.queue_free()
			await frames(2)
	await _check_big_ui_scale()
	Settings.video.set_pixel_size(real_pixel)
	Settings.video_applied.emit()
	PlatformCaps.webrtc = real_webrtc
	print("UI_LAYOUT %s (%d failures)" % ["OK" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


## Landscape at 150% UI scale: the versus results' row of buttons still fits
## across; and the arrows of the Controls' compact rows stay inside them.
func _check_big_ui_scale() -> void:
	_vp = SubViewport.new()
	_vp.size = BIG_UI_SCALE_SIZE
	_vp.gui_disable_input = true
	add_child(_vp)
	var saved := Game.last_result
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = MenuHelpers.character_ids()[0]
		cfg.players.append(p)
	Game.last_result = {"winner_slot": 0, "wins": PackedInt32Array([2, 1]), "config": cfg}
	var r := (load(Game.SCENE_RESULTS) as PackedScene).instantiate() as ResultsScreen
	_vp.add_child(r)
	await frames(4)
	var span := r._list.get_global_rect()
	check(r._list.get_child_count() == 3 and span.position.x >= -TOLERANCE and span.end.x <= _vp.size.x + TOLERANCE,
			"150%% UI scale: the results buttons fit across (%s)" % span)
	r.queue_free()
	Game.last_result = saved
	var c := (load(Game.SCENE_CONTROLS) as PackedScene).instantiate() as ControlsScreen
	_vp.add_child(c)
	await frames(4)
	var inside := true
	for a in c._player_sel.arrows:
		inside = inside and c._player_sel.get_global_rect().encloses(a.get_global_rect()) \
				and absf(a.get_global_rect().get_center().y - c._player_sel.get_global_rect().get_center().y) <= TOLERANCE
	check(inside and c._player_sel.arrows.size() == 2, "compact rows keep their arrows inside, centred")
	c.queue_free()
	_vp.queue_free()
	await frames(2)


func _run_all(tag: String) -> void:
	await _check_main_menu(tag)
	await _check_story(tag)
	await _check_settings(tag)
	await _check_scene(Game.SCENE_JOIN_ONLINE, "join online (room code + address) " + tag)
	await _check_how_to_play(tag)
	await _check_confirm_prompt(tag)
	await _check_background_tab_warning(tag)
	await _check_scene(Game.SCENE_CONTROLS, "controls screen (pad) " + tag)
	await _check_controls_keyboard(tag)
	await _check_controls_overlay(tag)
	for m in [MatchConfig.Mode.LOCAL_VERSUS, MatchConfig.Mode.COOP]:
		await _check_join(m, tag)
	await _check_touch_lobby(tag)
	await _check_results(tag)
	await _check_online_coop_lobby(tag)
	await _check_online_coop_results(tag)
	await _check_pause_menu(tag)
	await _check_pad_setup(tag)
	await _check_loading_curtain(tag)


func check(cond: bool, what: String) -> void:
	print("%s: %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Out-of-bounds visible controls under `root` (outside any ScrollContainer).
func overflows(root: Node) -> PackedStringArray:
	var out: PackedStringArray = []
	var bounds := Rect2(Vector2.ZERO, Vector2(_vp.size)).grow(TOLERANCE)
	_collect(root, bounds, out)
	return out


func _collect(n: Node, bounds: Rect2, out: PackedStringArray) -> void:
	if n is Control:
		var c := n as Control
		if not c.is_visible_in_tree():
			return
		var r := c.get_global_rect()
		if not bounds.encloses(r):
			var desc := "%s(%s) rect=%s" % [c.get_class(), c.name, r]
			if c is Label or c is Button:
				desc += " text=%s" % c.get("text").c_escape().left(40)
			elif c is RichTextLabel:
				desc += " text=%s" % (c as RichTextLabel).get_parsed_text().c_escape().left(60)
			out.append(desc)
		if c is ScrollContainer:
			return
	elif n is CanvasItem and not (n as CanvasItem).visible:
		return
	elif n is CanvasLayer and not (n as CanvasLayer).visible:
		return
	for child in n.get_children():
		_collect(child, bounds, out)


## Visible labels under `root` whose text is cut by their overrun behaviour
## (ellipsis), ignoring labels showing `except`.
func truncated(root: Node, except: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for n in root.find_children("*", "Label", true, false):
		var l := n as Label
		if not l.is_visible_in_tree() or l.text == except or l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING \
				or l.autowrap_mode != TextServer.AUTOWRAP_OFF:
			continue
		var font := l.get_theme_font("font")
		var fs := l.get_theme_font_size("font_size")
		for line in l.text.split("\n"):
			if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > l.size.x + TOLERANCE:
				out.append("%s (width %.0f)" % [line, l.size.x])
	return out


func _assert_fits(root: Node, what: String) -> void:
	await frames(3)
	var bad := overflows(root)
	check(bad.is_empty(), "%s fits the viewport" % what)
	for b in bad.slice(0, 6):
		print("    overflow: ", b)


## A results screen fits with its headline at the pulse's peak. The pulse
## runs on real time, so after a few frames it sits wherever the frames' speed
## left it (near rest on an idle machine, anywhere under load): measure the
## worst case instead. Set and measured in one frame, as a container re-sort
## resets the scale.
func _assert_results_fit(r: ResultsScreen, what: String) -> void:
	await frames(6)
	r._headline.pivot_offset = r._headline.size * 0.5
	r._headline.scale = Vector2.ONE * (1.0 + UiTheme.tuning().results_pulse_amount)
	var bad := overflows(r)
	check(bad.is_empty(), "%s fits the viewport (headline at the pulse's peak)" % what)
	for b in bad.slice(0, 6):
		print("    overflow: ", b)


func _check_scene(path: String, what: String) -> void:
	var n := (load(path) as PackedScene).instantiate()
	_vp.add_child(n)
	await _assert_fits(n, what)
	n.queue_free()
	await frames(1)


func _back_rect() -> Rect2:
	return Rect2(Tuning.touch.back_margin, Tuning.touch.back_min_size)


func _check_main_menu(tag: String) -> void:
	var n := (load(Game.SCENE_MAIN_MENU) as PackedScene).instantiate()
	_vp.add_child(n)
	await _assert_fits(n, "main menu " + tag)
	var title: Label = n.get("_title")
	if title != null:
		var r := title.get_global_rect()
		check(absf(r.get_center().x - _vp.size.x * 0.5) <= 2.0,
				"main menu: DRAGON HAND title is centered (center=%.1f, mid=%.1f) %s" % [
					r.get_center().x, _vp.size.x * 0.5, tag])
	# Clear of the top and bottom edges, the emblem still readable.
	var u := UiTheme.tuning()
	var col := (n.get("_col") as Control).get_global_rect()
	check(minf(col.position.y, _vp.size.y - col.end.y) >= u.main_menu_vertical_margin - TOLERANCE,
			"main menu keeps its top / bottom margin (%.0f, %.0f) %s" % [
				col.position.y, _vp.size.y - col.end.y, tag])
	var emblem := n.get("_emblem") as Control
	check(emblem.size.y > u.main_menu_emblem_min_size, "main menu emblem isn't squeezed to its floor (%.0f) %s" % [
			emblem.size.y, tag])
	n.queue_free()
	await frames(1)


## The story world map mid-run at a fork (the panel's tallest layout: two Go
## buttons naming generals) and the shop, from Game.story_run so the shared
## user:// suspend file is never read.
func _check_story(tag: String) -> void:
	var chars: Array[StringName] = [MenuHelpers.character_ids()[_longest_character()]]
	Game.story_run = StoryRun.create(1, chars)
	Game.story_run.goto_stage(1)
	await _check_scene(Game.SCENE_STORY, "story map " + tag)
	# Shop with the longest playable character name.
	var shop_chars: Array[StringName] = [MenuHelpers.character_ids()[_longest_character()]]
	Game.story_run = StoryRun.create(1, shop_chars)
	Game.story_run.goto_stage(2)
	Game.story_run.players[0]["gold"] = 500
	var s := (load(Game.SCENE_STORY) as PackedScene).instantiate() as StoryScreen
	_vp.add_child(s)
	await frames(2)
	s.open_shop()
	await _assert_fits(s, "story shop " + tag)
	s.queue_free()
	await frames(1)
	# A beaten general's powers: the usual pick, and other generals' (their
	# portraits on the cards) for a player of that very general.
	for who: StringName in [&"brawler", &"dragon_bulwark"]:
		Game.story_run = StoryRun.create(1, [who] as Array[StringName])
		Game.story_run.players[0]["boon"] = &"dragon_bulwark"
		var b := (load(Game.SCENE_STORY) as PackedScene).instantiate() as StoryScreen
		_vp.add_child(b)
		await _assert_fits(b, "story powers (%s) %s" % [who, tag])
		b.queue_free()
		await frames(1)
	# No run: the fighter select (big preview, card, strip, menu).
	Game.story_run = null
	var n := (load(Game.SCENE_STORY) as PackedScene).instantiate() as StoryScreen
	_vp.add_child(n)
	await _assert_fits(n, "story fighter select " + tag)
	var sel := n._select
	check(sel != null, "story fighter select is up " + tag)
	if sel != null:
		check(sel.lineup().size.y >= UiTheme.tuning().story_select_preview_min_height - TOLERANCE,
				"story fighter preview keeps its height (%.0f) %s" % [sel.lineup().size.y, tag])
	n.queue_free()
	await frames(1)


func _check_confirm_prompt(tag: String) -> void:
	for pair: Array in [["Keep these display settings?", "Keep", "Revert", 10.0],
			["Abandon this run?", "Abandon", "Keep playing", 0.0]]:
		var host := Control.new()
		host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_vp.add_child(host)
		var p := ConfirmPrompt.open(host, pair[0], pair[1], pair[2], pair[3])
		await _assert_fits(p, "confirm prompt (%s) %s" % [pair[2], tag])
		host.queue_free()
		await frames(1)


func _check_background_tab_warning(tag: String) -> void:
	var w := BackgroundTabWarning.new()
	w.set_process(false)
	_vp.add_child(w)
	w.show_warning()
	var root := w.get_child(0) as Control
	w.remove_child(root)
	_vp.add_child(root)
	await _assert_fits(root, "background tab warning " + tag)
	root.queue_free()
	w.queue_free()
	await frames(1)


func _check_how_to_play(tag: String) -> void:
	var h := HowToPlayPanel.new()
	_vp.add_child(h)
	await _assert_fits(h, "how-to-play overlay " + tag)
	var scroll := _find(h, func(c: Node) -> bool: return c is ScrollContainer) as ScrollContainer
	check(scroll != null, "how-to-play controls list is in a ScrollContainer " + tag)
	if scroll != null:
		var bar := scroll.get_v_scroll_bar()
		var can_scroll := bar.max_value - bar.page > 1.0
		# The list uses the free height: all of it, or at least half the screen.
		check(scroll.size.y >= minf(bar.max_value, _vp.size.y * 0.5) - TOLERANCE,
				"how-to-play list gets a usable height (%.0f of %.0f) %s" % [scroll.size.y, bar.max_value, tag])
		if can_scroll:
			var before := scroll.scroll_vertical
			h.call("scroll_by", 1)
			await frames(2)
			check(scroll.scroll_vertical > before, "how-to-play scrolls down from the pad/keyboard " + tag)
	h.queue_free()
	await frames(1)


## The settings hub, every tab: the screen fits, and each page's rows fit
## its width (pages scroll only vertically: a wider row would be cut).
func _check_settings(tag: String) -> void:
	var s := (load(SettingsScreen.SCENE_PATH) as PackedScene).instantiate() as SettingsScreen
	_vp.add_child(s)
	for i in s.pages.size():
		s.select_tab(i)
		var page := s.page()
		await _assert_fits(s, "settings (%s) %s" % [page.get("title"), tag])
		var span := page.get_global_rect()
		var wide: PackedStringArray = []
		for n in page.find_children("*", "Control", true, false):
			var c := n as Control
			if not c.is_visible_in_tree():
				continue
			var r := c.get_global_rect()
			if r.position.x < span.position.x - TOLERANCE or r.end.x > span.end.x + TOLERANCE:
				wide.append("%s(%s) %s" % [c.get_class(), c.name, r])
		check(wide.is_empty(), "settings (%s) rows fit the page's width %s" % [page.get("title"), tag])
		for w in wide.slice(0, 4):
			print("    too wide: ", w)
	# Upright, the title clears the top-left corner TouchUi's Back takes.
	if _vp.size.y > _vp.size.x:
		var title := s.find_children("*", "Label", true, false)[0] as Label
		var w := title.get_theme_font(&"font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				title.get_theme_font_size(&"font_size")).x
		var back := Rect2(Tuning.touch.back_margin, Tuning.touch.back_min_size)
		check(title.text == "SETTINGS" and title.get_global_rect().get_center().x - w * 0.5 > back.end.x,
				"settings upright: the title clears the Back button's corner %s" % tag)
		check(s.tab_buttons.all(func(b: Button) -> bool: return not b.get_global_rect().intersects(back)),
				"settings upright: the tabs start below the Back button %s" % tag)
	s.queue_free()
	await frames(1)


func _check_controls_keyboard(tag: String) -> void:
	var cs := (load(Game.SCENE_CONTROLS) as PackedScene).instantiate() as ControlsScreen
	cs.kind = Bindings.Kind.KEYBOARD
	cs.slot = 1
	_vp.add_child(cs)
	await _assert_fits(cs, "controls screen (keyboard P2) " + tag)
	# Longest status line (rebind prompt).
	cs.begin_listen("DODGE_RIGHT")
	await _assert_fits(cs, "controls screen while listening " + tag)
	cs.cancel_listen()
	cs.queue_free()
	await frames(1)


func _check_controls_overlay(tag: String) -> void:
	var cs := ControlsScreen.open_overlay(_vp)
	await _assert_fits(cs.get_parent(), "controls overlay " + tag)
	cs.get_parent().queue_free()
	await frames(1)


func _check_join(m: MatchConfig.Mode, tag: String) -> void:
	var names := {MatchConfig.Mode.LOCAL_VERSUS: "versus", MatchConfig.Mode.COOP: "co-op"}
	var what := "lobby %s " % names[m]
	LobbyModel._memory = {}
	LobbyModel._coop_memory = {}
	Lobby.pending_mode = m
	var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	j.auto_start = false
	_vp.add_child(j)
	await _assert_fits(j, what + "(nobody joined) " + tag)
	j.join(Bindings.Kind.PAD, 0)
	j.join(Bindings.Kind.PAD, 1)
	# Widest values: longest fighter name everywhere, longest level name.
	var longest := _longest_character()
	var low_level := 0
	for s in j.slots:
		s.char_index = longest
		s.cpu_level = low_level
	j.model.cpu_level_all = low_level
	j.model.coop_enemy_level = LobbyModel.LEVEL_ALL  # "<level> (all)": the widest level text
	j.model.coop_ally_level = low_level
	j.model.coop_ally_char = longest
	if m == MatchConfig.Mode.COOP:
		# Every row shown (Waves + ally rows), endless: the longest rules line.
		j.model.coop_structure = CoopConfig.Structure.WAVES
		j.model.coop_ally = true
		j.model.coop_roster = longest + 1
		j.model.coop_waves = Tuning.coop.max_wave_count + 1
		j.model.coop_enemy_count = Tuning.coop.max_enemy_count
		j.model.friendly_fire = true
	elif m == MatchConfig.Mode.LOCAL_VERSUS:
		# A CPU in a seat, named teams, and P1's cursor on it.
		j.model.change_seat(2, Lobby.Row.SEAT_TYPE, 1)
		j.model.slots[2].cpu_level = LobbyModel.LEVEL_ALL
		for s in j.slots:
			s.team = 0
			s.cursor = Lobby.Row.TEAM
	j._refresh()
	for i in j.slots.size():
		if j.slots[i].type == Lobby.SlotType.HUMAN and j.slots[i].state != Lobby.SlotState.EMPTY:
			(j._ui[i]["device"] as Label).text = LONG_PAD_NAME
	await _assert_fits(j, what + "(2 pads joined) " + tag)
	var cut := truncated(j, LONG_PAD_NAME)
	check(cut.is_empty(), what + "shows every row / name untrimmed %s %s" % [tag, cut])
	for c in cut.slice(0, 6):
		print("    trimmed: ", c)
	# P1's cursor on every row of every other seat.
	for target in j.seat_targets_for(0):
		for r in j.model.seat_rows(target):
			j._focus[0] = {"target": target, "row": r}
			j._refresh()
			(j._ui[0]["device"] as Label).text = LONG_PAD_NAME
			(j._ui[1]["device"] as Label).text = LONG_PAD_NAME
			await _assert_fits(j, what + "(P1 on seat %d row %d) %s" % [target + 1, r, tag])
			cut = truncated(j, LONG_PAD_NAME)
			check(cut.is_empty(), what + "seat %d row %d untrimmed %s %s" % [target + 1, r, tag, cut])
	j._focus.clear()
	# The options screen: every rule row and action, the cursor walked to the end.
	j.open_options()
	await _assert_fits(j, what + "(options) " + tag)
	if _vp.size.y > _vp.size.x:
		var back := _back_rect()
		check(not j._options_panel.get_global_rect().intersects(back),
				what + "upright: options panel clears the Back button " + tag)
	cut = truncated(j._options, "")
	check(cut.is_empty(), what + "options untrimmed %s %s" % [tag, cut])
	var items := j.option_items()
	check(items.size() >= j.model.rule_rows().size() + 2 and j._options_item == j.page_items()[0],
			what + "options list the rules and the room actions " + tag)
	# Every page: it fits, and the cursor walked to its end stays in view.
	for p in j.option_pages().size():
		j.select_options_page(p)
		await _assert_fits(j, what + "(options page %d) %s" % [p, tag])
		var page := j.page_items()
		for i in page.size() - 1:
			j._options_command(Lobby.Cmd.DOWN)
		await frames(3)
		var view := j._options_scroll.get_global_rect().grow(TOLERANCE)
		var last: Control = j._option_controls[page[-1]]
		check(j._options_item == Lobby.ACT_DONE and last.is_visible_in_tree() and view.encloses(last.get_global_rect()),
				what + "options page %d follows the cursor to the last item %s" % [p, tag])
		cut = truncated(j._options, "")
		check(cut.is_empty(), what + "options page %d untrimmed %s %s" % [p, tag, cut])
	j.close_options()
	# The stage picker (covers the lobby): every card and the preview on screen.
	for s in j.slots:
		s.team = LobbyModel.TEAM_FFA  # one named team above: no match could start
	for i in j.slots.size():
		if j.slots[i].type == Lobby.SlotType.HUMAN and j.slots[i].state == Lobby.SlotState.JOINED:
			j.model.command(i, Lobby.Cmd.CONFIRM)
	j._open_stage_pick()
	check(j.picking_stage(), what + "stage picker opens " + tag)
	for c in [ArenaCatalog.IDS.size() - 1, ArenaCatalog.random_choice()]:
		j.set_stage(c)
		await _assert_fits(j, what + "(stage picker, choice %d) %s" % [c, tag])
		cut = truncated(j._stage_picker, "")
		check(cut.is_empty(), what + "stage picker untrimmed %s %s" % [tag, cut])
	if _vp.size.y > _vp.size.x:
		var sp := j._stage_picker
		var prev_r := sp._preview.get_global_rect()
		var name_r := sp._name.get_global_rect()
		var back := _back_rect()
		check(prev_r.size.x >= _vp.size.x * 0.75,
				what + "stage picker upright: preview uses the width (%.0f of %.0f) %s" % [
					prev_r.size.x, _vp.size.x, tag])
		check(name_r.position.y >= prev_r.end.y - TOLERANCE,
				what + "stage picker upright: name sits below preview %s" % tag)
		var hdr := sp._header
		var hdr_w := hdr.get_theme_font(&"font").get_string_size(hdr.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				hdr.get_theme_font_size(&"font_size")).x
		var hdr_r := hdr.get_global_rect()
		var hdr_text_rect := Rect2(hdr_r.get_center().x - hdr_w * 0.5, hdr_r.position.y, hdr_w, hdr_r.size.y)
		check(not hdr_text_rect.intersects(back),
				what + "stage picker upright: header clears the Back button %s" % tag)
	j.leave_stage_pick()
	LobbyModel._memory = {}
	LobbyModel._coop_memory = {}
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	j.queue_free()
	await frames(1)


## The lobby by touch: a touch player joined (Ready / Leave under their
## card, its rows' arrows lit), then ready and alone (Add CPU / Cancel);
## upright the two buttons stack to the card's width.
func _check_touch_lobby(tag: String) -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	Prompts.note_event(touch)
	LobbyModel._memory = {}
	Lobby.pending_mode = MatchConfig.Mode.LOCAL_VERSUS
	var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	j.auto_start = false
	_vp.add_child(j)
	var me := j.join(Bindings.Kind.TOUCH, -1)
	var pad := j.join(Bindings.Kind.PAD, 0)
	j.slots[me].char_index = _longest_character()
	j._refresh()
	await _assert_fits(j, "lobby by touch (joined) " + tag)
	var ok: Button = j._ui[me]["touch_ok"]
	var back: Button = j._ui[me]["touch_back"]
	check(ok.is_visible_in_tree() and back.is_visible_in_tree(), "lobby by touch: Ready / Leave show " + tag)
	if _vp.size.y > _vp.size.x:
		var back_box := _back_rect()
		check(j._tab_buttons.all(func(b: Button) -> bool: return not b.get_global_rect().intersects(back_box)),
				"lobby by touch upright: mode tabs clear the Back button " + tag)
		check(not j._room_bar.get_global_rect().intersects(back_box),
				"lobby by touch upright: top bar clears the Back button " + tag)
		check(back.global_position.y >= ok.get_global_rect().end.y and absf(ok.size.x - back.size.x) < TOLERANCE,
				"lobby by touch upright: Ready over Leave, as wide as each other " + tag)
		var card: Control = j._ui[me]["panel"]
		check(absf(card.size.y - card.get_combined_minimum_size().y) < TOLERANCE
				and j._lineup.size.y > UiTheme.tuning().lineup_min_height_portrait,
				"lobby by touch upright: the card keeps to its content, the fighters take the height left " + tag)
	j.leave(pad)
	j.model.command(me, Lobby.Cmd.CONFIRM)
	j._refresh()
	await _assert_fits(j, "lobby by touch (ready, alone: Add CPU) " + tag)
	j.queue_free()
	LobbyModel._memory = {}
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.pressed = true
	Prompts.note_event(key)
	await frames(1)


## The web controller setup (a made-up pad, no browser): picking, asking
## for a control, the test view; every button row on screen.
func _check_pad_setup(tag: String) -> void:
	var pads := LayoutPads.new()
	pads.list[0] = {"index": 0, "id": "8BitDo Ultimate 2 Wireless (Vendor: 2dc8 Product: 6012)", "key": "layout",
		"source": WebGamepads.Source.GUESS}
	pads.list[1] = {"index": 1, "id": "Xbox Wireless Controller (STANDARD GAMEPAD)", "key": "layout2",
		"source": WebGamepads.Source.BROWSER}
	var s := PadSetupScreen.open(-1, false, pads, _vp)
	s.set_physics_process(false)
	await _assert_fits(s, "controller setup (pick) " + tag)
	s.start_capture(0)
	await _assert_fits(s, "controller setup (capture) " + tag)
	s.start_test()
	await _assert_fits(s, "controller setup (test) " + tag)
	s.cancel()
	await frames(1)


## A made-up browser for the controller setup: the pads, nothing pressed.
class LayoutPads:
	extends PadSetupScreen.Backend

	var list := {}

	func pads() -> Dictionary:
		return list.duplicate(true)

	func raw(_device: int) -> Dictionary:
		var b := []
		b.resize(15)
		b.fill(0.0)
		return {"buttons": b, "axes": [0.0, 0.0, 0.0, -1.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0]}

	func mute(_device: int, _on: bool) -> void:
		pass

	func preview(_layouts: Dictionary) -> void:
		pass

	func saved_layouts() -> Dictionary:
		return {}

	func save(_key: String, _layout: String) -> void:
		pass


## The loading curtain's screen (built, not loading: its root moved here).
func _check_loading_curtain(tag: String) -> void:
	var cfg := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	var c := LoadingCurtain.new(cfg, Game.SCENE_MATCH)
	c._build_ui()
	var root: Control = c._root
	c.remove_child(root)
	_vp.add_child(root)
	await _assert_fits(root, "loading curtain (co-op) " + tag)
	var mr := c._matchup.get_global_rect()
	var er := c._emblem.get_global_rect()
	check(not mr.intersects(er), "loading curtain: matchup does not overlap emblem " + tag)
	check(absf(mr.get_center().x - _vp.size.x * 0.5) <= 2.0,
			"loading curtain: matchup is centered (center=%.1f, mid=%.1f) %s" % [
				mr.get_center().x, _vp.size.x * 0.5, tag])
	root.queue_free()
	c.free()
	await frames(1)


func _check_pause_menu(tag: String) -> void:
	var p := PauseMenu.new()
	_vp.add_child(p)
	p.call("_build")
	p.visible = true
	await _assert_fits(p, "pause menu " + tag)
	p.queue_free()
	await frames(1)


## Results screen: a versus result, and a co-op Waves run with three team-0
## players (P1, P2, CPU ally) and their stats table.
func _check_results(tag: String) -> void:
	var saved := Game.last_result
	var vs := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	var coop := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	coop.coop = CoopConfig.new()
	coop.coop.structure = CoopConfig.Structure.WAVES
	for i in 3:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = MenuHelpers.character_ids()[0]
		if i == 2:
			p.input_kind = PlayerSlotConfig.InputKind.CPU
		coop.players.append(p)
		if i < 2:
			vs.players.append(p)
	var stats := {}
	for i in 4:
		stats[i] = {RunStats.KOS: 12, RunStats.DAMAGE: 4321.0, RunStats.BEST_COMBO: 23,
				RunStats.REVIVES: 3, RunStats.PERFECT_DODGES: 17}
	# Four online players with long names: four plates in a row, 5-round pips.
	var ffa := MatchConfig.from_defaults(MatchConfig.Mode.LOCAL_VERSUS)
	ffa.rounds_to_win = 5
	for i in 4:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = MenuHelpers.character_ids()[0]
		p.owner_peer = i + 1
		p.display_name = LONG_PLAYER_NAME
		ffa.players.append(p)
	var results: Array[Dictionary] = [
		{"winner_slot": 0, "wins": PackedInt32Array([2, 1]), "config": vs, "stats": stats},
		{"winner_slot": 2, "wins": PackedInt32Array([1, 0, 5, 1]), "config": ffa, "stats": stats},
		{"winner_slot": 0, "wins": PackedInt32Array([1, 0]), "config": coop, "stats": stats,
				"run": {"cleared": true, "frames": 7380, "seconds": 123.0, "waves_cleared": 3}},
	]
	for res in results:
		Game.last_result = res
		var r := (load(Game.SCENE_RESULTS) as PackedScene).instantiate() as ResultsScreen
		_vp.add_child(r)
		await _assert_results_fit(r, "results screen (%s) %s" % ["co-op" if ResultsScreen.is_coop(res) else "versus", tag])
		if r._plate_list.size() > 1:
			var overlap := false
			for i in r._plate_list.size() - 1:
				if r._plate_list[i].get_global_rect().end.x > r._plate_list[i + 1].get_global_rect().position.x + TOLERANCE:
					overlap = true
			check(not overlap, "results screen: plates do not overlap %s" % tag)
		r.queue_free()
		await frames(1)
	Game.last_result = saved


## Online co-op lobby (hosted over a LoopbackNetwork): four compact cards,
## the local host, remote players, the CPU ally's place and empty slots;
## per-slot colours and the co-op status line.
func _check_online_coop_lobby(tag: String) -> void:
	var what := "online co-op lobby "
	var u := UiTheme.tuning()
	var net := LoopbackNetwork.new(1)
	Net.start_host(net.create_host())
	var m := Net.room.model
	m.set_mode(MatchConfig.Mode.COOP)
	var j := (load(Game.SCENE_LOBBY) as PackedScene).instantiate() as Lobby
	j.auto_start = false
	_vp.add_child(j)
	check(j._ui.size() == mini(Tuning.net.max_humans, Tuning.net.max_fighters), what + "has a panel per slot " + tag)
	await _assert_fits(j, what + "(nobody joined) " + tag)
	j.join(Bindings.Kind.PAD, 0)
	m.join(Bindings.Kind.PAD, 0, REMOTE_PEERS[0], LONG_PLAYER_NAME)
	var longest := _longest_character()
	for s in m.slots:
		s.char_index = longest
	m.coop_ally = true
	m.coop_ally_char = longest
	m.coop_ally_level = 0
	m.coop_structure = CoopConfig.Structure.WAVES
	j._refresh()
	var colored := true
	for i in j._ui.size():
		colored = colored and j._ui[i]["color"] == Tuning.colors.color(i)
	check(colored and Tuning.colors.color(2) != Tuning.colors.color(0) and Tuning.colors.color(3) != Tuning.colors.color(1),
			what + "P1..P4 have their own colours " + tag)
	var last := j.slots.size() - 1
	var ally_ui: Dictionary = j._ui[last]
	check(j.ally_slots() == [last] and (ally_ui["header"] as Label).text == "CPU ALLY"
			and (ally_ui["character"] as Label).text == MenuHelpers.character_name(MenuHelpers.character_ids()[longest]),
			what + "the ally's place shows the CPU ally " + tag)
	check(not (j._ui[2]["header"] as Label).text.contains("ALLY") and not (j._ui[2]["seat"] as Label).visible,
			what + "the other empty slot stays open (no seat switch: the ally has its place) " + tag)
	j.open_options()
	await _assert_fits(j, what + "(host's options) " + tag)
	check(truncated(j._options, "").is_empty(), what + "host's options untrimmed " + tag)
	j.close_options()
	check(j._status_label.text.begins_with("Ready up") and j._status_label.text.contains("can still join"),
			what + "status: ready up, more can join (got %s) %s" % [j._status_label.text, tag])
	(j._ui[0]["device"] as Label).text = LONG_PAD_NAME
	await _assert_fits(j, what + "(host + remote + empty + ally) " + tag)
	var cut := truncated(j, LONG_PAD_NAME)
	check(cut.is_empty(), what + "shows every row / name untrimmed %s %s" % [tag, cut])
	for c in cut.slice(0, 6):
		print("    trimmed: ", c)
	m.join(Bindings.Kind.PAD, 0, REMOTE_PEERS[1], LONG_PLAYER_NAME)
	m.slots[0].state = LobbyModel.SlotState.READY
	for s in m.slots:
		s.char_index = longest
	j._refresh()
	check(m.first_free_slot() < 0 and j._status_label.text == "Waiting for everyone to ready up...",
			what + "status once full and ready: waiting for the others (got %s) %s" % [j._status_label.text, tag])
	await _assert_fits(j, what + "(full with the ally) " + tag)
	m.coop_ally = false
	j._refresh()
	check(j.ally_slots().is_empty() and (j._ui[last]["header"] as Label).text != "CPU ALLY",
			what + "ally off: the last slot is a player slot again " + tag)
	m.join(Bindings.Kind.PAD, 0, REMOTE_PEERS[2], LONG_PLAYER_NAME)
	for s in m.slots:
		s.char_index = longest
	j._refresh()
	await _assert_fits(j, what + "(four players) " + tag)
	j.queue_free()
	Net.leave()
	await frames(1)


## Online co-op results: a column per human (one taken over by a CPU) and
## the online buttons, the vote one called Retry.
func _check_online_coop_results(tag: String) -> void:
	var saved := Game.last_result
	var net := LoopbackNetwork.new(1)
	Net.start_host(net.create_host())
	var coop := MatchConfig.from_defaults(MatchConfig.Mode.COOP)
	coop.coop = CoopConfig.new()
	coop.coop.structure = CoopConfig.Structure.WAVES
	var stats := {}
	var n := mini(Tuning.net.max_humans, Tuning.net.max_fighters)
	for i in n:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.character_id = MenuHelpers.character_ids()[_longest_character()]
		p.owner_peer = Net.local_peer() if i == 0 else REMOTE_PEERS[i - 1]
		p.display_name = LONG_PLAYER_NAME
		coop.players.append(p)
		stats[i] = {RunStats.KOS: 12, RunStats.DAMAGE: 4321.0, RunStats.BEST_COMBO: 23,
				RunStats.REVIVES: 3, RunStats.PERFECT_DODGES: 17}
	Net.room.last_config = coop
	Net.room._set_phase(OnlineRoom.Phase.MATCH)
	Net.room.match_finished()
	Game.last_result = {"winner_slot": 0, "wins": PackedInt32Array([1, 0]), "config": coop, "stats": stats,
			"run": {"cleared": true, "frames": 7380, "seconds": 123.0, "waves_cleared": 3},
			"cpu_takeovers": PackedInt32Array([n - 1])}
	var r := (load(Game.SCENE_RESULTS) as PackedScene).instantiate() as ResultsScreen
	r.navigate = func(_path: String) -> void: pass
	_vp.add_child(r)
	await _assert_results_fit(r, "results screen (online co-op, %d players) %s" % [n, tag])
	check(r._table.columns == 1 + n, "online co-op results: a column per player " + tag)
	var takeover := Tuning.hud.text_cpu_takeover % LONG_PLAYER_NAME
	var tags: Array = r._table.get_children().slice(1, 1 + n).map(func(l: Node) -> String: return (l as Label).text)
	check(tags[n - 1] == takeover and tags[0] == LONG_PLAYER_NAME,
			"online co-op results: a taken-over slot reads %s (got %s) %s" % [takeover, tags, tag])
	check(r._rematch_btn.text.begins_with("Retry ("), "online co-op results: the vote button is Retry " + tag)
	var cut := truncated(r, "")
	check(cut.is_empty(), "online co-op results: names untrimmed " + tag)
	for c in cut.slice(0, 6):
		print("    trimmed: ", c)
	r.queue_free()
	Net.leave()
	await frames(1)
	Game.last_result = saved


func _longest_character() -> int:
	var ids := MenuHelpers.character_ids()
	var best := 0
	for i in ids.size():
		if MenuHelpers.character_name(ids[i]).length() > MenuHelpers.character_name(ids[best]).length():
			best = i
	return best


func _find(n: Node, pred: Callable) -> Node:
	for c in n.get_children():
		if pred.call(c):
			return c
		var d := _find(c, pred)
		if d != null:
			return d
	return null
