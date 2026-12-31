extends Node
## Headless test for the match effects (VfxManager sprites, KiAura,
## KiBlastVisual, BeamVisual): every handled fighter event plays and
## finishes, effects only ever use the shared effect materials (no material
## or shader built per effect) and reuse pooled meshes, a quick repeat hit on
## the same victim plays a smaller burst, the ki aura flares up past full,
## settles and dies down after the charge, an ended ki blast / beam
## dissipates instead of vanishing (not during a rollback), a character's own
## hit look wears its fighter's colour, and the sprite shape / facing
## enums match the shader's constants.
##   godot --headless res://tests/vfx_test.tscn

const EVENTS: Array[StringName] = [
	&"hit", &"perfect_dodge", &"dodge", &"teleport", &"vanish", &"reappear", &"guard_break",
	&"push_off", &"ki_deflect", &"counter_guard", &"throw", &"throw_break", &"ground_bounce", &"taunt_done",
	&"ko", &"ultimate_start", &"ki_blast", &"beam", &"entry", &"downed", &"revived", &"lock_broken",
]

var _ok := true


func _check(cond: bool, what: String) -> void:
	if not cond:
		_ok = false
		printerr("FAIL: ", what)
	else:
		print("PASS ", what)


func _ready() -> void:
	_test_shader_enums()
	_test_no_instance_uniforms()
	await _test_events()
	await _test_hit_fx_colors()
	await _test_aura()
	await _test_projectile_visuals()
	await _test_projectile_fade()
	print("PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)


func _new_match() -> MatchDirector:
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
	return d


## Sprite shapes / facings in FxMaterials match the shader's constants.
func _test_shader_enums() -> void:
	var code := FileAccess.get_file_as_string("res://presentation/vfx/shaders/fx_sprite.gdshaderinc")
	var re := RegEx.create_from_string("const int (SHAPE|FACE)_(\\w+) = (\\d+);")
	var found := {}
	for m in re.search_all(code):
		found["%s_%s" % [m.get_string(1), m.get_string(2)]] = m.get_string(3).to_int()
	for k: String in FxMaterials.Shape.keys():
		_check(found.get("SHAPE_" + k, -1) == FxMaterials.Shape[k], "shader SHAPE_%s matches FxMaterials.Shape" % k)
	for k: String in FxMaterials.Facing.keys():
		_check(found.get("FACE_" + k, -1) == FxMaterials.Facing[k], "shader FACE_%s matches FxMaterials.Facing" % k)
	_check(found.size() == FxMaterials.Shape.size() + FxMaterials.Facing.size(), "no shader shape/facing missing from the enums")
	for fx: FxMaterials.Fx in FxMaterials.Fx.values():
		var m := FxMaterials.shared(fx)
		_check(m.shader != null and m.shader.code.length() > 0, "shared effect shader %d loads" % fx)
		_check(FxMaterials.shared(fx) == m, "shared effect material %d is built once" % fx)


func _test_events() -> void:
	var d := _new_match()
	var hub := MatchEventHub.new()
	add_child(hub)
	hub.bind_director(d)
	hub.watch(d.fighters)
	var vfx := VfxManager.new()
	add_child(vfx)
	vfx.setup(hub)
	var victim := d.fighters[1]
	var chest := victim.global_position + Vector3.UP
	for kind in EVENTS:
		var data := {"slot": victim.slot, "position": chest, "attacker_slot": 0, "heavy": true}
		vfx._on_fighter_event(victim, kind, data)
		_check(kind == &"perfect_dodge" or kind == &"dodge" or vfx.active_count() > 0, "%s plays an effect" % kind)
		_check(_own_effect_materials(vfx), "%s gives each effect mesh its own material on a shared shader" % kind)
		await _settle(vfx)
	# A heavy hit is the busiest effect: replaying it must reuse the pool.
	var before := vfx.get_child_count()
	for i in 3:
		vfx._on_fighter_event(victim, &"hit", {"slot": victim.slot, "position": chest, "heavy": true})
		await _settle(vfx)
	_check(vfx.get_child_count() == before, "repeat hits reuse pooled sprites (no new nodes)")
	# Quick repeat hit on one victim (beam multi-hit): a smaller burst.
	vfx._on_fighter_event(victim, &"hit", {"slot": victim.slot, "position": chest, "heavy": true})
	var first := vfx.active_count()
	vfx._on_fighter_event(victim, &"hit", {"slot": victim.slot, "position": chest, "heavy": true})
	var second := vfx.active_count() - first
	_check(second > 0 and second < first, "a repeat hit within hit_repeat_window plays a smaller burst (%d < %d)" % [second, first])
	await _settle(vfx)
	await _test_fall_dust(vfx, victim)
	vfx.queue_free()
	hub.queue_free()
	d.queue_free()
	await get_tree().process_frame


## A character's own hit look (CharacterDef.hit_fx) and Bulk's clap wear the
## colour its fighter does (a versus pick, story's enemy colour), first hits
## and quick repeats alike, not one fixed per character.
func _test_hit_fx_colors() -> void:
	var d := _new_match()
	var hub := MatchEventHub.new()
	add_child(hub)
	hub.bind_director(d)
	hub.watch(d.fighters)
	var vfx := VfxManager.new()
	add_child(vfx)
	vfx.setup(hub)
	var attacker := d.fighters[0]
	var victim := d.fighters[1]
	for id: StringName in [&"bulk", &"sprite", &"titan"]:
		attacker.def = CharacterRegistry.load_def(id)
		for color: Color in [Tuning.colors.enemy_color, Tuning.colors.color(1), Tuning.colors.color(5)]:
			attacker.body_color = color
			for heavy: bool in [false, true]:
				vfx.clear()
				var data := {"slot": attacker.slot, "position": victim.global_position + Vector3.UP,
						"attacker_slot": attacker.slot, "victim_slot": victim.slot, "heavy": heavy}
				for hit: String in ["hit", "repeat hit"]:
					var from := vfx._active.size()
					vfx._on_fighter_event(attacker, &"hit", data)
					_check(_wears(vfx, from, color), "%s's %s %s wears #%s" % [id,
							"heavy" if heavy else "light", hit, color.to_html(false)])
			if id == &"bulk":
				vfx.clear()
				vfx._on_fighter_event(attacker, &"clap", {"slot": attacker.slot,
						"position": attacker.global_position, "radius": 2.0})
				_check(_wears(vfx, 0, color), "the clap wears #%s" % color.to_html(false))
	vfx.queue_free()
	hub.queue_free()
	d.queue_free()
	await get_tree().process_frame


## Whether the effects from index `from` on are all `color`'s hue (white-hot
## cores and dust aside), and at least one is.
func _wears(vfx: VfxManager, from: int, color: Color) -> bool:
	var seen := 0
	for i in range(from, vfx._active.size()):
		var c: Color = vfx._active[i].color
		if c.s < 0.01 or is_equal_approx(c.h, Tuning.vfx.dust_color.h):
			continue
		var off := absf(c.h - color.h)
		if minf(off, 1.0 - off) > 0.02:
			return false
		seen += 1
	return seen > 0


## A body falling flat (land, body) kicks up dodge-style dust along the
## body, sized by the character's body_scale; landing on the feet doesn't.
func _test_fall_dust(vfx: VfxManager, f: Fighter) -> void:
	var feet := f.global_position
	vfx._on_fighter_event(f, &"land", {"slot": f.slot, "position": feet, "body": false})
	_check(vfx.active_count() == 0, "landing on the feet kicks up no fall dust")
	vfx._on_fighter_event(f, &"land", {"slot": f.slot, "position": feet, "body": true})
	_check(vfx.active_count() > 0, "a body falling flat kicks up dust")
	await _settle(vfx)
	vfx._on_fighter_event(f, &"dodge_land", {"slot": f.slot, "position": feet})
	_check(vfx.active_count() == Tuning.vfx.dodge_dust_count,
		"a backflip landing kicks up dodge dust (%d puffs)" % vfx.active_count())
	await _settle(vfx)
	var small := _fall_dust_extent(vfx, feet, Vector3(0.78, 0.8, 0.78))
	await _settle(vfx)
	var big := _fall_dust_extent(vfx, feet, Vector3(1.45, 1.02, 1.4))
	await _settle(vfx)
	_check(big.x > small.x, "a bigger body spreads its fall dust further (%.2f > %.2f m)" % [big.x, small.x])
	_check(big.y > small.y, "a bigger body throws bigger puffs (%.2f > %.2f m)" % [big.y, small.y])
	_check(big.z >= small.z, "a bigger body throws at least as many puffs (%d >= %d)" % [big.z, small.z])


## Plays fall dust for `body_scale` at `feet`: (farthest puff start from the
## feet, mean puff size, puff count).
func _fall_dust_extent(vfx: VfxManager, feet: Vector3, body_scale: Vector3) -> Vector3:
	vfx.fall_dust(feet, Vector3.FORWARD, body_scale)
	var far := 0.0
	var size := 0.0
	for fx: VfxManager.Fx in vfx._active:
		far = maxf(far, Vector2(fx.pos_from.x - feet.x, fx.pos_from.z - feet.z).length())
		size += fx.size_from.x
	return Vector3(far, size / maxf(vfx._active.size(), 1), vfx._active.size())


func _settle(vfx: VfxManager) -> void:
	for i in 60:  # up to 3 s of real time (headless frames can be very short)
		if vfx.active_count() == 0:
			return
		await get_tree().create_timer(0.05).timeout
	_check(vfx.active_count() == 0, "effects finish")


## Every effect mesh under `root` draws with its own ShaderMaterial on one of
## the shared effect shaders (no shader per effect, so nothing compiles), and
## no two meshes share a material: per-effect values are plain uniforms on
## it, not instance uniforms (broken on the web build, see FxMaterials).
func _own_effect_materials(root: Node) -> bool:
	var shaders: Array[Shader] = []
	var templates: Array[Material] = []
	for fx: FxMaterials.Fx in FxMaterials.Fx.values():
		shaders.append(FxMaterials.shared(fx).shader)
		templates.append(FxMaterials.shared(fx))
	var seen := {}
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if gi.get_parent().name == "MaterialWarmUp" or gi.get_parent().name == "Afterimage" \
				or gi.get_parent() is Skeleton3D:
			continue
		var m := gi.material_override as ShaderMaterial
		if m == null or not m.shader in shaders or m in templates or seen.has(m):
			printerr("  effect mesh %s: material %s" % [gi.get_path(), gi.material_override])
			return false
		seen[m] = true
	return true


## Effect shaders take per-effect values as plain uniforms: `instance
## uniform`s come out zeroed or swapped with another mesh's on the web build
## (Compatibility on WebGL 2: a black ki blast, invisible auras / vanishes).
func _test_no_instance_uniforms() -> void:
	var dir := "res://presentation/vfx/shaders/"
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gdshader") or f.ends_with(".gdshaderinc"):
			var code := FileAccess.get_file_as_string(dir + f)
			_check(not code.contains("instance uniform"), "%s declares no instance uniform" % f)


func _test_aura() -> void:
	var v := Tuning.vfx
	var aura := KiAura.new()
	add_child(aura)
	aura.setup(Color.ORANGE, Vector3.ONE)
	_check(_own_effect_materials(aura), "aura gives each effect mesh its own material on a shared shader")
	var dt := 1.0 / 60.0
	aura.update(dt, false, false, true)
	_check(not aura.visible, "aura hidden before charging")
	var peak := 0.0
	var t := 0.0
	while t < v.aura_ramp_in * 4.0:
		aura.update(dt, true, false, true)
		peak = maxf(peak, aura.power())
		t += dt
	_check(aura.visible, "aura shows while charging")
	_check(peak > 1.0, "aura flares up past full power when the charge starts (%.2f)" % peak)
	_check(is_equal_approx(aura.power(), 1.0), "aura settles at full power (%.2f)" % aura.power())
	aura.update(dt, true, false, false)
	_check(not aura.visible, "aura hidden while the body is (vanished)")
	aura.update(dt, false, false, true)
	_check(aura.visible and aura.power() < 1.0, "aura dies down instead of popping out")
	t = 0.0
	while t < v.aura_ramp_out + dt:
		aura.update(dt, false, false, true)
		t += dt
	_check(not aura.visible and aura.power() == 0.0, "aura gone after aura_ramp_out")
	aura.queue_free()
	await get_tree().process_frame


## A ki blast and a beam build their looks from shared materials only.
func _test_projectile_visuals() -> void:
	var d := _new_match()
	var f := d.fighters[0]
	f.ki = f.ki_max()
	var blast_move := f.def.move(f.def.ki_blast).spawn_move
	var blast := KiBlast.new()
	d.spawn_entity(blast)
	blast.launch(f, blast_move, f.global_position + Vector3.UP, d.fighters[1].global_position + Vector3.UP)
	await get_tree().process_frame
	_check(blast.find_children("*", "KiBlastVisual", true, false).size() == 1, "ki blast has its visual")
	_check(_own_effect_materials(blast), "ki blast gives each effect mesh its own material on a shared shader")
	var beam_move := f.def.move(f.def.super2).spawn_move
	var beam := Beam.new()
	d.spawn_entity(beam)
	beam.fire(f, beam_move, 0)
	await get_tree().process_frame
	_check(_own_effect_materials(beam), "beam gives each effect mesh its own material on a shared shader")
	d.queue_free()
	await get_tree().process_frame


## A ki blast / beam leaving the sim hands its visual to the VfxManager,
## which lets it dissipate where it was drawn and then frees it; nothing is
## taken over while a rollback rewinds (the resim would draw it twice).
func _test_projectile_fade() -> void:
	var d := _new_match()
	var hub := MatchEventHub.new()
	add_child(hub)
	hub.bind_director(d)
	var vfx := VfxManager.new()
	add_child(vfx)
	vfx.setup(hub)
	var f := d.fighters[0]
	var blast_move := f.def.move(f.def.ki_blast).spawn_move
	var blast := KiBlast.new()
	d.spawn_entity(blast)
	blast.launch(f, blast_move, f.global_position + Vector3.UP, d.fighters[1].global_position + Vector3.UP)
	await get_tree().process_frame
	var look := blast.find_children("*", "KiBlastVisual", true, false)[0] as KiBlastVisual
	var drawn := look.global_position
	blast.sim_dead = true
	d.step()
	_check(not is_instance_valid(blast) or not blast.is_inside_tree(), "dead blast leaves the sim")
	_check(is_instance_valid(look) and look.get_parent() == vfx and look.is_dissipating(),
			"its visual stays behind under the VfxManager, dissipating")
	_check(is_instance_valid(look) and look.global_position.distance_to(drawn) < 0.01,
			"the fade starts where the blast was drawn")
	# Caster is in no move: the beam ends on its first tick.
	var beam := Beam.new()
	d.spawn_entity(beam)
	beam.fire(f, f.def.move(f.def.super2).spawn_move, f.current_move_serial())
	await get_tree().process_frame
	var beam_look := beam.find_children("*", "BeamVisual", true, false)[0] as BeamVisual
	for k in 30:  # give it length before it ends
		beam._grow()
	beam_look.refresh()
	d.step()
	_check(is_instance_valid(beam_look) and beam_look.get_parent() == vfx and beam_look.is_dissipating(),
			"an ended beam dissipates too")
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(beam_look):
		var shells := 0
		var swelled := true
		for i in beam_look._fade_parts.size():
			if beam_look._fade_kind[i] != BeamVisual._Part.SHELL:
				continue
			shells += 1
			var mi: MeshInstance3D = beam_look._fade_parts[i]
			swelled = swelled and mi.transform.basis.x.length() >= beam_look._fade_base[i].basis.x.length() - 0.0001
		_check(shells > 2, "the fading beam is cut into pieces (%d shells)" % shells)
		_check(swelled, "every fading beam flame swells, none thins like a core")
	_check(is_instance_valid(look) and look.visible, "the blast is still drawn mid-fade")
	var v := Tuning.vfx
	await get_tree().create_timer(maxf(v.blast_fade_time, v.beam_fade_time) + 0.25).timeout
	_check(not is_instance_valid(look), "the faded blast frees itself")
	_check(not is_instance_valid(beam_look), "the faded beam frees itself")
	# Rewinding: removals are not shown.
	var again := KiBlast.new()
	d.spawn_entity(again)
	again.launch(f, blast_move, f.global_position + Vector3.UP, d.fighters[1].global_position + Vector3.UP)
	await get_tree().process_frame
	again.sim_dead = true
	d.resimulating = true
	d.step()
	d.resimulating = false
	_check(vfx.find_children("*", "KiBlastVisual", true, false).is_empty(), "no fade for a removal during a resim")
	vfx.queue_free()
	hub.queue_free()
	d.queue_free()
	await get_tree().process_frame
