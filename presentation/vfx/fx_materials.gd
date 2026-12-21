class_name FxMaterials
extends RefCounted
## Materials for visuals that come and go during a match: hit sparks,
## flashes, shockwaves, afterimages, ki blasts, beams, the ki aura.
##
## Godot compiles a shader (and its pipelines) per material feature set and
## frees it once the last material using it goes away; an effect that brought
## its own material would recompile on every hit, teleport and blast (a frame
## hitch). So:
## - The effect shaders (Fx: sprites, bursts, ki energy, aura, motes) are
##   loaded once and kept alive for the session by one template
##   ShaderMaterial each (shared()). Every effect mesh draws with its OWN
##   ShaderMaterial on that same Shader (material(); a pooled mesh keeps
##   it), and what varies per effect (colour, shape, progress, flow...) is a
##   plain uniform on it, set with param(). Same Shader = same compiled
##   variants, so a new material compiles nothing.
##   Not `instance uniform`s: on the web build (Compatibility renderer on
##   WebGL 2) instance uniform values come out zeroed or taken from another
##   mesh once a few effects exist, so the ki blast drew black and auras,
##   vanishes and rings didn't draw at all (tools/shader_probe.gd shows it;
##   desktop, even desktop Compatibility, never did).
## - StandardMaterial3D effects (Kind: afterimage ghosts) keep a template of
##   every kind alive (its shader with it) and make() builds copies with the
##   template's exact flags, so they share that shader.
## - warm_up() draws every template and shared material once at match start
##   so the first hit doesn't compile either.
##
## make() builds fresh instead of duplicate(): on the web build (WASM)
## duplicate() walks every material property, ~15x slower than new + sets
## (0.32 vs 0.02 ms each), enough to drop a frame on a heavy hit.
##
## On a live material, vary values (colors, emission energy), never feature
## flags (emission_enabled, transparency, ...): a flag change swaps shaders.

enum Kind {
	TRANSLUCENT,  ## unshaded alpha, both faces (afterimages)
}

## Effect shaders (one template material each, session lifetime; meshes get their own from material()).
enum Fx {
	SPRITE,         ## any 2D effect shape on a quad (Shape, Facing), depth tested
	BURST,          ## 3D effect mesh: hit flash spheres, debris chunks
	ENERGY_CORE,    ## opaque white-hot ki core (blasts, beams)
	ENERGY_SHELL,   ## translucent ragged flame around a core
	AURA,           ## ki charge flame shell (KiAura's lathe mesh)
	MOTES,          ## rising ki streaks (MultiMesh of quads, animated in the shader)
	GOLD,           ## metallic Gold material (story coins and gold objects)
}

## Sprite shapes: SHAPE_* in shaders/fx_sprite.gdshaderinc.
enum Shape { RING, STREAK, PUFF, SWIRL, FLARE, TAIL }
## Sprite facing: FACE_* in shaders/fx_sprite.gdshaderinc.
enum Facing { CAMERA, NODE, AXIS }
## What a character's ki is drawn as (CharacterDef.ki_fx).
enum Element { KI, FIRE, ICE }

const SHADER_PATHS := {
	Fx.SPRITE: "res://presentation/vfx/shaders/fx_sprite.gdshader",
	Fx.BURST: "res://presentation/vfx/shaders/fx_burst.gdshader",
	Fx.ENERGY_CORE: "res://presentation/vfx/shaders/ki_energy_core.gdshader",
	Fx.ENERGY_SHELL: "res://presentation/vfx/shaders/ki_energy_shell.gdshader",
	Fx.AURA: "res://presentation/vfx/shaders/ki_aura.gdshader",
	Fx.MOTES: "res://presentation/vfx/shaders/ki_motes.gdshader",
	Fx.GOLD: "res://presentation/vfx/shaders/gold.gdshader",
}

static var _templates: Dictionary = {}  # Kind -> StandardMaterial3D
static var _shared: Dictionary = {}  # Fx -> ShaderMaterial
static var _quad: QuadMesh


## A new material of `kind` (sharing the template's shader), tinted `color`.
static func make(kind: Kind, color: Color = Color.WHITE) -> StandardMaterial3D:
	template(kind)  # keeps the shader alive
	var m := _build(kind)
	m.albedo_color = color
	return m


## The session-lifetime template of `kind` (read only: get copies from make()).
static func template(kind: Kind) -> StandardMaterial3D:
	var m: StandardMaterial3D = _templates.get(kind)
	if m == null:
		m = _build(kind)
		_templates[kind] = m
	return m


## The session-lifetime template of `fx`: keeps its shader loaded and is
## what warm_up() draws. Never put it on an effect mesh (read only: meshes
## get their own from material()).
static func shared(fx: Fx) -> ShaderMaterial:
	var m: ShaderMaterial = _shared.get(fx)
	if m == null:
		m = ShaderMaterial.new()
		m.shader = load(SHADER_PATHS[fx])
		_shared[fx] = m
	return m


## A new material of `fx` for one effect mesh: the shared shader, defaults
## for every uniform. Built with new (not duplicate(): ~15x slower on web).
static func material(fx: Fx) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shared(fx).shader
	return m


## Set uniform `name` of effect mesh `gi`'s own material (material()).
static func param(gi: GeometryInstance3D, name: StringName, value: Variant) -> void:
	(gi.material_override as ShaderMaterial).set_shader_parameter(name, value)


## Apply the shared Tuning.vfx metallic Gold parameters to `m` (either
## gold.gdshader or toon.gdshader's gold slot).
static func apply_gold_params(m: ShaderMaterial) -> void:
	var v := Tuning.vfx
	m.set_shader_parameter(&"gold_shadow", v.gold_shadow_color)
	m.set_shader_parameter(&"gold_highlight", v.gold_highlight_color)
	m.set_shader_parameter(&"gold_env_strength", v.gold_env_strength)
	m.set_shader_parameter(&"gold_fresnel_strength", v.gold_fresnel_strength)
	m.set_shader_parameter(&"gold_fresnel_power", v.gold_fresnel_power)
	m.set_shader_parameter(&"gold_direct_strength", v.gold_direct_strength)
	m.set_shader_parameter(&"gold_shade_floor", v.gold_shade_floor)
	m.set_shader_parameter(&"gold_sheen_strength", v.gold_sheen_strength)
	m.set_shader_parameter(&"gold_sheen_power", v.gold_sheen_power)
	m.set_shader_parameter(&"gold_spec_strength", v.gold_spec_strength)
	m.set_shader_parameter(&"gold_spec_power", v.gold_spec_power)
	m.set_shader_parameter(&"gold_sheen_band_strength", v.gold_sheen_band_strength)


## A metallic Gold material on the shared Fx.GOLD shader (story coins, etc.).
static func make_gold(base_color: Color = Color(-1, -1, -1), glow_boost: float = 0.0) -> ShaderMaterial:
	var v := Tuning.vfx
	var m := material(Fx.GOLD)
	m.set_shader_parameter(&"gold_base", v.gold_color if base_color.r < 0.0 else base_color)
	m.set_shader_parameter(&"threshold", v.toon_threshold)
	m.set_shader_parameter(&"softness", v.toon_softness)
	m.set_shader_parameter(&"gold_glow_boost", glow_boost)
	apply_gold_params(m)
	return m


## Turn ki energy mesh `gi` (ENERGY_CORE / ENERGY_SHELL) to fire, or to ice
## (ki_energy.gdshaderinc fx_fire; colours and rise from Tuning.vfx).
static func set_fire(gi: GeometryInstance3D, elem: Element = Element.FIRE) -> void:
	var v := Tuning.vfx
	var ice := elem == Element.ICE
	param(gi, &"fx_fire", 1.0)
	param(gi, &"fx_fire_hot", v.ice_hot if ice else v.fire_hot)
	param(gi, &"fx_fire_edge", v.ice_edge if ice else v.fire_edge)
	param(gi, &"fx_fire_rise", v.ice_rise if ice else v.fire_rise)


## The flame colour of a fire caster drawn in `tint` (its body colour).
static func fire_color(tint: Color) -> Color:
	var v := Tuning.vfx
	return v.fire_color.lerp(tint, v.fire_tint_mix)


## Whether `def` draws its ki as fire / breathes its beams (CharacterDef.ki_fx).
static func is_fire(def: CharacterDef) -> bool:
	return def != null and (def.ki_fx == &"fire" or def.ki_fx == &"fire_breath")


## Whether `def`'s ki draws as frost (the Warden).
static func is_ice(def: CharacterDef) -> bool:
	return def != null and def.ki_fx == &"ice"


## What `def`'s ki is made of.
static func element(def: CharacterDef) -> Element:
	if is_ice(def):
		return Element.ICE
	return Element.FIRE if is_fire(def) else Element.KI


## Body colour of ki of `elem` for a caster drawn in `tint`.
static func element_color(elem: Element, tint: Color) -> Color:
	match elem:
		Element.FIRE: return fire_color(tint)
		Element.ICE: return Tuning.vfx.ice_color
	return tint


static func is_breath(def: CharacterDef) -> bool:
	return def != null and def.ki_fx == &"fire_breath"


## The 1x1 quad every sprite draws on.
static func quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
	return _quad


## A sprite mesh instance (not yet in the tree) drawing `shape`.
static func sprite(shape: Shape, color: Color, facing: Facing = Facing.CAMERA) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = quad()
	mi.material_override = material(Fx.SPRITE)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	param(mi, &"fx_shape", shape)
	param(mi, &"fx_facing", facing)
	param(mi, &"fx_color", color)
	return mi


## Build every template and shared material (loads their shaders) ahead
## of the match (the loading curtain); warm_up() still draws them.
static func prepare() -> void:
	for kind: Kind in Kind.values():
		template(kind)
	for fx: Fx in Fx.values():
		shared(fx)


## Draw every template and shared material once under `parent` (a tiny,
## never-culled mesh each, at its origin) for Tuning.vfx.material_warmup_frames
## frames, so shaders and pipelines compile while the match loads instead of
## on the first hit. Under the loading curtain they stay until it lifts: it
## stages the match's first draw, putting meshes back a shader at a time.
static func warm_up(parent: Node3D) -> void:
	var v := Tuning.vfx
	var holder := Node3D.new()
	holder.name = "MaterialWarmUp"
	parent.add_child(holder)
	var mesh := SphereMesh.new()
	mesh.radius = v.material_warmup_radius
	mesh.height = v.material_warmup_radius * 2.0
	var half := Vector3.ONE * v.material_warmup_cull_size * 0.5
	var mats: Array[Material] = []
	for kind: Kind in Kind.values():
		mats.append(template(kind))
	for fx: Fx in Fx.values():
		mats.append(shared(fx))
	for m in mats:
		var gi: GeometryInstance3D
		if m == shared(Fx.MOTES):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = 1
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			gi = mmi
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			gi = mi
		gi.material_override = m
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi.custom_aabb = AABB(-half, half * 2.0)
		holder.add_child(gi)
	var tree := parent.get_tree()
	while Game.is_loading() and is_instance_valid(holder):
		await tree.process_frame
	for i in v.material_warmup_frames:
		await tree.process_frame
	if is_instance_valid(holder):
		holder.queue_free()


## Number of meshes warm_up() draws (tests).
static func warm_up_count() -> int:
	return Kind.size() + Fx.size()


static func _build(kind: Kind) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	match kind:
		Kind.TRANSLUCENT:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
