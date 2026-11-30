class_name CristoRedentorArena
extends PropArena
## Late afternoon on the summit of Corcovado. Visual only, like every Arena:
## the play area is the circle of `radius` set in the terrace's wave mosaic,
## ringed by a low curb, and everything else stands outside it, so the
## fighters never meet a prop. The terrace is an octagon; on its -Z side a
## stair notch climbs to the upper terrace where the statue stands on its
## chapel pedestal, facing +Z, arms open over the fight. The other sides have
## balustrades, coin binoculars and lamps, and past them the mountain drops
## to the city, the beach and the bay, Sugarloaf rising from the water with
## its cable car, forested hills all around and clouds below the summit.
## Reads Tuning.arena_cristo_redentor (data/tuning/arena_cristo_redentor.tres).
## Repeated props are MultiMeshes of one PropMesh each; the city's buildings
## share one shader that draws their windows.

const FLOOR_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 stone_light : source_color;
uniform vec4 stone_dark : source_color;
uniform vec4 band : source_color;
uniform float radius = 18.0;
uniform float wave_period = 1.7;
uniform float wave_length = 3.4;
uniform float wave_amplitude = 0.42;
uniform float stone_size = 0.16;
varying vec3 world_pos;

//NOISE
float line(float d, float w, float aa) {
	return 1.0 - smoothstep(w - aa, w + aa, abs(d));
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz;
	float r = length(p);
	// The wave mosaic: dark and light stripes of equal width, waving along x.
	float v = p.y / wave_period + wave_amplitude * sin(p.x * 6.2831853 / wave_length);
	float aa = max(fwidth(v), 0.001);
	float s = fract(v);
	float dark = smoothstep(0.5 - aa, 0.5 + aa, s) * (1.0 - smoothstep(1.0 - aa, 1.0, s));
	vec3 c = mix(stone_light.rgb, stone_dark.rgb, dark);
	// Small cut stones, faded out where they would shimmer.
	vec2 q = p / stone_size;
	vec2 cell = floor(q + vec2(mod(floor(q.y), 2.0) * 0.5, 0.0));
	float fine = clamp(1.0 - fwidth(q.x) * 1.5, 0.0, 1.0);
	c *= 1.0 + (hash(cell) - 0.5) * 0.14 * fine;
	vec2 f = fract(q + vec2(mod(floor(q.y), 2.0) * 0.5, 0.0));
	float grout = 1.0 - smoothstep(0.03, 0.09, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
	c *= 1.0 - grout * 0.18 * fine;
	// Weathering.
	c *= 0.93 + 0.1 * fbm(p * 0.15);
	// The boundary: a dark band with light lines either side, at the curb.
	float raa = max(fwidth(r), 0.001);
	float b = line(r - (radius - 0.45), 0.32, raa);
	float edge = max(line(r - (radius - 0.95), 0.06, raa), line(r - (radius + 0.05), 0.06, raa));
	c = mix(c, band.rgb, b);
	c = mix(c, stone_light.rgb, edge);
	// The compass star at the centre.
	float a = atan(p.y, p.x + 1e-5);  // atan(0, 0) is undefined
	float star_r = 2.6 * (0.45 + 0.55 * pow(abs(cos(a * 4.0)), 6.0));
	float inside_star = 1.0 - smoothstep(star_r - raa, star_r + raa, r);
	float halves = step(0.0, sin(a * 8.0));
	c = mix(c, mix(stone_light.rgb, band.rgb, halves), inside_star);
	c = mix(c, band.rgb, line(r - 3.0, 0.08, raa));
	c = mix(c, stone_light.rgb, line(r - 0.35, 0.35, raa));
	ALBEDO = c;
	ROUGHNESS = 0.8;
}
"""

## Windows by world position on the buildings' walls, floors 3 m apart:
## dark glass, a few lit by the low sun's hour. Roofs and the vertex colour
## times the instance colour are the paint.
const CITY_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 glass : source_color;
uniform vec4 lit : source_color;
varying vec3 world_pos;
varying vec3 world_n;

//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));  // vertex colours are sRGB, as on PropMesh.material()
	float side = step(abs(world_n.y), 0.5);
	vec2 t = normalize(vec2(-world_n.z, world_n.x) + vec2(0.0001));
	float across = dot(world_pos.xz, t) / 2.6;
	float up = world_pos.y / 3.0;
	vec2 f = fract(vec2(across, up));
	float win = step(0.22, f.x) * step(f.x, 0.78) * step(0.3, f.y) * step(f.y, 0.8);
	float on = step(0.93, hash(floor(vec2(across, up)) + floor(world_pos.xz * 0.01)));
	vec3 w = mix(glass.rgb, lit.rgb, on);
	ALBEDO = mix(paint, w, win * side * 0.85);
	EMISSION = lit.rgb * on * win * side * 0.25;
	ROUGHNESS = 0.8;
}
"""

const SEA_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 deep : source_color;
uniform vec4 light : source_color;
varying vec3 world_pos;

//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz * 0.04;
	float n = fbm(p + vec2(TIME * 0.02, TIME * 0.013));
	float m = fbm(p * 2.3 - vec2(TIME * 0.017, -TIME * 0.025));
	ALBEDO = mix(deep.rgb, light.rgb, smoothstep(0.25, 0.85, n) * 0.6);
	NORMAL_MAP = vec3(0.5 + (n - 0.5) * 0.35, 0.5 + (m - 0.5) * 0.35, 1.0);
	ROUGHNESS = 0.22;
	SPECULAR = 0.6;
}
"""

const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 cloud : source_color;
uniform float fade_from = 380.0;
uniform float fade_to = 470.0;
uniform float clear_radius = 40.0;
varying vec3 world_pos;

//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz * 0.01 + vec2(TIME * 0.008, TIME * 0.003);
	float n = fbm(p) * 0.7 + fbm(p * 2.9 - TIME * 0.005) * 0.3;
	float r = length(world_pos.xz);
	float edge = (1.0 - smoothstep(fade_from, fade_to, r)) * smoothstep(clear_radius, clear_radius * 2.0, r);
	ALBEDO = cloud.rgb;
	ALPHA = cloud.a * smoothstep(0.5, 0.72, n) * edge;
}
"""

## The camera may pass over a low prop: none taller than this.
const LOW_PROP_HEIGHT := 0.6
## Footprint radius of a low prop (a bench is 2 m long).
const LOW_PROP_REACH := 1.3
## Coin binoculars stand this far in from the balustrade.
const VIEWER_INSET := 0.7
## Lamps stand this far in from the octagon's corners.
const LAMP_INSET := 1.3
## The octagon's side facing -Z (normals at TAU * k / 8, as Vector2(x, z)).
const STAIR_SIDE := 6
## How far inside the camera's far plane the far landscape fades out.
const FAR_MARGIN := 30.0
const CURB_SEGMENTS := 96
## Gap between the play circle and the curb's inner face.
const CURB_GAP := 0.05
## The statue's proportions put the top of its hair this high, in heights.
const STATUE_TOP := 0.924

var _city_mat: ShaderMaterial
## Terrain heights at the grid's vertices, (terrain_cells + 1)^2, row by row.
var _heights := PackedFloat32Array()

static var _noise: FastNoiseLite
static var _noise_key := Vector2(-1.0, -1.0)


func look() -> ArenaTuning:
	return Tuning.arena_cristo_redentor


func _make_sky_material() -> Material:
	var c := Tuning.arena_cristo_redentor
	var mat := _shader_material(BeachArena.SKY_SHADER)
	mat.set_shader_parameter("top", c.sky_top_color)
	mat.set_shader_parameter("horizon", c.sky_horizon_color)
	mat.set_shader_parameter("cloud_lit", c.cloud_lit)
	mat.set_shader_parameter("cloud_shade", c.cloud_shade)
	mat.set_shader_parameter("sun_glow", c.sun_glow)
	mat.set_shader_parameter("cover", c.cloud_cover)
	mat.set_shader_parameter("cloud_scale", c.cloud_scale)
	return mat


func _build_environment() -> void:
	super()
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	var scale := Tuning.arena_cristo_redentor.compatibility_light_scale
	_sun.light_energy *= scale
	var env: Environment = (get_node("WorldEnvironment") as WorldEnvironment).environment
	env.ambient_light_energy *= scale


# --- layout (no nodes, so tests can check it against the play circle) ---------

## Inner face of the balustrade: the octagon's apothem.
static func terrace_half(play_radius: float) -> float:
	return play_radius + Tuning.arena_cristo_redentor.terrace_margin


## Outer face of the terrace's edge wall.
static func terrace_outer(play_radius: float) -> float:
	return terrace_half(play_radius) + Tuning.arena_cristo_redentor.terrace_wall


## Outward normal (x, z) of the octagon's side k.
static func side_normal(k: int) -> Vector2:
	var a := TAU * k / 8.0
	return Vector2(cos(a), sin(a))


## Corner k of the octagon of that apothem, between sides k and k + 1.
static func octagon_corner(k: int, apothem: float) -> Vector2:
	var a := TAU * (k + 0.5) / 8.0
	return Vector2(cos(a), sin(a)) * apothem / cos(PI / 8.0)


## How far p is out along the octagon's nearest side normal: inside the
## octagon of apothem A when this is below A.
static func octagon_distance(p: Vector2) -> float:
	var d := -INF
	for k in 8:
		d = maxf(d, p.dot(side_normal(k)))
	return d


## Half width of the upper terrace: at least the octagon's -Z side.
static func upper_half_width(play_radius: float) -> float:
	return maxf(Tuning.arena_cristo_redentor.upper_half_width, terrace_half(play_radius) * tan(PI / 8.0))


## The upper terrace's front edge (flush with the -Z side) and back edge.
static func upper_front_z(play_radius: float) -> float:
	return -terrace_half(play_radius)


static func upper_back_z(play_radius: float) -> float:
	return upper_front_z(play_radius) - Tuning.arena_cristo_redentor.upper_depth


## The statue's (and its pedestal's) centre, behind the stair notch.
static func statue_spot(play_radius: float) -> Vector2:
	var c := Tuning.arena_cristo_redentor
	var front := upper_front_z(play_radius) - c.stairs_depth
	return Vector2(0.0, (front + upper_back_z(play_radius)) * 0.5)


## Signed distance from p to the terraces' footprint (octagon + upper terrace).
static func footprint_distance(p: Vector2, play_radius: float) -> float:
	var oct := octagon_distance(p) - terrace_outer(play_radius)
	var front := upper_front_z(play_radius)
	var back := upper_back_z(play_radius)
	var centre := Vector2(0.0, (front + back) * 0.5)
	var half := Vector2(upper_half_width(play_radius), (front - back) * 0.5)
	var q := (p - centre).abs() - half
	var box := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)
	return minf(oct, box)


## The sea's surface.
static func sea_y() -> float:
	return -Tuning.arena_cristo_redentor.summit_height


## The shoreline's z at x: the bay opens toward +Z.
static func coast_z(x: float) -> float:
	var c := Tuning.arena_cristo_redentor
	return c.coast_z + c.coast_curve * x * x


## The ground's height at (x, z): flat under the terraces, the mountain's
## steep fall, then the plain with its hills, the beach and the sea floor,
## rising again into far ranges toward the horizon.
static func ground_height(x: float, z: float, play_radius: float) -> float:
	var c := Tuning.arena_cristo_redentor
	var p := Vector2(x, z)
	var d := maxf(footprint_distance(p, play_radius) - c.plateau_margin, 0.0)
	var f := clampf(d / c.mountain_radius, 0.0, 1.0)
	var low := sea_y() + c.lowland_height
	var h := lerpf(-c.terrace_height, low, 1.0 - pow(1.0 - f, c.mountain_steepness))
	var n := _terrain_noise()
	var hills := n.get_noise_2d(x, z)
	h += c.hill_amplitude * smoothstep(0.08, 0.7, hills) * smoothstep(0.35, 1.0, f)
	var cz := coast_z(x)
	h = lerpf(h, sea_y() - c.sea_floor, smoothstep(cz - c.beach_width, cz + c.beach_width * 2.0, z))
	# Far ranges ring the horizon, their peaks above the summit so they show
	# over the terrace's edge.
	var far := smoothstep(c.far_start, c.far_end, p.length())
	h += c.far_amplitude * far * maxf(0.6 + 0.8 * n.get_noise_2d(z * 0.8 + 900.0, x * 0.8), 0.1)
	return h


## Whether (x, z) is the city's plain: flat lowland, off the beach and the
## hills, inside the far plane.
static func is_city(x: float, z: float, play_radius: float) -> bool:
	var c := Tuning.arena_cristo_redentor
	if Vector2(x, z).length() > Tuning.camera.far - FAR_MARGIN * 2.0:
		return false
	if z > coast_z(x) - c.beach_width * 1.2:
		return false
	var h := ground_height(x, z, play_radius)
	if h < sea_y() + 1.0 or h > sea_y() + c.lowland_height + 3.0:
		return false
	var sx := ground_height(x + 4.0, z, play_radius) - h
	var sz := ground_height(x, z + 4.0, play_radius) - h
	return Vector2(sx, sz).length() < 1.2


## Low prop spots (x, z): rings around the play circle, inside the camera's
## reach, so nothing on them may stand taller than LOW_PROP_HEIGHT. None in
## front of the stairs.
static func low_prop_spots(play_radius: float) -> PackedVector2Array:
	var c := Tuning.arena_cristo_redentor
	var out := PackedVector2Array()
	for row in c.prop_row_gaps.size():
		var r := play_radius + c.prop_row_gaps[row]
		var count := maxi(int(TAU * r / c.prop_spacing), 1)
		for i in count:
			var a := TAU * (i + 0.5 * (row % 2)) / count
			var spot := Vector2(cos(a), sin(a)) * r
			if spot.y < 0.0 and absf(spot.x) < c.stairs_width * 0.5 + LOW_PROP_REACH:
				continue
			out.append(spot)
	return out


## Inner face of the boundary curb: just outside the play circle.
static func curb_inner(play_radius: float) -> float:
	return play_radius + CURB_GAP


## Coin binoculars (x, z) along the balustrade of every side but the stairs',
## looking out.
static func viewer_spots(play_radius: float) -> PackedVector2Array:
	var c := Tuning.arena_cristo_redentor
	var at := terrace_half(play_radius) - VIEWER_INSET
	var side_half := at * tan(PI / 8.0) - LAMP_INSET * 1.5
	var count := maxi(int(side_half * 2.0 / c.viewer_spacing), 1)
	var out := PackedVector2Array()
	for k in 8:
		if k == STAIR_SIDE:
			continue
		var n := side_normal(k)
		var t := Vector2(-n.y, n.x)
		for i in count:
			var u := -side_half + side_half * 2.0 * (i + 0.5) / count
			out.append(n * at + t * u)
	return out


## Lamps in the octagon's corners.
static func lamp_spots(play_radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 8:
		var corner := octagon_corner(k, terrace_half(play_radius))
		out.append(corner - corner.normalized() * LAMP_INSET)
	return out


## Imperial palms either side of the stairs' foot.
static func palm_spots(play_radius: float) -> PackedVector2Array:
	var c := Tuning.arena_cristo_redentor
	var z := -terrace_half(play_radius) + 1.6
	var x := c.stairs_width * 0.5 + 2.2
	return PackedVector2Array([Vector2(x, z), Vector2(-x, z)])


static func _terrain_noise() -> FastNoiseLite:
	var c := Tuning.arena_cristo_redentor
	var key := Vector2(c.scenery_seed, c.hill_scale)
	if _noise == null or _noise_key != key:
		_noise = FastNoiseLite.new()
		_noise.seed = c.scenery_seed
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = c.hill_scale
		_noise.fractal_octaves = 3
		_noise_key = key
	return _noise


# --- stage ----------------------------------------------------------------------

func _build_ground() -> void:
	var c := Tuning.arena_cristo_redentor
	_city_mat = _shader_material(CITY_SHADER)
	_city_mat.set_shader_parameter("glass", c.window_color)
	_city_mat.set_shader_parameter("lit", c.window_lit)

	var mat := _shader_material(FLOOR_SHADER)
	mat.set_shader_parameter("stone_light", c.paving_light)
	mat.set_shader_parameter("stone_dark", c.paving_dark)
	mat.set_shader_parameter("band", c.band_color)
	mat.set_shader_parameter("radius", radius)
	mat.set_shader_parameter("wave_period", c.wave_period)
	mat.set_shader_parameter("wave_length", c.wave_length)
	mat.set_shader_parameter("wave_amplitude", c.wave_amplitude)
	mat.set_shader_parameter("stone_size", c.stone_size)
	var floor_mesh := PropMesh.new()
	var to := terrace_outer(radius)
	for k in 8:
		var a := octagon_corner(k - 1, to)
		var b := octagon_corner(k, to)
		_tri_facing(floor_mesh, Vector3.ZERO, Vector3(b.x, 0.0, b.y), Vector3(a.x, 0.0, a.y), Color.WHITE, Vector3.UP)
	var floor_mi := _add_static("Terrace", floor_mesh.commit(), mat)
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_floor_body()
	_build_terrain()
	_build_sea()
	_build_clouds()


## The play boundary: a low granite curb just outside the circle.
func _build_ring() -> void:
	var c := Tuning.arena_cristo_redentor
	var m := PropMesh.new()
	var inner := curb_inner(radius)
	var outer := inner + c.curb_width
	var h := c.curb_height
	for i in CURB_SEGMENTS:
		var a0 := TAU * i / CURB_SEGMENTS
		var a1 := TAU * (i + 1) / CURB_SEGMENTS
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var mid := (d0 + d1).normalized()
		var up := Vector3.UP * h
		_face(m, d0 * inner, d1 * inner, d1 * inner + up, d0 * inner + up, c.granite_color.darkened(0.1), -mid)
		_face(m, d0 * inner + up, d1 * inner + up, d1 * outer + up, d0 * outer + up, c.granite_color, Vector3.UP)
		_face(m, d0 * outer, d1 * outer, d1 * outer + up, d0 * outer + up, c.granite_color.darkened(0.1), mid)
	_add_static("Curb", m.commit())


func _build_scenery() -> void:
	_rng.seed = look().scenery_seed
	_build_terrace_body()
	_build_balustrades()
	_build_upper_terrace()
	_build_statue()
	_build_low_props()
	_build_tall_props()
	_build_sugarloaf()
	_build_city()
	_build_trees()
	_build_boats()


func _build_terrain() -> void:
	var c := Tuning.arena_cristo_redentor
	var n := c.terrain_cells
	var size := c.terrain_size
	var cell := size / n
	var half := size * 0.5
	_heights.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			_heights[j * (n + 1) + i] = ground_height(-half + i * cell, -half + j * cell, radius)
	var m := PropMesh.new()
	var far_reach := Tuning.camera.far
	for j in n:
		for i in n:
			var x0 := -half + i * cell
			var z0 := -half + j * cell
			var centre := Vector2(x0 + cell * 0.5, z0 + cell * 0.5)
			if footprint_distance(centre, radius) < -cell:
				continue  # under the terraces
			if centre.length() > far_reach + cell:
				continue  # past the far plane
			var p00 := Vector3(x0, _heights[j * (n + 1) + i], z0)
			var p10 := Vector3(x0 + cell, _heights[j * (n + 1) + i + 1], z0)
			var p01 := Vector3(x0, _heights[(j + 1) * (n + 1) + i], z0 + cell)
			var p11 := Vector3(x0 + cell, _heights[(j + 1) * (n + 1) + i + 1], z0 + cell)
			if maxf(maxf(p00.y, p10.y), maxf(p01.y, p11.y)) < sea_y() - 2.0:
				continue  # under the sea
			_ground_tri(m, p00, p10, p11)
			_ground_tri(m, p00, p11, p01)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = m.commit()
	mi.material_override = _prop_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## One terrain triangle, facing up, coloured by its slope and place: bare
## granite on steep faces, forest on the slopes, sand on the beach, the
## city's ground on the plain, hazed far away.
func _ground_tri(m: PropMesh, a: Vector3, b: Vector3, cc: Vector3) -> void:
	var c := Tuning.arena_cristo_redentor
	var normal := (b - a).cross(cc - a)
	if normal.y < 0.0:
		var t := b
		b = cc
		cc = t
		normal = -normal
	var up := normal.normalized().y
	var mid := (a + b + cc) / 3.0
	var color := c.forest_color.lerp(c.forest_dark, _rng.randf())
	var above := mid.y - sea_y()
	if above < c.lowland_height + 1.5 and mid.z > coast_z(mid.x) - c.beach_width * 1.6:
		color = c.sand_color.darkened(_rng.randf_range(0.0, 0.08))
	elif above < c.lowland_height + 2.5 and up > 0.9:
		color = c.city_ground.darkened(_rng.randf_range(0.0, 0.12))
	# Granite on the steep faces; the far ranges stay mostly forested.
	var far := smoothstep(c.far_start, c.far_end, Vector2(mid.x, mid.z).length())
	color = color.lerp(look().rock_color, (1.0 - smoothstep(0.42, 0.62, up)) * 0.85 * (1.0 - 0.65 * far))
	color = color.lerp(c.far_color, far * 0.3)
	m.tri(a, b, cc, color)


## The terrain mesh's own height at (x, z) (its triangles, not ground_height),
## so what stands on it stands on what is drawn.
func _mesh_height(x: float, z: float) -> float:
	var c := Tuning.arena_cristo_redentor
	var n := c.terrain_cells
	var cell := c.terrain_size / n
	var gx := clampf((x + c.terrain_size * 0.5) / cell, 0.0, n - 0.001)
	var gz := clampf((z + c.terrain_size * 0.5) / cell, 0.0, n - 0.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var h00 := _heights[j * (n + 1) + i]
	var h10 := _heights[j * (n + 1) + i + 1]
	var h01 := _heights[(j + 1) * (n + 1) + i]
	var h11 := _heights[(j + 1) * (n + 1) + i + 1]
	if fx >= fz:
		return h00 + (h10 - h00) * fx + (h11 - h10) * fz
	return h00 + (h11 - h01) * fx + (h01 - h00) * fz


func _build_sea() -> void:
	var c := Tuning.arena_cristo_redentor
	var mat := _shader_material(SEA_SHADER)
	mat.set_shader_parameter("deep", c.sea_deep)
	mat.set_shader_parameter("light", c.sea_light)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * c.terrain_size
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	mi.mesh = plane
	mi.position.y = sea_y()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_clouds() -> void:
	var c := Tuning.arena_cristo_redentor
	var mat := _shader_material(CLOUD_SHADER)
	mat.set_shader_parameter("cloud", c.cloud_color)
	mat.set_shader_parameter("fade_to", Tuning.camera.far - FAR_MARGIN)
	mat.set_shader_parameter("fade_from", Tuning.camera.far - FAR_MARGIN * 4.0)
	mat.set_shader_parameter("clear_radius", terrace_outer(radius) + c.upper_depth)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * c.terrain_size
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Clouds"
	mi.mesh = plane
	mi.position.y = c.cloud_height
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## The bottom of the terraces' walls: below the lowest ground around them.
func _footing_y() -> float:
	var c := Tuning.arena_cristo_redentor
	var low := 0.0
	var reach := terrace_outer(radius)
	for k in 16:
		var corner := octagon_corner(k % 8, reach)
		low = minf(low, ground_height(corner.x, corner.y, radius))
		var spot := statue_spot(radius) + Vector2(upper_half_width(radius) * (1.0 if k % 2 == 0 else -1.0), c.upper_depth * (0.5 if k < 8 else -0.5))
		low = minf(low, ground_height(spot.x, spot.y, radius))
	return low - c.terrace_height


## The octagon's edge walls, down into the rock.
func _build_terrace_body() -> void:
	var c := Tuning.arena_cristo_redentor
	var to := terrace_outer(radius)
	var bottom := _footing_y()
	var m := PropMesh.new()
	for k in 8:
		var a2 := octagon_corner(k - 1, to)
		var b2 := octagon_corner(k, to)
		var a := Vector3(a2.x, 0.0, a2.y)
		var b := Vector3(b2.x, 0.0, b2.y)
		var n2 := side_normal(k)
		var out := Vector3(n2.x, 0.0, n2.y)
		_face(m, a + Vector3.UP * bottom, b + Vector3.UP * bottom, b, a, c.granite_color.darkened(0.15), out)
		# A coping course a little proud at the top.
		var proud := out * 0.15
		_face(m, a + proud + Vector3.DOWN * 0.45, b + proud + Vector3.DOWN * 0.45, b + proud, a + proud, c.concrete_color, out)
	_add_static("TerraceWalls", m.commit())


## Balustrades: every side of the octagon but the stairs', and the upper
## terrace's edges. Balusters are one MultiMesh.
func _build_balustrades() -> void:
	var c := Tuning.arena_cristo_redentor
	var rails := PropMesh.new()
	var balusters: Array = []
	var at := terrace_half(radius) + c.terrace_wall * 0.5
	for k in 8:
		if k == STAIR_SIDE:
			continue
		var a := octagon_corner(k - 1, at)
		var b := octagon_corner(k, at)
		_balustrade(rails, balusters, Vector3(a.x, 0.0, a.y), Vector3(b.x, 0.0, b.y))
	var y := c.upper_height
	var uw := upper_half_width(radius) - c.terrace_wall * 0.5
	var front := upper_front_z(radius) - c.terrace_wall * 0.5
	var back := upper_back_z(radius) + c.terrace_wall * 0.5
	var notch := c.stairs_width * 0.5 + c.terrace_wall * 0.5
	var notch_end := upper_front_z(radius) - c.stairs_depth
	for s: float in [-1.0, 1.0]:
		_balustrade(rails, balusters, Vector3(s * uw, y, front), Vector3(s * notch, y, front))
		_balustrade(rails, balusters, Vector3(s * notch, y, front), Vector3(s * notch, y, notch_end))
		_balustrade(rails, balusters, Vector3(s * uw, y, front), Vector3(s * uw, y, back))
	_balustrade(rails, balusters, Vector3(-uw, y, back), Vector3(uw, y, back))
	_add_static("Balustrades", rails.commit())
	_batch("Balusters", _baluster_mesh(), balusters)


## A balustrade from a to b (centre line, at floor height): plinth, rail,
## and baluster spots appended to `balusters`.
func _balustrade(m: PropMesh, balusters: Array, a: Vector3, b: Vector3) -> void:
	var c := Tuning.arena_cristo_redentor
	var along := b - a
	var length := along.length()
	if length < 0.1:
		return
	var dir := along / length
	var basis := Basis(Vector3(-dir.z, 0.0, dir.x), Vector3.UP, -dir)
	var mid := (a + b) * 0.5
	var w := c.terrace_wall
	m.box(Transform3D(basis, mid + Vector3.UP * 0.1), Vector3(w, 0.2, length + w), c.concrete_color.darkened(0.05))
	m.box(Transform3D(basis, mid + Vector3.UP * (c.balustrade_height - 0.07)), Vector3(w * 1.1, 0.14, length + w * 1.1), c.concrete_color)
	var count := maxi(int(length / c.baluster_spacing), 1)
	for i in count:
		var at := a + dir * (length * (i + 0.5) / count) + Vector3.UP * 0.2
		balusters.append([Transform3D(basis, at), Color.WHITE])


## The upper terrace: its body either side of the stair notch and behind it,
## the steps in the notch, its paving.
func _build_upper_terrace() -> void:
	var c := Tuning.arena_cristo_redentor
	var bottom := _footing_y()
	var top := c.upper_height
	var uw := upper_half_width(radius)
	var front := upper_front_z(radius)
	var back := upper_back_z(radius)
	var sw := c.stairs_width * 0.5
	var notch_end := front - c.stairs_depth
	var wall := c.granite_color.darkened(0.15)
	var m := PropMesh.new()
	var mid_y := (top + bottom) * 0.5
	var h := top - bottom
	for s: float in [-1.0, 1.0]:
		var cx := s * (sw + uw) * 0.5
		m.block(Vector3(cx, mid_y, (front + notch_end) * 0.5), Vector3(uw - sw, h, front - notch_end), wall)
	m.block(Vector3(0.0, mid_y, (notch_end + back) * 0.5), Vector3(uw * 2.0, h, notch_end - back), wall)
	# Paving on top, a hair above the body so it wins the depth test.
	for s: float in [-1.0, 1.0]:
		m.block(Vector3(s * (sw + uw) * 0.5, top + 0.02, (front + notch_end) * 0.5), Vector3(uw - sw, 0.04, front - notch_end), c.paving_light)
	m.block(Vector3(0.0, top + 0.02, (notch_end + back) * 0.5), Vector3(uw * 2.0, 0.04, notch_end - back), c.paving_light)
	# Coping along the front wall.
	for s: float in [-1.0, 1.0]:
		m.block(Vector3(s * (sw + uw) * 0.5, top - 0.25, front + 0.08), Vector3(uw - sw, 0.5, 0.16), c.concrete_color)
	# The steps.
	var steps := maxi(ceili(top / c.step_rise), 1)
	var rise := top / steps
	var tread := c.stairs_depth / steps
	for i in steps:
		var z_front := front - i * tread
		var step_top := (i + 1) * rise
		var color := c.granite_color if i % 2 == 0 else c.granite_color.darkened(0.06)
		m.block(Vector3(0.0, step_top * 0.5, (z_front + notch_end) * 0.5), Vector3(sw * 2.0, step_top, z_front - notch_end), color)
	_add_static("UpperTerrace", m.commit())


## The pedestal with its chapel door, and the statue on it, facing +Z.
func _build_statue() -> void:
	var c := Tuning.arena_cristo_redentor
	var spot := statue_spot(radius)
	var base := Vector3(spot.x, c.upper_height, spot.y)
	var ps := c.pedestal_size
	var m := PropMesh.new()
	var stone := c.concrete_color
	var dark := Color(0.08, 0.07, 0.07)
	# Pedestal: a stepped base, the block with its grooves, a cornice.
	m.block(base + Vector3(0.0, 0.3, 0.0), Vector3(ps.x + 2.0, 0.6, ps.z + 2.0), stone.darkened(0.08))
	m.block(base + Vector3(0.0, 0.8, 0.0), Vector3(ps.x + 1.0, 0.4, ps.z + 1.0), stone.darkened(0.04))
	m.block(base + Vector3(0.0, ps.y * 0.5, 0.0), Vector3(ps.x, ps.y, ps.z), stone)
	m.block(base + Vector3(0.0, ps.y - 0.3, 0.0), Vector3(ps.x + 0.7, 0.6, ps.z + 0.7), stone.lightened(0.05))
	m.block(base + Vector3(0.0, ps.y + 0.15, 0.0), Vector3(ps.x - 1.0, 0.3, ps.z - 1.0), stone.darkened(0.05))
	for k in 4:
		var n := Vector3(sin(TAU * k / 4.0), 0.0, cos(TAU * k / 4.0))
		var t := Vector3(n.z, 0.0, -n.x)
		# k = 0, 2: the +Z / -Z faces, ps.x wide and ps.z / 2 out.
		var half := (ps.z if k % 2 == 0 else ps.x) * 0.5
		var wide := ps.x if k % 2 == 0 else ps.z
		for g in 4:
			var u := (g - 1.5) * wide * 0.22
			if k == 0 and absf(u) < 2.0:
				continue  # the door
			m.box(Transform3D(Basis(t, Vector3.UP, n), base + n * (half + 0.02) + t * u + Vector3.UP * ps.y * 0.48),
					Vector3(0.18, ps.y * 0.7, 0.04), stone.darkened(0.18))
	var face := base + Vector3(0.0, 0.0, ps.z * 0.5 + 0.03)
	m.block(face + Vector3(0.0, 1.0 + 1.6, 0.0), Vector3(2.4, 3.2, 0.05), dark)
	_arch(m, face + Vector3(0.0, 1.0 + 3.2, 0.03), 1.2, dark)  # in front of the frame panel
	m.block(face + Vector3(0.0, 3.5, -0.01), Vector3(3.4, 5.0, 0.04), stone.darkened(0.1))
	_add_static("Pedestal", m.commit())
	var statue := PropMesh.new()
	_statue(statue, base + Vector3.UP * (ps.y + 0.3), c.statue_height, c.arm_span)
	_add_static("Statue", statue.commit())


## The figure, its feet at `foot`, `height` tall to the top of the head, arms
## open along X, facing +Z: robe, belt, the cloak's fold, the heart, arms
## with their hanging sleeves, hands, neck, head and hair.
func _statue(m: PropMesh, foot: Vector3, height: float, span: float) -> void:
	var c := Tuning.arena_cristo_redentor
	var h := height / STATUE_TOP
	var stone := c.statue_color
	var shade := c.statue_shade
	m.block(foot + Vector3(0.0, h * 0.018, 0.0), Vector3(h * 0.23, h * 0.036, h * 0.2), shade)
	var robe: Array[Vector3] = [
		Vector3(0.095, 0.036, 0.075), Vector3(0.092, 0.08, 0.072), Vector3(0.086, 0.3, 0.066),
		Vector3(0.08, 0.5, 0.061), Vector3(0.075, 0.56, 0.058), Vector3(0.082, 0.66, 0.06),
		Vector3(0.092, 0.75, 0.058), Vector3(0.088, 0.775, 0.052), Vector3(0.05, 0.795, 0.038),
	]
	_column(m, foot, _scaled(robe, h), 12, stone)
	# Feet peeking out under the hem.
	for s: float in [-1.0, 1.0]:
		m.block(foot + Vector3(s * h * 0.025, h * 0.045, h * 0.075), Vector3(h * 0.03, h * 0.018, h * 0.04), shade)
	# Belt, the cloak's front fold, the heart.
	_column(m, foot, _scaled([Vector3(0.077, 0.535, 0.06), Vector3(0.078, 0.56, 0.061)] as Array[Vector3], h), 12, shade)
	m.block(foot + Vector3(h * 0.012, h * 0.3, h * 0.066), Vector3(h * 0.012, h * 0.48, h * 0.01), shade)
	m.block(foot + Vector3(-h * 0.02, h * 0.69, h * 0.061), Vector3(h * 0.022, h * 0.022, h * 0.008), shade)
	# Arms, straight out from the shoulders, a little down toward the hands.
	var shoulder_y := h * 0.765
	var reach := span * 0.5
	for s: float in [-1.0, 1.0]:
		var sh := foot + Vector3(s * h * 0.07, shoulder_y, 0.0)
		var wrist := foot + Vector3(s * (reach - h * 0.035), shoulder_y - h * 0.01, h * 0.005)
		m.rod(sh, wrist, h * 0.032, h * 0.021, 8, stone)
		# The sleeve hangs from the forearm: a thick drape under the arm.
		var t := h * 0.03
		var top_in := foot + Vector3(s * h * 0.1, shoulder_y - h * 0.01, 0.0)
		var top_out := foot + Vector3(s * reach * 0.72, shoulder_y - h * 0.012, 0.0)
		var low_out := foot + Vector3(s * reach * 0.6, shoulder_y - h * 0.075, 0.0)
		var low_in := foot + Vector3(s * h * 0.11, shoulder_y - h * 0.15, 0.0)
		_slab(m, top_in, top_out, low_out, low_in, Vector3(0.0, 0.0, t), stone)
		# The hand: open, palm forward, fingers together.
		m.box(Transform3D(Basis.IDENTITY, wrist + Vector3(s * h * 0.022, -h * 0.004, 0.0)), Vector3(h * 0.042, h * 0.034, h * 0.012), stone)
		m.box(Transform3D(Basis.IDENTITY, wrist + Vector3(s * h * 0.006, h * 0.012, h * 0.006)), Vector3(h * 0.01, h * 0.016, h * 0.01), stone)
	# Neck, head (tilted a little down and forward), hair.
	m.rod(foot + Vector3(0.0, h * 0.79, 0.0), foot + Vector3(0.0, h * 0.83, h * 0.004), h * 0.024, h * 0.022, 8, stone)
	var head: Array[Vector3] = [
		Vector3(0.0, 0.82, 0.0), Vector3(0.03, 0.825, 0.034), Vector3(0.04, 0.85, 0.045),
		Vector3(0.041, 0.875, 0.046), Vector3(0.036, 0.9, 0.04), Vector3(0.022, 0.915, 0.026), Vector3(0.0, 0.92, 0.0),
	]
	var head_at := foot + Vector3(0.0, -h * 0.004, h * 0.012)
	_column(m, head_at, _scaled(head, h), 10, stone)
	var hair: Array[Vector3] = [
		Vector3(0.0, 0.8, 0.0), Vector3(0.036, 0.805, 0.03), Vector3(0.045, 0.85, 0.04),
		Vector3(0.044, 0.89, 0.04), Vector3(0.03, 0.915, 0.028), Vector3(0.0, 0.924, 0.0),
	]
	_column(m, head_at + Vector3(0.0, 0.0, -h * 0.01), _scaled(hair, h), 10, shade)


static func _scaled(rings: Array[Vector3], h: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for ring in rings:
		out.append(ring * h)
	return out


## Benches, bromeliad planters and coconut piles in the rings around the
## curb: low enough for the camera to pass over.
func _build_low_props() -> void:
	var c := Tuning.arena_cristo_redentor
	var benches: Array = []
	var planters: Array = []
	var flowers: Array = []
	var coconuts: Array = []
	for spot in low_prop_spots(radius):
		if _rng.randf() < c.prop_skip_chance:
			continue
		var pos := Vector3(spot.x, 0.0, spot.y)
		var tangent := atan2(spot.x, spot.y) + PI * 0.5
		var roll := _rng.randf()
		if roll < 0.4:
			benches.append([Transform3D(Basis(Vector3.UP, tangent), pos), Color.WHITE.darkened(_rng.randf_range(0.0, 0.1))])
		elif roll < 0.8:
			var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), pos)
			planters.append([xf, Color.WHITE])
			flowers.append([xf, c.flower_colors[_rng.randi() % c.flower_colors.size()]])
		else:
			coconuts.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), pos), Color.WHITE.darkened(_rng.randf_range(0.0, 0.15))])
	_batch("Benches", _bench_mesh(), benches)
	_batch("Planters", _bromeliad_planter_mesh(), planters)
	_batch("Bromeliads", _bract_mesh(), flowers)
	_batch("Coconuts", _coconut_mesh(), coconuts)


## Coin binoculars, corner lamps, the palms at the stairs' foot: all beyond
## the camera's reach.
func _build_tall_props() -> void:
	var c := Tuning.arena_cristo_redentor
	var viewers: Array = []
	for spot in viewer_spots(radius):
		viewers.append([Transform3D(Basis(Vector3.UP, atan2(spot.x, spot.y)), Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_batch("Viewers", _viewer_mesh(), viewers)
	var lamps: Array = []
	for spot in lamp_spots(radius):
		lamps.append([Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_batch("Lamps", _lamp_mesh(), lamps)
	var palms: Array = []
	for spot in palm_spots(radius):
		var s := c.palm_height
		palms.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_batch("Palms", _palm_mesh(), palms)
	var tubs: Array = []
	for spot in palm_spots(radius):
		tubs.append([Transform3D(Basis.IDENTITY.scaled(Vector3(2.2, 1.4, 2.2)), Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_batch("PalmPlanters", _planter_mesh(), tubs)


## Sugarloaf and Urca rising from the bay, and the cable car linking the
## shore, Urca's top and Sugarloaf's.
func _build_sugarloaf() -> void:
	var c := Tuning.arena_cristo_redentor
	var m := PropMesh.new()
	var bed := sea_y() - c.sea_floor
	var loaf: Array[Vector3] = [
		Vector3(1.15, 0.0, 0.85), Vector3(1.0, 0.18, 0.75), Vector3(0.92, 0.32, 0.68), Vector3(0.84, 0.5, 0.6),
		Vector3(0.74, 0.66, 0.52), Vector3(0.6, 0.8, 0.42), Vector3(0.42, 0.91, 0.3), Vector3(0.2, 0.98, 0.15),
		Vector3(0.0, 1.0, 0.0),
	]
	var loaf_top := _rock(m, c.sugarloaf_pos, bed, c.sugarloaf_height + c.sea_floor, c.sugarloaf_radius, loaf, -0.5)
	var urca: Array[Vector3] = [
		Vector3(1.2, 0.0, 0.9), Vector3(1.0, 0.3, 0.8), Vector3(0.85, 0.6, 0.68), Vector3(0.62, 0.85, 0.52),
		Vector3(0.35, 0.97, 0.3), Vector3(0.0, 1.0, 0.0),
	]
	var urca_top := _rock(m, c.urca_pos, bed, c.urca_height + c.sea_floor, c.urca_radius, urca, 0.3)
	_add_static("Sugarloaf", m.commit())

	var cable := PropMesh.new()
	var shore := Vector3(c.urca_pos.x - c.urca_radius * 0.4, sea_y() + c.lowland_height + 6.0, coast_z(c.urca_pos.x) - c.beach_width * 1.5)
	shore.y = maxf(shore.y, ground_height(shore.x, shore.z, radius) + 6.0)
	var station := c.cable_car_size * Vector3(1.6, 1.0, 1.3)
	for at: Vector3 in [shore, urca_top, loaf_top]:
		cable.block(at + Vector3.DOWN * station.y * 0.3, station, c.concrete_color)
	var cars := 0
	for leg: Array in [[shore, urca_top], [urca_top, loaf_top]]:
		var a: Vector3 = leg[0]
		var b: Vector3 = leg[1]
		var points := PackedVector3Array()
		var radii := PackedFloat32Array()
		var span := Vector2(b.x - a.x, b.z - a.z).length()
		for i in 13:
			var t := i / 12.0
			points.append(a.lerp(b, t) + Vector3.DOWN * span * 0.04 * (1.0 - (2.0 * t - 1.0) * (2.0 * t - 1.0)))
			radii.append(c.cable_radius)
		cable.tube(points, radii, 4, c.iron_color)
		var at := points[4 + cars * 4] + Vector3.DOWN * c.cable_car_size.y * 0.7
		cable.block(at, c.cable_car_size, Color(0.9, 0.5, 0.15))
		cable.block(at + Vector3.UP * c.cable_car_size.y * 0.1, c.cable_car_size * Vector3(1.02, 0.35, 1.02), c.window_color)
		cars += 1
	_add_static("CableCar", cable.commit())


## A granite dome: `profile` rings (x/z half widths in radii, y in heights)
## around `pos`, from `bed` up `h`, the rock showing above a forested foot.
## Returns its summit.
func _rock(m: PropMesh, pos: Vector2, bed: float, h: float, r: float, profile: Array[Vector3], yaw: float) -> Vector3:
	var c := Tuning.arena_cristo_redentor
	var basis := Basis(Vector3.UP, yaw)
	var origin := Vector3(pos.x, bed, pos.y)
	var sides := 16
	var rings: Array[PackedVector3Array] = []
	for ring in profile:
		var pts := PackedVector3Array()
		for s in sides:
			var a := TAU * s / sides
			var jitter := 1.0 + _rng.randf_range(-0.06, 0.06) * (1.0 if ring.x > 0.0 else 0.0)
			pts.append(origin + basis * Vector3(cos(a) * ring.x * r * jitter, ring.y * h, sin(a) * ring.z * r * jitter))
		rings.append(pts)
	for i in rings.size() - 1:
		for s in sides:
			var e := (s + 1) % sides
			var a := rings[i][s]
			var b := rings[i][e]
			var cc := rings[i + 1][e]
			var d := rings[i + 1][s]
			var mid := (a + b + cc + d) * 0.25
			var out := Vector3(mid.x - origin.x, 0.0, mid.z - origin.z).normalized() + Vector3.UP * 0.3
			var above := mid.y - sea_y()
			var color := c.forest_color.lerp(c.forest_dark, _rng.randf()) if above < h * 0.25 else look().rock_color.darkened(_rng.randf_range(0.0, 0.15))
			if above < h * 0.25 and i == 0:
				color = look().rock_color.darkened(0.3)
			_face(m, a, b, cc, d, color, out)
	return rings[rings.size() - 1][0]


## Buildings on the plain (taller toward the beach) and houses climbing the
## lower hillsides: one MultiMesh of a unit block, windows by the shader.
func _build_city() -> void:
	var c := Tuning.arena_cristo_redentor
	var blocks: Array = []
	var half := minf(c.terrain_size * 0.5, Tuning.camera.far) - FAR_MARGIN
	var steps := int(half * 2.0 / c.city_spacing)
	for j in steps:
		for i in steps:
			if blocks.size() >= c.city_max:
				break
			var x := -half + (i + 0.5 + _rng.randf_range(-0.25, 0.25)) * c.city_spacing
			var z := -half + (j + 0.5 + _rng.randf_range(-0.25, 0.25)) * c.city_spacing
			if not is_city(x, z, radius):
				continue
			var to_shore := coast_z(x) - z
			var tall := c.beachfront_height if to_shore < c.beachfront_band else c.city_max_height
			var h := _rng.randf_range(c.city_min_height, tall) * (1.0 if _rng.randf() < 0.8 else 0.4)
			var w := c.city_spacing * _rng.randf_range(0.55, 0.85)
			var d := c.city_spacing * _rng.randf_range(0.55, 0.85)
			var yaw := _rng.randf_range(-0.12, 0.12)
			var y := _mesh_height(x, z)
			blocks.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(w, h, d)), Vector3(x, y, z)),
					c.building_colors[_rng.randi() % c.building_colors.size()]])
	var city := blocks.size()
	var attempts := 0
	while blocks.size() - city < c.house_count and attempts < c.house_count * 12:
		attempts += 1
		var x := _rng.randf_range(-half, half)
		var z := _rng.randf_range(-half, half)
		if Vector2(x, z).length() > half:
			continue
		var y := ground_height(x, z, radius)
		var above := y - sea_y()
		if above < c.house_band.x or above > c.house_band.y or z > coast_z(x) - c.beach_width:
			continue
		if footprint_distance(Vector2(x, z), radius) < c.mountain_radius * 0.5:
			continue  # Corcovado's own slopes are park
		if _terrain_noise().get_noise_2d(x * 2.3 + 300.0, z * 2.3) < 0.15:
			continue  # the houses come in clusters
		var slope := Vector2(ground_height(x + 3.0, z, radius) - y, ground_height(x, z + 3.0, radius) - y).length() / 3.0
		if slope > 0.9:
			continue
		var s := _rng.randf_range(4.0, 7.0)
		var hh := _rng.randf_range(3.0, 8.0)
		blocks.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, hh, s * _rng.randf_range(0.7, 1.2))),
				Vector3(x, _mesh_height(x, z), z)), c.house_colors[_rng.randi() % c.house_colors.size()]])
	var mi := _batch("City", _building_mesh(), blocks, false)
	if mi != null:
		mi.material_override = _city_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Atlantic forest on every slope that isn't bare rock, city or sea; palms
## along the beach.
func _build_trees() -> void:
	var c := Tuning.arena_cristo_redentor
	var trees: Array = []
	var half := minf(c.terrain_size * 0.5 - 20.0, Tuning.camera.far - FAR_MARGIN)
	var attempts := 0
	while trees.size() < c.tree_count and attempts < c.tree_count * 6:
		attempts += 1
		var x := _rng.randf_range(-half, half)
		var z := _rng.randf_range(-half, half)
		var p := Vector2(x, z)
		if p.length() > half or footprint_distance(p, radius) < 4.0:
			continue
		var y := _mesh_height(x, z)
		if y < sea_y() + c.lowland_height + 1.0 or is_city(x, z, radius):
			continue
		if z > coast_z(x) - c.beach_width:
			continue
		var slope := Vector2(_mesh_height(x + 3.0, z) - y, _mesh_height(x, z + 3.0) - y).length() / 3.0
		if slope > 1.3:
			continue  # bare granite
		var h := _rng.randf_range(c.tree_min_height, c.tree_max_height)
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(h * _rng.randf_range(0.8, 1.3), h, h)),
				Vector3(x, y - 0.4, z))
		trees.append([xf, c.tree_colors[_rng.randi() % c.tree_colors.size()]])
	var mi := _batch("Trees", _canopy_tree_mesh(), trees)
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var palms: Array = []
	var x := -half
	while x < half:
		var z := coast_z(x) - c.beach_width * 1.1
		if Vector2(x, z).length() < half:
			var y := _mesh_height(x, z)
			if y > sea_y() and y < sea_y() + c.lowland_height + 3.0:
				var s := _rng.randf_range(0.6, 0.9) * c.palm_height
				palms.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, y - 0.3, z)),
						Color.WHITE.darkened(_rng.randf_range(0.0, 0.15))])
		x += c.beach_palm_spacing * _rng.randf_range(0.7, 1.3)
	var pmi := _batch("BeachPalms", _palm_mesh(), palms)
	if pmi != null:
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_boats() -> void:
	var c := Tuning.arena_cristo_redentor
	var boats: Array = []
	var attempts := 0
	var reach := Tuning.camera.far - FAR_MARGIN * 3.0
	while boats.size() < c.boat_count and attempts < c.boat_count * 20:
		attempts += 1
		var x := _rng.randf_range(-reach, reach)
		var z := _rng.randf_range(c.coast_z, reach)
		var p := Vector2(x, z)
		if p.length() > reach or z < coast_z(x) + c.beach_width * 2.0:
			continue
		if ground_height(x, z, radius) > sea_y() - 3.0:
			continue
		if p.distance_to(c.sugarloaf_pos) < c.sugarloaf_radius * 1.4 or p.distance_to(c.urca_pos) < c.urca_radius * 1.4:
			continue
		var s := _rng.randf_range(0.5, 1.0)
		boats.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, sea_y(), z)), Color.WHITE])
	var mi := _batch("Boats", _boat_mesh(), boats)
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- helpers ------------------------------------------------------------------

## A quad facing `outward`, whatever order its corners come in.
static func _face(m: PropMesh, a: Vector3, b: Vector3, cc: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
	if (b - a).cross(d - a).dot(outward) >= 0.0:
		m.quad(a, b, cc, d, color)
	else:
		m.quad(d, cc, b, a, color)


static func _tri_facing(m: PropMesh, a: Vector3, b: Vector3, cc: Vector3, color: Color, outward: Vector3) -> void:
	if (b - a).cross(cc - a).dot(outward) >= 0.0:
		m.tri(a, b, cc, color)
	else:
		m.tri(a, cc, b, color)


## Elliptic rings (x = half width, y = height, z = half depth) stacked up
## from `origin`, faceted, capped where a ring isn't a point.
static func _column(m: PropMesh, origin: Vector3, rings: Array[Vector3], sides: int, color: Color) -> void:
	for i in rings.size() - 1:
		var lo := rings[i]
		var hi := rings[i + 1]
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var am := (a0 + a1) * 0.5
			var p00 := origin + Vector3(cos(a0) * lo.x, lo.y, sin(a0) * lo.z)
			var p01 := origin + Vector3(cos(a1) * lo.x, lo.y, sin(a1) * lo.z)
			var p11 := origin + Vector3(cos(a1) * hi.x, hi.y, sin(a1) * hi.z)
			var p10 := origin + Vector3(cos(a0) * hi.x, hi.y, sin(a0) * hi.z)
			var out := Vector3(cos(am), 0.0, sin(am)) + Vector3.UP * (lo.x - hi.x) / maxf(hi.y - lo.y, 0.001)
			if lo.x <= 0.0:  # a point below: one triangle (a quad's winding test degenerates)
				_tri_facing(m, p00, p11, p10, color, out)
			elif hi.x <= 0.0:
				_tri_facing(m, p00, p01, p11, color, out)
			else:
				_face(m, p00, p01, p11, p10, color, out)
	for end: int in [0, rings.size() - 1]:
		var ring := rings[end]
		if ring.x <= 0.0:
			continue
		var centre := origin + Vector3.UP * ring.y
		var out := Vector3.DOWN if end == 0 else Vector3.UP
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			_tri_facing(m, centre, origin + Vector3(cos(a0) * ring.x, ring.y, sin(a0) * ring.z),
					origin + Vector3(cos(a1) * ring.x, ring.y, sin(a1) * ring.z), color, out)


## A flat four-sided slab: the face a, b, c, d (in a plane) pushed `depth`
## both ways along it, with its rims.
static func _slab(m: PropMesh, a: Vector3, b: Vector3, cc: Vector3, d: Vector3, depth: Vector3, color: Color) -> void:
	var f: Array[Vector3] = [a + depth, b + depth, cc + depth, d + depth]
	var k: Array[Vector3] = [a - depth, b - depth, cc - depth, d - depth]
	_face(m, f[0], f[1], f[2], f[3], color, depth)
	_face(m, k[0], k[1], k[2], k[3], color, -depth)
	var centre := (a + b + cc + d) * 0.25
	for i in 4:
		var e := (i + 1) % 4
		var out := ((f[i] + f[e]) * 0.5 - depth) - centre
		_face(m, f[i], f[e], k[e], k[i], color.darkened(0.05), out)


## A half disc standing on `base` (its diameter), facing +Z.
static func _arch(m: PropMesh, base: Vector3, r: float, color: Color) -> void:
	var parts := 10
	for i in parts:
		var a0 := PI * i / parts
		var a1 := PI * (i + 1) / parts
		_tri_facing(m, base, base + Vector3(cos(a0), sin(a0), 0.0) * r, base + Vector3(cos(a1), sin(a1), 0.0) * r, color, Vector3.BACK)


## A faceted ball.
static func _ball(m: PropMesh, centre: Vector3, r: float, sides: int, color: Color) -> void:
	var rings: Array[Vector3] = []
	for i in 5:
		var a := PI * i / 4.0 - PI * 0.5
		rings.append(Vector3(cos(a) * r, sin(a) * r, cos(a) * r))
	_column(m, centre, rings, sides, color)


# --- prop meshes (local origin on the ground) --------------------------------

static func _baluster_mesh() -> ArrayMesh:
	var c := Tuning.arena_cristo_redentor
	var h := c.balustrade_height - 0.34
	var m := PropMesh.new()
	var rings: Array[Vector3] = [
		Vector3(0.09, 0.0, 0.09), Vector3(0.09, 0.06, 0.09), Vector3(0.05, 0.1, 0.05), Vector3(0.1, h * 0.4, 0.1),
		Vector3(0.05, h * 0.8, 0.05), Vector3(0.08, h * 0.9, 0.08), Vector3(0.08, h, 0.08),
	]
	_column(m, Vector3.ZERO, rings, 6, c.concrete_color)
	return m.commit()


## A granite slab bench on two legs.
static func _bench_mesh() -> ArrayMesh:
	var c := Tuning.arena_cristo_redentor
	var m := PropMesh.new()
	m.block(Vector3(0.0, 0.39, 0.0), Vector3(0.5, 0.08, 2.0), c.granite_color.lightened(0.1))
	for s: float in [-1.0, 1.0]:
		m.block(Vector3(0.0, 0.18, s * 0.72), Vector3(0.4, 0.36, 0.18), c.granite_color.darkened(0.1))
	return m.commit()


## A round concrete planter, 0.36 m tall.
static func _planter_mesh() -> ArrayMesh:
	var c := Tuning.arena_cristo_redentor
	var m := PropMesh.new()
	var rings: Array[Vector3] = [
		Vector3(0.34, 0.0, 0.34), Vector3(0.42, 0.3, 0.42), Vector3(0.46, 0.33, 0.46), Vector3(0.46, 0.36, 0.46),
		Vector3(0.4, 0.36, 0.4),
	]
	_column(m, Vector3.ZERO, rings, 10, c.concrete_color.darkened(0.05))
	m.rod(Vector3.UP * 0.3, Vector3.UP * 0.34, 0.4, 0.4, 10, Color(0.25, 0.17, 0.11))
	return m.commit()


## A planter with a bromeliad's rosette of leaves.
static func _bromeliad_planter_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	var c := Tuning.arena_cristo_redentor
	var rings: Array[Vector3] = [
		Vector3(0.34, 0.0, 0.34), Vector3(0.42, 0.3, 0.42), Vector3(0.46, 0.33, 0.46), Vector3(0.46, 0.36, 0.46),
		Vector3(0.4, 0.36, 0.4),
	]
	_column(m, Vector3.ZERO, rings, 10, c.concrete_color.darkened(0.05))
	m.rod(Vector3.UP * 0.3, Vector3.UP * 0.34, 0.4, 0.4, 10, Color(0.25, 0.17, 0.11))
	var leaf := Color(0.35, 0.55, 0.25)
	for i in 9:
		var a := TAU * i / 9.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		m.rod(Vector3.UP * 0.33, Vector3.UP * 0.5 + dir * 0.34, 0.07, 0.0, 3, leaf.darkened(0.08 * (i % 2)))
	return m.commit()


## The bromeliad's bracts, white: the instance colour is the flower's.
static func _bract_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	for i in 4:
		var a := TAU * i / 4.0
		m.rod(Vector3.UP * 0.33, Vector3(cos(a) * 0.05, LOW_PROP_HEIGHT, sin(a) * 0.05), 0.05, 0.0, 4, Color.WHITE)
	return m.commit()


## Green coconuts piled for sale.
static func _coconut_mesh() -> ArrayMesh:
	var c := Tuning.arena_cristo_redentor
	var m := PropMesh.new()
	var r := 0.14
	for i in 5:
		var a := TAU * i / 5.0
		_ball(m, Vector3(cos(a) * 0.24, r, sin(a) * 0.24), r, 7, c.coconut_color.darkened(0.06 * (i % 2)))
	_ball(m, Vector3(0.0, r * 2.6, 0.0), r, 7, c.coconut_color)
	m.rod(Vector3(0.0, r * 3.4, 0.0), Vector3(0.05, r * 3.4 + 0.12, 0.02), 0.01, 0.01, 3, Color(0.95, 0.3, 0.35))
	return m.commit()


## Coin binoculars on a post, looking out along local +Z.
static func _viewer_mesh() -> ArrayMesh:
	var c := Tuning.arena_cristo_redentor
	var m := PropMesh.new()
	var paint := Color(0.85, 0.6, 0.12)
	m.block(Vector3(0.0, 0.05, 0.0), Vector3(0.4, 0.1, 0.4), c.iron_color)
	m.rod(Vector3.UP * 0.1, Vector3.UP * 1.1, 0.07, 0.06, 6, paint)
	m.block(Vector3(0.0, 1.25, 0.0), Vector3(0.42, 0.3, 0.34), paint)
	for s: float in [-1.0, 1.0]:
		m.rod(Vector3(s * 0.11, 1.28, 0.1), Vector3(s * 0.11, 1.28, 0.32), 0.07, 0.08, 7, c.iron_color)
		m.rod(Vector3(s * 0.11, 1.28, -0.17), Vector3(s * 0.11, 1.28, -0.24), 0.05, 0.05, 6, c.iron_color)
	return m.commit()


## A cast-iron lamp post with a glass globe.
static func _lamp_mesh() -> ArrayMesh:
	var c := Tuning.arena_cristo_redentor
	var m := PropMesh.new()
	var h := c.lamp_height
	m.rod(Vector3.ZERO, Vector3.UP * 0.5, 0.2, 0.13, 8, c.iron_color)
	m.rod(Vector3.UP * 0.5, Vector3.UP * (h - 0.5), 0.07, 0.05, 6, c.iron_color)
	m.rod(Vector3.UP * (h - 0.55), Vector3.UP * (h - 0.4), 0.14, 0.1, 6, c.iron_color)
	_ball(m, Vector3.UP * (h - 0.15), 0.26, 8, c.glass_color)
	m.rod(Vector3.UP * (h + 0.08), Vector3.UP * (h + 0.22), 0.08, 0.0, 6, c.iron_color)
	return m.commit()


## A palm, 1 m tall (scaled per instance): a slender trunk and a crown of
## drooping fronds.
static func _palm_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	var trunk := Color(0.62, 0.6, 0.56)
	m.tube(PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3(0.0, 0.35, 0.0), Vector3(0.01, 0.75, 0.0), Vector3(0.02, 0.9, 0.0)]),
			PackedFloat32Array([0.0, 0.035, 0.028, 0.022, 0.03]), 6, trunk)
	var top := Vector3(0.02, 0.9, 0.0)
	m.rod(top, top + Vector3.UP * 0.05, 0.03, 0.01, 6, Color(0.4, 0.5, 0.3))
	var frond := Tuning.arena_cristo_redentor.palm_color
	for i in 9:
		var a := TAU * i / 9.0 + 0.3 * (i % 2)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x) * 0.06
		var p0 := top + Vector3.UP * 0.04
		var p1 := top + dir * 0.18 + Vector3.UP * 0.1
		var p2 := top + dir * 0.36 + Vector3.UP * 0.02
		var p3 := top + dir * 0.46 - Vector3.UP * 0.12
		m.two_sided_quad(p0 - side * 0.3, p1 - side, p1 + side, p0 + side * 0.3, frond)
		m.two_sided_quad(p1 - side, p2 - side * 0.8, p2 + side * 0.8, p1 + side, frond.darkened(0.08))
		m.two_sided_quad(p2 - side * 0.8, p3 - side * 0.1, p3 + side * 0.1, p2 + side * 0.8, frond.darkened(0.15))
	return m.commit()


## A rainforest tree, 1 m tall (scaled per instance): short trunk, a wide
## lumpy crown tinted by the instance colour.
static func _canopy_tree_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.rod(Vector3.ZERO, Vector3.UP * 0.45, 0.05, 0.035, 5, Color(0.45, 0.4, 0.33))
	m.tube(PackedVector3Array([Vector3.UP * 0.3, Vector3.UP * 0.3, Vector3.UP * 0.45, Vector3.UP * 0.65,
			Vector3.UP * 0.88, Vector3.UP * 1.0]),
			PackedFloat32Array([0.0, 0.22, 0.42, 0.46, 0.3, 0.0]), 7, Color.WHITE)
	m.tube(PackedVector3Array([Vector3(0.25, 0.45, 0.1), Vector3(0.25, 0.45, 0.1), Vector3(0.3, 0.6, 0.12), Vector3(0.28, 0.78, 0.1)]),
			PackedFloat32Array([0.0, 0.2, 0.22, 0.0]), 6, Color.WHITE.darkened(0.1))
	return m.commit()


## A unit block (origin at the foot, buried a little), roof a little darker.
static func _building_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.block(Vector3(0.0, 0.395, 0.0), Vector3(1.0, 1.19, 1.0), Color.WHITE)
	m.block(Vector3(0.0, 0.995, 0.0), Vector3(1.02, 0.01, 1.02), Color(0.7, 0.7, 0.7))
	return m.commit()


## A small white motor boat, about 9 m long along local +Z.
static func _boat_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.block(Vector3(0.0, 0.5, 0.0), Vector3(2.8, 1.2, 7.0), Color.WHITE)
	m.rod(Vector3(0.0, 0.5, 3.5), Vector3(0.0, 0.5, 5.0), 1.3, 0.1, 4, Color.WHITE)
	m.block(Vector3(0.0, 1.6, -0.8), Vector3(2.0, 1.1, 3.0), Color(0.85, 0.88, 0.9))
	m.block(Vector3(0.0, 1.75, 0.75), Vector3(1.9, 0.6, 0.08), Color(0.2, 0.25, 0.3))
	return m.commit()
