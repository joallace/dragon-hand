class_name LoadingCurtain
extends CanvasLayer
## The loading screen between the menus and a match (Game.start_match owns
## it, as a child of the Game autoload, so it outlives the scene change).
##
## It covers the old scene at once (disabling it, so menus stop reacting),
## then does the match's loading one step per row, drawing a frame between
## steps so the screen keeps moving and says what it is on:
##   FIGHTER  each character's def + model (threaded load, FighterModel cache)
##   HORDE    co-op enemy characters
##   STAGE    the match scene and every script under it (threaded load)
##   EFFECTS  FxMaterials templates and shared shaders
##   RING     change_scene_to_packed: MatchScene._ready builds the match
##   SHADERS  frames drawn under the curtain until frame times settle
##            (first-draw shader/pipeline compiles; Tuning.loading)
## then emits `revealed` (Game.match_revealed: an offline match scene holds
## its director until then, so the round intro isn't spent behind the
## curtain) and slides away. Online, nothing is held: the RollbackDriver
## already waits for peers that are still loading.
##
## Header: the matchup (teams, "VS", co-op vs THE HORDE), each name lit
## once its fighter is loaded; a ki gauge charges with the progress; a
## controls tip rotates at the bottom (HowToPlayPanel.ROWS, glyphs by
## PromptLabel). Presentation only; never touches the sim.

signal revealed

## Match-only scripts, loaded in their own step (a typed reference would
## load them, and everything they use, with this script).
const FIGHTER_MODEL_PATH := "res://presentation/fighter/fighter_model.gd"
const FX_MATERIALS_PATH := "res://presentation/vfx/fx_materials.gd"

enum Step { FIGHTER, HORDE, STAGE, EFFECTS, BUILD, WARMUP }
enum RowState { PENDING, ACTIVE, DONE }

var config: MatchConfig
var scene_path: String
## Set by cancel() (another scene change won): the running step stops at
## its next frame and the curtain frees itself.
var cancelled := false
var is_revealed := false

## Resources kept referenced until the match is built (the resource cache
## drops anything nobody holds).
var _keep: Array[Resource] = []
var _packed: PackedScene
## The scene under the curtain (disabled while loading) and its mode.
var _old_scene: Node
var _old_mode := Node.PROCESS_MODE_INHERIT
var _running := false
var _start_msec := 0
var _rng := RandomNumberGenerator.new()
var _rows: Array[Row] = []
var _done_rows := 0
var _active: Row
## Header name labels per character id (lit when it's loaded); the horde's
## under &"" .
var _names: Dictionary = {}
var _root: Control
var _emblem: DragonEmblem
var _gauge: KiGauge
var _gauge_label: Label
var _tip: PromptLabel
var _tips: Array[Array] = []
var _tip_index := 0
var _tip_time := 0.0
var _matchup: HBoxContainer
var _matchup_holder: Control
var _time := 0.0


func _init(p_config: MatchConfig = null, p_scene_path := "") -> void:
	config = p_config
	scene_path = p_scene_path
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = Tuning.loading.layer
	name = "LoadingCurtain"
	_rng.randomize()


func _ready() -> void:
	_build_ui()
	_run()


func _process(delta: float) -> void:
	var t := Tuning.loading
	_time += delta
	var p := progress()
	_gauge.target = p
	_gauge.follow(delta, t.gauge_follow_rate)
	_gauge_label.text = t.text_full if _gauge.is_full() \
			else "%s  %d%%" % [t.text_charging, roundi(_gauge.shown * 100.0)]
	_emblem.spin = lerpf(t.emblem_spin.x, t.emblem_spin.y, _gauge.shown)
	for r in _rows:
		r.animate(_time)
	_tip_time += delta
	if _tip_time >= t.tip_interval_sec:
		_tip_time = 0.0
		_show_tip(_tip_index + 1)


## Stop: another scene change (Game.goto, a newer start_match) took over.
func cancel() -> void:
	cancelled = true
	visible = false
	if not _running:
		queue_free()


## 0..1 over every row (the active one by its own progress).
func progress() -> float:
	if _rows.is_empty():
		return 1.0
	var part := _active.sub if _active != null else 0.0
	return clampf((_done_rows + part) / float(_rows.size()), 0.0, 1.0)


## Row kinds in order (tests).
func steps() -> Array[Step]:
	var out: Array[Step] = []
	for r in _rows:
		out.append(r.step)
	return out


# --- what gets loaded ------------------------------------------------------------

## Unique characters of the config's players, in slot order.
static func fighter_ids(cfg: MatchConfig) -> Array[StringName]:
	var out: Array[StringName] = []
	for p in cfg.players:
		if not out.has(p.character_id):
			out.append(p.character_id)
	return out


## Co-op enemy characters (a random pick anywhere = the whole roster);
## empty outside co-op.
static func horde_ids(cfg: MatchConfig) -> Array[StringName]:
	var out: Array[StringName] = []
	if cfg.mode != MatchConfig.Mode.COOP or cfg.coop == null:
		return out
	var picks: Array[StringName] = [cfg.coop.enemy_character]
	for w in cfg.coop.waves:
		if w != null and w.character != &"":
			picks.append(w.character)
	if picks.has(&""):
		return CharacterRegistry.ids()
	for id in picks:
		if not out.has(id):
			out.append(id)
	return out


# --- the steps -------------------------------------------------------------------

func _run() -> void:
	_running = true
	_start_msec = Time.get_ticks_msec()
	_old_scene = get_tree().current_scene
	if _old_scene != null:
		_old_mode = _old_scene.process_mode
		_old_scene.process_mode = Node.PROCESS_MODE_DISABLED
	for r in _rows:
		_begin(r)
		await _frame()  # draw the row as active before its work stalls
		if cancelled:
			break
		await _work(r)
		if cancelled:
			break
		_finish(r)
	_running = false
	if cancelled:
		queue_free()
		return
	_reveal()


func _work(r: Row) -> void:
	match r.step:
		Step.FIGHTER:
			await _load_character(r.id, r, 0.0, 1.0)
			_light(r.id)
		Step.HORDE:
			var ids := horde_ids(config)
			for i in ids.size():
				await _load_character(ids[i], r, i / float(ids.size()), 1.0 / ids.size())
				if cancelled:
					return
			_light(&"")
		Step.STAGE:
			_packed = await _load(scene_path, r, 0.0, 1.0) as PackedScene
		Step.EFFECTS:
			var fx := load(FX_MATERIALS_PATH) as Script
			if fx != null:
				fx.call("prepare")
		Step.BUILD:
			if _packed == null:
				_packed = load(scene_path) as PackedScene
			if _packed == null or get_tree().change_scene_to_packed(_packed) != OK:
				# Give the old scene back instead of hiding a dead one forever.
				push_error("LoadingCurtain: can't start %s" % scene_path)
				if is_instance_valid(_old_scene):
					_old_scene.process_mode = _old_mode
				cancelled = true
				return
			await get_tree().scene_changed
		Step.WARMUP:
			await _warm_up(r)


func _load_character(id: StringName, r: Row, from: float, span: float) -> void:
	var def := await _load(CharacterRegistry.DIR + String(id) + ".tres", r, from, span * 0.5) as CharacterDef
	if def == null or cancelled:
		return
	# The body FighterVisual.model_path_for picks: the def's, else the shared one.
	for model: String in [def.model_path, Tuning.vfx.fighter_model_path]:
		if model.is_empty() or not ResourceLoader.exists(model):
			continue
		await _load(model, r, from + span * 0.5, span * 0.5)
		var fm := load(FIGHTER_MODEL_PATH) as Script
		if fm != null and fm.call("available", model):  # parts cached for every fighter built later
			break
	r.sub = from + span


## Threaded load of `path`, the row's progress going from..from+span; the
## resource is kept until the curtain goes. Waits out the load even when
## cancelled (a request must be collected).
func _load(path: String, r: Row, from: float, span: float) -> Resource:
	var res: Resource
	if ResourceLoader.load_threaded_request(path) == OK:
		var prog := []
		var status := ResourceLoader.load_threaded_get_status(path, prog)
		while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			r.sub = maxf(r.sub, from + span * (float(prog[0]) if not prog.is_empty() else 0.0))
			await _frame()
			status = ResourceLoader.load_threaded_get_status(path, prog)
		# Always collect the request, failed or not, so a later request for
		# the same path doesn't rejoin a stale one.
		res = ResourceLoader.load_threaded_get(path)
	if res == null and ResourceLoader.exists(path):
		res = load(path)
	if res != null:
		_keep.append(res)
	r.sub = maxf(r.sub, from + span)
	return res


## Frames under the curtain until warmup_settled_frames in a row come in
## under warmup_settled_msec (after at least warmup_min_frames and
## min_visible_sec), or warmup_max_frames.
func _warm_up(r: Row) -> void:
	var t := Tuning.loading
	var settled := 0
	var last := Time.get_ticks_usec()
	for i in t.warmup_max_frames:
		await _frame()
		if cancelled:
			return
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		settled = settled + 1 if ms < t.warmup_settled_msec else 0
		r.sub = minf(float(i + 1) / t.warmup_min_frames, float(settled) / t.warmup_settled_frames)
		# Online the match already runs under the curtain: lift it as soon as
		# frames settle instead of holding it for the minimum time.
		var shown := config.is_online() or (Time.get_ticks_msec() - _start_msec) / 1000.0 >= t.min_visible_sec
		if i + 1 >= t.warmup_min_frames and settled >= t.warmup_settled_frames and shown:
			break
	r.sub = 1.0


func _frame() -> void:
	await get_tree().process_frame


func _begin(r: Row) -> void:
	_active = r
	r.set_state(RowState.ACTIVE)


func _finish(r: Row) -> void:
	r.sub = 1.0
	r.set_state(RowState.DONE)
	_active = null
	_done_rows += 1


func _light(id: StringName) -> void:
	for l: Control in _names.get(id, []):
		l.modulate.a = 1.0
		MenuHelpers.punch(l)


func _reveal() -> void:
	is_revealed = true
	_keep.clear()
	revealed.emit()
	var t := Tuning.loading
	_gauge.shown = 1.0
	_gauge.queue_redraw()
	var tw := create_tween().set_parallel()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_root, "position:y", -_root.size.y * t.exit_lift, t.exit_sec) \
			.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	tw.tween_property(_root, "modulate:a", 0.0, t.exit_sec) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(queue_free)


# --- UI --------------------------------------------------------------------------

func _build_ui() -> void:
	var t := Tuning.loading
	var u := UiTheme.tuning()
	_root = Control.new()
	_root.name = "Root"
	MenuHelpers.setup_screen(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bg := AnimatedBackground.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", u.list_separation * 2)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)

	var cfg := config if config != null else MatchConfig.from_defaults()
	var mode := LobbyModel.mode_name(cfg.mode).to_upper()
	col.add_child(MenuHelpers.ruled_label("%s  ·  %s" % [mode, ArenaCatalog.display_name(cfg.arena_id).to_upper()]))
	# A plain Control holds the matchup so its width never widens the column
	# (scaled down to fit in _fit_matchup instead).
	_matchup_holder = Control.new()
	_matchup_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_matchup_holder)
	_matchup = _build_matchup(cfg)
	_matchup_holder.add_child(_matchup)
	_matchup_holder.resized.connect(_fit_matchup)
	_matchup.minimum_size_changed.connect(_fit_matchup)

	_emblem = DragonEmblem.new()
	_emblem.custom_minimum_size = Vector2.ONE * t.emblem_size
	_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_emblem.spin = t.emblem_spin.x
	col.add_child(_emblem)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box(u.color_gold, u))
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.custom_minimum_size.x = t.list_width
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", t.row_separation)
	panel.add_child(list)
	for r in _plan(cfg):
		list.add_child(r)
		_rows.append(r)

	var gauge_box := VBoxContainer.new()
	gauge_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	gauge_box.add_theme_constant_override("separation", t.gauge_label_gap)
	col.add_child(gauge_box)
	_gauge_label = MenuHelpers.label("", &"HintLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_gauge_label.add_theme_font_override("font", UiTheme.button_font())
	_gauge_label.add_theme_color_override("font_color", u.color_gold)
	gauge_box.add_child(_gauge_label)
	_gauge = KiGauge.new()
	_gauge.custom_minimum_size = t.gauge_size
	gauge_box.add_child(_gauge)

	# "TIP  <action>: <glyphs>" centered along the bottom edge.
	var tip_row := HBoxContainer.new()
	tip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tip_row.add_theme_constant_override("separation", u.list_separation * 2)
	tip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	tip_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tip_row.offset_bottom = -t.tip_margin
	_root.add_child(tip_row)
	var tip_head := MenuHelpers.label(t.text_tip, &"HintLabel")
	tip_head.add_theme_font_override("font", UiTheme.button_font())
	tip_head.add_theme_color_override("font_color", u.color_gold)
	tip_row.add_child(tip_head)
	_tip = PromptLabel.new()
	_tip.theme_type_variation = &"HintPrompt"
	tip_row.add_child(_tip)
	_tips = _tip_rows(cfg)
	_show_tip(_rng.randi_range(0, maxi(_tips.size() - 1, 0)))


func _plan(cfg: MatchConfig) -> Array[Row]:
	var t := Tuning.loading
	var out: Array[Row] = []
	for id in fighter_ids(cfg):
		out.append(Row.new(Step.FIGHTER, t.text_kind_fighter, _character_name(id), _flavor(t.flavor_fighter), id))
	if cfg.mode == MatchConfig.Mode.COOP:
		out.append(Row.new(Step.HORDE, t.text_kind_horde, t.text_name_horde, _flavor(t.flavor_horde)))
	out.append(Row.new(Step.STAGE, t.text_kind_stage, ArenaCatalog.display_name(cfg.arena_id), _flavor(t.flavor_stage)))
	out.append(Row.new(Step.EFFECTS, t.text_kind_effects, t.text_name_effects, _flavor(t.flavor_effects)))
	out.append(Row.new(Step.BUILD, t.text_kind_build, t.text_name_build, _flavor(t.flavor_build)))
	out.append(Row.new(Step.WARMUP, t.text_kind_warmup, t.text_name_warmup, _flavor(t.flavor_warmup)))
	return out


func _flavor(lines: PackedStringArray) -> String:
	return lines[_rng.randi_range(0, lines.size() - 1)] if not lines.is_empty() else ""


static func _character_name(id: StringName) -> String:
	return MenuHelpers.character_name(id)


## Teams in team order, names joined by "&", teams by "VS"; co-op players vs
## THE HORDE. Names start dim and light up as they load.
func _build_matchup(cfg: MatchConfig) -> HBoxContainer:
	var t := Tuning.loading
	var u := UiTheme.tuning()
	var box := HBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", t.matchup_separation)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var teams := {}
	var order: Array[int] = []
	for p in cfg.players:
		var team := p.team if p.team >= 0 else p.slot
		if cfg.mode == MatchConfig.Mode.COOP:
			team = 0
		if not teams.has(team):
			teams[team] = []
			order.append(team)
		(teams[team] as Array).append(p)
	order.sort()
	var sides: Array = []
	for team in order:
		var side: Array = []
		for p: PlayerSlotConfig in teams[team]:
			side.append(_fighter_entry(_character_name(p.character_id).to_upper(),
					cfg.player_tag(p.slot), cfg.color_of(p.slot), p.character_id))
		sides.append(side)
	if cfg.mode == MatchConfig.Mode.COOP:
		sides.append([_fighter_entry(t.text_horde, t.text_horde_tag, Tuning.colors.enemy_color, &"")])
	for i in sides.size():
		if i > 0:
			box.add_child(_joiner(t.text_vs, t.vs_font_size, u.color_gold))
		var side: Array = sides[i]
		for j in side.size():
			if j > 0:
				box.add_child(_joiner(t.text_and, t.vs_font_size, u.color_text_dim))
			box.add_child(side[j])
	return box


func _fighter_entry(text: String, tag: String, color: Color, id: StringName) -> VBoxContainer:
	var t := Tuning.loading
	var e := VBoxContainer.new()
	e.add_theme_constant_override("separation", 0)
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_l := MenuHelpers.label(text, &"", HORIZONTAL_ALIGNMENT_CENTER)
	name_l.add_theme_font_override("font", UiTheme.title_font())
	name_l.add_theme_font_size_override("font_size", t.matchup_font_size)
	name_l.add_theme_color_override("font_color", color)
	name_l.add_theme_color_override("font_outline_color", UiTheme.tuning().color_outline)
	name_l.add_theme_constant_override("outline_size", UiTheme.tuning().outline_text)
	e.add_child(name_l)
	var tag_l := MenuHelpers.label(tag, &"HintLabel", HORIZONTAL_ALIGNMENT_CENTER)
	tag_l.add_theme_font_override("font", UiTheme.button_font())
	tag_l.add_theme_font_size_override("font_size", t.tag_font_size)
	e.add_child(tag_l)
	e.modulate.a = t.unlit_alpha
	if not _names.has(id):
		_names[id] = []
	(_names[id] as Array).append(e)
	return e


func _joiner(text: String, font_size: int, color: Color) -> Label:
	var l := MenuHelpers.label(text, &"", HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_font_override("font", UiTheme.title_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	# Centred on the names' line, not on name + tag.
	l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size.y = UiTheme.title_font().get_height(Tuning.loading.matchup_font_size)
	return l


## Shrink the matchup line to fit the screen (four long names).
func _fit_matchup() -> void:
	var want := _matchup.get_combined_minimum_size()
	var avail := _root.size.x * Tuning.loading.matchup_max_width
	var s := minf(1.0, avail / want.x) if want.x > 0.0 else 1.0
	_matchup_holder.custom_minimum_size.y = want.y * s
	_matchup.size = want
	_matchup.scale = Vector2.ONE * s
	_matchup.position = Vector2((_matchup_holder.size.x - want.x * s) * 0.5, 0.0)


## [action, pad template, key template] from the how-to-play list (co-op
## rows only in co-op).
static func _tip_rows(cfg: MatchConfig) -> Array[Array]:
	var out: Array[Array] = []
	for row: Array in HowToPlayPanel.ROWS:
		if String(row[0]).contains("co-op") and cfg.mode != MatchConfig.Mode.COOP:
			continue
		out.append(row)
	return out


func _show_tip(i: int) -> void:
	if _tips.is_empty():
		return
	_tip_index = posmod(i, _tips.size())
	var row: Array = _tips[_tip_index]
	var head := "%s:  " % row[0]
	var key: String = row[2]
	_tip.set_prompt(head + String(row[1]), head + key if not key.is_empty() else "")


## Index of the tip on screen (tests).
func tip_index() -> int:
	return _tip_index


# --- widgets ---------------------------------------------------------------------

## One checklist line: mark, KIND, name, flavor ("taping fists...").
class Row extends HBoxContainer:
	var step: Step
	var id: StringName
	var sub := 0.0
	var state := RowState.PENDING
	var mark: Mark
	var flavor: Label
	var flavor_text := ""

	func _init(p_step: Step, kind: String, title: String, p_flavor: String, p_id: StringName = &"") -> void:
		var t := Tuning.loading
		var u := UiTheme.tuning()
		step = p_step
		id = p_id
		flavor_text = p_flavor
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override("separation", u.list_separation * 2)
		mark = Mark.new()
		mark.custom_minimum_size = Vector2.ONE * t.row_mark_size
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(mark)
		var k := MenuHelpers.label(kind, &"HintLabel")
		k.add_theme_font_override("font", UiTheme.button_font())
		k.add_theme_color_override("font_color", u.color_gold)
		k.custom_minimum_size.x = t.row_kind_width
		add_child(k)
		var n := MenuHelpers.label(title)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.clip_text = true
		add_child(n)
		flavor = MenuHelpers.label(p_flavor, &"HintLabel", HORIZONTAL_ALIGNMENT_RIGHT)
		flavor.add_theme_color_override("font_color", u.color_text_dim)
		add_child(flavor)
		set_state(RowState.PENDING)

	func set_state(s: RowState) -> void:
		state = s
		mark.state = s
		mark.queue_redraw()
		modulate.a = Tuning.loading.row_pending_alpha if s == RowState.PENDING else 1.0
		flavor.text = flavor_text
		flavor.visible = s != RowState.DONE

	func animate(time: float) -> void:
		if state != RowState.ACTIVE:
			return
		mark.pulse = 0.5 + 0.5 * sin(time * TAU * Tuning.loading.pulse_hz)
		mark.queue_redraw()
		flavor.text = flavor_text + ".".repeat(1 + int(time * Tuning.loading.pulse_hz) % 3)


## A diamond: outline (pending), pulsing jade (active), solid gold (done).
class Mark extends Control:
	var state := RowState.PENDING
	var pulse := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var u := UiTheme.tuning()
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		match state:
			RowState.PENDING:
				pts.append(pts[0])
				draw_polyline(pts, u.color_text_dim, Tuning.loading.line_width, true)
			RowState.ACTIVE:
				draw_colored_polygon(pts, u.color_jade.lerp(u.color_gold_light, pulse))
			RowState.DONE:
				draw_colored_polygon(pts, u.color_gold)


## A BT3-style segmented ki gauge (slanted cells, jade fill, glowing edge,
## gold when full). `target` is the real progress; `shown` chases it.
class KiGauge extends Control:
	var target := 0.0
	var shown := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func is_full() -> bool:
		return shown >= 1.0 - Tuning.loading.gauge_snap

	func follow(delta: float, rate: float) -> void:
		var prev := shown
		shown = minf(target, shown + (target - shown) * minf(rate * delta, 1.0))
		if target - shown < Tuning.loading.gauge_snap:
			shown = target
		if shown != prev:
			queue_redraw()

	func _draw() -> void:
		var t := Tuning.loading
		var u := UiTheme.tuning()
		var n := maxi(t.gauge_segments, 1)
		var h := size.y
		var slant := h * 0.5
		var cell := (size.x - slant - t.gauge_gap * (n - 1)) / n
		var full := is_full()
		var fill_x := shown * size.x
		for i in n:
			var x0 := i * (cell + t.gauge_gap)
			var quad := _cell(x0, cell, h, slant)
			draw_colored_polygon(quad, u.color_panel)
			var right := minf(fill_x, x0 + cell + slant)
			if right > x0:
				var w := minf(right - x0, cell)
				draw_colored_polygon(_cell(x0, w, h, slant), u.color_gold if full else u.color_jade)
			quad.append(quad[0])
			draw_polyline(quad, u.color_gold if full else u.color_jade_dark, t.line_width, true)
		if not full and shown > 0.0:
			var gw := t.gauge_glow_width
			draw_rect(Rect2(fill_x - gw * 0.5, 0, gw, h), Color(u.color_gold_light, t.gauge_glow_alpha))

	static func _cell(x: float, w: float, h: float, slant: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x + slant, 0), Vector2(x + slant + w, 0), Vector2(x + w, h), Vector2(x, h)])
