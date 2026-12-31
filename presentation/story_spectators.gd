class_name StorySpectators
extends Node3D
## The story stage's fighters still to come, together on one side of the ring
## (docs/SPEC_story.md §6.1): the next wave on its feet at the rope,
## the later ones seated at the stage's tables behind it
## (Arena.ringside_chairs), the general in the middle, arms crossed. Once a
## wave is in, the next gets up and walks to the rope
## (Arena.ringside_path). On a stage with a throne (Arena.throne_chair) the
## general sits there instead, and stands up in front of it for the last
## minion. Presentation only: these are preview
## FighterVisuals, never sim entities. Who comes in which wave and who is
## still waiting is CoopRun's roster, read every frame, so a rollback or a
## restart in place needs nothing here (whoever should sit again just does).
##
## They turn after the nearest player, fidget, and react to the fight
## (REACTIONS, off the hub's immediate stream); `reacted` tells CrowdSfx.
##
## A fighter that enters leaves from where its body is by the leap its own
## visual draws (FighterVisual.begin_entry_leap, EntryLeap), started here
## because the spot is the stage's (Arena.ringside_spot).
##
## Cost (web): each body is posed at Tuning.anim.spectator_hz
## (spectator_busy_hz while it reacts), on staggered frames (every frame only
## while it walks), and only while some view shows it.
##
## The cameras go up to CameraTuning.radius_margin outside the ring, through
## the crowd: a body between a view's camera and its fighter or target isn't
## drawn in that view (a render layer per view).

## The crowd as one did this (whether or not a view shows it).
signal reacted(r: React)

enum Phase { SEATED, RISING, WALKING, STANDING }
enum React { CHEER, ROAR, GROAN, WELCOME, WAVE_LOST }

## Render layer (bit) of the first view; one per view from here.
const VIEW_LAYER_BIT := 10
const ALL_LAYERS := 0xFFFFF
const CHEST_HEIGHT := 1.0
## Stances while they wait (poses): the general's, a seated and a standing one's.
const GENERAL_STANCE := &"taunt_titan_cross"
const SIT_STANCE := &"crowd_sit"
const STAND_STANCE := &"crowd_stand"
## Tracks whose own head turn is the point: it stops watching meanwhile.
const LOOKS_AWAY: Array[StringName] = [&"crowd_sit_groan", &"crowd_stand_groan", &"crowd_general_scoff"]
## Not posed for this long (s; out of every view): what it was doing is over.
const AWAY_LIMIT := 0.3
const NOTHING := -1
## Enemies left (the general one of them) when it gets up from its throne.
const THRONE_RISE_LEFT := 2
## What a fighter's event is to the crowd: [when it is a player's, when it is
## one of theirs].
const REACTIONS := {
	&"knockdown": [React.CHEER, React.GROAN],
	&"guard_break": [React.CHEER, NOTHING],
	&"downed": [React.ROAR, NOTHING],
	&"ko": [React.ROAR, React.GROAN],
}
## Per reaction: track of the minions ("crowd_sit_" / "crowd_stand_" + this),
## track of the general (&"" = it doesn't move), whether everybody joins in,
## and its rank (it cuts lower ones short; a fidget is 0).
const REACT_TRACKS := {
	React.CHEER: [&"cheer", &"", false, 1],
	React.ROAR: [&"roar", &"", true, 2],
	React.GROAN: [&"groan", &"", false, 1],
	React.WELCOME: [&"clap", &"", true, 1],
	React.WAVE_LOST: [&"groan", &"crowd_general_scoff", true, 1],
}


## One waiting body.
class Body:
	var index: int  ## Minion (spawn order), or CoopRun.BOSS_SEAT.
	var wave: int
	var anchor: Node3D
	var visual: FighterVisual
	var meshes: Array[GeometryInstance3D] = []
	var stand: Transform3D  ## Its place at the rope, facing the ring.
	var chair: Transform3D  ## Where it sits, facing off the chair.
	## How far (m) it steps forward off its chair as it gets up.
	var rise_step := Tuning.anim.spectator_rise_step
	var has_chair := false
	var phase := Phase.STANDING
	var path := PackedVector3Array()  ## Points still to walk to.
	var rise := 0.0  ## Seconds into getting up (negative: not yet).
	var mask := 1  ## Views it is drawn in.
	var clock := 0.0  ## Seconds since its last pose.
	var act := 0.0  ## Seconds to its next fidget.
	var due := &""  ## Track it is about to start...
	var due_in := 0.0  ## ...in so many seconds.
	var rank := 0  ## Of that, or of what it plays (REACT_TRACKS).
	var away := 0.0  ## Seconds since a view last showed it.


var director: MatchDirector
var arena: Arena
var views: ViewLayout
var vfx: VfxManager
var _bodies: Array[Body] = []
var _cameras: Array[FighterCamera] = []
var _rng := RandomNumberGenerator.new()
## React -> seconds until the crowd does it again.
var _cooldown: Dictionary[int, float] = {}


func _init() -> void:
	name = "StorySpectators"


## Before director.setup(): the first wave spawns inside it.
func setup(p_director: MatchDirector, p_arena: Arena, p_views: ViewLayout, p_vfx: VfxManager,
		hub: MatchEventHub) -> void:
	director = p_director
	arena = p_arena
	views = p_views
	vfx = p_vfx
	director.entity_spawned.connect(_on_entity_spawned)
	hub.fighter_event.connect(_on_fighter_event)
	hub.director_event.connect(_on_director_event)


## After director.setup(): the bodies, for a stage with a ringside.
func build() -> void:
	var coop := director.coop
	if coop == null or not coop.is_ringside():
		return
	for i in coop.planned_minions():
		_add_body(i, coop.roster_character(i))
	if coop.roster_boss() != &"":
		_add_body(CoopRun.BOSS_SEAT, coop.roster_boss())
	_give_chairs()
	_give_throne()
	for slot: int in views.cameras:
		_cameras.append(views.cameras[slot])
	for i in _cameras.size():
		for k in _cameras.size():
			if k != i:
				_cameras[i].cull_mask &= ~(1 << (VIEW_LAYER_BIT + k))
	_update(0.0)
	for b in _bodies:
		b.visual.preview_step(1.0 / maxf(Tuning.anim.spectator_hz, 1.0))
		_show(b)  # _update only does on a change


## The match starts over (MatchScene.restart): nothing left to react to.
func reset() -> void:
	_cooldown.clear()
	for b in _bodies:
		_settle(b)


func _add_body(index: int, character: StringName) -> void:
	var def := CharacterRegistry.load_def(character)
	if def == null:
		return
	var b := Body.new()
	b.index = index
	b.wave = -1 if index == CoopRun.BOSS_SEAT else director.coop.minion_wave(index)
	var at := spot(index)
	b.stand = Transform3D(Basis.looking_at(Vector3(-at.x, 0.0, -at.z)), at)
	b.anchor = Node3D.new()
	b.anchor.name = "General" if index == CoopRun.BOSS_SEAT else "Minion%d" % index
	add_child(b.anchor)
	b.anchor.global_transform = b.stand
	var v := FighterVisual.new()
	v.preview_def = def
	if index == CoopRun.BOSS_SEAT:
		v.preview_stance = GENERAL_STANCE
	else:
		v.preview_stance = STAND_STANCE
		v.preview_tint = Tuning.colors.enemy_color
		v.preview_henchman = true
	b.visual = v
	b.anchor.add_child(v)
	v.own_floor = true  # its shadow follows it as it walks
	v.set_process(false)  # posed from here
	v.set_physics_process(false)
	for n in v.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # its blob shadow is enough
		b.meshes.append(g)
	b.clock = _rng.randf() / maxf(Tuning.anim.spectator_hz, 1.0)
	b.act = _next_fidget()
	_bodies.append(b)


## Chairs for every wave behind the one next in line, the nearest wave's
## first: by the general, facing the ring if possible. Inside
## a wave, left to right as they will stand, so their ways don't cross.
func _give_chairs() -> void:
	var middle := arena.ringside_spot(director.coop.seat_direction(CoopRun.BOSS_SEAT))
	var free := arena.ringside_chairs().duplicate()
	var cost := func(chair: Transform3D) -> float:
		var to_ring := Vector3(-chair.origin.x, 0.0, -chair.origin.z).normalized()
		var away := (1.0 - chair.basis.z.dot(to_ring)) * 0.5
		return chair.origin.distance_to(middle) + away * Tuning.anim.spectator_chair_facing_cost
	free.sort_custom(func(p: Transform3D, q: Transform3D) -> bool: return cost.call(p) < cost.call(q))
	var across := middle.cross(Vector3.UP)
	# The first wave is in by now, or what the field had no room for of it is
	# still next in line.
	for w in range(director.coop.front_wave() + 1, director.coop.wave_total()):
		var members := _bodies.filter(func(b: Body) -> bool: return b.wave == w)
		members.sort_custom(func(p: Body, q: Body) -> bool:
			return p.stand.origin.dot(across) < q.stand.origin.dot(across))
		var chairs := free.slice(0, members.size())
		free = free.slice(members.size())
		chairs.sort_custom(func(p: Transform3D, q: Transform3D) -> bool:
			return p.origin.dot(across) < q.origin.dot(across))
		for i in chairs.size():
			var b: Body = members[i]
			var chair: Transform3D = chairs[i]
			b.chair = Transform3D(chair.basis.rotated(Vector3.UP, PI), Vector3(chair.origin.x, 0.0, chair.origin.z))
			b.has_chair = true


## The general's throne, on a stage with one; up, it stands right before it.
func _give_throne() -> void:
	var b := _body(CoopRun.BOSS_SEAT)
	var throne: Variant = arena.throne_chair()
	if b == null or throne == null:
		return
	var at: Transform3D = throne
	b.chair = Transform3D(at.basis.rotated(Vector3.UP, PI), at.origin)
	b.rise_step = arena.throne_rise_step()
	b.stand = b.chair.translated_local(Vector3.FORWARD * b.rise_step)
	b.has_chair = true
	_place(b, b.stand)


## Where body `index` waits for its turn to enter (the feet), outside the
## rope.
func spot(index: int) -> Vector3:
	return arena.ringside_spot(director.coop.seat_direction(index))


func _body(index: int) -> Body:
	for b in _bodies:
		if b.index == index:
			return b
	return null


func _next_fidget() -> float:
	var gap := Tuning.anim.spectator_fidget_gap
	return _rng.randf_range(gap.x, gap.y)


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	for r in _cooldown:
		_cooldown[r] -= delta
	if _bodies.is_empty():
		return
	var front := director.coop.front_wave()
	for b in _bodies:
		var waiting := _is_there(b, front)
		if waiting:
			_take_turn(b, front)
		var at := b.anchor.global_position
		var mask := _view_mask(at, b.mask) if waiting else 0
		if mask != b.mask:
			b.mask = mask
			_show(b)
		if not waiting:
			continue
		var seen := mask != 0 and _on_screen(at + Vector3.UP * CHEST_HEIGHT)
		if b.phase == Phase.WALKING:
			_walk(b, delta, seen)
			continue
		if b.phase == Phase.RISING:
			_get_up(b, delta)
		_act(b, delta, seen)


## `b` is outside the ring now. A later wave than `front` without chairs isn't
## yet: its places are taken.
func _is_there(b: Body, front: int) -> bool:
	return is_waiting(b.index) and (b.has_chair or b.wave <= front)


## Pose one that isn't walking when its turn comes, and start what it does next.
func _act(b: Body, delta: float, seen: bool) -> void:
	var a := Tuning.anim
	var v := b.visual
	if b.due != &"":
		b.due_in -= delta
	if not seen:
		b.away += delta
		if b.away > AWAY_LIMIT and (b.due != &"" or v.preview_track() != &""):
			_settle(b)
		return
	b.away = 0.0
	b.act -= delta
	var getting_up := b.phase == Phase.RISING and b.rise >= 0.0
	var busy := v.preview_is_playing()
	var step := 1.0 / maxf(a.spectator_busy_hz if busy else a.spectator_hz, 1.0)
	b.clock = minf(b.clock + delta, step * 2.0)
	if b.clock < step and not getting_up:
		return
	if b.due != &"":
		if b.due_in <= 0.0:
			v.preview_play_track(b.due)
			b.due = &""
	elif not busy:
		b.rank = 0
		if b.act <= 0.0 and b.index != CoopRun.BOSS_SEAT and b.phase != Phase.RISING:
			b.act = _next_fidget()
			var idly: Array[StringName] = [&"crowd_stand_clap"]
			if b.phase == Phase.SEATED:
				idly = [&"crowd_sit_watch", &"crowd_sit_clap"]
			v.preview_play_track(idly[_rng.randi() % idly.size()])
	var away := v.preview_is_playing() and v.preview_track() in LOOKS_AWAY
	v.preview_look = lerpf(v.preview_look, 0.0 if away else _look_yaw(b), minf(a.spectator_look_rate * b.clock, 1.0))
	v.preview_step(b.clock)
	b.clock = 0.0


## Back to its stance, nothing pending.
func _settle(b: Body) -> void:
	b.visual.preview_play(null)
	b.due = &""
	b.rank = 0


## Turn (deg, + = left) toward the player nearest to `b`.
func _look_yaw(b: Body) -> float:
	var best := INF
	var yaw := 0.0
	for f in director.fighters:
		if f.team != CoopRun.HUMAN_TEAM:
			continue
		var to := b.anchor.global_transform.affine_inverse() * SmoothedVisual.render_transform_of(f).origin
		var d := to.length_squared()
		if d < best:
			best = d
			yaw = rad_to_deg(atan2(-to.x, -to.z))
	var most := Tuning.anim.sit_look_max_deg if b.phase == Phase.SEATED else Tuning.anim.spectator_look_deg
	return clampf(yaw, -most, most)


# --- reactions -----------------------------------------------------------------

func _on_fighter_event(f: Fighter, kind: StringName, _data: Dictionary) -> void:
	if REACTIONS.has(kind) and not f.is_illusion():
		var r: int = REACTIONS[kind][0 if f.team == CoopRun.HUMAN_TEAM else 1]
		if r != NOTHING:
			react(r as React)


func _on_director_event(kind: StringName, data: Dictionary) -> void:
	match kind:
		&"wave_cleared":
			react(React.WAVE_LOST)
		&"wave_started":
			if int(data["wave"]) > 0:
				react(React.WELCOME)
		&"run_ended":
			if not data["cleared"]:
				react(React.ROAR)


## The crowd does `r`, each body a moment after the other, unless it just did.
func react(r: React) -> void:
	if _bodies.is_empty() or _cooldown.get(r, 0.0) > 0.0:
		return
	var a := Tuning.anim
	_cooldown[r] = a.spectator_react_gap
	reacted.emit(r)
	var what: Array = REACT_TRACKS[r]
	var front := director.coop.front_wave()
	for b in _bodies:
		if b.rank >= what[3] or not _is_there(b, front):
			continue
		# One whose turn it is applauds the wave going in, then gets up;
		# nothing else keeps it from its place.
		if b.phase == Phase.WALKING or (b.phase == Phase.RISING and (b.rise >= 0.0 or r != React.WELCOME)):
			continue
		var track: StringName = what[1]
		if b.index != CoopRun.BOSS_SEAT:
			if not what[2] and _rng.randf() > a.spectator_react_share:
				continue
			track = StringName(("crowd_stand_%s" if b.phase == Phase.STANDING else "crowd_sit_%s") % what[0])
		elif b.phase != Phase.STANDING:
			continue  # its own tracks are on its feet
		if track == &"":
			continue
		b.due = track
		b.due_in = _rng.randf() * a.spectator_react_delay
		b.rank = what[3]


## Body `index` hasn't entered yet.
func is_waiting(index: int) -> bool:
	return director.coop.boss_waiting() if index == CoopRun.BOSS_SEAT else director.coop.minion_waiting(index)


# --- seats ---------------------------------------------------------------------

## Whether `b` is to be on its feet: its wave is next (`front`), or for the
## general on a throne, only one minion is left besides it.
func _is_turn(b: Body, front: int) -> bool:
	if b.index == CoopRun.BOSS_SEAT:
		return director.coop.is_last_wave() and director.coop.enemies_left() <= THRONE_RISE_LEFT
	return b.wave <= front


## Seated until its turn, then up and to the rope.
func _take_turn(b: Body, front: int) -> void:
	if not b.has_chair:
		return
	if not _is_turn(b, front):
		if b.phase != Phase.SEATED:
			_sit(b)  # the start, a restart, a rollback past its turn
	elif b.phase == Phase.SEATED:
		b.phase = Phase.RISING
		b.rise = -_rng.randf() * Tuning.anim.spectator_rise_stagger


func _sit(b: Body) -> void:
	b.phase = Phase.SEATED
	_place(b, b.chair)
	b.visual.preview_seat_height = arena.throne_seat_height() if b.index == CoopRun.BOSS_SEAT \
			else arena.ringside_seat_height()
	_settle(b)
	b.visual.preview_look = _look_yaw(b)
	b.visual.preview_hold(SIT_STANCE, true)
	b.act = _next_fidget()


func _place(b: Body, at: Transform3D) -> void:
	b.anchor.global_transform = at
	b.visual.snap()  # top_level: it doesn't follow the anchor by itself


func _get_up(b: Body, delta: float) -> void:
	var a := Tuning.anim
	var was := b.rise
	if was < 0.0 and (b.due != &"" or b.visual.preview_is_playing()):
		return  # its applause first
	b.rise += delta
	if b.rise < 0.0:
		return
	if was < 0.0:
		_settle(b)
		b.visual.preview_hold(&"sit_rise")
	var u := clampf(b.rise / a.spectator_rise_time, 0.0, 1.0)
	_place(b, b.chair.translated_local(Vector3.FORWARD * b.rise_step * u))
	if u >= 1.0:
		b.visual.preview_look = 0.0  # it looks where it goes
		b.visual.preview_hold(&"")
		b.phase = Phase.WALKING
		# The general is there already, in front of its throne.
		b.path = PackedVector3Array() if b.index == CoopRun.BOSS_SEAT \
				else arena.ringside_path(b.anchor.global_transform, b.stand.origin)


## Along the path, turning toward where it goes; at its place, toward the
## ring. Unseen it only moves.
func _walk(b: Body, delta: float, seen: bool) -> void:
	var a := Tuning.anim
	var from := b.anchor.global_transform
	var at := from.origin
	var left := a.spectator_walk_speed * delta
	while left > 0.0 and not b.path.is_empty():
		var d := at.distance_to(b.path[0])
		if d > left:
			at = at.move_toward(b.path[0], left)
			break
		left -= d
		at = b.path[0]
		b.path.remove_at(0)
	var moved := at - from.origin
	var toward := -b.stand.basis.z if b.path.is_empty() else b.path[0] - at
	var most := deg_to_rad(a.spectator_turn_speed) * delta
	var off := (-from.basis.z).signed_angle_to(toward, Vector3.UP)
	var turn := clampf(off, -most, most)
	_place(b, Transform3D(from.basis.rotated(Vector3.UP, turn).orthonormalized(), at))
	if seen and delta > 0.0:
		var local := from.basis.inverse() * moved / delta
		b.visual.drive_walk(Vector2(local.x, -local.z), delta, turn / delta)
	if b.path.is_empty() and absf(off - turn) < 0.01 and (not seen or b.visual.gait().weight <= 0.0):
		_place(b, b.stand)
		b.visual.preview_hold(GENERAL_STANCE if b.index == CoopRun.BOSS_SEAT else STAND_STANCE, not seen)
		b.phase = Phase.STANDING
		b.act = _next_fidget()


# --- views ---------------------------------------------------------------------

## Bodies drawn in at least one view (tests).
func shown_count() -> int:
	var n := 0
	for b in _bodies:
		n += int(b.mask != 0)
	return n


func seat_count() -> int:
	return _bodies.size()


## What body `index` is doing (tests).
func phase_of(index: int) -> Phase:
	return _body(index).phase


## Where body `index` is drawn (its feet).
func position_of(index: int) -> Vector3:
	return _body(index).anchor.global_position


func _show(b: Body) -> void:
	b.visual.visible = b.mask != 0
	var all := (1 << maxi(_cameras.size(), 1)) - 1
	var layers := 1 if b.mask == all else b.mask << VIEW_LAYER_BIT
	for g in b.meshes:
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
## where its body waits (the first wave comes before the bodies: its spots).
func _on_entity_spawned(e: SimEntity) -> void:
	var f := e as Fighter
	if f == null or director.coop == null or not director.coop.is_ringside():
		return
	var index := director.coop.seat_of_slot(f.slot)
	var v := SmoothedVisual.of(f) as FighterVisual
	if index == CoopRun.NO_SEAT or v == null:
		return
	var gold: Variant = arena.boss_dive_spot()
	if index == CoopRun.BOSS_SEAT and gold != null:
		v.dive_spot = gold
	var b := _body(index)
	var from := spot(index)
	if b != null:
		# The general leaps off its feet, even if the last minions fell too fast
		# for it to get up from its throne.
		from = b.stand.origin if index == CoopRun.BOSS_SEAT else b.anchor.global_position
	v.begin_entry_leap(from,
			GENERAL_STANCE if index == CoopRun.BOSS_SEAT else STAND_STANCE,
			b.visual.preview_look if b != null else 0.0)
	v.entry_landed.connect(_on_landed.bind(f))


func _on_landed(f: Fighter) -> void:
	var t := Tuning.vfx
	var feet := Vector3(f.global_position.x, 0.0, f.global_position.z)
	vfx.dust(feet, t.dodge_dust_count, t.dodge_dust_size, t.dodge_dust_size)
	if f.boss:
		vfx.shockwave(feet, t.general_land_color, t.general_land_size, t.general_land_duration)
		for cam in _cameras:
			cam.add_trauma(Tuning.camera.trauma_general_land)
