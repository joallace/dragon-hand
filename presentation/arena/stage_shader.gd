class_name StageShader
extends RefCounted
## The shared stage shader (shaders/stage.gdshader): every stage's props,
## plain materials, ground and city draw with it, a `stage_kind` uniform
## picking each one's look. On the web build each distinct shader is a
## blocking first-draw compile (~150-350 ms on a desktop GPU,
## docs/web_performance.md), so the first stage of a session compiles it
## once and later stages compile nothing new for these. The Shader is held
## here for the session, so it is never freed between stages (a freed
## shader would compile again).
##
## A material: `StageShader.material(StageShader.Kind.GIZA_COURT)`, then its
## stage's uniforms by `set_shader_parameter` (names in the .gdshader, by
## branch). A new opaque, lit, cull_back look joins as a Kind + a branch; one
## that needs another render mode or `discard` keeps its own shader (it
## would apply to every branch).

const PATH := "res://presentation/arena/shaders/stage.gdshader"

## Matches the KIND_ consts in the .gdshader (tests/arena_stage_test checks).
enum Kind {
	PROP,
	GROUND,
	BEACH,
	CRISTO_FLOOR,
	CRISTO_CITY,
	BEACH_TOWER,
	EIFFEL_FACADE,
	GIZA_COURT,
	GREAT_WALL_TERRACE,
	TAJ_DAIS,
	TAJ_GARDEN,
	TIMES_STREET,
	TIMES_BUILDING,
	HQ_FLOOR,
	HQ_LUXE,
	HQ_SEA,
}

## The prop material's roughness: glossier paint blows out on the web
## renderer.
const PROP_ROUGHNESS := 0.85

static var _shader: Shader


static func shader() -> Shader:
	if _shader == null:
		_shader = load(PATH) as Shader
	return _shader


static func material(kind: Kind) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader()
	m.set_shader_parameter("stage_kind", int(kind))
	return m


## Vertex colour (sRGB, as PropMesh writes it) times `color`: the props, and
## the plain one-colour surfaces (Arena._flat_mat).
static func prop_material(color := Color.WHITE, roughness := PROP_ROUGHNESS) -> ShaderMaterial:
	var m := material(Kind.PROP)
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("roughness", roughness)
	return m
