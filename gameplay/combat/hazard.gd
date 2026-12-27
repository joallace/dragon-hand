class_name Hazard
extends CombatEntity
## Ground hazard entity (docs/story_generals_kits.md §5): one shared spawnable
## for lingering fire patches (Zoner's burning ground) and expanding floor
## rings (Bulwark's shockwaves). Hits fighters whose feet sit within `height`
## of the floor on its horizontal footprint every `hit_interval_frames` ticks,
## so jumping clears it cleanly.
##
## spawn_init: {"caster": int, "move": String, "shape": int, "radius": float,
##   "growth": float, "ring_width": float, "height": float, "lifetime": int,
##   "interval": int, "velocity": Vector3}

## PATCH: a lingering disc (fire). RING: an expanding ring, only its edge
## hits. CRACK: a small disc running along the floor at `velocity` (Bulwark's
## Fault line), gone at the arena's edge.
enum Shape { PATCH, RING, CRACK }

var caster: Fighter
var move: MoveData
var shape: Shape = Shape.PATCH
var radius: float = 1.0
var growth_rate: float = 0.0
var ring_width: float = 0.5
var height: float = 0.55
var lifetime_frames: int = 240
var hit_interval_frames: int = 24
## Ground velocity (m/s) of a CRACK; zero for the others.
var velocity: Vector3 = Vector3.ZERO
var _age: int = 0
var _visual: HazardVisual


## Spawn a hazard at world ground position `at`.
func place(p_caster: Fighter, p_move: MoveData, at: Vector3, p_shape: Shape, p_radius: float,
		p_lifetime: int, p_height: float, p_interval: int, p_growth: float = 0.0,
		p_ring_width: float = 0.5, p_velocity: Vector3 = Vector3.ZERO) -> void:
	caster = p_caster
	velocity = Vector3(p_velocity.x, 0.0, p_velocity.z)
	move = p_move
	shape = p_shape
	radius = p_radius
	growth_rate = p_growth
	ring_width = p_ring_width
	height = p_height
	lifetime_frames = maxi(p_lifetime, 1)
	hit_interval_frames = maxi(p_interval, 1)
	_age = 0
	var p := Vector3(at.x, 0.0, at.z)
	if director != null:
		var margin := Tuning.boss.hazard_arena_margin
		var max_r := maxf(director.arena_radius - margin, margin)
		var flat := Vector2(p.x, p.z)
		if flat.length() > max_r:
			flat = flat.normalized() * max_r
			p = Vector3(flat.x, 0.0, flat.y)
	global_position = p
	clear_contacts()
	spawn_init = {
		"caster": p_caster.sim_id if p_caster != null else -1,
		"move": EntityFactory.move_ref(p_move),
		"shape": int(shape),
		"radius": radius,
		"growth": growth_rate,
		"ring_width": ring_width,
		"height": height,
		"lifetime": lifetime_frames,
		"interval": hit_interval_frames,
		"velocity": velocity,
	}
	_build_visual()


## Spawn an expanding shockwave ring at `at` (Bulwark's stomps). `scale`
## stretches its lifetime (how far it travels). One hit per victim.
static func spawn_ring(p_director: MatchDirector, p_caster: Fighter, p_move: MoveData,
		at: Vector3, scale: float = 1.0) -> Hazard:
	if p_director == null or p_move == null:
		return null
	var bt := Tuning.boss
	var life := maxi(roundi(bt.ring_lifetime_frames * scale), 1)
	var h := Hazard.new()
	p_director.spawn_entity(h)
	h.place(p_caster, p_move, at, Shape.RING, bt.ring_start_radius, life, bt.ring_height, life,
			bt.ring_growth, bt.ring_width)
	return h


## Spawn a floor crack at `at` running along `dir` (Bulwark's Fault line).
static func spawn_crack(p_director: MatchDirector, p_caster: Fighter, p_move: MoveData,
		at: Vector3, dir: Vector3) -> Hazard:
	if p_director == null or p_move == null:
		return null
	var bt := Tuning.boss
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
	var life := maxi(ceili(bt.crack_range / bt.crack_speed * Tuning.match_rules.tick_rate), 1)
	var h := Hazard.new()
	p_director.spawn_entity(h)
	h.place(p_caster, p_move, at, Shape.CRACK, bt.crack_radius, life, bt.ring_height, life,
			0.0, 0.5, flat * bt.crack_speed)
	return h


## Spawn a burning ground fire patch for `caster`, respecting `fire_patch_max_alive`
## (the oldest live fire patch expires when the cap is reached) and scaling
## lifetime when the caster is Stoked (boss_phase >= 1).
static func spawn_fire_patch(p_director: MatchDirector, p_caster: Fighter, p_move: MoveData,
		at: Vector3, small: bool = false) -> Hazard:
	if p_director == null or p_move == null:
		return null
	var bt := Tuning.boss
	# Enforce deterministic cap per caster (mirror matches don't erase each other's fire).
	var live: Array[Hazard] = []
	for e in p_director.entities:
		if e is Hazard and not e.sim_dead and (e as Hazard).shape == Shape.PATCH \
				and (p_caster == null or (e as Hazard).caster == p_caster):
			live.append(e as Hazard)
	var overflow := live.size() - bt.fire_patch_max_alive + 1
	for i in maxi(overflow, 0):
		live[i].sim_dead = true
	var r := bt.fire_patch_small_radius if small else bt.fire_patch_radius
	var life := bt.fire_patch_small_lifetime_frames if small else bt.fire_patch_lifetime_frames
	if p_caster != null and p_caster.has_skill(&"furnace") and p_caster.boss_phase >= 1:
		life = roundi(life * bt.stoked_hazard_lifetime_mult)
	var h := Hazard.new()
	p_director.spawn_entity(h)
	h.place(p_caster, p_move, at, Shape.PATCH, r, life, bt.fire_patch_height, bt.fire_patch_hit_interval_frames)
	return h


## This run leaves `victim` alone, as if it had connected already (a ring out
## of the ball that just hit them). Rings only: one hit id for their whole life.
func spare(victim: Fighter) -> void:
	_last_contact_id = 1
	_contacted_slots.append(victim.slot)


func spawn_type() -> StringName:
	return EntityFactory.HAZARD


func resolve_links(p_director: MatchDirector) -> void:
	var cid := int(spawn_init.get("caster", -1))
	caster = p_director.entity_by_id(cid) as Fighter if cid >= 0 else null
	move = EntityFactory.load_move(String(spawn_init.get("move", "")))
	shape = int(spawn_init.get("shape", 0)) as Shape
	radius = float(spawn_init.get("radius", 1.0))
	growth_rate = float(spawn_init.get("growth", 0.0))
	ring_width = float(spawn_init.get("ring_width", 0.5))
	height = float(spawn_init.get("height", 0.55))
	lifetime_frames = maxi(int(spawn_init.get("lifetime", 240)), 1)
	hit_interval_frames = maxi(int(spawn_init.get("interval", 24)), 1)
	velocity = spawn_init.get("velocity", Vector3.ZERO)
	if _visual == null:
		_build_visual()


func age() -> int:
	return _age


func life_ratio() -> float:
	return clampf(float(_age) / float(maxi(lifetime_frames, 1)), 0.0, 1.0)


func sim_tick(_tick: int) -> void:
	if caster != null and caster.is_ko():
		sim_dead = true
		return
	_age += 1
	if growth_rate > 0.0:
		radius += growth_rate / Tuning.match_rules.tick_rate
	if velocity != Vector3.ZERO:
		global_position += velocity / Tuning.match_rules.tick_rate
		if director != null and Vector2(global_position.x, global_position.z).length() > director.arena_radius:
			sim_dead = true
	if _age >= lifetime_frames:
		sim_dead = true


func get_active_hitboxes() -> Array[Hitbox]:
	var out: Array[Hitbox] = []
	if sim_dead or move == null:
		return out
	var hb := Hitbox.new()
	hb.source = self
	hb.attacker = caster
	hb.move = move
	hb.hit_id = (_age - 1) / hit_interval_frames + 1
	hb.a = global_position
	hb.b = global_position + Vector3.UP * height
	hb.radius = radius
	hb.flat_radius = radius
	hb.ring_inner_radius = maxf(radius - ring_width, 0.0) if shape == Shape.RING else 0.0
	hb.max_y = height
	hb.origin = global_position
	hb.forward = Vector3.FORWARD
	hb.right = Vector3.RIGHT
	hb.is_melee = false
	hb.opens_string = false
	hb.radial = true
	hb.single_target = false
	if caster != null:
		hb.damage_mult = caster.damage_dealt_mult
	out.append(hb)
	return out


func save_state() -> Dictionary:
	var s := super.save_state()
	s.merge({"age": _age, "radius": radius, "dead": sim_dead})
	save_contacts(s)
	return s


func load_state(s: Dictionary) -> void:
	super.load_state(s)
	_age = s["age"]
	radius = s["radius"]
	sim_dead = s["dead"]
	load_contacts(s)


func _build_visual() -> void:
	var smoothed := SmoothedVisual.new()
	smoothed.name = "Visual"
	add_child(smoothed)
	var look := HazardVisual.new()
	smoothed.add_child(look)
	var tint := (caster.tint() if caster != null else Color(1.0, 0.45, 0.1)).lightened(Tuning.vfx.energy_lighten)
	look.setup(self, tint)
	_visual = look
