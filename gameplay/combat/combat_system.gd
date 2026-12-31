class_name CombatSystem
extends RefCounted
## Runs once per sim tick after every entity ticked:
##   1. body separation (fighters can't overlap) + arena clamp, then ki
##      clashes: opposing projectiles / beams that touch, the bigger
##      (MoveData.ki_power) swallows the smaller (_clash_ki)
##   2. gather all live hitboxes (fighters in slot order, then entities in
##      spawn order) and test them against every other fighter's hurtbox
##      using the pre-resolution state (simultaneous hits trade); the
##      attacker's teammates are skipped unless MatchConfig.friendly_fire
##   3. apply contacts in that same deterministic order: the victim decides
##      the outcome (perfect dodge / invuln / block / hit), the source is told,
##      and hitstop is requested for the attacker, the victim and the hitting
##      entity only (bystanders keep simulating).
## Runs every tick the world isn't frozen. A source in its own hitstop makes
## no new contacts (it's mid-impact); a frozen victim can still be hit by a
## source that isn't frozen.
## Stateless: one-hit-per-victim per activation (or one hit at all for
## single-target hitboxes) is tracked by each CombatEntity. Several victims
## hit by one activation the same tick all apply; hitstop takes the max.

var director: MatchDirector


func _init(p_director: MatchDirector) -> void:
	director = p_director


func resolve(_tick: int) -> void:
	_separate_fighters()
	var radius := director.arena_radius
	for f in director.fighters:
		_clamp_to_arena(f, radius - f.tuning.body_radius)

	_clash_ki()

	var sources: Array[CombatEntity] = []
	for f in director.fighters:
		sources.append(f)
	for e in director.entities:
		if e is CombatEntity and not e.sim_dead:
			sources.append(e)

	var contacts: Array = []  # [Hitbox, Fighter]
	for src in sources:
		if src.hitstop > 0:
			continue
		for hb in src.get_active_hitboxes():
			if src.has_contacted(hb):
				continue
			for victim in _reach_order(hb):
				if victim == hb.attacker or (not hb.hits_allies and _is_friendly(hb, victim)) or src.has_contacted(hb, victim):
					continue
				if not hb.is_throw and hb.attacker != null and hb.attacker.grabbed_victim_slot() == victim.slot:
					continue
				if director.story != null and hb.attacker != null and hb.attacker.team == CoopRun.ENEMY_TEAM \
						and hb.attacker.is_ko():
					continue
				var hurt := victim.get_hurtbox()
				if hurt.is_empty():
					continue
				if hb.max_y < INF and victim.global_position.y > hb.max_y:
					continue
				var overlaps := false
				if hb.flat_radius > 0.0:
					var flat := Vector2(victim.global_position.x - hb.a.x, victim.global_position.z - hb.a.z).length()
					var vr: float = hurt[2]
					overlaps = flat <= hb.flat_radius + vr and (hb.ring_inner_radius <= 0.0 or flat >= hb.ring_inner_radius - vr)
				else:
					overlaps = capsules_overlap(hb.a, hb.b, hb.radius, hurt[0], hurt[1], hurt[2])
					for i in range(0, hb.fan.size(), 2):
						overlaps = overlaps or capsules_overlap(hb.fan[i], hb.fan[i + 1], hb.radius, hurt[0], hurt[1], hurt[2])
				if overlaps:
					contacts.append([hb, victim])

	# Ki a victim swallowed, sent back (Aegis) or batted away this tick: its other contacts,
	# found before that (a bent beam's segments, a neighbour), no longer count.
	var taken: Array[CombatEntity] = []
	for c: Array in contacts:
		var hb: Hitbox = c[0]
		var victim: Fighter = c[1]
		if hb.source in taken or hb.source.has_contacted(hb, victim):
			continue
		var outcome := victim.receive_hit(hb)
		if outcome == CombatEntity.Contact.NONE:
			if not hb.is_melee and (hb.source.sim_dead or (hb.source is KiBlast
					and ((hb.source as KiBlast).caster != hb.attacker or (hb.source as KiBlast).is_spent()))):
				taken.append(hb.source)
			continue
		hb.source.on_hitbox_contact(hb, victim, outcome)
		director.request_hitstop([hb.attacker, victim, hb.source], _hitstop_for(hb, victim, outcome))


## Who `hb` meets, in order: the fighters' own, but a long grab (Belt lasso)
## takes the nearest first, never someone behind them (ties: fighters' order).
func _reach_order(hb: Hitbox) -> Array[Fighter]:
	if not hb.is_throw or hb.move == null or hb.move.hitbox_length <= 0.0:
		return director.fighters
	var out: Array[Fighter] = []
	for f in director.fighters:
		var d := f.global_position.distance_squared_to(hb.origin)
		var at := out.size()
		while at > 0 and out[at - 1].global_position.distance_squared_to(hb.origin) > d:
			at -= 1
		out.insert(at, f)
	return out


## Ki clashes, before any fighter contact (so a swallowed blast can't hit
## the same tick): every pair of live ki entities (payload ki_power > 0)
## from opposing teams (or allies with friendly fire) whose hitboxes touch.
## The higher ki_power swallows the lower (it dies; the swallower goes on untouched and its caster emits
## &"ki_swallow"); equal ki blasts both die (&"ki_clash" from the first
## one's caster); equal beams pass through. Pairs go in spawn order and an
## entity already dead this tick takes no further part. Hitstop doesn't
## matter: a frozen projectile still fills its space.
func _clash_ki() -> void:
	var ki: Array[CombatEntity] = []
	for e in director.entities:
		if e is CombatEntity and not e.sim_dead and _ki_power(e) > 0:
			ki.append(e)
	for i in ki.size():
		for j in range(i + 1, ki.size()):
			var a := ki[i]
			var b := ki[j]
			if a.sim_dead or b.sim_dead or _same_side(a, b):
				continue
			var at: Variant = _ki_touch(a, b)
			if at == null:
				continue
			var pa := _ki_power(a)
			var pb := _ki_power(b)
			if pa == pb:
				if a is Beam and b is Beam:
					continue
				if a is Beam:
					b.sim_dead = true
					_emit_ki(a, &"ki_swallow", at, pb)
				elif b is Beam:
					a.sim_dead = true
					_emit_ki(b, &"ki_swallow", at, pa)
				else:
					a.sim_dead = true
					b.sim_dead = true
					_emit_ki(a, &"ki_clash", at, pa)
			elif pa > pb:
				b.sim_dead = true
				_emit_ki(a, &"ki_swallow", at, pb)
			else:
				a.sim_dead = true
				_emit_ki(b, &"ki_swallow", at, pa)


func _ki_power(e: CombatEntity) -> int:
	var m: MoveData = e.get(&"move")
	return m.ki_power if m != null and (e is KiBlast or e is Beam) else 0


func _ki_caster(e: CombatEntity) -> Fighter:
	var c: Fighter = e.get(&"caster")
	return c if c != null and is_instance_valid(c) else null


func _same_side(a: CombatEntity, b: CombatEntity) -> bool:
	var ca := _ki_caster(a)
	var cb := _ki_caster(b)
	if ca == null or cb == null or ca == cb:
		return true
	return ca.team == cb.team and (director.config == null or not director.config.friendly_fire)


## Midpoint of the first touching hitbox pair, or null.
func _ki_touch(a: CombatEntity, b: CombatEntity) -> Variant:
	for ha in a.get_active_hitboxes():
		for hb in b.get_active_hitboxes():
			var pts := Geometry3D.get_closest_points_between_segments(ha.a, ha.b, hb.a, hb.b)
			if pts[0].distance_to(pts[1]) <= ha.radius + hb.radius:
				return (pts[0] + pts[1]) * 0.5
	return null


## `power`: ki_power of what was swallowed / cancelled.
func _emit_ki(winner: CombatEntity, kind: StringName, at: Vector3, power: int) -> void:
	var c := _ki_caster(winner)
	if c != null:
		c.event.emit(kind, {"slot": c.slot, "position": at, "power": power})


## Same-team contact, skipped unless MatchConfig.friendly_fire.
func _is_friendly(hb: Hitbox, victim: Fighter) -> bool:
	if hb.attacker == null or hb.attacker.team != victim.team:
		return false
	return director.config == null or not director.config.friendly_fire


func _hitstop_for(hb: Hitbox, victim: Fighter, outcome: CombatEntity.Contact) -> int:
	var t := victim.tuning
	match outcome:
		CombatEntity.Contact.PERFECT_DODGE:
			return t.perfect_dodge_hitstop
		CombatEntity.Contact.BLOCKED:
			return mini(hb.move.hitstop_frames(t), t.hitstop_light)
		CombatEntity.Contact.THROW:
			return 0
	return hb.move.hitstop_frames(t)


## Push overlapping fighters apart equally (horizontal only). Vanished
## fighters are intangible, a dash-through passes; bodies at very different
## heights pass.
func _separate_fighters() -> void:
	var fs := director.fighters
	for i in fs.size():
		for j in range(i + 1, fs.size()):
			var a := fs[i]
			var b := fs[j]
			if a.is_vanished() or b.is_vanished() or a.is_entering() or b.is_entering():
				continue
			if a.is_illusion() or b.is_illusion():
				continue  # hollow
			if a.is_dashing_through() or b.is_dashing_through():
				continue  # Cross-up / Crosswind run through bodies
			if a.grabbed_victim_slot() == b.slot or b.grabbed_victim_slot() == a.slot:
				continue
			var lower := a if a.global_position.y <= b.global_position.y else b
			if absf(a.global_position.y - b.global_position.y) >= lower.tuning.body_height:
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


static func _clamp_to_arena(e: Node3D, max_r: float) -> void:
	var p := e.global_position
	var h := Vector2(p.x, p.z)
	if h.length() > max_r:
		h = h.normalized() * max_r
		e.global_position = Vector3(h.x, p.y, h.y)


static func capsules_overlap(a0: Vector3, a1: Vector3, ra: float, b0: Vector3, b1: Vector3, rb: float) -> bool:
	var pts := Geometry3D.get_closest_points_between_segments(a0, a1, b0, b1)
	return pts[0].distance_to(pts[1]) <= ra + rb
