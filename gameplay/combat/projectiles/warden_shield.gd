class_name WardenShield
extends CombatEntity
## The Warden's shield off its arm (docs/story_generals_kits.md §4.4):
## - OUT / BACK: Shield throw, a returning disc. Out on a bowed path through
##   the target's spot, then straight home to its thrower; it hits everyone once
##   each way and isn't stopped by a guard. Reaching the thrower = caught.
## - DROPPED: its thrower was hit while it flew: it lies on the floor until
##   the thrower walks over it.
## - PLANTED: driven into the floor by the turn (Unbound): a prop for the rest
##   of the round, no hitbox.
## `ice`: the disc an Unbound warden makes instead (never caught or dropped:
## it is gone when it gets home or its thrower is hit).
## Where the real shield is lives in Fighter.shield_place(); this entity is
## its body. Numbers: Tuning.boss "Aegis (Warden)".
##
## spawn_init: {"caster": int, "move": String ("" = planted), "ice": bool}

enum Mode { OUT, BACK, DROPPED, PLANTED }

var caster: Fighter
var move: MoveData
var ice: bool = false
var mode: Mode = Mode.OUT
## Frames in the current mode.
var _frame: int = 0
## Ends of the way out and its bow (world, m).
var _from: Vector3 = Vector3.ZERO
var _to: Vector3 = Vector3.ZERO
var _bow: Vector3 = Vector3.ZERO
## Share of the way out at which it crosses the target's spot.
var _cross: float = 1.0
## Flat travel direction last tick (guard side and knockback).
var _dir: Vector3 = Vector3.FORWARD
var _visual: WardenShieldVisual


## Throw it from `p_caster`'s hand through `at` (floor point), at most
## shield_throw_range away.
func launch(p_caster: Fighter, p_move: MoveData, at: Vector3, p_ice: bool) -> void:
	var bt := Tuning.boss
	_setup(p_caster, p_move, p_ice)
	var up := Vector3.UP * bt.shield_throw_height
	_from = Vector3(p_caster.global_position.x, 0.0, p_caster.global_position.z) + up
	var way := Vector3(at.x, 0.0, at.z) + up - _from
	_dir = way.normalized() if way.length_squared() > 0.0001 else -p_caster.global_basis.z
	var reach := minf(way.length() + bt.shield_throw_past, bt.shield_throw_range)
	_to = _from + _dir * reach
	_cross = clampf(way.length() / maxf(reach, 0.01), 0.1, 1.0)
	# Leaves the left arm, so it bows out to the left.
	_bow = Vector3(_dir.z, 0.0, -_dir.x) * bt.shield_throw_curve
	global_position = _from
	mode = Mode.OUT


## Stand it in the floor at `at` (the turn, with the shield still on the arm).
func plant_at(p_caster: Fighter, at: Vector3) -> void:
	_setup(p_caster, null, false)
	global_position = Vector3(at.x, 0.0, at.z)
	mode = Mode.PLANTED


func _setup(p_caster: Fighter, p_move: MoveData, p_ice: bool) -> void:
	caster = p_caster
	move = p_move
	ice = p_ice
	_frame = 0
	clear_contacts()
	spawn_init = {"caster": p_caster.sim_id, "move": EntityFactory.move_ref(p_move), "ice": p_ice}
	_build_visual()


func spawn_type() -> StringName:
	return EntityFactory.WARDEN_SHIELD


func resolve_links(p_director: MatchDirector) -> void:
	caster = p_director.entity_by_id(spawn_init["caster"]) as Fighter
	move = EntityFactory.load_move(spawn_init["move"])
	ice = bool(spawn_init.get("ice", false))
	if _visual == null:
		_build_visual()


func is_flying() -> bool:
	return mode == Mode.OUT or mode == Mode.BACK


## Its thrower was hit: the real shield falls where it is, the ice one breaks.
func drop() -> void:
	if not is_flying():
		return
	if ice:
		sim_dead = true
		return
	mode = Mode.DROPPED
	_frame = 0
	var floor_at := caster._inside_ring(global_position)
	global_position = Vector3(floor_at.x, global_position.y, floor_at.z)


## The turn found it off the arm: it stays where it is, as a prop.
func plant() -> void:
	var floor_at := caster._inside_ring(global_position)
	global_position = floor_at
	mode = Mode.PLANTED
	_frame = 0


func sim_tick(_tick: int) -> void:
	_frame += 1
	if caster == null:
		sim_dead = true
		return
	match mode:
		Mode.OUT: _tick_out()
		Mode.BACK: _tick_back()
		Mode.DROPPED: _tick_dropped()


func _tick_out() -> void:
	var frames := maxi(Tuning.boss.shield_throw_out_frames, 1)
	var t := clampf(float(_frame) / float(frames), 0.0, 1.0)
	var along := t * (2.0 - t)  # slows down to the turning point
	# Bows out and is back on the line (smoothly) by the target's spot.
	var s := minf(along / _cross, 1.0)
	_move_to(_from.lerp(_to, along) + _bow * (16.0 * s * s * (1.0 - s) * (1.0 - s)))
	if _frame >= frames:
		mode = Mode.BACK
		_frame = 0


func _tick_back() -> void:
	var bt := Tuning.boss
	var home := Vector3(caster.global_position.x, bt.shield_throw_height, caster.global_position.z)
	var way := home - global_position
	if way.length() <= bt.shield_catch_radius:
		if ice or caster.catch_shield():
			sim_dead = true
		else:
			caster.drop_shield()
		return
	if _frame > bt.shield_return_max_frames:
		caster.drop_shield()
		return
	_move_to(global_position + way.normalized() * minf(bt.shield_return_speed / Tuning.match_rules.tick_rate, way.length()))


func _tick_dropped() -> void:
	var bt := Tuning.boss
	if global_position.y > 0.0:
		global_position.y = maxf(global_position.y - bt.shield_drop_speed / Tuning.match_rules.tick_rate, 0.0)
		return
	var gap := caster.global_position - global_position
	gap.y = 0.0
	if gap.length() <= bt.shield_pickup_radius and caster.can_pick_up_shield() and caster.catch_shield():
		sim_dead = true


func _move_to(p: Vector3) -> void:
	var step := Vector3(p.x - global_position.x, 0.0, p.z - global_position.z)
	if step.length_squared() > 0.000001:
		_dir = step.normalized()
	global_position = p


func get_active_hitboxes() -> Array[Hitbox]:
	var out: Array[Hitbox] = []
	if sim_dead or move == null or not is_flying():
		return out
	var hb := Hitbox.new()
	hb.source = self
	hb.attacker = caster
	hb.move = move
	hb.hit_id = 1 if mode == Mode.OUT else 2  # once each way
	hb.a = global_position
	hb.b = global_position
	hb.radius = move.hitbox_radius
	hb.origin = global_position - _dir * Tuning.boss.shield_throw_origin_back
	hb.forward = _dir
	hb.right = Vector3(-_dir.z, 0.0, _dir.x)
	hb.is_melee = false
	hb.opens_string = false
	if caster != null:
		hb.damage_mult = caster.damage_dealt_mult
	out.append(hb)
	return out


func save_state() -> Dictionary:
	var s := super.save_state()
	s.merge({"mode": int(mode), "frame": _frame, "from": _from, "to": _to, "bow": _bow, "cross": _cross, "dir": _dir, "dead": sim_dead})
	save_contacts(s)
	return s


func load_state(s: Dictionary) -> void:
	super.load_state(s)
	mode = int(s["mode"]) as Mode
	_frame = s["frame"]
	_from = s["from"]
	_to = s["to"]
	_bow = s["bow"]
	_cross = s["cross"]
	_dir = s["dir"]
	sim_dead = s["dead"]
	load_contacts(s)


func _build_visual() -> void:
	var smoothed := SmoothedVisual.new()
	smoothed.name = "Visual"
	add_child(smoothed)
	_visual = WardenShieldVisual.new()
	smoothed.add_child(_visual)
	_visual.setup(self)
