class_name ResultsScreen
extends Control
## Post-match screen. Reads Game.last_result:
##   {"winner_slot": int (-1 = draw), "wins": PackedInt32Array (by team),
##    "config": MatchConfig}
## Versus: the headline names the winner (a team of 2+ by every tag, "P1 &
## P3 WIN!") in the winner slot's colour; under each fighter of the lineup a
## ResultsPlate (tag, character, win pips of config.rounds_to_win, the
## match's stats: RunStats.VERSUS_ROWS from "stats"; the
## winning team's lit with a WINNER tab, the others dimmed unless it's a
## draw). tally_text (the teams with their wins on one line) is only shown
## when there are no fighters to show (no config).
## Co-op runs (config.mode COOP) show STAGE CLEAR / WIPED OUT: the run is
## cleared when the winner slot is one of config.players (team 0; enemies
## aren't listed there), or when last_result has "cleared": true. Below it:
## the team line (run shape / waves cleared, run time; from "run") and a
## stats table with one column per team-0 player (rows RunStats.ROWS, from
## "stats", see presentation/run_stats.gd).
##
## The fighters (lineup_entries) stand in a LobbyLineup, each in its slot's
## colour, and after Tuning.ui.results_lineup_delay play their victory (the
## winning team, a cleared run) or defeat (everyone else, a draw, a wiped
## run) once, then hold its last pose (StateTracks.result_key). Versus: a
## strip under the headline, a column per fighter in the tally's order.
## Co-op: inside the stats card, each fighter over its own column. The
## local buttons go side by side to leave the room (stacked upright).
##
## Online (the config is_online(); docs/SPEC_online.md §10.6, §13) the buttons
## (a two-column grid; the vote / save lines show only when they say something) are
## Rematch (this peer's vote in Net.room; the host starts it once every human
## of the last match voted, and Net turns that into the match), Lobby (host
## takes the room back; every peer follows on phase_changed -> LOBBY), Save
## replay (copies last_result "replay_path") and Leave (also ui_cancel).
## Peers of the match that left show as "<name> disconnected"; a forfeit
## (end_reason &"forfeit") names the losing team. An online co-op run has
## the same buttons with Rematch called Retry; its stats table names the
## human slots a CPU took over (last_result "cpu_takeovers") "CPU (<name>)".

const ELLIPSIS := "…"
const NAME_SEP := ", "
const TALLY_SEP := "   |   "

var _headline: Label
## Co-op team line, or the versus score line when there are no fighters to
## show (no config); null when the versus plates replace it.
var _tally: Label
## Versus: a ResultsPlate under each lineup fighter (in a column each, the
## lineup's width), null otherwise.
var _plates: HBoxContainer
var _plate_list: Array[ResultsPlate] = []
var _rematch_btn: Button
var _list: Container
var _table: GridContainer  # co-op only
var _table_scroll: ScrollContainer  # co-op only
var _col: VBoxContainer
## Laid out upright (MenuHelpers.is_portrait; _apply_orientation).
var _portrait := false
var _t := 0.0
## The fighters (null when there are none: no contest), the track each
## plays (by lineup slot) and whether they started. Co-op: the lineup sits
## after _lineup_spacer, over the stats columns.
var _lineup: LobbyLineup
var _lineup_tracks: Array[StringName] = []
var _lineup_started := false
var _lineup_spacer: Control
## Someone in the lineup won (victory sting, else the defeat one), and the
## process frame each cue sound last played on.
const SOUND_VICTORY := &"results_victory"
const SOUND_DEFEAT := &"results_defeat"
var _lineup_won := false
var _cue_frames: Dictionary[StringName, int] = {}
# Online only.
var _online := false
var _lobby_btn: Button
var _save_btn: Button
var _vote_label: Label
var _status_label: Label
var _save_label: Label
## Scene changes go through this when set (tests); else Game.goto.
var navigate: Callable
## The path of the last scene change this screen asked for (tests).
var went_to: String = ""


func _ready() -> void:
	MenuHelpers.setup_screen(self)
	add_child(AnimatedBackground.new())
	var u := UiTheme.tuning()
	var res: Dictionary = Game.last_result
	var winner: int = int(res.get("winner_slot", -1))
	var wins: PackedInt32Array = PackedInt32Array(res.get("wins", PackedInt32Array()))
	var cfg: MatchConfig = res.get("config") as MatchConfig

	var col := VBoxContainer.new()
	_col = col
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", u.results_coop_separation if is_coop(res) else u.results_separation)

	_headline = MenuHelpers.title(headline_text(res))
	# Text-wide, so the pulse's scale stays inside the screen.
	_headline.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if is_coop(res):
		_headline.add_theme_color_override("font_color", u.color_ready if coop_cleared(res) else u.color_text_dim)
	elif winner >= 0 and cfg != null:
		_headline.add_theme_color_override("font_color", cfg.color_of(winner))
	if is_coop(res) or (winner >= 0 and cfg != null):
		# A coloured headline sits on a lacquer drop, not the title's jade.
		_headline.add_theme_color_override("font_shadow_color", u.color_outline)
	col.add_child(_headline)
	var entries := lineup_entries(res)
	if not is_coop(res) and not entries.is_empty():
		# The fighters and their plates as one block (the column's gap
		# would part them).
		var stage := VBoxContainer.new()
		stage.add_theme_constant_override("separation", u.results_plate_lineup_gap)
		stage.add_child(_make_lineup(entries, cfg))
		stage.add_child(_make_plates(entries, res, cfg))
		col.add_child(stage)
	else:
		if is_coop(res):
			_tally = MenuHelpers.label(coop_team_text(res), &"", HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_tally = MenuHelpers.label(tally_text(wins, cfg), &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
		_tally.add_theme_color_override("font_color", u.color_text)
		col.add_child(_tally)
	if is_coop(res) and cfg != null:
		col.add_child(_build_stats_panel(res, cfg, entries))

	_online = cfg != null and cfg.is_online()
	if _online:
		_build_online(res)
	else:
		var buttons: Array
		if is_story(res):
			# A story stage is never retried: on to the ladder (SPEC_story §4).
			buttons = [
				MenuHelpers.button("Continue", _on_story_continue),
				MenuHelpers.button("Main Menu", _on_main_menu),
			]
		else:
			_rematch_btn = MenuHelpers.button("Retry" if is_coop(res) else "Rematch", _on_rematch, cfg == null)
			buttons = [
				_rematch_btn,
				MenuHelpers.button("Change Setup", _on_change_setup),
				MenuHelpers.button("Main Menu", _on_main_menu),
			]
		# Side by side under the stats: the fighters take the height
		# (stacked upright: _apply_orientation).
		var row := BoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", u.list_separation)
		for b: Button in buttons:
			b.custom_minimum_size.x = u.results_row_button_width
			row.add_child(b)
		_list = row
		col.add_child(_list)
	add_child(MenuHelpers.centered(col))
	resized.connect(_relayout)
	MenuHelpers.follow_orientation(self, _apply_orientation)
	MenuHelpers.focus_first(_list)
	# The host already took the room back before this screen loaded.
	if _online and Net.room != null and Net.room.phase == OnlineRoom.Phase.LOBBY:
		_on_phase_changed.call_deferred(OnlineRoom.Phase.LOBBY)


static func headline_text(res: Dictionary) -> String:
	if res.is_empty():
		return "NO CONTEST"
	if is_coop(res):
		return "STAGE CLEAR!" if coop_cleared(res) else "WIPED OUT"
	var winner: int = int(res.get("winner_slot", -1))
	if winner < 0:
		return "DRAW!"
	var cfg := res.get("config") as MatchConfig
	if cfg != null:
		var team := team_slots(cfg, winner)
		if team.size() > 1:
			var tags: PackedStringArray = []
			for s in team:
				tags.append(cfg.player_tag(s).to_upper())
			return UiTheme.tuning().results_text_team_winner % Tuning.hud.text_team_join.join(tags)
	if cfg != null and cfg.player_tag(winner) == "CPU":
		return "CPU WINS!"
	if cfg != null and cfg.is_online():
		return "%s WINS!" % cfg.player_tag(winner).to_upper()
	return "PLAYER %d WINS!" % (winner + 1)


## A story mode stage (MatchConfig.story).
static func is_story(res: Dictionary) -> bool:
	var cfg := res.get("config") as MatchConfig
	return cfg != null and cfg.story != null


static func is_coop(res: Dictionary) -> bool:
	var cfg := res.get("config") as MatchConfig
	return cfg != null and cfg.mode == MatchConfig.Mode.COOP


static func coop_cleared(res: Dictionary) -> bool:
	if res.has("cleared"):
		return bool(res["cleared"])
	var run: Dictionary = res.get("run", {})
	if run.has("cleared"):
		return bool(run["cleared"])
	var winner: int = int(res.get("winner_slot", -1))
	var cfg := res.get("config") as MatchConfig
	if winner < 0 or cfg == null:
		return false
	for p in cfg.players:
		if p.slot == winner:
			return true
	return false


## Team line: run shape (or waves cleared in a Waves run) and the run time.
static func coop_team_text(res: Dictionary) -> String:
	var cfg := res.get("config") as MatchConfig
	var run: Dictionary = res.get("run", {})
	var parts: PackedStringArray = []
	if cfg != null and cfg.coop != null:
		if cfg.coop.structure == CoopConfig.Structure.WAVES:
			var waves := int(run.get("waves_cleared", -1))
			if waves < 0:
				parts.append("Endless waves" if cfg.coop.endless else "%d waves" % cfg.coop.waves.size())
			elif cfg.coop.endless:
				parts.append("Waves cleared: %d" % waves)
			else:
				parts.append("Waves cleared: %d / %d" % [waves, cfg.coop.waves.size()])
		else:
			parts.append("Brawl: %d enemies" % cfg.coop.enemy_count)
	if run.has("seconds"):
		parts.append("Time %s" % time_text(float(run["seconds"])))
	return "   |   ".join(parts)


## "m:ss" (whole seconds).
static func time_text(seconds: float) -> String:
	var s := maxi(floori(seconds), 0)
	return "%d:%02d" % [s / 60, s % 60]


## One stat cell; "-" when the run recorded nothing for it.
static func stat_text(stats: Dictionary, slot: int, key: String) -> String:
	var rec: Dictionary = stats.get(slot, {})
	if not rec.has(key):
		return "-"
	if key == RunStats.DAMAGE:
		return "%d" % roundi(float(rec[key]))
	return str(int(rec[key]))


func _build_stats_panel(res: Dictionary, cfg: MatchConfig, entries: Array[Dictionary]) -> Control:
	var u := UiTheme.tuning()
	var stats: Dictionary = res.get("stats", {})
	_table = GridContainer.new()
	_table.columns = 1 + cfg.players.size()
	_table.add_theme_constant_override("h_separation", u.results_table_h_gap)
	_table.add_theme_constant_override("v_separation", u.results_table_v_gap)
	_add_cell("", &"", u.results_label_col_width)
	var taken := PackedInt32Array(res.get("cpu_takeovers", PackedInt32Array()))
	for p in cfg.players:
		var tag := _add_cell(player_column_tag(cfg, p.slot, taken), &"", u.results_player_col_width,
				HORIZONTAL_ALIGNMENT_CENTER)
		tag.add_theme_color_override("font_color", _tag_color(cfg, p.slot, taken))
		# Long online names / "CPU (<name>)" wrap inside the column.
		tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_cell("", &"HintLabel", u.results_label_col_width)
	for p in cfg.players:
		var fighter := _add_cell(MenuHelpers.character_name(p.character_id), &"HintLabel",
				u.results_player_col_width, HORIZONTAL_ALIGNMENT_CENTER)
		fighter.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for row: Array in RunStats.ROWS:
		var name_cell := _add_cell(String(row[1]), &"", u.results_label_col_width)
		name_cell.add_theme_color_override("font_color", u.color_text_dim)
		for p in cfg.players:
			var stat := _add_cell(stat_text(stats, p.slot, String(row[0])), &"", u.results_player_col_width,
					HORIZONTAL_ALIGNMENT_CENTER)
			# Never wider than its column (tags and names wrap): every player
			# column stays results_player_col_width, under its fighter.
			stat.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	_table_scroll = ScrollContainer.new()
	_table_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_table_scroll.add_child(_table)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, u.results_panel_padding)
	if entries.is_empty():
		margin.add_child(_table_scroll)
	else:
		# The fighters over their columns: past a spacer as wide as the row
		# labels (sized by _fit_table), then the table.
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		_lineup_spacer = Control.new()
		row.add_child(_lineup_spacer)
		row.add_child(_make_lineup(entries, cfg))
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 0)
		stack.add_child(row)
		stack.add_child(_table_scroll)
		margin.add_child(stack)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelBox"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_child(margin)
	return panel


## Size the scroll box to the table (themed, so once in the tree), capped at
## results_table_max_height and at the height the rest of the screen leaves
## (not below results_table_min_height); taller tables scroll. The co-op
## lineup starts half a column gap past the row labels and spans the player
## columns, so each fighter's column centre is its stats column's.
func _fit_table() -> void:
	if _table == null:
		return
	var u := UiTheme.tuning()
	var need := _table.get_combined_minimum_size()
	# Control invalidates cached minimum sizes up its parents at once, so the
	# column's minimum already counts the lineup's latest height.
	var others := _col.get_combined_minimum_size().y - _table_scroll.get_combined_minimum_size().y
	var room := maxf(size.y - others - _pulse_room(), u.results_table_min_height) if size.y > 0.0 else INF
	var scroll_h := minf(need.y, minf(u.results_table_max_height, room))
	var bar_w := _table_scroll.get_v_scroll_bar().get_combined_minimum_size().x if need.y > scroll_h + 1.0 else 0.0
	_table_scroll.custom_minimum_size = Vector2(need.x + bar_w, scroll_h)
	if _lineup_spacer == null:
		return
	var label_w := 0.0
	for i in range(0, _table.get_child_count(), _table.columns):
		label_w = maxf(label_w, (_table.get_child(i) as Control).get_combined_minimum_size().x)
	var h_sep := float(_table.get_theme_constant(&"h_separation"))
	_lineup_spacer.custom_minimum_size.x = label_w + h_sep * 0.5
	_lineup.custom_minimum_size.x = need.x - label_w


## The screen changed size: the headline's font, the lineup first (its
## height is a share of the screen's), then the table takes the room left.
func _relayout() -> void:
	_fit_headline()
	_fit_buttons()
	_size_table_columns()
	_size_lineup()
	_fit_table()


func _fit_buttons() -> void:
	if _list == null or size.x <= 0.0:
		return
	var u := UiTheme.tuning()
	var avail_w := maxf(size.x - 2.0 * u.settings_margin_portrait.x, 0.0)
	if _tally != null:
		var tally_w := _tally.get_theme_font(&"font").get_string_size(_tally.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				_tally.get_theme_font_size(&"font_size")).x
		var wrap := tally_w > avail_w
		_tally.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
		_tally.custom_minimum_size.x = avail_w if wrap else 0.0
	if _portrait:
		var btn_w := minf(u.button_min_size.x, avail_w)
		for c in _list.get_children():
			if c is Button:
				(c as Button).theme_type_variation = &""
				(c as Button).custom_minimum_size.x = btn_w
	elif _list is BoxContainer:
		# A big UI scale leaves less than their full width: narrower, in the smaller face.
		var n := _list.get_child_count()
		var share := (avail_w - (n - 1) * u.list_separation) / maxi(n, 1)
		for c in _list.get_children():
			if c is Button:
				(c as Button).theme_type_variation = &"CompactButton" if share < u.results_row_button_width else &""
				(c as Button).custom_minimum_size.x = minf(u.results_row_button_width, share)
	else:
		for c in _list.get_children():
			if c is Button:
				(c as Button).custom_minimum_size.x = u.button_min_size.x


## Upright (a phone held upright, 648 across): the buttons stack, and the
## stats table's columns share the screen's width.
func _apply_orientation(portrait: bool) -> void:
	_portrait = portrait
	if _list is GridContainer:
		(_list as GridContainer).columns = 1 if portrait else UiTheme.tuning().results_online_coop_button_columns
	elif _list is BoxContainer:
		(_list as BoxContainer).vertical = portrait
	_relayout()


## The headline at the title's size, smaller when it (pulsing) would not
## fit the screen's width (long online names), down to
## results_headline_min_font.
func _fit_headline() -> void:
	if _headline == null or size.x <= 0.0:
		return
	var u := UiTheme.tuning()
	var room := (size.x - 2.0 * u.results_side_margin) / (1.0 + u.results_pulse_amount)
	var font := _headline.get_theme_font(&"font")
	var fs := u.font_title
	while fs > u.results_headline_min_font \
			and font.get_string_size(_headline.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	if _headline.get_theme_font_size(&"font_size") != fs:
		_headline.add_theme_font_size_override(&"font_size", fs)


## The co-op stats columns: row labels then one per player. Upright they
## share the screen's width (each player's column what the labels leave,
## up to its sideways width).
func _size_table_columns() -> void:
	if _table == null or _table.columns < 2:
		return
	var u := UiTheme.tuning()
	var n := _table.columns - 1
	var label_w := float(u.results_label_col_width_portrait if _portrait else u.results_label_col_width)
	if _portrait:
		# At least its longest label (the pixel faces run wider).
		for i in range(0, _table.get_child_count(), _table.columns):
			var l := _table.get_child(i) as Label
			var w := l.get_theme_font(&"font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
					l.get_theme_font_size(&"font_size")).x
			label_w = maxf(label_w, ceilf(w))
	var player_w := float(u.results_player_col_width)
	var h_gap := u.results_table_h_gap
	if _portrait and size.x > 0.0:
		var bar_w := _table_scroll.get_v_scroll_bar().get_combined_minimum_size().x if _table_scroll != null else 0.0
		var margin := u.settings_margin_portrait.x if size.x < u.portrait_narrow_width else u.results_side_margin * 0.5
		var panel_sb := UiTheme.get_theme().get_stylebox(&"panel", &"PanelBox")
		var box_pad := (panel_sb.content_margin_left + panel_sb.content_margin_right) if panel_sb != null else 40.0
		var panel_pad := 2.0 * u.results_panel_padding + box_pad
		var avail := size.x - 2.0 * margin - panel_pad - bar_w
		if avail - label_w - n * h_gap < n * u.results_player_col_min_width:
			h_gap = mini(h_gap, u.results_table_h_gap_narrow)
		_table.add_theme_constant_override("h_separation", h_gap)
		var room := avail - label_w - n * h_gap
		player_w = clampf(room / n, float(u.results_player_col_min_width_narrow), float(u.results_player_col_width))
	else:
		_table.add_theme_constant_override("h_separation", h_gap)
	for i in _table.get_child_count():
		(_table.get_child(i) as Control).custom_minimum_size.x = label_w if i % _table.columns == 0 else player_w


## The lineup's height (a share of the screen's, at least a minimum) and, in
## versus, its width (a column per fighter, at most the screen's). Co-op:
## the stats come first, so with the whole table (up to its max height) the
## lineup gets what the screen has left, between its minimum and its share.
func _size_lineup() -> void:
	if _lineup == null:
		return
	var u := UiTheme.tuning()
	if _lineup_spacer == null:
		_lineup.custom_minimum_size = Vector2(minf(_lineup.slot_count() * u.results_lineup_slot_width, size.x),
				maxf(u.results_lineup_min_height, size.y * u.results_lineup_height_ratio))
		_size_plates()
		return
	var need := _table.get_combined_minimum_size()
	_table_scroll.custom_minimum_size = Vector2(need.x, minf(need.y, u.results_table_max_height))
	var others := _col.get_combined_minimum_size().y - _lineup.get_combined_minimum_size().y
	var share := size.y * u.results_coop_lineup_height_ratio
	_lineup.custom_minimum_size.y = maxf(u.results_coop_lineup_min_height, minf(share, size.y - others - _pulse_room()))


## The height the headline's pulse grows it past its rect (half above, half
## below): the column leaves it free so the peak stays on screen.
func _pulse_room() -> float:
	return _headline.get_combined_minimum_size().y * UiTheme.tuning().results_pulse_amount


## The fighters (lineup_entries) standing, idle until _start_lineup.
func _make_lineup(entries: Array[Dictionary], cfg: MatchConfig) -> LobbyLineup:
	var u := UiTheme.tuning()
	_lineup = LobbyLineup.new(u.results_lineup_view_height, u.results_lineup_look_y, u.results_lineup_turn_deg)
	_lineup.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_lineup.set_slot_count(entries.size())
	_lineup_tracks.clear()
	_lineup_won = false
	for i in entries.size():
		var e := entries[i]
		_lineup.show_slot(i, e["id"], cfg.color_of(e["slot"]), false, false)
		_lineup_tracks.append(StateTracks.result_key(e["won"], e["id"]))
		_lineup_won = _lineup_won or e["won"]
		_lineup.visual_of(i).preview_cue.connect(_on_lineup_cue)
	return _lineup


## Versus: a ResultsPlate per lineup entry, each centred in an equal column
## so it sits under its fighter (the row is the lineup's width, _size_plates).
## The winning team's plates are lit with a WINNER tab; the others dim,
## except in a draw. Pips: config.rounds_to_win, filled by the team's wins.
func _make_plates(entries: Array[Dictionary], res: Dictionary, cfg: MatchConfig) -> HBoxContainer:
	var wins := PackedInt32Array(res.get("wins", PackedInt32Array()))
	var draw := int(res.get("winner_slot", -1)) < 0
	_plates = HBoxContainer.new()
	_plates.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_plates.add_theme_constant_override("separation", 0)
	_plates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate_list.clear()
	var stats: Dictionary = res.get("stats", {})
	for e in entries:
		var slot: int = e["slot"]
		var rows: Array[PackedStringArray] = []
		for row: Array in RunStats.VERSUS_ROWS if stats.has(slot) else []:
			rows.append(PackedStringArray([row[1], stat_text(stats, slot, row[0])]))
		var p := cfg.players[_player_index(cfg, slot)]
		var team := _team_of(p)
		var plate := ResultsPlate.new(cfg.player_tag(slot), MenuHelpers.character_name(p.character_id),
				wins[team] if team < wins.size() else 0, cfg.rounds_to_win, cfg.color_of(slot),
				e["won"], not draw and not e["won"], _tag_color(cfg, slot, PackedInt32Array()), rows)
		var cell := CenterContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(plate)
		_plates.add_child(cell)
		_plate_list.append(plate)
	return _plates


## The plates' row spans the lineup; each plate is results_plate_width, or
## its column less results_plate_gap when the columns are narrower.
func _size_plates() -> void:
	if _plates == null or _plate_list.is_empty():
		return
	var u := UiTheme.tuning()
	var w := _lineup.custom_minimum_size.x
	_plates.custom_minimum_size.x = w
	var gap := minf(u.results_plate_gap, maxf(w / _plate_list.size() * 0.08, 4.0))
	var plate_w := clampf(w / _plate_list.size() - gap, 40.0, u.results_plate_width)
	for plate in _plate_list:
		plate.fit_width(plate_w)


## Every fighter plays its victory / defeat; one sting for the screen.
func _start_lineup() -> void:
	_lineup_started = true
	Sfx.play(SOUND_VICTORY if _lineup_won else SOUND_DEFEAT)
	for i in _lineup_tracks.size():
		_lineup.play_track(i, _lineup_tracks[i])


## A fighter's animation beat (StateTracks "sfx"): fighters cueing the same
## sound on the same frame (two defeats) play it once.
func _on_lineup_cue(sound: StringName, pitch: float) -> void:
	var frame := Engine.get_process_frames()
	if _cue_frames.get(sound, -1) == frame:
		return
	_cue_frames[sound] = frame
	Sfx.play_varied(sound, pitch)


## The fighters the results show, in order: versus = the tally's teams (the
## lowest slot's team first, teammates by slot), co-op = config.players (the
## stats columns). Each {"slot": int, "id": StringName, "won": bool}: won =
## on the winning team (versus) or the run was cleared (co-op); a draw, a
## wiped run: nobody. No config: none.
static func lineup_entries(res: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cfg := res.get("config") as MatchConfig
	if cfg == null:
		return out
	if is_coop(res):
		var cleared := coop_cleared(res)
		for p in cfg.players:
			out.append({"slot": p.slot, "id": p.character_id, "won": cleared})
		return out
	var winner: int = int(res.get("winner_slot", -1))
	var won: Array[int] = []
	if winner >= 0:
		won = team_slots(cfg, winner)
	for team: Array[int] in teams(cfg):
		for s in team:
			out.append({"slot": s, "id": cfg.players[_player_index(cfg, s)].character_id, "won": s in won})
	return out


func _add_cell(text: String, variation: StringName, min_width: int,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := MenuHelpers.label(text, variation, align)
	l.custom_minimum_size.x = min_width
	_table.add_child(l)
	return l


## A stats column's name: the player's tag, "CPU (<name>)" when a CPU took
## the slot over (`taken`).
static func player_column_tag(cfg: MatchConfig, slot: int, taken: PackedInt32Array) -> String:
	var tag := cfg.player_tag(slot)
	return Tuning.hud.text_cpu_takeover % tag if slot in taken else tag


static func _tag_color(cfg: MatchConfig, slot: int, taken: PackedInt32Array) -> Color:
	var u := UiTheme.tuning()
	if cfg.player_tag(slot) == "CPU" or slot in taken:
		return u.color_text_dim
	return cfg.color_of(slot)


## Versus score line; `wins` is indexed by team. Two teams: "<A>   2  -  1
## <B>" (the lowest slot's team first, teammates joined by text_team_join);
## 3+ teams (FFA): every team with its wins, TALLY_SEP between them.
static func tally_text(wins: PackedInt32Array, cfg: MatchConfig) -> String:
	if cfg == null:
		return "P1   %d  -  %d   P2" % [wins[0], wins[1]] if wins.size() >= 2 else ""
	var names: PackedStringArray = []
	var scores: Array[int] = []
	for team: Array[int] in teams(cfg):
		var tags: PackedStringArray = []
		for s in team:
			var p := cfg.players[_player_index(cfg, s)]
			tags.append("%s (%s)" % [cfg.player_tag(s), MenuHelpers.character_name(p.character_id)])
		names.append(Tuning.hud.text_team_join.join(tags))
		var id := _team_of(cfg.players[_player_index(cfg, team[0])])
		scores.append(wins[id] if id < wins.size() else 0)
	if names.size() < 2:
		return ""
	if names.size() == 2:
		return "%s   %d  -  %d   %s" % [names[0], scores[0], scores[1], names[1]]
	var parts: PackedStringArray = []
	for i in names.size():
		parts.append("%s  %d" % [names[i], scores[i]])
	return TALLY_SEP.join(parts)


## The config's teams (slot lists, ascending), ordered by their lowest slot.
static func teams(cfg: MatchConfig) -> Array[Array]:
	var by_team := {}  # team id -> Array[int] of slots
	var order: Array[int] = []
	var slots: Array[int] = []
	for p in cfg.players:
		slots.append(p.slot)
	slots.sort()
	for s in slots:
		var id := _team_of(cfg.players[_player_index(cfg, s)])
		if not by_team.has(id):
			var empty: Array[int] = []
			by_team[id] = empty
			order.append(id)
		(by_team[id] as Array[int]).append(s)
	var out: Array[Array] = []
	for id in order:
		out.append(by_team[id])
	return out


## Slots on the team of `slot` (ascending; just `slot` if it isn't listed).
static func team_slots(cfg: MatchConfig, slot: int) -> Array[int]:
	for team: Array[int] in teams(cfg):
		if slot in team:
			return team
	var out: Array[int] = [slot]
	return out


static func _player_index(cfg: MatchConfig, slot: int) -> int:
	for i in cfg.players.size():
		if cfg.players[i].slot == slot:
			return i
	return -1


func _process(delta: float) -> void:
	_t += delta
	if _lineup != null and not _lineup_started and _t >= UiTheme.tuning().results_lineup_delay:
		_start_lineup()
	if _headline.size.x > 0.0:
		_headline.pivot_offset = _headline.size * 0.5
		var u := UiTheme.tuning()
		_headline.scale = Vector2.ONE * (1.0 + u.results_pulse_amount * sin(_t * u.results_pulse_speed))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Sfx.play(&"ui_back")
		if _online:
			_on_leave()
		else:
			_on_main_menu()
	elif get_viewport().gui_get_focus_owner() == null and (
			event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down")):
		MenuHelpers.focus_first(_list)


func _on_rematch() -> void:
	var cfg: MatchConfig = Game.last_result.get("config") as MatchConfig
	if cfg != null:
		Game.current_config = cfg
		Game.restart_match()


func _on_change_setup() -> void:
	Lobby.prepare_return(Game.last_result.get("config") as MatchConfig)
	_goto(Game.SCENE_LOBBY)


func _on_main_menu() -> void:
	_goto(Game.SCENE_MAIN_MENU)


## Story stage: back to the ladder (the result is already in Game.story_run).
func _on_story_continue() -> void:
	_goto(Game.SCENE_STORY)


func _goto(path: String) -> void:
	went_to = path
	if navigate.is_valid():
		navigate.call(path)
	else:
		Game.goto(path)


# --- online ---------------------------------------------------------------------

func _build_online(res: Dictionary) -> void:
	var u := UiTheme.tuning()
	var room := Net.room
	var info := MenuHelpers.label("\n".join(match_end_lines(res, room.departed if room != null else {})),
			&"", HORIZONTAL_ALIGNMENT_CENTER)
	info.add_theme_color_override("font_color", u.color_error)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.visible = not info.text.is_empty()
	_status_label = info
	_col.add_child(info)

	var host := room != null and room.is_host()
	_rematch_btn = MenuHelpers.button(_rematch_word(), _on_online_rematch, room == null)
	_lobby_btn = MenuHelpers.button("Lobby" if host or room == null else "Lobby (Host picks)",
			_on_online_lobby, not host)
	var replay_path := String(res.get("replay_path", ""))
	_save_btn = MenuHelpers.button("Save replay", _on_save_replay,
			replay_path.is_empty() or not FileAccess.file_exists(replay_path))
	var buttons: Array = [_rematch_btn, _lobby_btn, _save_btn, MenuHelpers.button("Leave", _on_leave)]
	# Under the stats table / the fighters' plates: two columns, so the
	# screen keeps its height.
	var grid := GridContainer.new()
	grid.columns = u.results_online_coop_button_columns
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", u.list_separation)
	grid.add_theme_constant_override("v_separation", u.list_separation)
	for b: Button in buttons:
		grid.add_child(b)
	_list = grid
	_col.add_child(_list)

	# Shown only with something to say (an empty line still takes the gap).
	_vote_label = MenuHelpers.label("", &"HintLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_vote_label.visible = false
	_col.add_child(_vote_label)
	_save_label = MenuHelpers.label("", &"HintLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_save_label.visible = false
	_col.add_child(_save_label)

	if room != null:
		room.changed.connect(_refresh_online)
		room.phase_changed.connect(_on_phase_changed)
		room.peer_departed.connect(_on_peer_departed)
	_refresh_online()


## "<name> disconnected" for every human peer of the match in `departed`
## (peer -> name), and for a forfeit "<names> forfeited" (the losing teams'
## humans that are still here; a disconnect forfeit is the line above).
static func match_end_lines(res: Dictionary, departed: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	var cfg := res.get("config") as MatchConfig
	if cfg == null:
		return out
	for peer in _human_peers(cfg):
		if departed.has(peer):
			out.append("%s disconnected" % _peer_name(cfg, peer, departed))
	if StringName(res.get("end_reason", &"")) != &"forfeit":
		return out
	var winner := int(res.get("winner_slot", -1))
	var win_team := -1
	for p in cfg.players:
		if p.slot == winner:
			win_team = _team_of(p)
	if win_team < 0:
		return out
	var names: PackedStringArray = []
	for p in cfg.players:
		if _team_of(p) != win_team and p.input_kind != PlayerSlotConfig.InputKind.CPU \
				and not departed.has(p.owner_peer):
			names.append(cfg.player_tag(p.slot))
	if not names.is_empty():
		out.append("%s forfeited" % NAME_SEP.join(names))
	return out


## A slot's team (-1 in the config = its own team, the slot).
static func _team_of(p: PlayerSlotConfig) -> int:
	return p.team if p.team >= 0 else p.slot


## Owner peers of the human slots, in slot order, once each.
static func _human_peers(cfg: MatchConfig) -> Array[int]:
	var out: Array[int] = []
	for p in cfg.players:
		if p.input_kind != PlayerSlotConfig.InputKind.CPU and p.owner_peer != 0 and not p.owner_peer in out:
			out.append(p.owner_peer)
	return out


## The match's name for `peer`, else the room's (departed), else a number.
static func _peer_name(cfg: MatchConfig, peer: int, departed: Dictionary) -> String:
	for p in cfg.players:
		if p.owner_peer == peer and p.display_name != "":
			return p.display_name
	if departed.has(peer):
		return String(departed[peer])
	return "Player %d" % peer


## The shared config of the match the votes are about.
func _vote_config() -> MatchConfig:
	if Net.room != null and Net.room.last_config != null:
		return Net.room.last_config
	return Game.last_result.get("config") as MatchConfig


func _refresh_online() -> void:
	var room := Net.room
	var cfg := _vote_config()
	if room == null or cfg == null:
		_rematch_btn.disabled = true
		return
	var peers := _human_peers(cfg)
	var gone := 0
	var waiting: PackedStringArray = []
	var votes := 0
	for peer in peers:
		if room.departed.has(peer):
			gone += 1
		elif peer in room.rematch_votes:
			votes += 1
		else:
			waiting.append(_peer_name(cfg, peer, room.departed))
	var voted := room.local_peer() in room.rematch_votes
	var word := _rematch_word()
	_rematch_btn.text = "%s (%d/%d)" % ["Cancel " + word if voted else word, votes, peers.size()]
	_rematch_btn.disabled = gone > 0 or room.phase != OnlineRoom.Phase.RESULTS
	if gone > 0:
		_vote_label.text = "%s unavailable" % word
	elif voted and not waiting.is_empty():
		_vote_label.text = "Waiting for %s%s" % [NAME_SEP.join(waiting), ELLIPSIS]
	elif votes > 0:
		_vote_label.text = "%s requested" % word
	else:
		_vote_label.text = ""
	if _vote_label.visible == _vote_label.text.is_empty():
		_vote_label.visible = not _vote_label.text.is_empty()
		_fit_table()


## "Retry" for a co-op run, "Rematch" for versus (button and vote lines).
func _rematch_word() -> String:
	return "Retry" if is_coop(Game.last_result) else "Rematch"


func _on_peer_departed(_peer: int, _peer_name_text: String) -> void:
	if Net.room != null:
		_status_label.text = "\n".join(match_end_lines(Game.last_result, Net.room.departed))
		_status_label.visible = not _status_label.text.is_empty()
		_fit_table()
	_refresh_online()


func _on_phase_changed(phase: OnlineRoom.Phase) -> void:
	if phase == OnlineRoom.Phase.LOBBY and went_to.is_empty():
		_goto(Game.SCENE_LOBBY)


func _on_online_rematch() -> void:
	var room := Net.room
	if room == null:
		return
	room.request({"op": OnlineRoom.OP_REMATCH, "on": not room.local_peer() in room.rematch_votes})
	if room.phase == OnlineRoom.Phase.RESULTS:
		_refresh_online()


func _on_online_lobby() -> void:
	if Net.room != null and Net.room.is_host():
		Net.room.request({"op": OnlineRoom.OP_TO_LOBBY})


func _on_save_replay() -> void:
	var u := UiTheme.tuning()
	var replay := Replay.load_file(String(Game.last_result.get("replay_path", "")))
	_save_label.visible = true  # every outcome below reports
	_fit_table()
	# Browser: user:// is IndexedDB the player can't open, so download it.
	if replay != null and WebPage.is_browser():
		var file_name := replay.default_saved_name().validate_filename() + Replay.EXT
		WebPage.download(replay.to_bytes(), file_name)
		_save_label.text = "Downloaded %s" % file_name
		_save_label.add_theme_color_override("font_color", u.color_ok)
		_save_btn.disabled = true
		return
	var path := replay.save_copy() if replay != null else ""
	if path.is_empty():
		_save_label.text = "Could not save the replay"
		_save_label.add_theme_color_override("font_color", u.color_error)
		return
	_save_label.text = "Saved: %s" % ProjectSettings.globalize_path(path)
	_save_label.add_theme_color_override("font_color", u.color_ok)
	_save_btn.disabled = true


func _on_leave() -> void:
	Net.leave()
	_goto(Game.SCENE_MAIN_MENU)
