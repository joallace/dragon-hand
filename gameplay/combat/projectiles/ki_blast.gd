class_name KiBlast
extends CombatEntity
## Straight-flying ki ball. Hit payload = a MoveData (radius, damage, speed,
## lifetime). Dies on hit or block; passes through dodges. With
## MoveData.homing_deg it bends toward the fighter its caster aimed at
## (straight on while that one is gone or can't be targeted). With
## MoveData.hitbox_length it is a lance: that long behind its head.

var caster: Fighter
var move: MoveData
var _vel: Vector3 = Vector3.ZERO
## Slot a homing blast turns toward (-1 = none).
var _home_slot: int = -1
var _frame: int = 0
## Batted away by a guard (deflect): flies off, can't hit or clash any more.
var _spent: bool = false
var _visual: KiBlastVisual


func launch(p_caster: Fighter, p_move: MoveData, from: Vector3, toward: Vector3) -> void:
	caster = p_caster
	move = p_move
	global_position = from
	if move.projectile_gravity > 0.0:
		var flat := Vector3(toward.x - from.x, 0.0, toward.z - from.z)
		var t := lob_seconds(move, flat.length())
		_vel = Vector3(flat.x / t, _lob_rise(move, from.y, t), flat.z / t)
	else:
		var dir := toward - from
		if dir.length_squared() < 0.0001:
			dir = -p_caster.global_basis.z
		_vel = dir.normalized() * move.travel_speed
	if move.homing_deg > 0.0 and p_caster.aim_target() != null:
		_home_slot = p_caster.aim_target().slot
	clear_contacts()
	spawn_init = {"caster": p_caster.sim_id, "move": EntityFactory.move_ref(p_move)}
	_build_visual()


## Flight time (s) of lobbed shot `m` onto a spot `dist` m away.
static func lob_seconds(m: MoveData, dist: float) -> float:
	var rate := float(Tuning.match_rules.tick_rate)
	return clampf(dist / maxf(m.travel_speed, 1.0), Tuning.boss.lob_min_flight_frames / rate,
			Tuning.boss.lob_max_flight_frames / rate)


## Upward speed that brings a lob let go at height `from_y` down in `t` s.
static func _lob_rise(m: MoveData, from_y: float, t: float) -> float:
	return (0.0 - from_y + 0.5 * m.projectile_gravity * t * t) / t


## Frames until lobbed shot `m`, let go `dist` m from a body standing on its
## spot, touches that body: a big ball does well before it lands.
static func lob_contact_frames(m: MoveData, dist: float, body_height: float, body_radius: float) -> int:
	var rate := float(Tuning.match_rules.tick_rate)
	var t := lob_seconds(m, dist)
	var at := Vector2(0.0, m.hitbox_offset.y)
	var vel := Vector2(dist / t, _lob_rise(m, at.y, t))
	var frames := ceili(t * rate)
	for i in frames:
		vel.y -= m.projectile_gravity / rate
		at += vel / rate
		var axis_y := clampf(at.y, body_radius, maxf(body_height - body_radius, body_radius))
		if at.distance_to(Vector2(dist, axis_y)) <= m.hitbox_radius + body_radius:
			return i + 1
	return frames


## Sent back by `by`'s shield (Aegis): it is `by`'s now, flying back along its
## path (a lobbed one arcs back at whoever threw it), its lifetime renewed.
func reflect(by: Fighter) -> void:
	var from := caster
	var back := -_vel
	_drop_visual()  # tinted by its owner
	_frame = 0
	if move.projectile_gravity > 0.0 and from != null:
		launch(by, move, global_position, Vector3(from.global_position.x, 0.0, from.global_position.z))
		return
	launch(by, move, global_position, global_position + back)


## Batted away (Fighter._try_guard_deflect): off at `vel` for `frames` more,
## harmless, leaving nothing where it ends.
func deflect(vel: Vector3, frames: int) -> void:
	_spent = true
	_vel = vel
	_home_slot = -1
	_frame = move.lifetime_frames - frames


func is_spent() -> bool:
	return _spent


## Flight velocity (m/s), read by the visual.
func velocity() -> Vector3:
	return _vel


func spawn_type() -> StringName:
	return EntityFactory.KI_BLAST


## Factory rebuild: caster and move from spawn_init; load_state does the rest.
func resolve_links(p_director: MatchDirector) -> void:
	caster = p_director.entity_by_id(spawn_init["caster"]) as Fighter
	move = EntityFactory.load_move(spawn_init["move"])
	if _visual == null:
		_build_visual()


func sim_tick(_tick: int) -> void:
	_frame += 1
	var rate := float(Tuning.match_rules.tick_rate)
	if _spent:
		pass  # straight off
	elif move.projectile_gravity > 0.0:
		_vel.y -= move.projectile_gravity / rate
	elif move.homing_deg > 0.0:
		_home(DetMath.deg_to_rad(move.homing_deg) / rate)
	global_position += _vel / rate
	var limit := director.arena_radius * 1.5
	var flat_len := Vector2(global_position.x, global_position.z).length()
	if global_position.y <= 0.0:
		global_position.y = 0.0
		_maybe_spawn_hazard(global_position)
		sim_dead = true
	elif _frame >= move.lifetime_frames or flat_len > limit:
		if _frame >= move.lifetime_frames and flat_len <= director.arena_radius:
			_maybe_spawn_hazard(global_position)
		sim_dead = true


## Turn the flight toward the homing target, at most `step` rad, on the
## ground plane (the height it was fired at stays).
func _home(step: float) -> void:
	var at := director.fighter_for_slot(_home_slot) if _home_slot >= 0 else null
	if at == null or not at.is_targetable() or (caster != null and at.team == caster.team):
		return  # (its own side: a popped illusion's slot was taken again)
	var flat := Vector3(_vel.x, 0.0, _vel.z)
	var to := at.global_position - global_position
	to.y = 0.0
	if to.length_squared() < 0.0001 or flat.length_squared() < 0.0001:
		return
	var diff := wrapf(DetMath.yaw_of(to) - DetMath.yaw_of(flat), -PI, PI)
	var turned := DetMath.rotate_y(flat, clampf(diff, -step, step))
	_vel = Vector3(turned.x, _vel.y, turned.z)


## What the shot leaves where it ends, at `at`; `struck`: whom it hit there.
func _maybe_spawn_hazard(at: Vector3, struck: Fighter = null) -> void:
	if _spent or director == null or move == null or move.spawn_move == null:
		return
	if move.burst_ring_scale > 0.0:
		var ring := Hazard.spawn_ring(director, caster, move.spawn_move, at, move.burst_ring_scale)
		if struck != null:
			ring.spare(struck)
		if caster != null:
			caster.event.emit(&"stomp", {"slot": caster.slot, "position": at, "big": true})
	elif move.spawns_hazard:
		Hazard.spawn_fire_patch(director, caster, move.spawn_move, at, false)
	elif caster != null and caster.has_skill(&"furnace") and caster.boss_phase >= 1:
		Hazard.spawn_fire_patch(director, caster, move.spawn_move, at, true)


func get_active_hitboxes() -> Array[Hitbox]:
	var out: Array[Hitbox] = []
	if sim_dead or _spent:
		return out
	var hb := Hitbox.new()
	hb.source = self
	hb.attacker = caster
	hb.move = move
	hb.hit_id = 1
	hb.a = global_position
	hb.b = global_position
	if move.hitbox_length > 0.0 and _vel.length_squared() > 0.0001:
		# No longer than it has flown: nothing sticks out behind the hand.
		var flown := _vel.length() * _frame / float(Tuning.match_rules.tick_rate)
		hb.b -= _vel.normalized() * minf(move.hitbox_length, flown)
	hb.radius = move.hitbox_radius
	# From its tail: a fast lance's head may be past the body it first touches,
	# and a guard faces where the shot came from.
	hb.origin = hb.b
	var flat := Vector3(_vel.x, 0.0, _vel.z)
	if flat.length_squared() < 0.0001:
		flat = -caster.global_basis.z if caster != null else Vector3.FORWARD
		flat.y = 0.0
	hb.forward = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
	hb.right = Vector3.UP.cross(hb.forward).normalized() * -1.0
	hb.is_melee = false
	hb.single_target = true
	if caster != null:
		hb.damage_mult = caster.damage_dealt_mult
	out.append(hb)
	return out


func on_hitbox_contact(hb: Hitbox, victim: Fighter, outcome: Contact) -> void:
	super.on_hitbox_contact(hb, victim, outcome)
	if outcome == Contact.HIT or outcome == Contact.BLOCKED:
		_maybe_spawn_hazard(victim.global_position, victim)
		sim_dead = true


func save_state() -> Dictionary:
	var s := super.save_state()
	s.merge({"vel": _vel, "frame": _frame, "dead": sim_dead, "home": _home_slot, "spent": _spent,
		"caster": spawn_init["caster"]})
	save_contacts(s)
	return s


func load_state(s: Dictionary) -> void:
	super.load_state(s)
	_vel = s["vel"]
	_frame = s["frame"]
	_home_slot = s["home"]
	_spent = s["spent"]
	load_contacts(s)
	sim_dead = s["dead"]
	if s["caster"] != spawn_init["caster"]:  # reflected since (or not yet)
		spawn_init = spawn_init.duplicate()  # snapshots may hold the old one
		spawn_init["caster"] = s["caster"]
		caster = director.entity_by_id(s["caster"]) as Fighter
		_drop_visual()
		_build_visual()


func _drop_visual() -> void:
	if _visual == null:
		return
	var smoothed := _visual.get_parent()
	remove_child(smoothed)
	smoothed.queue_free()
	_visual = null


func _build_visual() -> void:
	var smoothed := SmoothedVisual.new()
	smoothed.name = "Visual"
	add_child(smoothed)
	var look := KiBlastVisual.new()
	smoothed.add_child(look)
	look.length = move.hitbox_length
	look.setup(self, move.hitbox_radius, (caster.tint() if caster else Color.WHITE).lightened(Tuning.vfx.energy_lighten),
			FxMaterials.element(caster.def if caster else null))
	_visual = look
