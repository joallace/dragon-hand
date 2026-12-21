class_name Beam
extends CombatEntity
## Beam super fired from the caster's hands. Its head grows out at
## `move.travel_speed` up to `move.hitbox_length` of travel, bending toward
## the caster's target by up to `move.beam_homing_deg` per frame until it
## comes within `move.beam_homing_stop_distance` of them (or passes them);
## after that it flies straight, so a late sidestep gets out of the line.
## Only the part already grown can hit: the beam is a polyline (hands ->
## trail points -> head), one capsule hitbox per segment, all sharing the
## beam's hit id so a victim touching several segments is hit once per
## `move.multi_hit_interval`. Pierces (hits every fighter it overlaps) unless
## `move.single_target`. Lasts `move.active` frames (travel + sustain); it
## ends early if the caster leaves the firing move (got hit).

var caster: Fighter
var move: MoveData
var _caster_move_serial: int = 0
## Firing direction (fixed): orients the hands anchor and the entity.
var _dir: Vector3 = Vector3.FORWARD
var _frame: int = 0
## Head of the beam (world) and the direction it is growing in.
var _head: Vector3 = Vector3.ZERO
var _head_dir: Vector3 = Vector3.FORWARD
## Distance the head has travelled (<= move.hitbox_length).
var _travel: float = 0.0
## Still steering toward the target (off for good once it gets close/passes).
var _homing: bool = false
## Homing turned the head since the last trail point.
var _bent: bool = false
## Bend points between the hands and the head (world space, oldest first).
## Bounded: one per `beam_trail_sample_frames` frames of travel at most.
var _trail: PackedVector3Array = PackedVector3Array()
## Sweeping beams (Dragon's furnace): vertical height override, whether it's a
## low ground-burning sweep, and ticks since the last fire patch dropped.
var _y_off: float = 0.0
var _low_sweep: bool = false
var _patch_cd: int = 0
## Damage multiplier of this one shot (Absorbing ward: by what it stored).
var _power: float = 1.0
var _visual: BeamVisual


## `aim`: firing direction (ZERO = flat along the caster's facing).
## `low_sweep`: for sweeping beams (move.beam_sweep_deg > 0), true = low
## ground-burning sweep (jumpable), false = high sweep (duckable).
func fire(p_caster: Fighter, p_move: MoveData, caster_move_serial: int, aim: Vector3 = Vector3.ZERO,
		low_sweep: bool = false, power: float = 1.0) -> void:
	_power = power
	caster = p_caster
	move = p_move
	_caster_move_serial = caster_move_serial
	_low_sweep = low_sweep
	_patch_cd = 0
	_dir = aim
	if move.beam_sweep_deg > 0.0:
		_dir.y = 0.0
	if _dir.is_zero_approx():
		_dir = -p_caster.global_basis.z
		_dir.y = 0.0
	_dir = _dir.normalized()
	if move.beam_sweep_deg > 0.0:
		_y_off = Tuning.boss.furnace_low_y if _low_sweep else Tuning.boss.furnace_high_y
		_head_dir = DetMath.rotate_y(_dir, DetMath.deg_to_rad(-move.beam_sweep_deg * 0.5))
		_homing = false
	else:
		_y_off = move.hitbox_offset.y
		_head_dir = _dir
		_homing = move.beam_homing_deg > 0.0
	_head = _start()
	_travel = 0.0
	_trail = PackedVector3Array()
	_bent = false
	if move.travel_speed <= 0.0:  # instant beam: full length at once
		_travel = move.hitbox_length
		_head = _start() + _head_dir * move.hitbox_length
		_homing = false
	clear_contacts()
	spawn_init = {"caster": p_caster.sim_id, "move": EntityFactory.move_ref(p_move),
		"low_sweep": _low_sweep, "y_off": _y_off}
	_place()
	_build_visual()


func spawn_type() -> StringName:
	return EntityFactory.BEAM


## Factory rebuild: caster and move from spawn_init; load_state does the rest.
func resolve_links(p_director: MatchDirector) -> void:
	caster = p_director.entity_by_id(spawn_init["caster"]) as Fighter
	move = EntityFactory.load_move(spawn_init["move"])
	_low_sweep = bool(spawn_init.get("low_sweep", false))
	_y_off = float(spawn_init.get("y_off", move.hitbox_offset.y if move else 0.0))
	if _visual == null:
		_build_visual()


func sim_tick(_tick: int) -> void:
	_frame += 1
	if _frame >= move.active or caster.current_move_serial() != _caster_move_serial \
			or caster.current_move() == null:
		sim_dead = true
		return
	if move.beam_sweep_deg > 0.0:
		_tick_sweep()
		_place()
		return
	_place()
	_grow()


## Sweeping beam (Dragon's furnace): rotates smoothly from -half to +half across
## `active` frames; a low sweep lays fire patches along its path.
func _tick_sweep() -> void:
	var frac := clampf(float(_frame) / float(maxi(move.active, 1)), 0.0, 1.0)
	var angle := DetMath.deg_to_rad(move.beam_sweep_deg * (frac - 0.5))
	_head_dir = DetMath.rotate_y(_dir, angle)
	if move.travel_speed > 0.0:
		_travel = minf(_travel + move.travel_speed / Tuning.match_rules.tick_rate, move.hitbox_length)
	else:
		_travel = move.hitbox_length
	_trail.clear()
	_head = _start() + _head_dir * _travel
	if _low_sweep and move.spawns_hazard and move.spawn_move != null:
		_patch_cd += 1
		if _patch_cd >= Tuning.boss.furnace_patch_interval_frames and _travel >= Tuning.boss.furnace_patch_min_travel:
			_patch_cd = 0
			var dist := minf(_travel, Tuning.boss.furnace_patch_distance)
			Hazard.spawn_fire_patch(director, caster, move.spawn_move, _start() + _head_dir * dist, false)


## Advance the head one frame (steer, then move), clamped to the max length.
func _grow() -> void:
	if _travel >= move.hitbox_length:
		return
	if _homing:
		_steer()
	var step := minf(move.travel_speed / Tuning.match_rules.tick_rate, move.hitbox_length - _travel)
	_head += _head_dir * step
	_travel += step
	if _bent and _frame % maxi(move.beam_trail_sample_frames, 1) == 0:
		_trail.append(_head)
		_bent = false


## Turn the head toward the caster's aim target (Fighter.aim_target: the
## soft target in free roam) at beam height by at most beam_homing_deg; stop
## homing for good once it is close or behind the head, or there is none.
func _steer() -> void:
	var t := caster.aim_target()
	if t == null or not is_instance_valid(t):
		_homing = false
		return
	var to := t.global_position + Vector3.UP * move.hitbox_offset.y - _head
	var dist := to.length()
	if dist <= move.beam_homing_stop_distance or to.dot(_head_dir) <= 0.0:
		_homing = false
		return
	var want := to / dist
	var angle := DetMath.angle_to(_head_dir, want)
	var max_turn := DetMath.deg_to_rad(move.beam_homing_deg)
	if angle <= 0.0:
		return
	if angle <= max_turn:
		_head_dir = want
	else:
		# Rotate toward `want` in the plane they span by max_turn.
		var perp := (want - _head_dir * _head_dir.dot(want)).normalized()
		_head_dir = (_head_dir * DetMath.cos(max_turn) + perp * DetMath.sin(max_turn)).normalized()
	_bent = true


func _start() -> Vector3:
	var d := _head_dir if move.beam_sweep_deg > 0.0 else _dir
	var right := Vector3.UP.cross(-d).normalized()
	var o := move.hitbox_offset
	var y := _y_off if move.beam_sweep_deg > 0.0 else o.y
	return caster.global_position + right * o.x + Vector3.UP * y + d * o.z


func _place() -> void:
	global_position = _start()
	global_basis = DetMath.looking_at(_head_dir if move.beam_sweep_deg > 0.0 else _dir)


## The beam's polyline in world space: hands, bend points, head.
func points() -> PackedVector3Array:
	var pts := PackedVector3Array([_start()])
	pts.append_array(_trail)
	pts.append(_head)
	return pts


func head_position() -> Vector3:
	return _head


## Distance grown so far (m).
func grown_length() -> float:
	return _travel


func get_active_hitboxes() -> Array[Hitbox]:
	var out: Array[Hitbox] = []
	if sim_dead:
		return out
	var hit_id := _frame / maxi(move.multi_hit_interval, 1) if move.multi_hit_interval > 0 else 0
	var pts := points()
	for i in pts.size() - 1:
		var seg := pts[i + 1] - pts[i]
		if seg.length_squared() < 0.000001 and pts.size() > 2:
			continue
		var fwd := seg.normalized() if seg.length_squared() > 0.000001 else _dir
		var flat := Vector3(fwd.x, 0.0, fwd.z)
		if flat.length_squared() < 0.000001:
			flat = Vector3(_dir.x, 0.0, _dir.z)
		var hb := Hitbox.new()
		hb.source = self
		hb.attacker = caster
		hb.move = move
		hb.hit_id = hit_id
		hb.a = pts[i]
		hb.b = pts[i + 1]
		hb.radius = move.hitbox_radius
		hb.origin = caster.global_position
		hb.forward = fwd
		hb.right = Vector3.UP.cross(-flat).normalized()
		hb.is_melee = false
		hb.single_target = move.single_target
		if caster != null:
			hb.damage_mult = caster.damage_dealt_mult * _power
		if move.beam_sweep_deg > 0.0 and _low_sweep:
			hb.max_y = Tuning.boss.furnace_low_max_y
		out.append(hb)
	return out


func save_state() -> Dictionary:
	var s := super.save_state()
	s.merge({"frame": _frame, "dir": _dir, "caster_serial": _caster_move_serial, "dead": sim_dead,
		"head": _head, "head_dir": _head_dir, "travel": _travel, "homing": _homing, "bent": _bent,
		"trail": _trail.duplicate(), "y_off": _y_off, "low_sweep": _low_sweep, "patch_cd": _patch_cd,
		"power": _power})
	save_contacts(s)
	return s


func load_state(s: Dictionary) -> void:
	super.load_state(s)
	_frame = s["frame"]
	_dir = s["dir"]
	load_contacts(s)
	_caster_move_serial = s["caster_serial"]
	sim_dead = s["dead"]
	_head = s["head"]
	_head_dir = s["head_dir"]
	_travel = s["travel"]
	_homing = s["homing"]
	_bent = s["bent"]
	_trail = (s["trail"] as PackedVector3Array).duplicate()
	_y_off = s["y_off"]
	_low_sweep = s["low_sweep"]
	_patch_cd = s["patch_cd"]
	_power = s["power"]


func _build_visual() -> void:
	var c := caster.tint()
	_visual = BeamVisual.new()
	var mouth: FighterVisual = null
	if FxMaterials.is_breath(caster.def):
		mouth = SmoothedVisual.of(caster) as FighterVisual
	_visual.setup(self, move.hitbox_radius, c.lightened(Tuning.vfx.energy_lighten), FxMaterials.element(caster.def),
			mouth)
	var smoothed := SmoothedVisual.new()
	smoothed.name = "Visual"
	smoothed.add_child(_visual)
	add_child(smoothed)
