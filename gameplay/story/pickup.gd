class_name Pickup
extends SimEntity
## Something a story stage drops (docs/SPEC_story.md §5.2): a GOLD coin
## (value = gold) or a HEALTH orb (value = heal, permille of max health).
## Spawned by StoryStage (director.story) with a scatter velocity, it falls,
## rests at Tuning.story.pickup_rest_height, and is collected by the nearest
## team-0 fighter that can take it (StoryStage.taker_for) within
## pickup_radius; a coin also slides toward one inside coin_magnet_radius.
## A coin does neither for its first coin_grab_delay_frames (it is seen
## falling, not grabbed on the hit that dropped it; can_grab).
## It vanishes after its lifetime (a coin's gold is lost). In the stage clear
## window (`homing`) it flies to a taker instead and never expires.
##
## spawn_init {kind, value}; position, velocity, age and homing are state.
## No links to other entities.

enum Kind { GOLD, HEALTH }

var kind: Kind = Kind.GOLD
var value: int = 0
## Ticks since it was dropped.
var age: int = 0
## Clear window: flying to a taker (StoryStage.begin_clear).
var homing := false
var _vel := Vector3.ZERO
var _visual: Node3D


## Drop it (call after director.spawn_entity): `from` = world position,
## `vel` = initial velocity (m/s).
func drop(p_kind: Kind, p_value: int, from: Vector3, vel: Vector3) -> void:
	kind = p_kind
	value = p_value
	global_position = from
	_vel = vel
	spawn_init = {"kind": int(kind), "value": value}
	_build_visual()


func spawn_type() -> StringName:
	return EntityFactory.PICKUP


## Factory rebuild: kind and value from spawn_init; load_state does the rest.
func resolve_links(_director: MatchDirector) -> void:
	kind = int(spawn_init["kind"]) as Kind
	value = int(spawn_init["value"])
	if _visual == null:
		_build_visual()


## Frames it lives before vanishing (by kind).
func lifetime() -> int:
	return Tuning.story.coin_lifetime_frames if kind == Kind.GOLD else Tuning.story.health_lifetime_frames


## Frames left before it vanishes (never counts down while homing).
func frames_left() -> int:
	return lifetime() - age


## Can it be taken (or pulled by the magnet) yet: a coin only once it has
## fallen for Tuning.story.coin_grab_delay_frames; a health orb at once.
func can_grab() -> bool:
	return kind != Kind.GOLD or age >= Tuning.story.coin_grab_delay_frames


func velocity() -> Vector3:
	return _vel


func sim_tick(_tick: int) -> void:
	var st := director.story
	if st == null:
		sim_dead = true
		return
	var t := Tuning.story
	var dt := 1.0 / Tuning.match_rules.tick_rate
	if homing:
		_fly_home(st, dt)
		return
	if not director.coop.in_entrance() and not director.in_scene():
		age += 1  # the players can't fetch it during a boss's entrance or change
	_vel.y -= t.pickup_gravity * dt
	var p := global_position + _vel * dt
	if p.y <= t.pickup_rest_height:
		p.y = t.pickup_rest_height
		_vel = Vector3.ZERO
	var grab := can_grab()
	if grab and kind == Kind.GOLD:
		var m := st.taker_for(self, t.coin_magnet_radius, true)
		if m != null:
			p = _slide_toward(p, m.global_position, t.coin_magnet_speed * dt)
	global_position = _clamp_to_arena(p)
	var f := st.taker_for(self, t.pickup_radius) if grab else null
	if f != null:
		st.collect(self, f)
		return
	if age >= lifetime():
		st.expire(self)


## Clear window: head for the nearest taker fast enough to arrive before the
## window closes; collected on arrival.
func _fly_home(st: StoryStage, dt: float) -> void:
	var f := st.taker_for(self, INF)
	if f == null and kind == Kind.GOLD:
		f = st.nearest_teammate(global_position)
	if f == null:
		return
	var target := f.global_position + Vector3.UP * Tuning.story.pickup_rest_height
	var to := target - global_position
	var dist := to.length()
	var step := maxf(Tuning.story.clear_fly_speed * dt, dist / maxi(st.clear_frames_left(), 1))
	if dist <= maxf(step, Tuning.story.pickup_radius):
		st.collect(self, f)
		return
	_vel = to / dist * (step / dt)
	global_position += to / dist * step


## `p` moved up to `step` metres toward `to` on the ground plane.
static func _slide_toward(p: Vector3, to: Vector3, step: float) -> Vector3:
	var d := Vector2(to.x - p.x, to.z - p.z)
	var dl := d.length()
	if dl < 0.0001:
		return p
	var k := minf(step, dl) / dl
	return Vector3(p.x + d.x * k, p.y, p.z + d.y * k)


func _clamp_to_arena(p: Vector3) -> Vector3:
	var r := director.arena_radius - Tuning.fighter.body_radius
	var flat := Vector2(p.x, p.z)
	if flat.length() <= r:
		return p
	flat = flat.normalized() * r
	_vel.x = 0.0
	_vel.z = 0.0
	return Vector3(flat.x, p.y, flat.y)


func save_state() -> Dictionary:
	var s := super.save_state()
	s.merge({"vel": _vel, "age": age, "homing": homing, "dead": sim_dead})
	return s


func load_state(s: Dictionary) -> void:
	super.load_state(s)
	_vel = s["vel"]
	age = s["age"]
	homing = s["homing"]
	sim_dead = s["dead"]


func _build_visual() -> void:
	var smoothed := SmoothedVisual.new()
	smoothed.name = "Visual"
	add_child(smoothed)
	var look := PickupVisual.new()
	smoothed.add_child(look)
	look.setup(self)
	_visual = look
