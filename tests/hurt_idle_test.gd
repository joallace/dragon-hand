extends Node
## Hurt idle (FighterVisual "idle_hurt", AnimTuning hurt_breath_*): on a real
## match, a fighter idling with health above its last bar stands in the
## normal stance; dropped to its last bar (HudHealthBar.is_low_health) it
## slumps into the hurt idle and pants (hurt_breath_hz, deeper), the breath
## easing over without jumping the cycle; healed back it returns to the
## normal stance; charging ki on the last bar still breathes the charge
## breath; and the match HUD's bar glows for the hurt fighter only. Also the
## healthy idle's guard and its rock between the feet (AnimTuning stance_*).
##   godot --headless res://tests/hurt_idle_test.tscn

const B := InputFrame.Btn
const DT := 1.0 / 60.0

var _ok := true


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		_ok = false


func _ready() -> void:
	_test_stance()
	_test_fighting_stance()
	_test_charge_on_last_bar()
	await _test_hud_glow()
	print("HURT IDLE TEST %s" % ("PASS" if _ok else "FAIL"))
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


func _tick(d: MatchDirector, n := 1) -> void:
	for i in n:
		d.step()
		for f in d.fighters:
			_visual(f).record()
			_visual(f)._process(DT)


## Drawn torso joint rotation (deg) of `v`.
func _torso(v: FighterVisual) -> Vector3:
	return (v._joints[&"torso"] as Node3D).rotation_degrees


## Upward breath crossings over `n` drawn frames.
func _breaths(d: MatchDirector, v: FighterVisual, n: int) -> int:
	var count := 0
	var last := v.breath()
	for i in n:
		_tick(d)
		var b := v.breath()
		if last < 0.0 and b >= 0.0:
			count += 1
		last = b
	return count


func _test_stance() -> void:
	var a := Tuning.anim
	var d := _new_match()
	var f := d.fighters[0]
	var v := _visual(f)
	var n := HudHealthBar.bars_of(f)
	_check(n > 1, "the default character has several bars (%d)" % n)
	_tick(d, 90)
	_check(f.current_state_name() == &"idle", "standing idle (%s)" % f.current_state_name())
	_check(not v.is_hurt_idle(), "full health: normal idle")
	var calm := _breaths(d, v, 600)
	var upright := _torso(v)
	# Down to the last bar (health is sim state; the visual only reads it).
	f._set_health(f.tuning.max_health / n * 0.5)
	_check(HudHealthBar.fighter_low_health(f), "half of the last bar is low health")
	var worst_step := 0.0
	var last := v.breath()
	for i in 120:
		_tick(d)
		worst_step = maxf(worst_step, absf(v.breath() - last))
		last = v.breath()
	_check(v.is_hurt_idle(), "last bar: hurt idle")
	var cap := TAU * a.hurt_breath_hz * DT * 1.05
	_check(worst_step <= cap, "into the pant the breath never jumps (step %.3f <= %.3f)" % [worst_step, cap])
	var slumped := _torso(v)
	print("torso x: upright %.1f, hurt %.1f" % [upright.x, slumped.x])
	# On this rig torso +X tilts back: the hurt stance hunches forward.
	_check(slumped.x < upright.x - 8.0, "hurt idle hunches forward (torso %.1f vs %.1f)" % [slumped.x, upright.x])
	var pant := _breaths(d, v, 600)
	print("10 s: %d calm breaths, %d hurt breaths" % [calm, pant])
	_check(absi(calm - roundi(10.0 * a.breath_hz)) <= 1, "calm idle breathes at breath_hz (%d)" % calm)
	_check(absi(pant - roundi(10.0 * a.hurt_breath_hz)) <= 1, "hurt idle pants at hurt_breath_hz (%d)" % pant)
	_check(v._hurt_mix > 0.95 and v._charge_depth() > 1.5, "the pant is deeper (depth %.2f)" % v._charge_depth())
	# Healed off the last bar: back to the normal stance.
	f._set_health(f.tuning.max_health)
	_tick(d, 120)
	_check(not v.is_hurt_idle() and v._hurt_mix < 0.05, "healed: normal idle again")
	_check(absf(_torso(v).x - upright.x) < 4.0, "healed: upright again (torso %.1f)" % _torso(v).x)
	# Walking on the last bar keeps the hurt upper body.
	f._set_health(f.tuning.max_health / n * 0.5)
	(d.sources[0] as ScriptedInput).stick_at_tick(d.tick + 1, d.tick + 61, Vector2(1, 0))
	_tick(d, 30)
	_check(f.current_state_name() == &"walk" and v.is_hurt_idle(), "walking on the last bar: hurt stance (%s)" % f.current_state_name())


## The idle is a bladed guard, not mirrored arms: the lead fist well ahead
## of the rear one; it rocks between the feet with the fists drifting apart
## in time, and the boots never slide under it.
func _test_fighting_stance() -> void:
	var d := _new_match()
	var v := _visual(d.fighters[0])
	_tick(d, 90)
	var joints: Array[StringName] = [&"an_l", &"an_r", &"wr_l", &"wr_r", &"hip_l"]
	var lo := {}
	var hi := {}
	var ahead := INF
	for i in 180:
		_tick(d)
		for j in joints:
			var p := v.to_local((v._joints[j] as Node3D).global_position)
			lo[j] = p.min(lo.get(j, p))
			hi[j] = p.max(hi.get(j, p))
		var lead := v.to_local((v._joints[&"wr_l"] as Node3D).global_position)
		var rear := v.to_local((v._joints[&"wr_r"] as Node3D).global_position)
		ahead = minf(ahead, rear.z - lead.z)
	_check(ahead > 0.15, "the lead fist stays ahead of the rear one (%.2f m)" % ahead)
	for j: StringName in [&"an_l", &"an_r"]:
		var slide := Vector2(hi[j].x - lo[j].x, hi[j].z - lo[j].z).length()
		_check(slide < 0.01, "idle: %s doesn't slide (%.4f m)" % [j, slide])
	var rock: float = hi[&"hip_l"].z - lo[&"hip_l"].z
	_check(rock > Tuning.anim.stance_rock, "the hips rock between the feet (%.3f m)" % rock)
	for j: StringName in [&"wr_l", &"wr_r"]:
		_check((hi[j] - lo[j]).length() > 0.02, "%s drifts (%.3f m)" % [j, (hi[j] - lo[j]).length()])


func _test_charge_on_last_bar() -> void:
	var a := Tuning.anim
	var d := _new_match()
	var f := d.fighters[0]
	var v := _visual(f)
	f._set_health(f.tuning.max_health / HudHealthBar.bars_of(f) * 0.5)
	f.ki = 0.0
	(d.sources[0] as ScriptedInput).press_at_tick(d.tick + 1, B.CHARGE, 900)
	_tick(d, 120)
	_check(f.current_state_name() == &"charge", "charging on the last bar (%s)" % f.current_state_name())
	_check(not v.is_hurt_idle() and v._hurt_mix < 0.05, "charging: the charge breath, not the pant")
	_check(is_equal_approx(v._breath_hz, a.charge_breath_hz), "charge breath rate (%.2f)" % v._breath_hz)


func _test_hud_glow() -> void:
	for c in get_children():
		c.free()
	var cfg := MatchConfig.new()
	cfg.round_time_seconds = 0
	for i in 2:
		var p := PlayerSlotConfig.new()
		p.slot = i
		p.device_kind = Bindings.Kind.KEYBOARD
		cfg.players.append(p)
	Game.current_config = cfg
	var m := (load(Game.SCENE_MATCH) as PackedScene).instantiate()
	add_child(m)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: MatchHud = m.find_children("*", "MatchHud", true, false)[0]
	var hurt: Fighter = m.director.fighters[0]
	hurt._set_health(hurt.tuning.max_health / HudHealthBar.bars_of(hurt) * 0.5)
	var peak := [0.0, 0.0]
	for i in 90:
		await get_tree().process_frame
		for f: Fighter in m.director.fighters:
			var hb: HudHealthBar = hud.panels[f.slot]["health"]
			peak[f.slot] = maxf(peak[f.slot], hb.glow_strength())
	_check(peak[0] > 0.5, "P1 on the last bar: its health bar glows (peak %.2f)" % peak[0])
	_check(peak[1] == 0.0, "P2 at full health: no glow")
	m.queue_free()
	await get_tree().process_frame
