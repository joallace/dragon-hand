extends Node
## Headless test for the dragon generals' 5-bone tail rig, procedural wiggle,
## inertial follow-through, floor clearance, and authored tail attack tracks.
##   godot --headless res://tests/dragon_tail_test.tscn

const FLOOR_TOLERANCE := 0.015
const DT := 1.0 / 60.0

var _ok := true


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)
	else:
		print("PASS: ", what)


func _ready() -> void:
	_test_model_bones()
	_test_wiggle_wave()
	_test_walk_turn_dash_wiggle()
	_test_attack_tracks_and_blend()
	_test_floor_clearance()
	_test_fallen_tail_beside_body()
	_test_live_match_reactions()
	print("DRAGON TAIL TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


func _make(id: StringName) -> FighterVisual:
	var v := FighterVisual.new()
	v.preview_def = CharacterRegistry.load_def(id)
	add_child(v)
	return v


func _tail_bone_indices(v: FighterVisual) -> PackedInt32Array:
	var out := PackedInt32Array()
	for j in FighterVisual.TAIL_JOINTS:
		var idx := v._skeleton.find_bone(j)
		if idx >= 0:
			out.append(idx)
	return out


func _lowest_tail_y(v: FighterVisual) -> float:
	var low := INF
	for p in FighterModel.posed_points(v._skeleton, _tail_bone_indices(v)):
		low = minf(low, p.y)
	return low


func _tip_pos(v: FighterVisual) -> Vector3:
	return (v._joints[&"tail_5"] as Node3D).global_position


## Every dragon general (and the shared dragon body) carries vertices on all 5
## tail bones; non-dragon roster bodies carry none and report has_tail() false.
func _test_model_bones() -> void:
	var shared_dragon := "res://assets/models/fighter_dragon.glb"
	for j in FighterVisual.TAIL_JOINTS:
		_check(FighterModel.has_part(shared_dragon, j), "shared fighter_dragon.glb has part %s" % j)
	for id in CharacterRegistry.all_ids():
		var v := _make(id)
		var is_gen := CharacterRegistry.is_general(id)
		_check(v.has_tail() == is_gen, "%s has_tail == %s" % [id, is_gen])
		for j in FighterVisual.TAIL_JOINTS:
			var idx := v._skeleton.find_bone(j)
			var pts := FighterModel.posed_points(v._skeleton, PackedInt32Array([idx]))
			if is_gen:
				_check(not pts.is_empty(), "%s bone %s has vertices (%d)" % [id, j, pts.size()])
			else:
				_check(pts.is_empty(), "%s bone %s has no vertices" % [id, j])
		v.queue_free()


## Live preview idle produces a travelling S-wave down tail_1..tail_5:
## every joint oscillates, tip swings wider than base, and base/tip are out of phase.
func _test_wiggle_wave() -> void:
	var v := _make(&"dragon_bulwark")
	v.preview_live = true
	var min_y: Array[float] = []
	var max_y: Array[float] = []
	var samples_base: Array[float] = []
	var samples_mid: Array[float] = []
	var samples_tip: Array[float] = []
	for i in FighterVisual.TAIL_JOINTS.size():
		min_y.append(INF)
		max_y.append(-INF)
	var frames := 180  # 3 seconds (> 1.5 idle cycles)
	for f in frames:
		v._process(DT)
		for i in FighterVisual.TAIL_JOINTS.size():
			var yaw := (v._joints[FighterVisual.TAIL_JOINTS[i]] as Node3D).rotation_degrees.y
			min_y[i] = minf(min_y[i], yaw)
			max_y[i] = maxf(max_y[i], yaw)
		samples_base.append((v._joints[&"tail_1"] as Node3D).rotation_degrees.y)
		samples_mid.append((v._joints[&"tail_3"] as Node3D).rotation_degrees.y)
		samples_tip.append((v._joints[&"tail_5"] as Node3D).rotation_degrees.y)
	var span_base := max_y[0] - min_y[0]
	var span_tip := max_y[4] - min_y[4]
	_check(span_base > 6.0 and span_tip > span_base * 1.4,
		"idle wiggle grows from base to tip (base %.1f deg, tip %.1f deg)" % [span_base, span_tip])
	# Travelling S-wave: base & mid are out of phase (near quadrature), base & tip bend opposite.
	var corr_mid := _corr(samples_base, samples_mid)
	var corr_tip := _corr(samples_base, samples_tip)
	_check(absf(corr_mid) < 0.5 and corr_tip < 0.0,
		"travelling S-wave phase lag (base-mid corr %.2f, base-tip corr %.2f)" % [corr_mid, corr_tip])
	# Charging speeds up the wiggle and lifts the tail.
	v.preview_set_charging(true)
	for f in 60:
		v._process(DT)
	_check(v._tail_hz > Tuning.anim.tail_wiggle_hz * 1.8,
		"charging speeds up tail wiggle (%.2f Hz vs idle %.2f Hz)" % [v._tail_hz, Tuning.anim.tail_wiggle_hz])
	v.queue_free()


## Walking speeds up wiggle, turning produces trailing inertial yaw lag, and
## dashing lifts the tail back.
func _test_walk_turn_dash_wiggle() -> void:
	var v := _make(&"dragon_clawer")
	var speed := v.preview_def.build_tuning(Tuning.fighter).walk_speed
	for f in 60:
		v.drive_walk(Vector2(0, speed), DT)
	_check(v._tail_hz > Tuning.anim.tail_wiggle_hz * 1.5,
		"walking speeds up tail wiggle (%.2f Hz)" % v._tail_hz)
	# Turning left (+turn_rate) lags the tail in -Y.
	var turn_rate := deg_to_rad(Tuning.anim.turn_full_rate_deg)
	for f in 45:
		v.drive_walk(Vector2.ZERO, DT, turn_rate)
	_check(v._tail_inertia < -8.0, "turning left trails tail in -Y (inertia %.1f deg)" % v._tail_inertia)
	# Dashing lifts the tail (-X).
	for f in 45:
		v.drive_walk(Vector2(0, speed * 2.0), DT, 0.0, 1)
	_check(v._tail_lift < -5.0, "dashing lifts tail back (lift %.1f deg)" % v._tail_lift)
	v.queue_free()


## Authored tail attacks (club_tail, tail_reaper, whip_tail) report uses_tail,
## fade procedural wiggle out during the strike, and sweep the tail weapon cleanly.
func _test_attack_tracks_and_blend() -> void:
	for track in [&"club_tail", &"tail_reaper", &"whip_tail"]:
		_check(MoveTracks.uses_tail(track), "%s reports uses_tail == true" % track)
	_check(not MoveTracks.uses_tail(&"claw_jab"), "claw_jab reports uses_tail == false")
	# Bulwark club_tail: sweeps wide horizontally at shin height and fades wiggle out.
	var bulwark := _make(&"dragon_bulwark")
	bulwark.snap_to_pose(MoveTracks.KEY_POSES[&"club_tail_load"])
	var p_load := _tip_pos(bulwark)
	bulwark.snap_to_pose(MoveTracks.KEY_POSES[&"club_tail_hit"])
	var p_hit := _tip_pos(bulwark)
	bulwark.snap_to_pose(MoveTracks.KEY_POSES[&"club_tail_over"])
	var p_over := _tip_pos(bulwark)
	var reach := Vector2(p_hit.x, p_hit.z).length()
	var sweep := p_load.distance_to(p_hit) + p_hit.distance_to(p_over)
	_check(reach > 1.1 and p_hit.y > 0.1 and p_hit.y < 0.9,
		"bulwark club_tail extends out at shin height (reach %.2f m, y %.2f m)" % [reach, p_hit.y])
	_check(sweep > 1.8, "bulwark club_tail sweeps wide arc (%.2f m)" % sweep)
	# Live drive_pose fades wiggle down during club_tail, then back up in idle.
	bulwark.preview_live = false
	var m := bulwark.preview_def.move(&"dragon_bulwark_club_tail")
	var idle := FighterVisual.POSES[&"idle"]
	for f in 30:
		bulwark.drive_pose(idle, DT, false)
	var w_idle := bulwark.tail_wiggle_weight()
	for f in m.startup + m.active:
		var pose := MoveTracks.sample(m.pose, MoveTracks.timeline_u(m, float(f)), idle)
		bulwark.drive_pose(pose, DT, true)
	var w_attack := bulwark.tail_wiggle_weight()
	for f in 40:
		bulwark.drive_pose(idle, DT, false)
	var w_after := bulwark.tail_wiggle_weight()
	_check(w_idle > 0.9 and w_attack < 0.15 and w_after > 0.85,
		"club_tail fades wiggle out and back in (idle %.2f -> hit %.2f -> after %.2f)" % [w_idle, w_attack, w_after])
	bulwark.queue_free()
	# Phantom whip_tail: lashes straight forward (-Z) at chest/head height without spinning body.
	var phantom := _make(&"dragon_phantom")
	phantom.snap_to_pose(MoveTracks.KEY_POSES[&"whip_tail_hit"])
	var tip_whip := _tip_pos(phantom)
	var spin_y := (phantom._joints[&"spin"] as Node3D).rotation_degrees.y
	_check(is_zero_approx(spin_y) and tip_whip.z < -0.5 and tip_whip.y > 0.9,
		"phantom whip_tail lashes forward high without spin (tip %s)" % tip_whip)
	phantom.queue_free()
	# Clawer tail_reaper: sweeps opposite spin direction at shin height.
	var clawer := _make(&"dragon_clawer")
	clawer.snap_to_pose(MoveTracks.KEY_POSES[&"tail_reaper_hit"])
	var tip_reaper := _tip_pos(clawer)
	var reaper_reach := Vector2(tip_reaper.x, tip_reaper.z).length()
	_check(reaper_reach > 0.95 and tip_reaper.y > 0.1 and tip_reaper.y < 0.85,
		"clawer tail_reaper sweeps low (reach %.2f m, y %.2f m)" % [reaper_reach, tip_reaper.y])
	clawer.queue_free()


## Floor clearance: across all 6 dragon generals, idle wiggle, walking, crouching,
## knockdown and club_tail keep the articulated tail above the floor.
func _test_floor_clearance() -> void:
	var poses: Array[StringName] = [&"idle", &"guard_low", &"duck", &"duck_curl", &"duck_wide",
		&"wakeup", &"backflip_load", &"backflip_land", &"defeat_orz"]
	for id in CharacterRegistry.all_ids():
		if not CharacterRegistry.is_general(id):
			continue
		var v := _make(id)
		var worst := INF
		var worst_pose := ""
		for p in poses:
			v.snap_to_pose(FighterVisual.POSES[p])
			v._ground_tail()
			FighterModel.sync_pose(v._skeleton, v._rig)
			var lo := _lowest_tail_y(v)
			if lo < worst:
				worst = lo
				worst_pose = String(p)
		var speed := v.preview_def.build_tuning(Tuning.fighter).walk_speed
		for f in 40:
			v.drive_walk(Vector2(0, speed), DT)
			var lo := _lowest_tail_y(v)
			if lo < worst:
				worst = lo
				worst_pose = "walk"
		for k in [&"club_tail_load", &"club_tail_hit", &"club_tail_over"]:
			v.snap_to_pose(MoveTracks.KEY_POSES[k])
			v._ground_tail()
			FighterModel.sync_pose(v._skeleton, v._rig)
			var lo := _lowest_tail_y(v)
			if lo < worst:
				worst = lo
				worst_pose = String(k)
		_check(worst >= -FLOOR_TOLERANCE,
			"%s tail stays above floor across poses & walk (lowest %.3f m in %s)" % [id, worst, worst_pose])
		# Knockdown: tail_2..tail_5 curl beside the body above the floor (not -0.85 m underground).
		v.snap_to_pose(FighterVisual.POSES[&"knockdown"])
		v._ground_tail()
		FighterModel.sync_pose(v._skeleton, v._rig)
		var distal := PackedInt32Array()
		for j in FighterVisual.TAIL_JOINTS.slice(1):
			distal.append(v._skeleton.find_bone(j))
		var kd_lo := INF
		for pt in FighterModel.posed_points(v._skeleton, distal):
			kd_lo = minf(kd_lo, pt.y)
		_check(kd_lo >= -FLOOR_TOLERANCE,
			"%s knockdown tail_2..tail_5 stays above floor (lowest %.3f m)" % [id, kd_lo])
		v.queue_free()


## Fallen: the tail comes out at the hip and lies on the floor beside the body,
## never up through it (the live match test checks a KO the same way).
func _test_fallen_tail_beside_body() -> void:
	for id in CharacterRegistry.all_ids():
		if not CharacterRegistry.is_general(id):
			continue
		var v := _make(id)
		v.snap_to_pose(FighterVisual.POSES[&"knockdown"])
		v._ground_tail()
		FighterModel.sync_pose(v._skeleton, v._rig)
		_check_fallen(v, "%s knockdown pose" % id)
		v.queue_free()


## Tail segments past the root: none of their vertices inside another body
## part (the first one leaves from under the hip, so hips and the chest's
## coat tails under them don't count for it), and none higher than the body
## lying there.
func _check_fallen(v: FighterVisual, what: String) -> void:
	var top := -INF
	var inside := {}
	var tail_top := -INF
	for j in FighterVisual.JOINTS + ([&"pelvis"] as Array[StringName]):
		var bone := v._skeleton.find_bone(j)
		if bone < 0 or j in FighterVisual.TAIL_JOINTS:
			continue
		var own := FighterModel.posed_points(v._skeleton, PackedInt32Array([bone]))
		if own.is_empty():
			continue
		var to_bone := (v._skeleton.global_transform * v._skeleton.get_bone_global_pose(bone)).affine_inverse()
		var box := AABB(to_bone * own[0], Vector3.ZERO)
		for p in own:
			box = box.expand(to_bone * p)
			top = maxf(top, p.y)
		for i in range(1, FighterVisual.TAIL_JOINTS.size()):
			if i == 1 and j in [&"pelvis", &"hip_l", &"hip_r", &"chest"]:
				continue
			var seg := v._skeleton.find_bone(FighterVisual.TAIL_JOINTS[i])
			for p in FighterModel.posed_points(v._skeleton, PackedInt32Array([seg])):
				tail_top = maxf(tail_top, p.y)
				if box.has_point(to_bone * p):
					inside["%s in %s" % [FighterVisual.TAIL_JOINTS[i], j]] = true
	_check(inside.is_empty(), "%s: tail clear of the body %s" % [what, inside.keys()])
	_check(tail_top < top, "%s: tail lies low (top %.2f m, body %.2f m)" % [what, tail_top, top])


## Real match: a dragon general wiggles in idle, gets its tail kicked on a hit,
## and stops wiggling when KO'd.
func _test_live_match_reactions() -> void:
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		p.character_id = &"dragon_bulwark" if i == 0 else &"brawler"
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	var f0: Fighter = d.fighters[0]
	var v0 := f0.get_node("Visual") as FighterVisual
	for t in 30:
		d.step()
		v0.record()
		v0._process(DT)
	_check(v0.has_tail() and v0.tail_wiggle_weight() > 0.9, "live match dragon wiggles in idle")
	# Hit reaction kicks the tail springs.
	v0._hit_reaction(f0.global_position + Vector3(0.4, 1.2, -0.4), false, false)
	var kicked := v0._springs.velocity(&"tail_5").length()
	_check(kicked > 100.0, "hit reaction kicks dragon tail springs (%.1f deg/s)" % kicked)
	# KO fades wiggle down to 0.
	f0.health = 0.0
	f0._enter(Fighter.State.KO)
	for t in 45:
		v0._process(DT)
	_check(v0.tail_wiggle_weight() < 0.05, "KO fades tail wiggle to 0 (%.3f)" % v0.tail_wiggle_weight())
	# Landed and settled, the tail lies beside the body.
	for t in 90:
		d.step()
		v0.record()
		v0._process(DT)
	_check(f0.current_pose() == &"knockdown", "KO'd dragon is down (%s)" % f0.current_pose())
	_check_fallen(v0, "live KO")
	d.queue_free()


static func _corr(a: Array[float], b: Array[float]) -> float:
	var dot := 0.0
	var na := 0.0
	var nb := 0.0
	for k in a.size():
		dot += a[k] * b[k]
		na += a[k] * a[k]
		nb += b[k] * b[k]
	return dot / maxf(sqrt(na * nb), 1e-6)
