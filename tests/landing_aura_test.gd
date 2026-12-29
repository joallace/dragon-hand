extends Node
## FighterVisual procedural polish (docs/animation_roadmap.md step 6):
## - ki aura pulse: one breath cycle drives the body and the aura; charging
##   ki it eases to the faster, deeper charge breath (the cycle never jumps)
##   and the aura's flames swell and brighten on each in-breath;
## - landing squash: coming down on its feet from a jump, the body dips and
##   springs back (feet kept on the floor by the foot IK), harder from a
##   faster fall; a knockdown landing doesn't squash.
##   godot --headless res://tests/landing_aura_test.tscn

const B := InputFrame.Btn
const DT := 1.0 / 60.0

var _ok := true


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_ok = false


func _ready() -> void:
	# The idle's own sink between the feet, held still: this measures landings.
	Tuning.anim.stance_dip = 0.0
	_test_breath_rate()
	_test_charge_pulse()
	_test_landing_squash()
	print("LANDING AURA TEST %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit(0 if _ok else 1)


## Match in FIGHT with two fighters on ScriptedInput, no round timer, 3 m apart.
func _new_match() -> MatchDirector:
	for c in get_children():
		c.free()
	var cfg := MatchConfig.from_defaults()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.input_kind = PlayerSlotConfig.InputKind.CPU
		cfg.players.append(p)
	var d := MatchDirector.new()
	d.auto_step = false
	add_child(d)
	d.setup(cfg)
	for i in 2:
		d.sources[i] = ScriptedInput.new()
	while d.phase != MatchDirector.Phase.FIGHT:
		d.step()
	for i in 2:
		var pos := Vector3(0, 0, 1.5 if i == 0 else -1.5)
		d.fighters[i].reset_for_round(Transform3D(Basis.looking_at(-pos.normalized()), pos))
		(d.sources[i] as ScriptedInput).start_tick = d.tick + 1
	return d


func _visual(f: Fighter) -> FighterVisual:
	return f.get_node(^"Visual") as FighterVisual


## One sim tick and one 60 Hz drawn frame for every fighter.
func _tick(d: MatchDirector, n := 1) -> void:
	for i in n:
		d.step()
		for f in d.fighters:
			_visual(f).record()  # the physics frame's SmoothedVisual record
			_visual(f)._process(DT)


## Breath crossings upward through 0 in `samples` (one per cycle).
func _cycles(samples: Array[float]) -> int:
	var n := 0
	for i in range(1, samples.size()):
		if samples[i - 1] < 0.0 and samples[i] >= 0.0:
			n += 1
	return n


func _test_breath_rate() -> void:
	var a := Tuning.anim
	var v := FighterVisual.new()
	add_child(v)
	var idle: Array[float] = []
	for i in 600:
		v._advance_breath(DT, false)
		idle.append(v.breath())
	var charge: Array[float] = []
	var worst_step := 0.0
	var last := v.breath()
	for i in 600:
		v._advance_breath(DT, true)
		worst_step = maxf(worst_step, absf(v.breath() - last))
		last = v.breath()
		charge.append(v.breath())
	var idle_n := _cycles(idle)
	var charge_n := _cycles(charge)
	print("10 s idle: %d breaths, 10 s charging: %d breaths" % [idle_n, charge_n])
	_check(absi(idle_n - roundi(10.0 * a.breath_hz)) <= 1, "idle breathes at breath_hz (%d in 10 s)" % idle_n)
	_check(absi(charge_n - roundi(10.0 * a.charge_breath_hz)) <= 1,
		"charging breathes at charge_breath_hz (%d in 10 s)" % charge_n)
	# One 60 Hz frame at the charge rate moves the breath at most 2*PI*hz/60.
	var cap := TAU * a.charge_breath_hz * DT * 1.05
	_check(worst_step <= cap, "switching to the charge breath never jumps the cycle (step %.3f <= %.3f)" % [worst_step, cap])
	# The depth eases in too: no frame jumps the breath's depth.
	var mix_steps := 0.0
	var mix := v._charge_mix
	for i in 120:
		v._advance_breath(DT, i < 60)
		mix_steps = maxf(mix_steps, absf(v._charge_mix - mix))
		mix = v._charge_mix
	_check(mix_steps < 0.1, "the charge breath's depth eases in and out (largest step %.3f)" % mix_steps)
	v.free()


func _test_charge_pulse() -> void:
	var d := _new_match()
	var f := d.fighters[0]
	var v := _visual(f)
	f.ki = 0.0
	(d.sources[0] as ScriptedInput).press(1, B.CHARGE, 400)
	_tick(d, 30)
	_check(f.current_state_name() == &"charge" and f.is_gaining_ki(), "holding CHARGE charges ki (%s)" % f.current_state_name())
	var aura := v._aura
	var sizes: Array[float] = []
	var breaths: Array[float] = []
	var in_step := true
	var torso: Array[float] = []
	for i in 240:
		_tick(d)
		if f.current_state_name() != &"charge":
			break
		sizes.append(aura.pulse_size())
		breaths.append(v.breath())
		torso.append((v._joints[&"torso"] as Node3D).rotation_degrees.x)
		# The shells drawn this frame: the outer one at the breath's size.
		in_step = in_step and is_equal_approx(aura._outer.scale.x, 1.0 + Tuning.vfx.aura_pulse_size * v.breath())
	_check(aura.visible, "the aura burns while charging")
	var lo: float = sizes.min()
	var hi: float = sizes.max()
	var want := Tuning.vfx.aura_pulse_size
	print("charging: aura size %.3f..%.3f, %d breaths in %d frames, torso pitch %.1f..%.1f"
		% [lo, hi, _cycles(breaths), sizes.size(), torso.min(), torso.max()])
	_check(hi > 1.0 + want * 0.9 and lo < 1.0 - want * 0.9, "the aura swells and shrinks by aura_pulse_size (%.3f..%.3f)" % [lo, hi])
	_check(in_step, "the aura pulses in step with the breath (swells on the in-breath)")
	_check(_cycles(breaths) >= 4, "several charge breaths in 4 s (%d)" % _cycles(breaths))
	var heave: float = torso.max() - torso.min()
	_check(heave > Tuning.anim.breath_deg * 2.0 * 1.5, "the charging chest heaves deeper than the idle breath (%.1f deg)" % heave)


## Drawn root height (body space, m) of fighter `f`'s body.
func _root_y(f: Fighter) -> float:
	return _visual(f)._body.position.y


func _test_landing_squash() -> void:
	var d := _new_match()
	var f := d.fighters[0]
	var v := _visual(f)
	_tick(d, 60)
	var stand := _root_y(f)
	var src := d.sources[0] as ScriptedInput
	src.press(d.tick - src.start_tick + 1, B.JUMP)
	var landed := -1
	for i in 120:
		_tick(d)
		if landed < 0 and i > 2 and not f.is_airborne():
			landed = i
			break
	_check(landed > 0, "the jump comes down (frame %d)" % landed)
	var k := v.last_land_scale()
	print("landing squash scale %.2f" % k)
	_check(k > Tuning.anim.land_min_scale + 0.1, "a jump's fall is measured: it squashes above the minimum (%.2f)" % k)
	var low := INF
	var lowest_boot := INF
	for i in 40:
		_tick(d)
		low = minf(low, _root_y(f))
		lowest_boot = minf(lowest_boot, _lowest_boot(v))
	var dip := stand - low
	_tick(d, 60)
	var after := _root_y(f)
	print("landing: root dips %.3f m, back to %.3f (standing %.3f), lowest boot %.3f" % [dip, after, stand, lowest_boot])
	_check(dip > 0.04, "landing dips the body (%.3f m)" % dip)
	_check(absf(after - stand) < 0.01, "the body springs back to the stance (%.3f vs %.3f)" % [after, stand])
	_check(lowest_boot > -0.03, "the boots stay out of the floor through the dip (%.3f)" % lowest_boot)
	# A short drop squashes less than a fast fall, never below the minimum.
	_check(FighterVisual.land_scale(1.0) < FighterVisual.land_scale(5.0)
		and FighterVisual.land_scale(0.0) == Tuning.anim.land_min_scale
		and FighterVisual.land_scale(100.0) == 1.0, "a slower fall squashes less, clamped to land_min_scale..1")
	# A knocked-down body landing doesn't squash (it has its own fall).
	var lands: Array[bool] = []
	f.event.connect(func(kind: StringName, data: Dictionary) -> void:
		if kind == &"land":
			lands.append(data.get("body", false)))
	var squashes := v.last_land_scale()
	v._last_land_scale = 0.0
	f._enter(Fighter.State.KNOCKDOWN)
	f._land_frame = -1
	f.global_position.y = 1.0
	f._vel = Vector3(0, 3.0, 0)
	for i in 120:
		_tick(d)
		if not lands.is_empty():
			break
	_check(lands == [true], "the knockdown comes down as a body landing (%s)" % [lands])
	_check(v.last_land_scale() == 0.0, "a body landing (knockdown) doesn't squash (scale %.2f, jump's %.2f)"
		% [v.last_land_scale(), squashes])


## Lowest point (world y) of either boot of `v`'s model.
func _lowest_boot(v: FighterVisual) -> float:
	v._ensure_soles()
	var low := INF
	for i in 2:
		var an := v._joints[FighterVisual.LEG_JOINTS[i][2]] as Node3D
		for p in v._sole_points[i]:
			low = minf(low, (an.global_transform * p).y)
	return low
