class_name StoryScreen
extends Control
## Story mode's ladder (docs/SPEC_story.md §4; build step 2: the map is a
## plain list of stages until the world map screen, step 6). Built in code.
##
## No run: pick a fighter and start one. A run: the stages with their
## general (the HQ last), the next one highlighted, the fighter's carried
## health; Fight starts the next stage (Game.start_story_stage), Abandon Run
## (confirmed) ends it, Main Menu leaves it saved; Shop (between stages,
## StoryRun.shop_open) swaps the ladder for a StoryShopPanel until Done; a
## spent continue shows the retry. A run that just ended
## shows its outcome over the new-run setup.
##
## The run comes from Game.story_run, else the suspend file (StorySave). A
## run still marked in a stage when this screen opens was quit mid-stage:
## it is lost (no save inside a stage).
##
## Single player on this machine: the fighter plays on the device used
## last (Prompts.last_kind / last_pad).

const TITLE := "THE DRAGON CLAN"

## Tests: replaces Game.goto(path) when valid.
var navigate: Callable
## Tests: replaces Game.start_story_stage(devices) when valid.
var start_stage: Callable
## The path of the last scene change asked for (tests).
var went_to: String = ""

var _col: VBoxContainer
var _title: Label
var _notice_label: Label
var _prompt_label: PromptLabel
var _list: VBoxContainer
var _fighter: OptionSelector
var _boss_stats: OptionSelector
var _ids: Array[StringName] = []
## Shown once: an ended run's outcome or a dropped save.
var _notice: String = ""
var _prompt: ConfirmPrompt
## The shop panel is open (in place of the ladder).
var _shopping := false
var _shop: StoryShopPanel
## Upright screen (648 wide): ladder lines break in two.
var _portrait := false


func _ready() -> void:
	MenuHelpers.setup_screen(self)
	add_child(AnimatedBackground.new())
	_restore_run()
	resized.connect(_fit)
	Settings.video_applied.connect(_fit)
	MenuHelpers.follow_orientation(self, func(portrait: bool) -> void:
		_portrait = portrait
		_build())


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
		_notice = outcome_text(run)
		StorySave.clear()
		Game.story_run = null


static func outcome_text(run: StoryRun) -> String:
	if run.result == StoryRun.CLEARED:
		return "RUN CLEARED! The clan's leader has fallen."
	return "RUN OVER: you fell at stage %d of %d." % [run.stage + 1, run.stage_count()]


func _build() -> void:
	for c in get_children():
		if c is CenterContainer:
			remove_child(c)
			c.queue_free()
	var u := UiTheme.tuning()
	_col = VBoxContainer.new()
	_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_col.add_theme_constant_override("separation", u.list_separation)
	_title = MenuHelpers.title(TITLE)
	MenuHelpers.fit_title(_title, _portrait)
	_col.add_child(_title)
	_notice_label = null
	if not _notice.is_empty():
		var n := MenuHelpers.label(_notice, &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
		n.name = "Notice"
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_notice_label = n
		_col.add_child(n)
	_shop = null
	if Game.story_run == null:
		_shopping = false
		_build_setup()
	elif _shopping and Game.story_run.shop_open():
		_build_shop(Game.story_run)
	else:
		_shopping = false
		_build_ladder(Game.story_run)
	_prompt_label = MenuHelpers.prompt("{accept} select     {back} back")
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(_prompt_label)
	add_child(MenuHelpers.centered(_col))
	_fit()
	if _shop == null:
		MenuHelpers.focus_first(_list)


func _fit() -> void:
	if _col == null or not is_inside_tree() or size.x <= 0.0:
		return
	var u := UiTheme.tuning()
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
		_notice_label.custom_minimum_size.x = minf(avail_w, float(u.story_shop_list_size.x))
	if _prompt_label != null:
		_prompt_label.custom_minimum_size.x = minf(avail_w, float(u.story_shop_list_size.x))
	if _list != null:
		var btn_w := minf(u.button_min_size.x, avail_w)
		for c in _list.get_children():
			if c is Control:
				(c as Control).custom_minimum_size.x = btn_w
	if _shop != null:
		var avail_h := maxf(size.y - top_clearance - m.y, 0.0)
		_shop.fit_to(avail_w, avail_h)


func _build_shop(run: StoryRun) -> void:
	_shop = StoryShopPanel.create(run, int(run.players[0]["slot"]), _portrait)
	_shop.closed.connect(_on_shop_closed)
	_list = null
	_col.add_child(_shop)


## Open the shop (the ladder's Shop button).
func open_shop() -> void:
	_shopping = true
	_build()


func _on_shop_closed() -> void:
	_shopping = false
	_build()


func _build_setup() -> void:
	_ids = MenuHelpers.character_ids()
	var names := PackedStringArray()
	for id in _ids:
		names.append(MenuHelpers.character_name(id))
	_fighter = MenuHelpers.selector("Fighter", names)
	_fighter.name = "Fighter"
	_boss_stats = MenuHelpers.selector("Boss stats", PackedStringArray(["Balanced", "Boss"]), 0)
	_boss_stats.name = "BossStats"
	_list = MenuHelpers.vlist([
		_fighter,
		_boss_stats,
		MenuHelpers.button("Start Run", _on_start_run),
		MenuHelpers.button("Main Menu", _on_main_menu),
	])
	_list.name = "Buttons"
	_col.add_child(_list)


func _build_ladder(run: StoryRun) -> void:
	var u := UiTheme.tuning()
	var stages := VBoxContainer.new()
	stages.name = "Stages"
	for i in run.stage_count():
		var l := MenuHelpers.label(stage_line(run, i, _portrait), &"", HORIZONTAL_ALIGNMENT_LEFT)
		if i < run.stage:
			l.add_theme_color_override("font_color", u.color_text_dim)
		elif i == run.stage:
			l.add_theme_color_override("font_color", u.color_ready)
		stages.add_child(l)
	_col.add_child(MenuHelpers.centered(stages))
	var health := MenuHelpers.label(health_text(run, _portrait), &"", HORIZONTAL_ALIGNMENT_CENTER)
	health.name = "Health"
	health.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(health)
	if run.retrying:
		var r := MenuHelpers.label("Continue used: one more try at stage %d." % (run.stage + 1), &"",
				HORIZONTAL_ALIGNMENT_CENTER)
		r.name = "Retry"
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_col.add_child(r)
	var buttons: Array = [MenuHelpers.button(("Retry: Stage %d" if run.retrying else "Fight: Stage %d") % (run.stage + 1),
			_on_fight)]
	if run.shop_open():
		var shop := MenuHelpers.button("Shop", open_shop)
		shop.name = "ShopButton"
		buttons.append(shop)
	buttons.append(MenuHelpers.button("Abandon Run", _on_abandon))
	buttons.append(MenuHelpers.button("Main Menu", _on_main_menu))
	_list = MenuHelpers.vlist(buttons)
	_list.name = "Buttons"
	_col.add_child(_list)


## "3  Taj Mahal  ·  General: Titan  ·  NEXT" (upright: the general on a
## second line).
static func stage_line(run: StoryRun, i: int, portrait := false) -> String:
	var who := ("Clan leader: %s" if run.is_hq(i) else "General: %s") \
			% MenuHelpers.character_name(run.boss_for(i))
	var mark := "CLEARED" if i < run.stage else ("NEXT" if i == run.stage else "")
	var rest := PackedStringArray([who])
	if mark != "":
		rest.append(mark)
	var place := "%d  %s" % [i + 1, ArenaCatalog.display_name(Tuning.story.arena_for(i))]
	return place + ("\n     " if portrait else "  ·  ") + "  ·  ".join(rest)


## "Brawler  ·  Health 72%  ·  150 G  (+25% at the stage start)" (upright:
## the top-up on a second line). A player who ended the last stage down
## gets no top-up (StoryRun.start_health).
static func health_text(run: StoryRun, portrait := false) -> String:
	var parts := PackedStringArray()
	for p in run.players:
		parts.append("%s  ·  Health %d%%  ·  %s" % [MenuHelpers.character_name(StringName(p["character"])),
				roundi(int(p["health_permille"]) / 10.0), Tuning.hud.text_gold % int(p["gold"])])
	var revived := run.players.any(func(p: Dictionary) -> bool: return bool(p.get("revived", false)))
	var note := "(back from a knockout: no top-up)" if revived \
			else "(+%d%% at the stage start)" % roundi(Tuning.story.stage_start_heal_ratio * 100.0)
	return "   ".join(parts) + ("\n" if portrait else "  ") + note


## The device this machine's player uses: the one used last.
static func local_device() -> Dictionary:
	var kind := Prompts.last_kind
	return {"device_kind": kind, "device_id": Prompts.last_pad if kind == Bindings.Kind.PAD else -1}


func _on_start_run() -> void:
	var id: StringName = _ids[clampi(_fighter.index, 0, _ids.size() - 1)]
	var characters: Array[StringName] = [id]
	var boss_stats := _boss_stats != null and _boss_stats.index == 1
	Game.story_run = StoryRun.create(randi() & 0x7FFFFFFF, characters, boss_stats)
	StorySave.save(Game.story_run)
	_notice = ""
	_build()


func _on_fight() -> void:
	var devices := [local_device()]
	if start_stage.is_valid():
		Game.story_run.begin_stage()
		StorySave.save(Game.story_run)
		start_stage.call(devices)
		return
	Game.start_story_stage(devices)


func _on_abandon() -> void:
	_prompt = ConfirmPrompt.open(self, "Abandon this run?", "Abandon", "Keep")
	_prompt.resolved.connect(_on_abandon_resolved)


func _on_abandon_resolved(yes: bool) -> void:
	_prompt = null
	if not yes or Game.story_run == null:
		MenuHelpers.focus_first(_list)
		return
	Game.story_run.abandon()
	_notice = outcome_text(Game.story_run)
	StorySave.clear()
	Game.story_run = null
	_build()


func _on_main_menu() -> void:
	_goto(Game.SCENE_MAIN_MENU)


func _goto(path: String) -> void:
	went_to = path
	if navigate.is_valid():
		navigate.call(path)
	else:
		Game.goto(path)


func _unhandled_input(event: InputEvent) -> void:
	if _prompt != null or _shop != null:
		return  # the shop panel handles its own back
	if event.is_action_pressed("ui_cancel"):
		_on_main_menu()
		get_viewport().set_input_as_handled()
	elif get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed("ui_up")
			or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_accept")):
		MenuHelpers.focus_first(_list)
		get_viewport().set_input_as_handled()
