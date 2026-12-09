class_name RoadTraffic
extends RefCounted
## Vehicles for the stages' streets, and traffic that drives itself: each
## vehicle is a MultiMesh instance whose INSTANCE_CUSTOM = (start x, lane z at
## x = 0, signed speed m/s, unused) and whose instance transform is identity;
## the vertex shader moves it along x by `drive_time` (fed by a pausable
## RoadTraffic.Clock, so traffic stops on pause), bends its lane with the stage's
## bay (z - bend * x * |x|) and wraps it at +-loop_half. No per-frame CPU work,
## no nodes per car (web cost). Visual only, like every Arena prop: the clock
## is presentation time, never the sim's. `position_at` mirrors the shader for
## tests. All of it is in the node's space: rotate the MultiMeshInstance to
## run the road along another axis. Lights and signs that ride on a vehicle
## are a second batch with the same custom data on `glow_material`.

const CAR_SIZE := Vector3(1.9, 1.5, 4.8)
const BUS_LENGTH := 12.0

const SHADER := """
shader_type spatial;
render_mode cull_back;
//DRIVE
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));  // vertex and instance colours are sRGB, as on PropMesh.material()
	ROUGHNESS = 0.85;  // as PropMesh.material(): glossier paint blows out on the web renderer
}
"""

## Unshaded vertex colour x instance colour, brightened (headlights, cab
## signs), on the same drive as SHADER.
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform float energy = 3.0;
//DRIVE
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * energy;
}
"""

const DRIVE_GLSL := """
uniform float loop_half = 400.0;
uniform float bend = 0.0;
uniform float wrap_fade = 30.0;
uniform float drive_time = 0.0;  // RoadTraffic.Clock: stops when the tree pauses

void vertex() {
	vec4 c = INSTANCE_CUSTOM;  // start x, lane z at x = 0, signed speed
	float x = mod(c.x + drive_time * c.z + loop_half, 2.0 * loop_half) - loop_half;
	float z = c.y - bend * x * abs(x);
	// Heading along the lane; the mesh faces +Z.
	vec2 fwd = normalize(vec2(1.0, -2.0 * bend * abs(x))) * sign(c.z);
	// Shrunk to nothing before the wrap, in case its end is in view.
	vec3 v = VERTEX * clamp((loop_half - abs(x)) / wrap_fade, 0.0, 1.0);
	VERTEX = vec3(x + v.x * fwd.y + v.z * fwd.x, v.y, z - v.x * fwd.x + v.z * fwd.y);
	vec3 n = NORMAL;
	NORMAL = vec3(n.x * fwd.y + n.z * fwd.x, n.y, -n.x * fwd.x + n.z * fwd.y);
}
"""


## One shared material per road: its bend and loop length. `wrap_fade`: how
## far before the wrap vehicles shrink away (small where a wall hides it).
static func material(loop_half: float, bend: float, wrap_fade := 30.0) -> ShaderMaterial:
	return _material(SHADER, loop_half, bend, wrap_fade)


## For the lights and signs riding on the vehicles of `material`'s road.
static func glow_material(loop_half: float, bend: float, wrap_fade: float, energy: float) -> ShaderMaterial:
	var mat := _material(GLOW_SHADER, loop_half, bend, wrap_fade)
	mat.set_shader_parameter("energy", energy)
	return mat


static func _material(code: String, loop_half: float, bend: float, wrap_fade: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = code.replace("//DRIVE", DRIVE_GLSL)
	mat.shader = sh
	mat.set_shader_parameter("loop_half", loop_half)
	mat.set_shader_parameter("bend", bend)
	mat.set_shader_parameter("wrap_fade", wrap_fade)
	return mat


## The traffic's clock: a Node beside the batches that feeds `drive_time` to
## their materials each frame. Pausable (inherits), so the cars stop with the
## pause menu's get_tree().paused, where the renderer's TIME would run on.
## Wraps at rollover(), which seamless_speed makes a whole number of loops.
class Clock extends Node:
	var materials: Array[ShaderMaterial] = []
	var time := 0.0

	func _process(delta: float) -> void:
		time = fposmod(time + delta, RoadTraffic.rollover())
		for mat in materials:
			mat.set_shader_parameter("drive_time", time)


## A Clock named "TrafficClock" driving `materials`; add it beside the batches.
static func clock(materials: Array[ShaderMaterial]) -> Clock:
	var c := Clock.new()
	c.name = "TrafficClock"
	c.materials = materials
	return c


## Period of the traffic clock: the renderer's TIME rollover (rendering/
## limits/time/time_rollover_secs), kept so float precision stays as good.
static func rollover() -> float:
	return float(ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs", 3600.0))


## `speed` nudged so one clock rollover() is a whole number of loops: else
## every vehicle jumps when the clock wraps.
static func seamless_speed(speed: float, loop_half: float) -> float:
	var step := 2.0 * loop_half / rollover()
	return maxf(roundf(absf(speed) / step), 1.0) * step * signf(speed)


## Custom data for a vehicle starting at x0 in the lane through (0, lane_z).
static func custom(x0: float, lane_z: float, speed: float) -> Color:
	return Color(x0, lane_z, speed, 0.0)


## Where SHADER draws the vehicle at time t: (x, z) of its centre.
static func position_at(c: Color, t: float, loop_half: float, bend: float) -> Vector2:
	var x := fposmod(c.r + t * c.b + loop_half, 2.0 * loop_half) - loop_half
	return Vector2(x, c.g - bend * x * absf(x))


## A MultiMesh of `mesh` driven by SHADER. items: [Color custom, Color paint].
## The bounds (node space) cover the whole loop: the instance transforms say
## nothing about where the shader puts them. `road` places the node; lights
## and signs pass `shadow` = false.
static func batch(node_name: String, mesh: Mesh, items: Array, mat: ShaderMaterial,
		bounds: AABB, road := Transform3D.IDENTITY, shadow := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
	mm.custom_aabb = bounds
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = mat
	mi.transform = road
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A sedan facing +Z, tinted by the instance colour (taxi yellow or paint).
static func car_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	var s := CAR_SIZE
	var c := Color.WHITE
	var dark := Color(0.06, 0.06, 0.07)
	var glass := Color(0.12, 0.14, 0.17)
	m.block(Vector3(0.0, 0.55, 0.0), Vector3(s.x, 0.6, s.z), c)
	m.block(Vector3(0.0, 1.12, -0.2), Vector3(s.x * 0.86, 0.55, s.z * 0.5), glass)
	m.block(Vector3(0.0, 1.41, -0.2), Vector3(s.x * 0.84, 0.05, s.z * 0.46), c)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m.rod(Vector3(sx * s.x * 0.5 - sx * 0.12, 0.33, sz * s.z * 0.32), Vector3(sx * s.x * 0.5 + sx * 0.02, 0.33, sz * s.z * 0.32),
					0.33, 0.33, 10, dark)
	m.block(Vector3(0.0, 0.3, s.z * 0.5 + 0.03), Vector3(s.x, 0.16, 0.08), dark)
	m.block(Vector3(0.0, 0.3, -s.z * 0.5 - 0.03), Vector3(s.x, 0.16, 0.08), dark)
	return m.commit()


## A city bus facing +Z, tinted by the instance colour.
static func bus_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	var l := BUS_LENGTH
	var c := Color.WHITE
	m.block(Vector3(0.0, 1.75, 0.0), Vector3(2.55, 2.9, l), c)
	m.block(Vector3(0.0, 0.45, 0.0), Vector3(2.5, 0.5, l * 0.98), Color(0.85, 0.85, 0.85))
	var glass := Color(0.1, 0.12, 0.16)
	for sx: float in [-1.0, 1.0]:
		m.block(Vector3(sx * 1.28, 2.1, -0.4), Vector3(0.02, 1.0, l * 0.8), glass)
		for sz: float in [-1.0, 1.0]:
			m.rod(Vector3(sx * 1.15, 0.5, sz * l * 0.32), Vector3(sx * 1.3, 0.5, sz * l * 0.32), 0.5, 0.5, 10,
					Color(0.06, 0.06, 0.07))
	m.block(Vector3(0.0, 2.0, l * 0.5 + 0.01), Vector3(2.3, 1.4, 0.02), glass)
	return m.commit()
