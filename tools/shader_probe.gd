extends Node3D
## Renderer feature probe for the effect shaders: one cell per case, each a
## mesh that should come out GREEN (red / missing = that feature is broken
## on this renderer). Cases cover the bits the effect shaders lean on
## (instance uniforms of each type, TIME, varyings, alpha) and then the real
## effect shaders on their own materials, as the game uses them. The
## instance-uniform cells are kept on purpose: on the web build they come
## out wrong once several instances exist (why FxMaterials doesn't use them). Meant for the web build (Compatibility on WebGL 2),
## where native Compatibility can't reproduce driver quirks:
##   HEADLESS=0 tools/web_tools.sh tool=shader_probe
## Desktop: godot res://tools/shader_probe.tscn [--rendering-method
## gl_compatibility] -- out=<dir>.  Prints SHADER_PROBE lines (and, on web, a
## VFX_SHOT line with the screenshot); cell order = CASES.

const GREEN := Color(0.1, 0.9, 0.2)
const HEAD := "shader_type spatial;\nrender_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;\n"

## [name, extra header, vertex body, fragment body, instance params]
const CASES := [
	["plain", "", "", "ALBEDO = vec3(0.1, 0.9, 0.2);", {}],
	["inst_vec4", "instance uniform vec4 c : source_color = vec4(1.0, 0.0, 0.0, 1.0);", "",
			"ALBEDO = c.rgb;", {"c": GREEN}],
	["inst_float", "instance uniform float f = 0.0;", "",
			"ALBEDO = f > 0.5 ? vec3(0.1, 0.9, 0.2) : vec3(1.0, 0.0, 0.0);", {"f": 1.0}],
	["inst_int", "instance uniform int i = 0;", "",
			"ALBEDO = i == 3 ? vec3(0.1, 0.9, 0.2) : (i == 0 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));", {"i": 3}],
	["inst_int_vtx", "instance uniform int i = 0;\nvarying float v_ok;",
			"v_ok = i == 3 ? 1.0 : 0.0;",
			"ALBEDO = mix(vec3(1.0, 0.0, 0.0), vec3(0.1, 0.9, 0.2), v_ok);", {"i": 3}],
	["inst_vec3", "instance uniform vec3 d = vec3(0.0);", "",
			"ALBEDO = d.y > 0.5 ? vec3(0.1, 0.9, 0.2) : vec3(1.0, 0.0, 0.0);", {"d": Vector3(0, 1, 0)}],
	["inst_many", "instance uniform vec4 c : source_color = vec4(1.0);\ninstance uniform float p = 0.0;\ninstance uniform int s = 0;\ninstance uniform int fa = 0;\ninstance uniform float se = 0.0;\ninstance uniform float sp = 0.0;\ninstance uniform vec3 d = vec3(0.0);\ninstance uniform float pu = 0.0;", "",
			"bool ok = p > 0.4 && s == 2 && fa == 1 && se > 0.2 && sp > 1.0 && d.x > 0.5 && pu > 0.05;\nALBEDO = ok ? c.rgb : vec3(1.0, 0.0, 0.0);",
			{"c": GREEN, "p": 0.5, "s": 2, "fa": 1, "se": 0.3, "sp": 2.0, "d": Vector3(1, 0, 0), "pu": 0.1}],
	["time", "", "", "ALBEDO = TIME > 0.0 ? vec3(0.1, 0.9, 0.2) : vec3(1.0, 0.0, 0.0);", {}],
	["alpha", "", "", "ALBEDO = vec3(0.1, 0.9, 0.2); ALPHA = 0.8;", {}],
	["vtx_time", "instance uniform vec4 c : source_color = vec4(1.0, 0.0, 0.0, 1.0);",
			"VERTEX *= 1.0 + 0.01 * sin(TIME);", "ALBEDO = c.rgb;", {"c": GREEN}],
]

## Real shared materials: [name, Fx, mesh ("sphere"/"quad"), instance params]
const FX_CASES := [
	["fx_core", FxMaterials.Fx.ENERGY_CORE, "sphere", {"fx_color": GREEN}],
	["fx_shell", FxMaterials.Fx.ENERGY_SHELL, "sphere", {"fx_color": GREEN}],
	["fx_aura", FxMaterials.Fx.AURA, "sphere", {"fx_color": GREEN, "fx_power": 1.0}],
	["fx_burst", FxMaterials.Fx.BURST, "sphere", {"fx_color": GREEN}],
	["fx_ring", FxMaterials.Fx.SPRITE, "quad", {"fx_color": GREEN, "fx_shape": FxMaterials.Shape.RING, "fx_progress": 0.3}],
	["fx_streak", FxMaterials.Fx.SPRITE, "quad", {"fx_color": GREEN, "fx_shape": FxMaterials.Shape.STREAK}],
	["fx_flare", FxMaterials.Fx.SPRITE, "quad", {"fx_color": GREEN, "fx_shape": FxMaterials.Shape.FLARE}],
	["fx_puff", FxMaterials.Fx.SPRITE, "quad", {"fx_color": GREEN, "fx_shape": FxMaterials.Shape.PUFF}],
	["fx_swirl", FxMaterials.Fx.SPRITE, "quad", {"fx_color": GREEN, "fx_shape": FxMaterials.Shape.SWIRL, "fx_spin": 1.0}],
]

const COLS := 6
const STEP := 1.3

var _out := "user://"


func _ready() -> void:
	var pad := 0
	var late := false
	var hide := false
	var swap := false
	var objs := PackedStringArray(["aura", "blast"])
	for pair in ToolArgs.pairs():
		var kv := pair.split("=", true, 1)
		if kv.size() == 2 and kv[0] == "out":
			_out = kv[1]
		if kv.size() == 2 and kv[0] == "pad":
			pad = kv[1].to_int()
		if kv.size() == 2 and kv[0] == "late":
			late = kv[1] == "1"
		if kv.size() == 2 and kv[0] == "hide":
			hide = kv[1] == "1"
		if kv.size() == 2 and kv[0] == "swap":
			swap = kv[1] == "1"
		if kv.size() == 2 and kv[0] == "objs":
			objs = kv[1].split(",", false)
	# hide=1: cells start hidden and are shown with their values later (the
	# pooled / toggled effects); swap=1: they start on another effect
	# material and get theirs later (VfxManager's pool switches materials).
	late = late or hide or swap
	# pad=N: N extra effect sprites (all their instance uniforms set, out of
	# view) first, to load the instance-uniform buffer like a match does.
	for p in pad:
		var s := FxMaterials.sprite(FxMaterials.Shape.RING, Color.WHITE)
		# In view (a row of small rings along the bottom), so they are drawn.
		s.position = Vector3(-0.5 + (p % 40) * 0.18, 1.0 - 0.18 * (p / 40), 0.0)
		s.scale = Vector3.ONE * 0.15
		for k: String in ["fx_progress", "fx_seed", "fx_spin", "fx_pull"]:
			FxMaterials.param(s, StringName(k), 0.0)
		FxMaterials.param(s, &"fx_dir", Vector3.UP)
		add_child(s)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.25, 0.25)
	add_child(env)
	var cam := Camera3D.new()
	add_child(cam)
	var n := CASES.size() + FX_CASES.size()
	var rows := ceili(float(n) / COLS)
	cam.position = Vector3((COLS - 1) * STEP * 0.5, -(rows - 1) * STEP * 0.5, 7.0)
	var i := 0
	var cells: Array[MeshInstance3D] = []
	var params: Array[Dictionary] = []
	for c: Array in CASES:
		var sh := Shader.new()
		sh.code = HEAD + c[1] + "\nvoid vertex() {\n" + c[2] + "\n}\nvoid fragment() {\n" + c[3] + "\n}\n"
		var m := ShaderMaterial.new()
		m.shader = sh
		cells.append(_cell(i, "quad", m, _first(c[4], late)))
		params.append(c[4])
		i += 1
	var mats: Array[Material] = []
	for c: Array in FX_CASES:
		var other := FxMaterials.Fx.BURST if c[1] != FxMaterials.Fx.BURST else FxMaterials.Fx.SPRITE
		cells.append(_cell(i, c[2], FxMaterials.material(other if swap else c[1]), _first(c[3], late)))
		mats.append(FxMaterials.material(c[1]))
		params.append(c[3])
		i += 1
	if hide:
		for c in cells:
			c.visible = false
	# The real effect objects, last cells: a charging KiAura (green), and a
	# KiBlastVisual (no blast: it flies along -Z).
	# objs=aura,blast,motes picks them (default aura,blast); motes = only a
	# MultiMeshInstance3D on the motes material.
	var aura: KiAura
	if "aura" in objs:
		aura = KiAura.new()
		add_child(aura)
		aura.setup(GREEN, Vector3.ONE * 0.4)
		aura.position = Vector3((i % COLS) * STEP, -(i / COLS) * STEP - 0.5, 0.0)
		i += 1
	if "blast" in objs:
		var blast := KiBlastVisual.new()
		add_child(blast)
		blast.setup(null, 0.4, GREEN)
		blast.position = Vector3((i % COLS) * STEP, -(i / COLS) * STEP, 0.0)
		i += 1
	if "motes" in objs:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = FxMaterials.quad()
		mm.instance_count = 8
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = FxMaterials.material(FxMaterials.Fx.MOTES)
		FxMaterials.param(mmi, &"fx_color", GREEN)
		mmi.position = Vector3((i % COLS) * STEP, -(i / COLS) * STEP - 0.5, 0.0)
		mmi.scale = Vector3.ONE * 0.4
		add_child(mmi)
		i += 1
	for f in 30:
		if aura != null:
			aura.update(1.0 / 60.0, true, false, true)
		await get_tree().process_frame
	if late:
		# The real values only now, after the instances have been drawn (what
		# effects do every frame: VfxManager, KiAura, KiBlastVisual).
		for ci in cells.size():
			cells[ci].visible = true
			if swap and ci >= CASES.size():
				cells[ci].material_override = mats[ci - CASES.size()]
			_apply(cells[ci], params[ci])
		for f in 30:
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var names: Array = CASES.map(func(c: Array) -> String: return c[0]) \
			+ FX_CASES.map(func(c: Array) -> String: return c[0])
	print("SHADER_PROBE %s cells=%s" % [RenderingServer.get_current_rendering_method(), ",".join(names)])
	if OS.has_feature("web"):
		print("VFX_SHOT shader_probe %s" % Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.9)))
	else:
		img.save_png("%s/shader_probe.png" % _out)
	print("VFX_PREVIEW DONE")
	get_tree().quit()


## late=1: the first values the cells get (red colours), replaced later.
func _first(p: Dictionary, late: bool) -> Dictionary:
	if not late:
		return p
	var q := p.duplicate()
	for k: String in q:
		if q[k] is Color:
			q[k] = Color.RED
	return q


func _cell(i: int, mesh_kind: String, mat: Material, params: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if mesh_kind == "sphere":
		var s := SphereMesh.new()
		s.radius = 0.5
		s.height = 1.0
		mi.mesh = s
	else:
		mi.mesh = FxMaterials.quad()
	mi.material_override = mat
	mi.position = Vector3((i % COLS) * STEP, -(i / COLS) * STEP, 0.0)
	_apply(mi, params)
	add_child(mi)
	return mi


## CASES cells take instance uniforms (the feature under test); FX cells
## take material uniforms on their own material, as the game sets them.
func _apply(mi: MeshInstance3D, params: Dictionary) -> void:
	var path := (mi.material_override as ShaderMaterial).shader.resource_path
	var fx := path in FxMaterials.SHADER_PATHS.values()
	for k: String in params:
		if fx:
			FxMaterials.param(mi, StringName(k), params[k])
		else:
			mi.set_instance_shader_parameter(StringName(k), params[k])
