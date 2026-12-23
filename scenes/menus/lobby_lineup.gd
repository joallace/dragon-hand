class_name LobbyLineup
extends SubViewportContainer
## The lobby's VS lineup: one 3D strip above the cards with each seated
## fighter standing over its own card, in its slot's colour. Picking a
## fighter makes it show off a move (Tuning.ui.lineup_showcase_roles); a
## ready player powers up (ki charge + aura); CPUs and the co-op ally idle.
## The results screen reuses it: each fighter of the match plays its victory
## or defeat (play_track). Presentation only: FighterVisuals in preview mode
## (no Fighter, no sim).
##
## One viewport for every slot (cheaper than one per card, on web too). Its
## camera is orthographic with a fixed height, so slot i's fighter stands at
## the centre of the i-th of `count` equal columns: the cards below share
## the row's width the same way.

## Framing: the world height the orthographic camera shows (m), the height
## it looks at (the strip's middle) and how far each fighter turns toward
## the centre (deg). The lobby's (Tuning.ui lineup_*) unless given to new().
var view_height: float
var look_y: float
var turn_deg: float
## Tallest the fighters are drawn, as a multiple of a column's width (0:
## no cap, the strip's height frames them). A taller strip (the upright
## lobby) widens the view instead, the fighters keeping their feet at the
## bottom and open sky above.
var max_height_per_column := 0.0:
	set(v):
		max_height_per_column = v
		_layout()
## Grows the view by this factor (>= 1) with the floor kept at the bottom,
## so a fighter taller than the framing was made for still fits (the story
## select sets it from the pick's body_scale).
var fit_scale := 1.0:
	set(v):
		fit_scale = maxf(v, 1.0)
		_layout()
## The camera's height when the view isn't widened.
var _camera_y := 0.0
var _viewport: SubViewport
var _camera: Camera3D
## Per slot: {"anchor": Node3D, "visual": FighterVisual or null, "id",
## "color", "ready"}.
var _slots: Array[Dictionary] = []


## Non-positive `p_view_height` / `p_look_y`, negative `p_turn_deg`: the
## lobby's framing.
func _init(p_view_height := 0.0, p_look_y := 0.0, p_turn_deg := -1.0) -> void:
	var u := UiTheme.tuning()
	view_height = p_view_height if p_view_height > 0.0 else u.lineup_view_height
	look_y = p_look_y if p_look_y > 0.0 else u.lineup_look_y
	turn_deg = p_turn_deg if p_turn_deg >= 0.0 else u.lineup_turn_deg
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_build_world()
	resized.connect(_layout)


## Pixel look: drawn in big unfiltered pixels like the match
## (UiTheme.configure_preview), following the setting and the window scale.
func _ready() -> void:
	Settings.video_applied.connect(_apply_pixel_look)
	get_viewport().size_changed.connect(_apply_pixel_look)
	_apply_pixel_look()


func _apply_pixel_look() -> void:
	UiTheme.sync_settings()  # may run before UiTheme's own video_applied handler
	UiTheme.configure_preview(self)


func _build_world() -> void:
	var u := UiTheme.tuning()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = u.lineup_ambient
	env.ambient_light_energy = u.lineup_ambient_energy
	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(u.lineup_light_angles.x, u.lineup_light_angles.y, 0)
	sun.light_energy = u.lineup_light_energy
	_viewport.add_child(sun)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.size = view_height
	# Tilted down, aimed at look_y over the fighters' line (z = 0).
	# Presentation only: plain trig is fine here.
	var pitch := deg_to_rad(u.lineup_camera_pitch_deg)
	_camera.position = Vector3(0, look_y + u.lineup_camera_distance * sin(pitch),
			u.lineup_camera_distance * cos(pitch))
	_camera_y = _camera.position.y
	_camera.rotation_degrees.x = -u.lineup_camera_pitch_deg
	_camera.current = true
	_viewport.add_child(_camera)


func slot_count() -> int:
	return _slots.size()


## One column per lobby slot (a change empties the strip).
func set_slot_count(n: int) -> void:
	if n == _slots.size():
		return
	for s in _slots:
		(s["anchor"] as Node).queue_free()
	_slots.clear()
	for i in n:
		var anchor := Node3D.new()
		anchor.name = "Slot%d" % i
		_viewport.add_child(anchor)
		_slots.append({"anchor": anchor, "visual": null, "id": &"", "color": Color.WHITE, "ready": false})
	_layout()


## Slot `i` stands as character `id` in `color`; `ready` powers it up. A
## new character shows off a move (unless `showcase` is off); a new colour
## rebuilds the same one (body, aura and fallback primitives all take their
## tint when built).
func show_slot(i: int, id: StringName, color: Color, ready: bool, showcase := true) -> void:
	if i < 0 or i >= _slots.size():
		return
	var s := _slots[i]
	var v: FighterVisual = s["visual"]
	if v == null or s["id"] != id or s["color"] != color:
		var new_id: bool = v == null or s["id"] != id
		if v != null:
			v.queue_free()
		var d := CharacterRegistry.load_def(id)
		v = FighterVisual.new()
		v.name = "Fighter"
		v.preview_def = d
		v.preview_live = true
		v.preview_tint = color
		(s["anchor"] as Node3D).add_child(v)
		s["visual"] = v
		s["id"] = id
		s["color"] = color
		var m := showcase_move(d) if showcase else null
		if m != null and new_id:
			v.preview_play(m)
	s["ready"] = ready
	v.preview_set_charging(ready)


## The fighter in slot `i` plays StateTracks track `key` once, then holds
## its last key (FighterVisual.preview_play_track). No fighter: nothing.
func play_track(i: int, key: StringName) -> void:
	var v := visual_of(i)
	if v != null:
		v.preview_play_track(key)


## Nobody stands in slot `i` (an empty seat).
func hide_slot(i: int) -> void:
	if i < 0 or i >= _slots.size():
		return
	var s := _slots[i]
	if s["visual"] != null:
		(s["visual"] as Node).queue_free()
	s["visual"] = null
	s["id"] = &""
	s["ready"] = false


## The fighter standing in slot `i`, or null (tests).
func visual_of(i: int) -> FighterVisual:
	return _slots[i]["visual"] if i >= 0 and i < _slots.size() else null


func anchor_of(i: int) -> Node3D:
	return _slots[i]["anchor"] if i >= 0 and i < _slots.size() else null


## Compile what a lineup draws and load the roster before a lobby needs
## them: an unseen lineup (transparent, lineup_warmup_size px, its viewport
## drawn every frame) shows the base roster powered up, and every effect
## material (FxMaterials.warm_up), for lineup_warmup_frames frames under
## `parent`, then the playable generals one by one (_warm_up_rest), then
## frees itself. Otherwise a fighter's first show compiles its toon, outline
## and blob shadow shaders and the first ready its ki aura's (about a second
## each on the web build, where WebGL compiles a shader on its first draw)
## and loads the character and its body. The main menu runs it from its
## _ready: the base roster and the compiles land in the game's first frame,
## behind the boot splash; the generals share those shaders, so theirs is
## only loading, spread over the menu's next frames. Returns the lineup.
static func warm_up(parent: Node) -> LobbyLineup:
	var u := UiTheme.tuning()
	var l := LobbyLineup.new()
	l.name = "LineupWarmUp"
	l.modulate.a = 0.0
	l.size = Vector2.ONE * u.lineup_warmup_size
	# Drawn even though its (transparent) picture is never shown.
	l._viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(l)
	var ids := CharacterRegistry.playable_ids()
	l.set_slot_count(ids.size())
	var later: Array[int] = []
	for i in ids.size():
		if CharacterRegistry.is_general(ids[i]):
			later.append(i)
		else:
			l.show_slot(i, ids[i], Color.WHITE, true, false)
	# The aura only shows from its second update: draw its shaders (and the
	# other effects') in this light now, so all of it compiles in one frame.
	var fx_root := Node3D.new()
	fx_root.name = "FxWarmUp"
	l._viewport.add_child(fx_root)
	FxMaterials.warm_up(fx_root)
	l._warm_up_rest(ids, later)
	return l


## The warm-up after its first frame: once the base roster has been drawn it
## leaves, then the characters of the `later` slots stand in one at a time,
## lineup_warmup_gap_frames between the steps of their loads so the menu
## keeps moving. What was loaded stays cached (CharacterRegistry, FighterModel).
## The menu leaving ends it where it is (the lineup is freed with the menu).
func _warm_up_rest(ids: Array[StringName], later: Array[int]) -> void:
	var u := UiTheme.tuning()
	if not await _frames(u.lineup_warmup_frames):
		return
	for i in ids.size():
		hide_slot(i)
	for i in later:
		# Its def (moves and all), its model's parts and its merged body are
		# each a slow frame on web: never two of them in one.
		if not await _frames(u.lineup_warmup_gap_frames):
			return
		var d := CharacterRegistry.load_def(ids[i])
		if not await _frames(u.lineup_warmup_gap_frames):
			return
		FighterModel.available(d.model_path)  # reads and caches them
		if not await _frames(u.lineup_warmup_gap_frames):
			return
		show_slot(i, ids[i], Color.WHITE, true, false)
		if not await _frames(u.lineup_warmup_frames):
			return
		hide_slot(i)
	queue_free()


## Waits `n` frames; false once this is out of the tree (a scene change
## takes the menu out first and frees it later).
func _frames(n: int) -> bool:
	for i in n:
		if not is_inside_tree():
			return false
		await get_tree().process_frame
	return is_inside_tree()


## The move `d` shows off when picked: the first lineup_showcase_roles role
## it has a move for.
static func showcase_move(d: CharacterDef) -> MoveData:
	if d == null:
		return null
	for role: StringName in UiTheme.tuning().lineup_showcase_roles:
		var id: Variant = d.get(role)
		if id is StringName and id != &"":
			var m := d.move(id)
			if m != null:
				return m
	return null


## Column centres across the strip's visible width; each fighter turns
## toward the middle.
func _layout() -> void:
	var n := _slots.size()
	if n == 0 or _camera == null:
		return
	# Capped: a taller strip shows more world above the same fighters (the
	# floor stays at the bottom).
	var cap := size.x / n * max_height_per_column
	var widen := maxf(size.y / cap, 1.0) if max_height_per_column > 0.0 and cap > 0.0 else 1.0
	widen *= fit_scale
	_camera.size = view_height * widen
	_camera.position.y = _camera_y + view_height * (widen - 1.0) * 0.5
	var aspect := size.x / size.y if size.y > 0.0 else 1.0
	var width := _camera.size * aspect
	for i in n:
		var k := (i + 0.5) / n - 0.5
		var anchor: Node3D = _slots[i]["anchor"]
		anchor.position = Vector3(k * width, 0, 0)
		# Model forward is -Z: 180 faces the camera, +turn faces +X (centre
		# for the left half).
		var turn := 0.0 if n == 1 or is_zero_approx(k) else (turn_deg if k < 0.0 else -turn_deg)
		anchor.rotation_degrees = Vector3(0, 180.0 + turn, 0)
		var v: FighterVisual = _slots[i]["visual"]
		if v != null:
			v.snap()
