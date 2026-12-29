class_name SliceWorld
extends Node
## MatchDirector + CombatSystem of the benchmark slice (slice_fighter.gd):
## input feed, fighter ticks, body separation, arena clamp, hit resolution.

## The clean hit of a combo that floors the victim (keeps the slice moving
## through every state without the real knockdown moves).
const KNOCKDOWN_HITS := 5
## Ints per fighter and tick in the shared input stream.
const INPUT_STRIDE := 4

var fighters: Array[SliceFighter] = []
var arena_radius := 0.0


func setup(count: int, humans: int, moves: Array[MoveData], tuning: FighterTuning) -> void:
	arena_radius = Tuning.match_rules.arena_radius
	for i in count:
		var f := SliceFighter.new()
		f.world = self
		f.slot = i
		f.team = 0 if i < humans else 1
		f.tuning = tuning
		f.moves = moves
		f.health = tuning.max_health
		add_child(f)
		fighters.append(f)
		# A line per team, facing each other.
		f.global_position = Vector3((i if i < humans else i - humans) * 1.5, 0.0, 2.0 if f.team == 0 else -2.0)
		f.set_yaw(0.0 if f.team == 0 else PI)


func fighter_for_slot(p_slot: int) -> SliceFighter:
	return fighters[p_slot] if p_slot >= 0 and p_slot < fighters.size() else null


func step(stream: PackedInt32Array, tick: int) -> void:
	var at := tick * fighters.size() * INPUT_STRIDE
	for f in fighters:
		var frame := InputFrame.new()
		frame.move_x = stream[at]
		frame.move_y = stream[at + 1]
		frame.held = stream[at + 2]
		frame.dodge = stream[at + 3] as InputFrame.Dodge
		frame.compute_edges(f._input)
		f.feed_input(frame)
		at += INPUT_STRIDE
	for f in fighters:
		if f.hitstop > 0:
			f.hitstop -= 1
		else:
			f.sim_tick()
	_resolve()


func _resolve() -> void:
	_separate()
	for f in fighters:
		CombatSystem._clamp_to_arena(f, arena_radius - f.tuning.body_radius)
	var contacts: Array = []
	for src in fighters:
		if src.hitstop > 0:
			continue
		for hb in src.get_active_hitboxes():
			for victim in fighters:
				if victim.team == src.team or src.has_contacted(hb, victim):
					continue
				var hurt := victim.get_hurtbox()
				if hurt.is_empty():
					continue
				if CombatSystem.capsules_overlap(hb.a, hb.b, hb.radius, hurt[0], hurt[1], hurt[2]):
					contacts.append([hb, victim])
	for c: Array in contacts:
		var hb: SliceHitbox = c[0]
		var victim: SliceFighter = c[1]
		var outcome := victim.receive_hit(hb)
		if outcome == 0:
			continue
		hb.attacker.on_hitbox_contact(hb, victim, outcome == 1)
		var stop := hb.move.hitstop_frames(victim.tuning)
		if outcome == 2:
			stop = mini(stop, victim.tuning.hitstop_light)
		hb.attacker.hitstop = maxi(hb.attacker.hitstop, stop)
		victim.hitstop = maxi(victim.hitstop, stop)


func _separate() -> void:
	for i in fighters.size():
		for j in range(i + 1, fighters.size()):
			var a := fighters[i]
			var b := fighters[j]
			if absf(a.global_position.y - b.global_position.y) >= a.tuning.body_height:
				continue
			var d := b.global_position - a.global_position
			d.y = 0.0
			var min_d := a.tuning.body_radius + b.tuning.body_radius
			var dist := d.length()
			if dist >= min_d:
				continue
			var n := d / dist if dist > 0.0001 else Vector3.RIGHT
			var push := n * ((min_d - dist) * 0.5)
			a.global_position -= push
			b.global_position += push


func save_state() -> Dictionary:
	return {"fighters": fighters.map(func(f: SliceFighter) -> Dictionary: return f.save_state())}


func load_state(s: Dictionary) -> void:
	var records: Array = s["fighters"]
	for i in fighters.size():
		fighters[i].load_state(records[i])


func digest() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for f in fighters:
		f.digest(out)
	return out
