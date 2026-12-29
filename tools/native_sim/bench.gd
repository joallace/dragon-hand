extends Node
## Native sim core benchmark: the same slice of the sim (slice_fighter.gd,
## slice_world.gd) in GDScript, C++ and Rust (native/sim_bench/, build.sh
## first). One seeded input stream drives all of them; every tick's state must
## match bit for bit before anything is timed. Results: docs/native_sim_bench.md.
##   godot --headless res://tools/native_sim/bench.tscn -- [fighters=2,6,10
##       ticks=3000 rollback=8 seed=7]
## In Chrome: tools/native_sim/web_bench.sh.
## A second, untimed parity pass (stress) runs what the Brawler's moves don't
## reach: capsule hitboxes, a knockdown move, the arena's edge.
## Exits 1 on a mismatch, or when no native core is built (nothing compared).

const EXTENSION := "res://native/sim_bench/sim_bench.gdextension"
## Field order of Tuning in native/sim_bench/src/core.h.
const TUNING_KEYS: Array[String] = ["max_health", "walk_speed", "dash_speed", "dash_startup_frames", "dash_frames",
	"dash_end_lag_frames", "dash_cooldown_frames", "jump_velocity", "gravity", "knockdown_fall_gravity",
	"body_radius", "body_height", "duck_height", "lying_height", "turn_speed_deg", "attack_track_turn_deg",
	"attack_track_lock_frames", "lunge_stop_reach", "ground_friction", "dodge_invuln_start", "duck_total_frames",
	"duck_invuln_frames", "sway_distance", "sway_move_frames", "sway_total_frames", "sway_invuln_frames",
	"backflip_distance", "backflip_move_frames", "backflip_total_frames", "backflip_invuln_frames",
	"dodge_cancel_recovery_frames", "knockdown_frames", "wakeup_frames", "wakeup_invuln_frames",
	"guard_half_angle_deg", "guard_pushback_ratio", "guard_chip_ratio", "chip_min_health", "knockback_taken_mult",
	"combo_scaling_start_hit", "combo_scaling_step", "combo_scaling_min", "juggle_knockback_mult",
	"juggle_pop_velocity", "hitstop_light"]
const TARGETING_KEYS: Array[String] = ["angle_weight", "distance_weight", "far_range", "far_weight", "close_range",
	"close_bonus", "attacking_bonus", "engaged_bonus", "engaged_frames", "intent_stick_threshold", "intent_weight",
	"hysteresis_margin", "retarget_check_frames"]
## Chance out of 100 of each choice when a stream fighter picks its next action.
const ACTIONS := {"light": 40, "heavy": 12, "dodge": 14, "guard": 14, "dash": 8, "jump": 6, "walk": 6}
## Digest values per fighter (DIGEST_PER_FIGHTER in core.h); state is value 8.
const DIGEST_STRIDE := 55
const DIGEST_STATE := 8
## Stress pass: hitbox length (m), the move that knocks down, arena radius (m).
const STRESS_LENGTH := 0.8
const STRESS_KNOCKDOWN_MOVE := 1
const STRESS_ARENA_RADIUS := 3.0
## Repeats of the native batch timings (they are microseconds long).
const NATIVE_REPEATS := 20

var _args := {"fighters": "2,6,10", "ticks": "3000", "rollback": "8", "seed": "7"}


func _ready() -> void:
	for a in ToolArgs.pairs():
		var kv := a.split("=")
		if kv.size() == 2 and _args.has(kv[0]):
			_args[kv[0]] = kv[1]
	var cores: Array[String] = []
	# A web export has already loaded it at startup.
	if not ClassDB.class_exists(&"NativeSim") and FileAccess.file_exists(EXTENSION):
		GDExtensionManager.load_extension(EXTENSION)
	if ClassDB.class_exists(&"NativeSim"):
		cores.append("cpp")
		if ClassDB.class_call_static(&"NativeSim", &"has_rust"):
			cores.append("rust")
	print("SIM_BENCH cores: gdscript %s" % " ".join(cores))
	if cores.is_empty():
		print("SIM_BENCH no native core: run native/sim_bench/build.sh; GDScript timings only, nothing compared")
	var ok := not cores.is_empty()
	for n in (_args["fighters"] as String).split(","):
		ok = _parity(int(n), cores, true) and _parity(int(n), cores, false) and ok
		_time(int(n), cores)
	print("SIM_BENCH DONE %s" % ("OK" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)


func _tuning() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for k in TUNING_KEYS:
		out.append(Tuning.fighter.get(k))
	for k in TARGETING_KEYS:
		out.append(Tuning.targeting.get(k))
	out.append_array([Tuning.input.input_buffer_frames, Tuning.match_rules.tick_rate, Tuning.match_rules.arena_radius])
	return out


func _moves(stress: bool) -> Array[MoveData]:
	var def := CharacterRegistry.load_def(&"brawler")
	var out: Array[MoveData] = []
	for id in def.light_string:
		out.append(def.move(id))
	out.append(def.move(def.heavy))
	if stress:
		for i in out.size():
			out[i] = out[i].duplicate()
			out[i].hitbox_length = STRESS_LENGTH
			out[i].knockdown = i == STRESS_KNOCKDOWN_MOVE
	return out


## Field order of Move in core.h.
func _move_row(m: MoveData) -> Array:
	return [m.startup, m.active, m.recovery, m.damage, m.hitstun, m.guard_stun, m.knockback.x, m.knockback.y,
		m.knockback.z, float(m.knockdown), m.hitstop_frames(Tuning.fighter), m.hitbox_offset.x, m.hitbox_offset.y,
		m.hitbox_offset.z, m.hitbox_radius, m.hitbox_length, m.lunge_speed, m.lunge_start, m.lunge_frames,
		m.track_frames, m.cancel_start, m.cancel_end, float(m.cancel_requires_hit)]


## Seeded brawl inputs: fighters walk in (stress: any way) and mash, dodge,
## guard, dash.
func _stream(fighters: int, ticks: int, stress: bool) -> PackedInt32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_args["seed"])
	var out := PackedInt32Array()
	out.resize(fighters * ticks * SliceWorld.INPUT_STRIDE)
	for f in fighters:
		var left := 0
		var action := "walk"
		var mx := 0
		var my := 0
		for t in ticks:
			var held := 0
			var dodge := 0
			if left == 0:
				left = rng.randi_range(8, 40)
				var roll := rng.randi_range(0, 99)
				for k: String in ACTIONS:
					action = k
					roll -= ACTIONS[k]
					if roll < 0:
						break
				mx = rng.randi_range(-60, 60)
				my = rng.randi_range(-127 if stress else 0, 127)
				if action == "dodge":
					dodge = rng.randi_range(1, 4)
				elif action == "heavy":
					held = InputFrame.Btn.HEAVY
				elif action == "dash":
					held = InputFrame.Btn.DASH
				elif action == "jump":
					held = InputFrame.Btn.JUMP
			left -= 1
			if action == "light" and t % 6 < 3:
				held = InputFrame.Btn.LIGHT
			elif action == "guard":
				held = InputFrame.Btn.GUARD
			var at := (t * fighters + f) * SliceWorld.INPUT_STRIDE
			out[at] = mx
			out[at + 1] = my
			out[at + 2] = held
			out[at + 3] = dodge
	return out


func _new_world(fighters: int, stress := false) -> SliceWorld:
	var w := SliceWorld.new()
	add_child(w)
	w.setup(fighters, maxi(fighters / 2, 1) if fighters <= 2 else 2, _moves(stress), Tuning.fighter)
	return w


func _new_native(core: String, fighters: int, stress := false) -> RefCounted:
	var rows := PackedFloat64Array()
	for m in _moves(stress):
		rows.append_array(_move_row(m))
	var s: RefCounted = ClassDB.instantiate(&"NativeSim")
	if not s.call(&"setup", core == "rust", _tuning(), rows, fighters, maxi(fighters / 2, 1) if fighters <= 2 else 2):
		push_error("NativeSim.setup failed")
	return s


## Every tick of every core against GDScript, bit for bit.
func _parity(fighters: int, cores: Array[String], stress: bool) -> bool:
	var ticks := int(_args["ticks"])
	var stream := _stream(fighters, ticks, stress)
	var radius: float = Tuning.match_rules.arena_radius
	if stress:
		Tuning.match_rules.arena_radius = STRESS_ARENA_RADIUS
	var gd := _new_world(fighters, stress)
	var natives := {}
	for c in cores:
		natives[c] = _new_native(c, fighters, stress)
	Tuning.match_rules.arena_radius = radius
	var states := {}
	var at_edge := 0
	var edge := gd.arena_radius - Tuning.fighter.body_radius - 0.001
	var ok := true
	for t in ticks:
		gd.step(stream, t)
		var want := gd.digest()
		for f in fighters:
			var st := int(want[f * DIGEST_STRIDE + DIGEST_STATE])
			states[st] = states.get(st, 0) + 1
			var p := gd.fighters[f].global_position
			at_edge += int(Vector2(p.x, p.z).length() >= edge)
		for c in cores:
			var s: RefCounted = natives[c]
			s.call(&"step", stream, t)
			var got: PackedFloat64Array = s.call(&"digest")
			if got.to_byte_array() != want.to_byte_array():
				ok = false
				for i in want.size():
					if got[i] != want[i]:
						print("SIM_BENCH MISMATCH %s tick %d fighter %d value %d: gdscript %s, native %s" % [
							c, t, i / DIGEST_STRIDE, i % DIGEST_STRIDE, String.num(want[i], 17), String.num(got[i], 17)])
		if not ok:
			break
	var seen := PackedStringArray()
	for k: String in SliceFighter.State:
		seen.append("%s %.0f%%" % [k.to_lower(), 100.0 * states.get(SliceFighter.State[k], 0) / (ticks * fighters)])
	print("SIM_BENCH fighters=%d%s ticks=%d parity %s (%s), hash %08x; at the edge %.0f%%, %s" % [fighters,
		" stress" if stress else "", ticks, ("OK" if ok else "MISMATCH") if not cores.is_empty() else "not checked",
		", ".join(cores), hash(gd.digest().to_byte_array()), 100.0 * at_edge / (ticks * fighters), ", ".join(seen)])
	gd.free()
	return ok


func _time(fighters: int, cores: Array[String]) -> void:
	var ticks := int(_args["ticks"])
	var rb := int(_args["rollback"])
	var stream := _stream(fighters, ticks, false)
	var us := {"gdscript": _time_gdscript(fighters, stream, ticks, rb)}
	for c in cores:
		us[c] = _time_native(c, fighters, stream, ticks, rb)
	print("SIM_BENCH %-34s %12s %s" % ["us per call (mean)", "gdscript", " ".join(cores.map(func(c: String) -> String: return "%12s %8s" % [c, "x"]))])
	for op: String in ["step", "step + read view", "save_state", "load_state", "rollback"]:
		var line := "%-34s %12.2f" % [op if op != "rollback" else "rollback %d (load+(save+step))" % rb, us["gdscript"][op]]
		for c in cores:
			line += " %12.3f %7.0fx" % [us[c][op], us["gdscript"][op] / maxf(us[c][op], 0.0001)]
		print("SIM_BENCH " + line)
	for c in cores:
		print("SIM_BENCH %s: step in one batch call %.3f us, snapshot %d bytes" % [c, us[c]["batch step"], us[c]["bytes"]])


## The values NativeSim.view() returns, read off the GDScript fighters.
func _read_view(w: SliceWorld) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f in w.fighters:
		var p := f.global_position
		out.append_array([p.x, p.y, p.z, f._yaw, f.state, f._state_frame, f.health])
	return out


func _time_gdscript(fighters: int, stream: PackedInt32Array, ticks: int, rb: int) -> Dictionary:
	var w := _new_world(fighters)
	var step := 0
	var view := 0
	var save := 0
	var load_us := 0
	var roll := 0
	var rolls := 0
	var ring: Array[Dictionary] = []
	for t in ticks:
		var at := Time.get_ticks_usec()
		var snap := w.save_state()
		save += Time.get_ticks_usec() - at
		ring.append(snap)
		if ring.size() > rb:
			ring.pop_front()
		at = Time.get_ticks_usec()
		w.step(stream, t)
		step += Time.get_ticks_usec() - at
		at = Time.get_ticks_usec()
		_read_view(w)
		view += Time.get_ticks_usec() - at
		if t % rb == rb - 1:
			at = Time.get_ticks_usec()
			w.load_state(ring[0])
			load_us += Time.get_ticks_usec() - at
			for k in rb:
				w.save_state()
				w.step(stream, t - rb + 1 + k)
			roll += Time.get_ticks_usec() - at
			rolls += 1
	w.free()
	return {"step": float(step) / ticks, "step + read view": float(step + view) / ticks, "save_state": float(save) / ticks,
		"load_state": float(load_us) / rolls, "rollback": float(roll) / rolls}


## Whole runs under one stopwatch: single native calls are below its 1 us.
func _time_native(core: String, fighters: int, stream: PackedInt32Array, ticks: int, rb: int) -> Dictionary:
	var s := _new_native(core, fighters)
	var start: PackedByteArray = s.call(&"save_state")
	var out := {"bytes": start.size()}
	var n := float(ticks * NATIVE_REPEATS)
	var at := Time.get_ticks_usec()
	for r in NATIVE_REPEATS:
		s.call(&"load_state", start)
		for t in ticks:
			s.call(&"step", stream, t)
	out["step"] = (Time.get_ticks_usec() - at) / n
	at = Time.get_ticks_usec()
	for r in NATIVE_REPEATS:
		s.call(&"load_state", start)
		for t in ticks:
			s.call(&"step", stream, t)
			var _v: PackedFloat32Array = s.call(&"view")
	out["step + read view"] = (Time.get_ticks_usec() - at) / n
	at = Time.get_ticks_usec()
	for r in NATIVE_REPEATS:
		s.call(&"load_state", start)
		s.call(&"run", stream, 0, ticks)
	out["batch step"] = (Time.get_ticks_usec() - at) / n
	at = Time.get_ticks_usec()
	for i in int(n):
		s.call(&"save_state")
	out["save_state"] = (Time.get_ticks_usec() - at) / n
	at = Time.get_ticks_usec()
	for i in int(n):
		s.call(&"load_state", start)
	out["load_state"] = (Time.get_ticks_usec() - at) / n
	# Rollbacks spread over the match, each from its own snapshot.
	var snaps: Array[PackedByteArray] = []
	s.call(&"load_state", start)
	for t in ticks:
		if t % rb == 0 and t + rb <= ticks:
			snaps.append(s.call(&"save_state"))
		s.call(&"step", stream, t)
	at = Time.get_ticks_usec()
	for r in NATIVE_REPEATS:
		for i in snaps.size():
			s.call(&"rollback", snaps[i], stream, i * rb, rb)
	out["rollback"] = float(Time.get_ticks_usec() - at) / (snaps.size() * NATIVE_REPEATS)
	return out
