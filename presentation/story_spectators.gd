class_name StorySpectators
extends Node3D
## The story stage's fighters still to come, waiting outside the ring: the
## minions of the later waves cheering at the rope and the general on its own
## spot, arms crossed (docs/SPEC_story.md §6.1). Presentation only: these are
## preview FighterVisuals, never sim entities. Who sits where comes from
## CoopRun's ringside roster, and who is still waiting is read from it every
## frame, so a rollback or a restart in place needs nothing here.
##
## A fighter that enters leaves its spot by the leap its own visual draws
## (FighterVisual.begin_entry_leap, EntryLeap), started here because the spot
## is the stage's (Arena.ringside_spot).
##
## Cost (web): each body is posed at Tuning.anim.spectator_hz, on staggered
## frames, and only while some view shows it.
##
## The cameras go up to CameraTuning.radius_margin outside the ring, through
## the crowd: a body between a view's camera and its fighter or target isn't
## drawn in that view (a render layer per view).

## Render layer (bit) of the first view; one per view from here.
const VIEW_LAYER_BIT := 10
const ALL_LAYERS := 0xFFFFF
const CHEST_HEIGHT := 1.0
## The general's stance while it waits (a FighterVisual pose).
const GENERAL_STANCE := &"taunt_titan_cross"

var director: MatchDirector
var arena: Arena
var views: ViewLayout
var vfx: VfxManager
## Per body: {"index": minion (-1 = the general), "visual", "meshes",
## "mask": views it is drawn in, "clock": s since its last pose, "act": s to
## its next cheer, "cheers": StateTracks keys}.
var _seats: Array[Dictionary] = []
var _cameras: Array[FighterCamera] = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "StorySpectators"


## Before director.setup(): the first wave spawns inside it.
func setup(p_director: MatchDirector, p_arena: Arena, p_views: ViewLayout, p_vfx: VfxManager) -> void:
	director = p_director
	arena = p_arena
	views = p_views
	vfx = p_vfx
	director.entity_spawned.connect(_on_entity_spawned)


## After director.setup(): the bodies, for a stage with a ringside.
func build() -> void:
	var coop := director.coop
	if coop == null or not coop.is_ringside():
		return
	for i in coop.planned_minions():
		_add_seat(i, coop.roster_character(i))
	if coop.roster_boss() != &"":
		_add_seat(CoopRun.BOSS_SEAT, coop.roster_boss())
	for slot: int in views.cameras:
		_cameras.append(views.cameras[slot])
	for i in _cameras.size():
		for k in _cameras.size():
			if k != i:
				_cameras[i].cull_mask &= ~(1 << (VIEW_LAYER_BIT + k))
	_update(0.0)
	for s in _seats:
		_show(s)  # _update only does on a change


func _add_seat(index: int, character: StringName) -> void:
	var def := CharacterRegistry.load_def(character)
	if def == null:
		return
	var at := spot(index)
	var anchor := Node3D.new()
	anchor.name = "General" if index == CoopRun.BOSS_SEAT else "Minion%d" % index
	add_child(anchor)
	anchor.global_position = at
	anchor.look_at(Vector3(0.0, at.y, 0.0))
	var v := FighterVisual.new()
	v.preview_def = def
	if index == CoopRun.BOSS_SEAT:
		v.preview_stance = GENERAL_STANCE
	else:
		v.preview_tint = Tuning.colors.enemy_color
	anchor.add_child(v)
	v.set_process(false)  # posed from here
	v.set_physics_process(false)
	var meshes: Array[GeometryInstance3D] = []
	for n in v.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # its blob shadow is enough
		meshes.append(g)
	var hz := maxf(Tuning.anim.spectator_hz, 1.0)
	v.preview_step(1.0 / hz)
	_seats.append({"index": index, "visual": v, "meshes": meshes, "mask": 1,
			"clock": _rng.randf() / hz, "act": _next_cheer(), "cheers": _cheers(character)})


## Where body `index` stands (the feet), outside the rope.
func spot(index: int) -> Vector3:
	return arena.ringside_spot(director.coop.seat_direction(index))


func _next_cheer() -> float:
	return _rng.randf_range(Tuning.anim.spectator_cheer_gap.x, Tuning.anim.spectator_cheer_gap.y)


static func _cheers(character: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for state: StringName in [&"victory", &"taunt"]:
		out.append(StateTracks.key_for(state, &"", Fighter.DodgeKind.DODGE, character))
	return out


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	var step := 1.0 / maxf(Tuning.anim.spectator_hz, 1.0)
	for s in _seats:
		var v: FighterVisual = s["visual"]
		var at := v.global_position
		var mask := _view_mask(at, s["mask"]) if is_waiting(s["index"]) else 0
		if mask != s["mask"]:
			s["mask"] = mask
			_show(s)
		if mask == 0:
			continue
		s["act"] -= delta
		s["clock"] = minf(s["clock"] + delta, step * 2.0)
		if s["clock"] < step or not _on_screen(at + Vector3.UP * CHEST_HEIGHT):
			continue
		if s["act"] <= 0.0 and s["index"] != CoopRun.BOSS_SEAT and not v.preview_is_playing():
			s["act"] = _next_cheer()
			var cheers: Array[StringName] = s["cheers"]
			# One in three: back to standing.
			var pick := _rng.randi_range(0, cheers.size())
			if pick < cheers.size():
				v.preview_play_track(cheers[pick])
			else:
				v.preview_play(null)
		v.preview_step(s["clock"])
		s["clock"] = 0.0


## Body `index` hasn't entered yet.
func is_waiting(index: int) -> bool:
	return director.coop.boss_waiting() if index == CoopRun.BOSS_SEAT else director.coop.minion_waiting(index)


## Bodies drawn in at least one view (tests).
func shown_count() -> int:
	var n := 0
	for s in _seats:
		n += int(s["mask"] != 0)
	return n


func seat_count() -> int:
	return _seats.size()


func _show(s: Dictionary) -> void:
	var mask: int = s["mask"]
	(s["visual"] as FighterVisual).visible = mask != 0
	var all := (1 << maxi(_cameras.size(), 1)) - 1
	var layers := 1 if mask == all else mask << VIEW_LAYER_BIT
	for g: GeometryInstance3D in s["meshes"]:
		g.layers = layers


## Bit i = drawn in view i. `was`: the last mask (a body on the edge of the
## line of sight doesn't flicker).
func _view_mask(at: Vector3, was: int) -> int:
	if _cameras.is_empty():
		return 1
	var out := 0
	for i in _cameras.size():
		var cam := _cameras[i]
		var f := cam.fighter
		var reach := Tuning.anim.spectator_clear_view * (1.0 if was & (1 << i) else 1.25)
		var hides := false
		if is_instance_valid(f):
			hides = blocks(cam.global_position, SmoothedVisual.render_transform_of(f).origin, at, reach)
			if not hides and f.target != null and is_instance_valid(f.target):
				hides = blocks(cam.global_position, SmoothedVisual.render_transform_of(f.target).origin, at, reach)
		if not hides:
			out |= 1 << i
	return out


## `at` is within `reach` metres of the line from the camera to what it
## frames (ground plane).
static func blocks(cam: Vector3, framed: Vector3, at: Vector3, reach: float) -> bool:
	var p := Vector2(at.x, at.z)
	var near := Geometry2D.get_closest_point_to_segment(p, Vector2(cam.x, cam.z), Vector2(framed.x, framed.z))
	return near.distance_to(p) < reach


func _on_screen(chest: Vector3) -> bool:
	for cam in _cameras:
		if cam.is_position_in_frustum(chest):
			return true
	return _cameras.is_empty()


# --- entering ------------------------------------------------------------------

## A fighter joined (or was rebuilt by a rollback): its visual leaps in from
## its spot.
func _on_entity_spawned(e: SimEntity) -> void:
	var f := e as Fighter
	if f == null or director.coop == null or not director.coop.is_ringside():
		return
	var index := director.coop.seat_of_slot(f.slot)
	var v := SmoothedVisual.of(f) as FighterVisual
	if index == CoopRun.NO_SEAT or v == null:
		return
	v.begin_entry_leap(spot(index), GENERAL_STANCE if index == CoopRun.BOSS_SEAT else &"")
	v.entry_landed.connect(_on_landed.bind(f))


func _on_landed(f: Fighter) -> void:
	var t := Tuning.vfx
	var feet := Vector3(f.global_position.x, 0.0, f.global_position.z)
	vfx.dust(feet, t.dodge_dust_count, t.dodge_dust_size, t.dodge_dust_size)
	if f.boss:
		vfx.shockwave(feet, t.general_land_color, t.general_land_size, t.general_land_duration)
		for cam in _cameras:
			cam.add_trauma(Tuning.camera.trauma_general_land)
