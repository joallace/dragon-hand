class_name SliceFighter
extends Node3D
## One fighter of the native-core benchmark slice (tools/native_sim/bench.gd):
## a cut of Fighter written the way Fighter is (Node3D position, Resources,
## signals, Dictionary snapshots), so its cost per line is the real sim's.
## native/sim_bench/ ports exactly this file and slice_world.gd; every digest
## must match bit for bit, so change all three together.

signal event(kind: StringName, data: Dictionary)
signal state_changed(state: int)
signal health_changed(value: float, max_value: float)

enum State { IDLE, WALK, DASH, JUMP, ATTACK, DODGE, GUARD, GUARD_STUN, HITSTUN, KNOCKDOWN, WAKEUP }

const BUFFER_SIZE := 12
const NEVER := 1 << 20

var world: SliceWorld
var slot := 0
var team := 0
var tuning: FighterTuning
## The light string in order, then the heavy.
var moves: Array[MoveData] = []

var hitstop := 0
var health := 0.0
var state: int = State.IDLE
var target: SliceFighter
var _state_frame := 0
var _state_len := 0
var _yaw := 0.0
var _vel := Vector3.ZERO
var _driven := false
var _move := -1
var _move_serial := 0
var _move_connected := false
var _move_hit := false
var _dodge_dir := 0
var _dodge_buf_dir := 0
var _dodge_buf_frames := 0
var _invuln := 0
var _land_frame := -1
var _since_hit_landed := NEVER
var _dash_cooldown := 0
var _retarget_timer := 0
var _combo_hits_taken := 0
var _last_attacker := -1
var _last_victim := -1
var _contact_id := -1
var _contacted := PackedInt32Array()
var _buffer := PackedInt32Array()
var _held_frames := PackedInt32Array()
var _input := InputFrame.new()


func _init() -> void:
	_buffer.resize(BUFFER_SIZE)
	_held_frames.resize(BUFFER_SIZE)


func feed_input(frame: InputFrame) -> void:
	_input = frame
	var keep := Tuning.input.input_buffer_frames + 1
	for i in BUFFER_SIZE:
		if frame.pressed & (1 << i):
			_buffer[i] = keep
		_held_frames[i] = _held_frames[i] + 1 if frame.held & (1 << i) else 0
	if frame.dodge != InputFrame.Dodge.NONE:
		_dodge_buf_dir = frame.dodge
		_dodge_buf_frames = keep


func sim_tick() -> void:
	_state_frame += 1
	_driven = false
	_tick_timers()
	_tick_targeting()
	match state:
		State.IDLE, State.WALK: _tick_neutral()
		State.DASH: _tick_dash()
		State.JUMP: _face_toward(target, _turn_step())
		State.ATTACK: _tick_attack()
		State.DODGE: _tick_dodge()
		State.GUARD: _tick_guard()
		State.GUARD_STUN: _tick_guard_stun()
		State.HITSTUN: _tick_hitstun()
		State.KNOCKDOWN: _tick_knockdown()
		State.WAKEUP: _tick_wakeup()
	_apply_motion()
	for i in BUFFER_SIZE:
		if _buffer[i] > 0:
			_buffer[i] -= 1
	if _dodge_buf_frames > 0:
		_dodge_buf_frames -= 1


func is_airborne() -> bool:
	return global_position.y > 0.0 or _vel.y > 0.0


func is_attacking() -> bool:
	return state == State.ATTACK


func is_targetable() -> bool:
	return state != State.KNOCKDOWN


func _enter(s: int) -> void:
	var prev := state
	state = s
	_state_frame = 0
	if prev == State.DASH and s != State.DASH:
		_dash_cooldown = tuning.dash_cooldown_frames
	if prev != s or s == State.ATTACK or s == State.HITSTUN:
		state_changed.emit(s)


func _tick_timers() -> void:
	if _dash_cooldown > 0:
		_dash_cooldown -= 1
	if _invuln > 0:
		_invuln -= 1
	if _since_hit_landed < NEVER:
		_since_hit_landed += 1


func _tick_targeting() -> void:
	if _retarget_timer > 0:
		_retarget_timer -= 1
	if state == State.DODGE or _dodge_buf_frames > 0 or _buffered(InputFrame.Btn.HEAVY):
		return
	if target == null or (_retarget_timer == 0 and state != State.ATTACK):
		_retarget_timer = Tuning.targeting.retarget_check_frames
		var keep := target.slot if target != null else -1
		var pick := world.fighter_for_slot(Targeting.pick_auto(global_position, _fwd(), _target_candidates(),
				keep, null, _stick_intent(_input.move())))
		if pick != null:
			target = pick


func _target_candidates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in world.fighters:
		if f.team == team:
			continue
		out.append({"slot": f.slot, "pos": f.global_position, "targetable": f.is_targetable(),
			"attacking_me": f.target == self and f.is_attacking(),
			"engaged": f.slot == _last_victim and _since_hit_landed <= Tuning.targeting.engaged_frames})
	return out


func _stick_intent(m: Vector2) -> Vector3:
	if m.length() < Tuning.targeting.intent_stick_threshold:
		return Vector3.ZERO
	return _to_world2(m.normalized())


func _tick_neutral() -> void:
	_face_toward(target, _turn_step())
	if _try_actions(true):
		return
	var m := _input.move()
	if m.is_zero_approx():
		if state != State.IDLE:
			_enter(State.IDLE)
		return
	if state != State.WALK:
		_enter(State.WALK)
	_set_ground_velocity(_to_world2(m) * tuning.walk_speed)


func _try_actions(allow_guard: bool) -> bool:
	if _try_dodge():
		return true
	if _consume(InputFrame.Btn.HEAVY):
		_start_move(moves.size() - 1)
		return true
	if _consume(InputFrame.Btn.LIGHT):
		_start_move(0)
		return true
	if _consume(InputFrame.Btn.JUMP):
		_enter(State.JUMP)
		_vel = _to_world2(_input.move()) * tuning.walk_speed
		_vel.y = tuning.jump_velocity
		global_position.y = maxf(global_position.y, 0.001)
		return true
	if _dash_cooldown == 0 and _consume(InputFrame.Btn.DASH):
		_enter(State.DASH)
		return true
	if allow_guard and _input.is_held(InputFrame.Btn.GUARD):
		_enter(State.GUARD)
		return true
	return false


func _tick_dash() -> void:
	_face_toward(target, _turn_step())
	if _try_dodge():
		return
	if _state_frame > tuning.dash_startup_frames + tuning.dash_frames + tuning.dash_end_lag_frames:
		_enter(State.IDLE)
		return
	_set_ground_velocity(_fwd() * Fighter.dash_speed_for(tuning, _state_frame))


func _start_move(index: int) -> void:
	_move = index
	_move_serial += 1
	_move_connected = false
	_move_hit = false
	_enter(State.ATTACK)


func _tick_attack() -> void:
	var m := moves[_move]
	var f := _state_frame
	var track := m.startup - tuning.attack_track_lock_frames if m.track_frames < 0 else m.track_frames
	if f <= track:
		_face_toward(target, _attack_turn_step())
	if f >= m.lunge_start and f < m.lunge_start + m.lunge_frames:
		_set_ground_velocity(Vector3.ZERO if _lunge_arrived(m) else _fwd() * m.lunge_speed)
	if f >= m.cancel_start and f <= m.cancel_end and (_move_hit or not m.cancel_requires_hit):
		if _move + 1 < moves.size() - 1 and _consume(InputFrame.Btn.LIGHT):
			_start_move(_move + 1)
			return
	if f >= m.total() - tuning.dodge_cancel_recovery_frames and _try_dodge():
		return
	if f >= m.total():
		_enter(State.IDLE)


func _lunge_arrived(m: MoveData) -> bool:
	if _move_connected:
		return true
	if target == null:
		return false
	var d := target.global_position - (global_position + _to_world3(m.hitbox_offset))
	d.y = 0.0
	return d.length() <= target.tuning.body_radius + tuning.lunge_stop_reach


func _try_dodge() -> bool:
	if _dodge_buf_frames <= 0 or _dodge_buf_dir == InputFrame.Dodge.NONE:
		return false
	_dodge_dir = _dodge_buf_dir
	_dodge_buf_frames = 0
	_dodge_buf_dir = InputFrame.Dodge.NONE
	_enter(State.DODGE)
	_vel.x = 0.0
	_vel.z = 0.0
	event.emit(&"dodge", {"slot": slot, "dodge": _dodge_dir})
	return true


func _tick_dodge() -> void:
	var f := _state_frame
	var total := tuning.duck_total_frames
	match _dodge_dir:
		InputFrame.Dodge.LEFT, InputFrame.Dodge.RIGHT:
			total = tuning.sway_total_frames
			if f <= tuning.sway_move_frames:
				_sway_step(tuning.sway_distance / tuning.sway_move_frames, _dodge_dir == InputFrame.Dodge.RIGHT)
			_set_ground_velocity(Vector3.ZERO)
		InputFrame.Dodge.BACK:
			total = tuning.backflip_total_frames
			var speed := tuning.backflip_distance / (tuning.backflip_move_frames / float(Tuning.match_rules.tick_rate))
			_set_ground_velocity(-_fwd() * speed if f <= tuning.backflip_move_frames else Vector3.ZERO)
		_:
			_set_ground_velocity(Vector3.ZERO)
	if f >= total:
		_enter(State.IDLE)


## Along the circle around the target (straight sideways without one).
func _sway_step(step: float, to_right: bool) -> void:
	var sgn := 1.0 if to_right else -1.0
	if target == null:
		global_position += _right() * (step * sgn)
		return
	var c := target.global_position
	var off := global_position - c
	off.y = 0.0
	var r := off.length()
	if r < 0.1:
		return
	off = DetMath.rotate_y(off, sgn * step / r)
	global_position = Vector3(c.x + off.x, global_position.y, c.z + off.z)
	_face_toward(target, PI)


func _dodge_invulnerable() -> bool:
	var last := tuning.duck_invuln_frames
	if _dodge_dir == InputFrame.Dodge.LEFT or _dodge_dir == InputFrame.Dodge.RIGHT:
		last = tuning.sway_invuln_frames
	elif _dodge_dir == InputFrame.Dodge.BACK:
		last = tuning.backflip_invuln_frames
	return state == State.DODGE and _state_frame >= tuning.dodge_invuln_start and _state_frame <= last


func _tick_guard() -> void:
	_face_toward(target, _turn_step())
	if not _input.is_held(InputFrame.Btn.GUARD):
		_enter(State.IDLE)
		return
	_try_actions(false)


func _tick_guard_stun() -> void:
	if _state_frame >= _state_len:
		_enter(State.GUARD if _input.is_held(InputFrame.Btn.GUARD) else State.IDLE)


func _tick_hitstun() -> void:
	if _state_frame >= _state_len and not is_airborne():
		_enter(State.IDLE)


func _tick_knockdown() -> void:
	if _land_frame < 0 and not is_airborne():
		_land_frame = _state_frame
	if _land_frame >= 0 and _state_frame - _land_frame >= tuning.knockdown_frames:
		_enter(State.WAKEUP)
		_invuln = tuning.wakeup_invuln_frames
		event.emit(&"wakeup", {"slot": slot})


func _tick_wakeup() -> void:
	_face_toward(target, _turn_step())
	if _state_frame >= tuning.wakeup_frames:
		_enter(State.IDLE)


func _apply_motion() -> void:
	var dt := 1.0 / Tuning.match_rules.tick_rate
	var was_air := is_airborne()
	if was_air:
		var falling_down := state == State.KNOCKDOWN and _vel.y < 0.0
		_vel.y -= (tuning.knockdown_fall_gravity if falling_down else tuning.gravity) * dt
	elif not _driven:
		var h := Vector2(_vel.x, _vel.z)
		h = h.move_toward(Vector2.ZERO, tuning.ground_friction * dt)
		_vel.x = h.x
		_vel.z = h.y
	global_position += _vel * dt
	if global_position.y <= 0.0:
		global_position.y = 0.0
		if _vel.y < 0.0:
			_vel.y = 0.0
		if was_air:
			event.emit(&"land", {"slot": slot, "position": global_position})
			if state == State.JUMP:
				_enter(State.IDLE)
			elif state == State.KNOCKDOWN:
				_vel.x *= 0.5
				_vel.z *= 0.5


func get_active_hitboxes() -> Array[SliceHitbox]:
	var out: Array[SliceHitbox] = []
	if state != State.ATTACK or not moves[_move].is_active_frame(_state_frame):
		return out
	var m := moves[_move]
	var hb := SliceHitbox.new()
	hb.attacker = self
	hb.move = m
	hb.hit_id = _move_serial * 256
	hb.forward = _fwd()
	hb.right = _right()
	hb.a = global_position + _to_world3(m.hitbox_offset)
	hb.b = hb.a + hb.forward * m.hitbox_length
	hb.radius = m.hitbox_radius
	hb.origin = global_position
	out.append(hb)
	return out


func has_contacted(hb: SliceHitbox, victim: SliceFighter) -> bool:
	return hb.hit_id == _contact_id and victim.slot in _contacted


func on_hitbox_contact(hb: SliceHitbox, victim: SliceFighter, hit: bool) -> void:
	if hb.hit_id != _contact_id:
		_contact_id = hb.hit_id
		_contacted = PackedInt32Array()
	_contacted.append(victim.slot)
	_move_connected = true
	if hit:
		_move_hit = true


func get_hurtbox() -> Array:
	if state == State.KNOCKDOWN and _land_frame >= 0:
		return []
	var h := tuning.body_height
	if state == State.DODGE and _dodge_dir == InputFrame.Dodge.FORWARD:
		h = tuning.duck_height
	elif state == State.KNOCKDOWN:
		h = tuning.lying_height
	var r := tuning.body_radius
	h = maxf(h, r * 2.0)
	var base := global_position
	return [base + Vector3.UP * r, base + Vector3.UP * (h - r), r]


## 0 = no contact, 1 = hit, 2 = blocked.
func receive_hit(hb: SliceHitbox) -> int:
	_last_attacker = hb.attacker.slot
	if _invuln > 0 or _dodge_invulnerable() or get_hurtbox().is_empty():
		return 0
	var m := hb.move
	if (state == State.GUARD or state == State.GUARD_STUN) and _is_facing(hb.origin):
		var chip := m.damage * tuning.guard_chip_ratio
		_set_health(maxf(health - chip, minf(health, tuning.chip_min_health)))
		var push := hb.world_knockback() * tuning.guard_pushback_ratio * tuning.knockback_taken_mult
		_enter(State.GUARD_STUN)
		_state_len = m.guard_stun
		_vel.x = push.x
		_vel.z = push.z
		event.emit(&"hit", {"slot": slot, "attacker": hb.attacker.slot, "damage": chip, "blocked": true,
			"position": global_position})
		return 2
	if state != State.HITSTUN and state != State.KNOCKDOWN:
		_combo_hits_taken = 0
	var scaled_hits := maxi(_combo_hits_taken - tuning.combo_scaling_start_hit + 1, 0)
	var dmg := m.damage * maxf(1.0 - tuning.combo_scaling_step * scaled_hits, tuning.combo_scaling_min)
	_combo_hits_taken += 1
	_set_health(health - dmg)
	if health <= 0.0:
		_set_health(tuning.max_health)  # no KO here: the slice keeps fighting
	hb.attacker._last_victim = slot
	hb.attacker._since_hit_landed = 0
	var kb := hb.world_knockback() * tuning.knockback_taken_mult
	var was_juggle := state == State.KNOCKDOWN
	if m.knockdown or was_juggle or _combo_hits_taken >= SliceWorld.KNOCKDOWN_HITS:
		_enter(State.KNOCKDOWN)
		_land_frame = -1
		_vel = Vector3(kb.x * tuning.juggle_knockback_mult, maxf(kb.y, tuning.juggle_pop_velocity),
				kb.z * tuning.juggle_knockback_mult)
		global_position.y = maxf(global_position.y, 0.001)
	else:
		_enter(State.HITSTUN)
		_state_len = m.hitstun
		_vel = Vector3(kb.x, kb.y if is_airborne() else 0.0, kb.z)
	event.emit(&"hit", {"slot": slot, "attacker": hb.attacker.slot, "damage": dmg, "blocked": false,
		"position": global_position})
	return 1


func _is_facing(from: Vector3) -> bool:
	var to := from - global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return true
	return DetMath.rad_to_deg(DetMath.angle_to(_fwd(), to.normalized())) <= tuning.guard_half_angle_deg


func _set_health(v: float) -> void:
	health = clampf(v, 0.0, tuning.max_health)
	health_changed.emit(health, tuning.max_health)


func _turn_step() -> float:
	return DetMath.deg_to_rad(tuning.turn_speed_deg) / Tuning.match_rules.tick_rate


func _attack_turn_step() -> float:
	return DetMath.deg_to_rad(tuning.attack_track_turn_deg) / Tuning.match_rules.tick_rate


func _face_toward(f: SliceFighter, max_step: float) -> void:
	if f == null:
		return
	var to := f.global_position - global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return
	var diff := wrapf(DetMath.yaw_of(to) - _yaw, -PI, PI)
	set_yaw(_yaw + clampf(diff, -max_step, max_step))


func set_yaw(y: float) -> void:
	_yaw = wrapf(y, -PI, PI)
	global_basis = DetMath.yaw_basis(_yaw)


func _set_ground_velocity(v: Vector3) -> void:
	_vel.x = v.x
	_vel.z = v.z
	_driven = true


func _fwd() -> Vector3:
	return Vector3(-DetMath.sin(_yaw), 0.0, -DetMath.cos(_yaw))


func _right() -> Vector3:
	return Vector3(DetMath.cos(_yaw), 0.0, -DetMath.sin(_yaw))


func _to_world2(v: Vector2) -> Vector3:
	return _right() * v.x + _fwd() * v.y


func _to_world3(v: Vector3) -> Vector3:
	return _right() * v.x + Vector3.UP * v.y + _fwd() * v.z


static func _bit(btn: int) -> int:
	var i := 0
	while i < BUFFER_SIZE and (1 << i) != btn:
		i += 1
	return i


func _buffered(btn: int) -> bool:
	return _buffer[_bit(btn)] > 0


func _consume(btn: int) -> bool:
	var i := _bit(btn)
	if _buffer[i] > 0:
		_buffer[i] = 0
		return true
	return false


func save_state() -> Dictionary:
	return {
		"pos": global_position, "rot": global_basis, "hitstop": hitstop, "health": health, "state": state,
		"state_frame": _state_frame, "state_len": _state_len, "yaw": _yaw, "vel": _vel, "driven": _driven,
		"move": _move, "move_serial": _move_serial, "move_connected": _move_connected, "move_hit": _move_hit,
		"dodge_dir": _dodge_dir, "dodge_buf_dir": _dodge_buf_dir, "dodge_buf_frames": _dodge_buf_frames,
		"invuln": _invuln, "land_frame": _land_frame, "since_hit_landed": _since_hit_landed,
		"dash_cooldown": _dash_cooldown, "retarget_timer": _retarget_timer, "combo_hits_taken": _combo_hits_taken,
		"last_attacker": _last_attacker, "last_victim": _last_victim, "contact_id": _contact_id,
		"contacted": _contacted.duplicate(), "buffer": _buffer.duplicate(), "held": _held_frames.duplicate(),
		"input": _input.to_array(), "target": target.slot if target != null else -1,
	}


func load_state(s: Dictionary) -> void:
	global_position = s["pos"]
	global_basis = s["rot"]
	hitstop = s["hitstop"]
	health = s["health"]
	state = s["state"]
	_state_frame = s["state_frame"]
	_state_len = s["state_len"]
	set_yaw(s["yaw"])
	_vel = s["vel"]
	_driven = s["driven"]
	_move = s["move"]
	_move_serial = s["move_serial"]
	_move_connected = s["move_connected"]
	_move_hit = s["move_hit"]
	_dodge_dir = s["dodge_dir"]
	_dodge_buf_dir = s["dodge_buf_dir"]
	_dodge_buf_frames = s["dodge_buf_frames"]
	_invuln = s["invuln"]
	_land_frame = s["land_frame"]
	_since_hit_landed = s["since_hit_landed"]
	_dash_cooldown = s["dash_cooldown"]
	_retarget_timer = s["retarget_timer"]
	_combo_hits_taken = s["combo_hits_taken"]
	_last_attacker = s["last_attacker"]
	_last_victim = s["last_victim"]
	_contact_id = s["contact_id"]
	_contacted = (s["contacted"] as PackedInt32Array).duplicate()
	_buffer = (s["buffer"] as PackedInt32Array).duplicate()
	_held_frames = (s["held"] as PackedInt32Array).duplicate()
	_input = InputFrame.from_array(s["input"])
	target = world.fighter_for_slot(s["target"])
	health_changed.emit(health, tuning.max_health)
	state_changed.emit(state)


## Every state value as float64, in the order the native cores write them.
func digest(out: PackedFloat64Array) -> void:
	var p := global_position
	var mask := 0
	for s in _contacted:
		mask |= 1 << s
	for v: float in [p.x, p.y, p.z, _vel.x, _vel.y, _vel.z, _yaw, health, state, _state_frame, _state_len,
			hitstop, int(_driven), _move, _move_serial, int(_move_connected), int(_move_hit), _dodge_dir,
			_dodge_buf_dir, _dodge_buf_frames, _invuln, _land_frame, _since_hit_landed, _dash_cooldown,
			_retarget_timer, _combo_hits_taken, _last_attacker, _last_victim, _contact_id, mask,
			target.slot if target != null else -1]:
		out.append(v)
	for i in BUFFER_SIZE:
		out.append(_buffer[i])
		out.append(_held_frames[i])
