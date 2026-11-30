class_name GizaArena
extends PropArena
## A golden afternoon at Giza: a paved excavation court in the desert, the
## play circle roped off on wooden stakes in its middle. Visual only, like
## every Arena: everything stands outside the rope, so the fighters never
## meet a prop. Looking at -Z: the Sphinx facing the court from below the
## plateau's escarpment, and on the plateau the three pyramids in their
## diagonal with their queens' pyramids. Elsewhere: dunes, palm groves and a
## camel caravan on +X.
## Reads Tuning.arena_giza (data/tuning/arena_giza.tres). Stone shares one
## material (STONE_SHADER: strata, weathering, block joints up close),
## painted parts PropMesh's; repeated props are MultiMeshes of one PropMesh.

const COURT_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 stone_light : source_color;
uniform vec4 stone_dark : source_color;
uniform vec4 sand : source_color;
uniform vec4 granite : source_color;
uniform vec4 gold : source_color;
uniform float radius = 18.0;
uniform float court_half = 28.0;
varying vec3 world_pos;

//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz;
	float near = 1.0 - smoothstep(20.0, 60.0, length(world_pos - CAMERA_POSITION_WORLD));
	// Big limestone slabs in running bond.
	vec2 size = vec2(1.8, 1.2);
	vec2 q = p / size;
	q.x += mod(floor(q.y), 2.0) * 0.5;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float tone = fbm(p * 0.1);
	vec3 c = mix(stone_light.rgb, stone_dark.rgb, clamp(hash(cell) * 0.5 + tone * 0.6 - 0.2, 0.0, 1.0));
	float e = min(min(f.x, 1.0 - f.x) * size.x, min(f.y, 1.0 - f.y) * size.y);
	float joint = 1.0 - smoothstep(0.02, 0.06, e);
	c = mix(c, stone_dark.rgb * 0.75, joint * near);
	// Sand blown into the joints and drifting in from the edges.
	float edge = max(abs(p.x), abs(p.y));
	float drift = smoothstep(0.5, 0.8, fbm(p * 0.22 + 7.0) + smoothstep(court_half - 6.0, court_half, edge) * 0.4);
	c = mix(c, sand.rgb, max(joint * 0.6, drift * 0.85));
	// The inlay: a granite band at the boundary with a gold line, and a
	// sun disc with its rays in the middle.
	float r = length(p);
	float band = 1.0 - smoothstep(0.34, 0.4, abs(r - (radius - 0.5)));
	float line = 1.0 - smoothstep(0.04, 0.08, abs(r - (radius - 0.5)));
	float disc = 1.0 - smoothstep(1.5, 1.56, r);
	float ring = 1.0 - smoothstep(0.12, 0.17, abs(r - 2.4));
	float a = atan(p.y, p.x);
	float rays = step(0.6, 0.5 + 0.5 * cos(a * 12.0)) * step(2.7, r) * (1.0 - step(4.2 - 0.3 * abs(sin(a * 6.0)), r));
	float worn = 0.75 + 0.25 * smoothstep(0.3, 0.7, fbm(p * 0.6));
	c = mix(c, granite.rgb, max(band, ring) * worn);
	c = mix(c, gold.rgb, max(line, max(disc, rays * 0.85)) * worn);
	// The court's edge: a coping course of darker stone.
	c = mix(c, stone_dark.rgb * 0.9, 1.0 - smoothstep(0.55, 0.6, court_half - edge));
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
"""

## Limestone and sandstone: horizontal strata by world height, weathered
## patches, block joints on vertical faces up close. Vertex colour times the
## instance colour is the stone's tint; vertex alpha below 0.75 marks smooth
## casing (no joints, no strata).
const STONE_SHADER := """
shader_type spatial;
render_mode cull_back;
varying vec3 world_pos;
varying vec3 world_n;

//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));  // vertex colours are sRGB, as on PropMesh.material()
	float coursed = step(0.75, COLOR.a);
	float side = 1.0 - abs(world_n.y);
	float strata = 0.9 + 0.1 * sin(world_pos.y * 2.3 + fbm(world_pos.xz * 0.05) * 4.0);
	float weather = fbm(world_pos.xz * 0.08 + world_pos.y * 0.15);
	vec3 c = paint * mix(1.0, strata * (0.9 + 0.2 * weather), coursed);
	float near = 1.0 - smoothstep(20.0, 70.0, length(world_pos - CAMERA_POSITION_WORLD));
	vec2 t = normalize(vec2(-world_n.z, world_n.x) + vec2(0.0001));
	float across = dot(world_pos.xz, t);
	float row = floor(world_pos.y / 0.6);
	float bx = across / 1.3 + mod(row, 2.0) * 0.5;
	float fy = fract(world_pos.y / 0.6);
	float fx = fract(bx);
	float joint = max(1.0 - smoothstep(0.0, 0.06, min(fy, 1.0 - fy)), 1.0 - smoothstep(0.0, 0.04, min(fx, 1.0 - fx)));
	c *= 1.0 - joint * near * side * coursed * 0.35;
	ALBEDO = c;
	ROUGHNESS = 0.95;
}
"""

## Brazier flames: a tapered tube licking upward, yellow at its root.
const FLAME_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 core : source_color;
uniform vec4 tip : source_color;
uniform float height = 1.0;
varying float rise;
void vertex() {
	rise = clamp(VERTEX.y / height, 0.0, 1.0);
	float phase = MODEL_MATRIX[3].x * 1.3 + MODEL_MATRIX[3].z * 0.7;
	VERTEX.x += sin(TIME * 7.0 + VERTEX.y * 5.0 + phase) * 0.08 * rise;
	VERTEX.z += cos(TIME * 6.1 + VERTEX.y * 4.0 + phase) * 0.08 * rise;
	VERTEX.y *= 1.0 + 0.15 * sin(TIME * 9.0 + phase);
}
void fragment() {
	ALBEDO = mix(core.rgb, tip.rgb, smoothstep(0.1, 0.8, rise)) * 1.6;
}
"""

## Footprint radius of a low prop (a fallen block, an amphora lying down).
const LOW_PROP_REACH := 1.4
## Brazier bowl's radius, and its flame's height.
const BRAZIER_REACH := 0.55
const FLAME_HEIGHT := 0.9
## Palms: a crown's reach at scale 1 (BeachArena._palm_mesh: lean plus the
## longest frond), the biggest scale one is drawn at, and how far off the
## court's edge one stands.
const PALM_REACH := 6.4
const PALM_MAX_SCALE := 1.25
const PALM_EDGE_CLEAR := 3.0
## The Sphinx is modelled SPHINX_MODEL_LENGTH long (scaled to sphinx_length);
## half its width (the haunches) at that length.
const SPHINX_MODEL_LENGTH := 46.0
const SPHINX_HALF_WIDTH := 5.5
const ROPE_POINTS_PER_STAKE := 5
const ROPE_SAG := 0.1
const ROPE_RADIUS := 0.035
## How far inside the camera's far plane the monuments stop (checked by
## tests/arena_stage_test).
const FAR_MARGIN := 30.0
## Smallest number of courses a pyramid is built from.
const MIN_COURSES := 6

var _stone_mat: ShaderMaterial
## Terrain heights at the grid's vertices, (terrain_cells + 1)^2, row by row.
var _heights := PackedFloat32Array()

static var _noise: FastNoiseLite
static var _noise_key := Vector2(-1.0, -1.0)


func look() -> ArenaTuning:
	return Tuning.arena_giza


func _make_sky_material() -> Material:
	var g := Tuning.arena_giza
	var mat := _shader_material(BeachArena.SKY_SHADER)
	mat.set_shader_parameter("top", g.sky_top_color)
	mat.set_shader_parameter("horizon", g.sky_horizon_color)
	mat.set_shader_parameter("cloud_lit", g.cloud_lit)
	mat.set_shader_parameter("cloud_shade", g.cloud_shade)
	mat.set_shader_parameter("sun_glow", g.sun_glow)
	mat.set_shader_parameter("cover", g.cloud_cover)
	mat.set_shader_parameter("cloud_scale", g.cloud_scale)
	return mat


func _build_environment() -> void:
	super()
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	var scale := Tuning.arena_giza.compatibility_light_scale
	_sun.light_energy *= scale
	var env: Environment = (get_node("WorldEnvironment") as WorldEnvironment).environment
	env.ambient_light_energy *= scale


# --- layout (no nodes, so tests can check it against the play circle) ---------

## The paved court's edge, on every side.
static func court_half(play_radius: float) -> float:
	return play_radius + Tuning.arena_giza.court_margin


## The Sphinx's paws (its front, on the court's axis) and its haunches (z).
static func sphinx_front_z(play_radius: float) -> float:
	return -court_half(play_radius) - Tuning.arena_giza.sphinx_gap


static func sphinx_back_z(play_radius: float) -> float:
	return sphinx_front_z(play_radius) - Tuning.arena_giza.sphinx_length


## Where the plateau's escarpment starts rising (z, a little wavy along x),
## behind the Sphinx.
static func plateau_start_z(x: float, play_radius: float) -> float:
	var g := Tuning.arena_giza
	return sphinx_back_z(play_radius) - g.plateau_gap - 6.0 * (0.5 + 0.5 * sin(x * 0.021 + 1.3))


## Where it is fully risen, at its lowest (furthest from the court).
static func plateau_top_z(play_radius: float) -> float:
	var g := Tuning.arena_giza
	return sphinx_back_z(play_radius) - g.plateau_gap - 6.0 - g.plateau_ramp


## Pyramid i: (x, z) centre, base width, height and its base's y.
static func pyramid_count() -> int:
	return Tuning.arena_giza.pyramids.size()


static func pyramid(i: int) -> Vector4:
	return Tuning.arena_giza.pyramids[i]


static func pyramid_base_y(i: int, play_radius: float) -> float:
	var p := pyramid(i)
	return ground_height(p.x, p.y, play_radius)


## The ground's height at (x, z): the court's sand, the plateau behind the
## Sphinx, dunes away from the court and the monuments, big dunes on the
## horizon.
static func ground_height(x: float, z: float, play_radius: float) -> float:
	var g := Tuning.arena_giza
	var off := maxf(absf(x), absf(z)) - court_half(play_radius)
	var h := -g.kerb_height
	var climb := plateau_start_z(x, play_radius) - z
	h += g.plateau_height * smoothstep(0.0, g.plateau_ramp, climb)
	var free := _dune_freedom(x, z, play_radius)
	var n := _terrain_noise()
	var ridged := 1.0 - absf(n.get_noise_2d(x, z * 0.6))
	var dunes := ridged * ridged * 0.8 + 0.2 * (0.5 + 0.5 * n.get_noise_2d(z * 0.4 + 500.0, x * 0.4))
	h += g.dune_amplitude * smoothstep(g.dune_start, g.dune_start + g.dune_ramp, off) * free * dunes
	h += g.far_amplitude * smoothstep(g.far_start, g.far_end, Vector2(x, z).length()) * free \
			* (0.5 + 0.5 * n.get_noise_2d(x * 0.5 + 900.0, z * 0.5))
	return h


## 0 on and around a monument's footprint (flat ground), 1 where dunes may be.
static func _dune_freedom(x: float, z: float, play_radius: float) -> float:
	var g := Tuning.arena_giza
	var free := 1.0
	for i in g.pyramids.size():
		var p: Vector4 = g.pyramids[i]
		var d := maxf(absf(x - p.x), absf(z - p.y)) - p.z * 0.5
		free = minf(free, smoothstep(g.flat_margin, g.flat_margin + g.flat_blend, d))
	var sz := (sphinx_front_z(play_radius) + sphinx_back_z(play_radius)) * 0.5
	var half_width := SPHINX_HALF_WIDTH * g.sphinx_length / SPHINX_MODEL_LENGTH
	var sd := maxf(absf(x) - half_width * 2.0, absf(z - sz) - g.sphinx_length * 0.5)
	return minf(free, smoothstep(g.flat_margin, g.flat_margin + g.flat_blend, sd))


## Low prop spots (x, z): rings around the play circle, inside the camera's
## reach, so nothing on them may stand taller than an amphora.
static func low_prop_spots(play_radius: float) -> PackedVector2Array:
	var g := Tuning.arena_giza
	var out := PackedVector2Array()
	for row in g.prop_row_gaps.size():
		var r := play_radius + g.prop_row_gaps[row]
		var count := maxi(int(TAU * r / g.prop_spacing), 1)
		for i in count:
			var a := TAU * (i + 0.5 * (row % 2)) / count
			out.append(Vector2(cos(a), sin(a)) * r)
	return out


## Brazier spots (x, z) along the inside of the court's edge.
static func brazier_spots(play_radius: float) -> PackedVector2Array:
	var g := Tuning.arena_giza
	var at := court_half(play_radius) - 1.2
	var count := maxi(int(at * 2.0 / g.brazier_spacing), 1)
	var out := PackedVector2Array()
	for i in count + 1:
		var u := -at + at * 2.0 * i / count
		for spot: Vector2 in [Vector2(u, at), Vector2(u, -at), Vector2(at, u), Vector2(-at, u)]:
			if not out.has(spot):
				out.append(spot)
	return out


## The caravan's camels: (x, z, heading) along an arc off the court's +X side.
static func camel_spots(play_radius: float) -> PackedVector3Array:
	var g := Tuning.arena_giza
	var out := PackedVector3Array()
	var arc := court_half(play_radius) + g.caravan_gap
	for i in g.camel_count:
		var a := -0.35 + i * g.camel_spacing / arc
		out.append(Vector3(cos(a) * arc, sin(a) * arc, a))
	return out


static func _terrain_noise() -> FastNoiseLite:
	var g := Tuning.arena_giza
	var key := Vector2(g.scenery_seed, g.dune_scale)
	if _noise == null or _noise_key != key:
		_noise = FastNoiseLite.new()
		_noise.seed = g.scenery_seed
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = g.dune_scale
		_noise.fractal_octaves = 3
		_noise_key = key
	return _noise


# --- stage ----------------------------------------------------------------------

func _build_ground() -> void:
	var g := Tuning.arena_giza
	_stone_mat = _shader_material(STONE_SHADER)
	var mat := _shader_material(COURT_SHADER)
	mat.set_shader_parameter("stone_light", g.paving_light)
	mat.set_shader_parameter("stone_dark", g.paving_dark)
	mat.set_shader_parameter("sand", g.sand_color)
	mat.set_shader_parameter("granite", g.granite_color)
	mat.set_shader_parameter("gold", g.inlay_gold)
	mat.set_shader_parameter("radius", radius)
	mat.set_shader_parameter("court_half", court_half(radius))
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * court_half(radius) * 2.0
	plane.material = mat
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "Court"
	floor_mi.mesh = plane
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)
	_build_floor_body()
	_build_terrain()


## The play boundary: a rope on wooden stakes, in place of the energy wall.
func _build_ring() -> void:
	var g := Tuning.arena_giza
	var stake := PropMesh.new()
	stake.rod(Vector3.ZERO, Vector3.UP * g.stake_height, 0.07, 0.05, 6, g.wood_color)
	stake.rod(Vector3.UP * g.stake_height, Vector3.UP * (g.stake_height + 0.08), 0.05, 0.0, 6, g.wood_color.darkened(0.2))
	var stakes: Array = []
	var ring_at := radius + 0.15
	var count := maxi(int(TAU * ring_at / g.stake_spacing), 3)
	for i in count:
		var a := TAU * i / count
		var lean := Basis(Vector3.RIGHT, _rng.randf_range(-0.06, 0.06)) * Basis(Vector3.FORWARD, _rng.randf_range(-0.06, 0.06))
		stakes.append([Transform3D(Basis(Vector3.UP, -a) * lean, Vector3(cos(a), 0.0, sin(a)) * ring_at), Color.WHITE])
	_batch("Stakes", stake.commit(), stakes)

	var rope := PropMesh.new()
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var rope_y := g.stake_height - 0.08
	for i in count * ROPE_POINTS_PER_STAKE + 1:
		var t := float(i) / ROPE_POINTS_PER_STAKE
		var a := TAU * t / count
		var u := 2.0 * fmod(t, 1.0) - 1.0
		points.append(Vector3(cos(a) * ring_at, rope_y - ROPE_SAG * (1.0 - u * u), sin(a) * ring_at))
		radii.append(ROPE_RADIUS)
	rope.tube(points, radii, 5, g.rope_color)
	_add_static("Rope", rope.commit())


func _build_scenery() -> void:
	_rng.seed = look().scenery_seed
	_build_kerb()
	_build_pyramids()
	_build_sphinx()
	_build_low_props()
	_build_braziers()
	_build_palms()
	_build_caravan()


func _build_terrain() -> void:
	var g := Tuning.arena_giza
	var n := g.terrain_cells
	var size := g.terrain_size
	var cell := size / n
	var half := size * 0.5
	_heights.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			_heights[j * (n + 1) + i] = ground_height(-half + i * cell, -half + j * cell, radius)
	var m := PropMesh.new()
	var hidden := court_half(radius) - cell
	var far_reach := Tuning.camera.far
	for j in n:
		for i in n:
			var x0 := -half + i * cell
			var z0 := -half + j * cell
			if maxf(absf(x0 + cell * 0.5), absf(z0 + cell * 0.5)) < hidden:
				continue  # under the court
			if Vector2(x0 + cell * 0.5, z0 + cell * 0.5).length() > far_reach + cell:
				continue  # past the far plane
			var p00 := Vector3(x0, _heights[j * (n + 1) + i], z0)
			var p10 := Vector3(x0 + cell, _heights[j * (n + 1) + i + 1], z0)
			var p01 := Vector3(x0, _heights[(j + 1) * (n + 1) + i], z0 + cell)
			var p11 := Vector3(x0 + cell, _heights[(j + 1) * (n + 1) + i + 1], z0 + cell)
			_ground_tri(m, p00, p10, p11)
			_ground_tri(m, p00, p11, p01)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = m.commit()
	mi.material_override = _prop_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## One terrain triangle, facing up: sand, shaded on the slopes, bare rock on
## the escarpment, hazed far away.
func _ground_tri(m: PropMesh, a: Vector3, b: Vector3, c: Vector3) -> void:
	var g := Tuning.arena_giza
	var normal := (b - a).cross(c - a)
	if normal.y < 0.0:
		var t := b
		b = c
		c = t
		normal = -normal
	var up := normal.normalized().y
	var mid := (a + b + c) / 3.0
	var color := g.sand_color.lerp(g.sand_shade, clampf(_rng.randf() * 0.25 + (1.0 - up) * 2.5, 0.0, 1.0))
	color = color.lerp(look().rock_color, 1.0 - smoothstep(0.75, 0.9, up))
	color = color.lerp(g.far_color, smoothstep(g.far_start, g.far_end, Vector2(mid.x, mid.z).length()) * 0.5)
	m.tri(a, b, c, color)


## The terrain mesh's own height at (x, z) (its triangles, not ground_height),
## so props stand on what is drawn.
func _mesh_height(x: float, z: float) -> float:
	var g := Tuning.arena_giza
	var n := g.terrain_cells
	var cell := g.terrain_size / n
	var gx := clampf((x + g.terrain_size * 0.5) / cell, 0.0, n - 0.001)
	var gz := clampf((z + g.terrain_size * 0.5) / cell, 0.0, n - 0.001)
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


## The court's sides, from its paving down into the sand.
func _build_kerb() -> void:
	var g := Tuning.arena_giza
	var h := court_half(radius)
	var m := PropMesh.new()
	var corners := [Vector3(-h, 0.0, -h), Vector3(h, 0.0, -h), Vector3(h, 0.0, h), Vector3(-h, 0.0, h)]
	for k in 4:
		var a: Vector3 = corners[k]
		var b: Vector3 = corners[(k + 1) % 4]
		var outward := ((a + b) * 0.5).normalized()
		GreatWallArena._face(m, a + Vector3.DOWN * g.kerb_depth, b + Vector3.DOWN * g.kerb_depth, b, a,
				g.paving_dark, outward)
	_add_stone("Kerb", m.commit())


## Every pyramid as stepped courses on its flat patch of plateau; the ones
## with casing left keep a smooth cap on their upper courses.
func _build_pyramids() -> void:
	var g := Tuning.arena_giza
	var m := PropMesh.new()
	for i in pyramid_count():
		var p := pyramid(i)
		var base := pyramid_base_y(i, radius)
		var casing := g.pyramid_casing[i] if i < g.pyramid_casing.size() else 0.0
		var courses := maxi(roundi(p.w / g.course_height), MIN_COURSES)
		var cased_from := courses - roundi(courses * casing)
		var hb := p.z * 0.5
		var rise := p.w / courses
		var centre := Vector3(p.x, base, p.y)
		for k in cased_from:
			var w := hb * (1.0 - float(k) / courses)
			var y0 := rise * k - (g.pyramid_footing if k == 0 else 0.0)
			var y1 := rise * (k + 1)
			var tint := g.limestone.darkened(_rng.randf_range(0.0, 0.08))
			_step(m, centre, w, y0, y1, tint)
		if cased_from < courses:
			# The cap starts half a course in, on the last course's ledge.
			var y := rise * cased_from
			var w := hb * (1.0 - float(cased_from) / courses) + hb / courses * 0.5
			var cap := Color(g.casing_color, 0.5)
			var top := centre + Vector3.UP * p.w
			var c := [Vector3(-w, y, -w), Vector3(w, y, -w), Vector3(w, y, w), Vector3(-w, y, w)]
			for s in 4:
				var a: Vector3 = centre + c[s]
				var b: Vector3 = centre + c[(s + 1) % 4]
				GreatWallArena._tri_facing(m, a, b, top, cap.darkened(0.03 * s), (a + b) * 0.5 - centre)
	_add_stone("Pyramids", m.commit())


## One course: a box from y0 to y1 of half width w; its bottom is never seen.
static func _step(m: PropMesh, centre: Vector3, w: float, y0: float, y1: float, color: Color) -> void:
	var lo := [Vector3(-w, y0, -w), Vector3(w, y0, -w), Vector3(w, y0, w), Vector3(-w, y0, w)]
	for s in 4:
		var a: Vector3 = lo[s]
		var b: Vector3 = lo[(s + 1) % 4]
		var up := Vector3.UP * (y1 - y0)
		GreatWallArena._face(m, centre + a, centre + b, centre + b + up, centre + a + up, color,
				((a + b) * 0.5) * Vector3(1.0, 0.0, 1.0))
	GreatWallArena._face(m, centre + Vector3(-w, y1, -w), centre + Vector3(w, y1, -w),
			centre + Vector3(w, y1, w), centre + Vector3(-w, y1, w), color.lightened(0.04), Vector3.UP)


## The Sphinx on the court's axis, paws toward it, on a bedrock ledge.
func _build_sphinx() -> void:
	var g := Tuning.arena_giza
	var s := g.sphinx_length / SPHINX_MODEL_LENGTH
	var hs := g.sphinx_height / 18.0
	var stone := g.sphinx_color
	var lappet := stone.darkened(0.12)
	var dark := Color(0.16, 0.11, 0.08)
	var m := PropMesh.new()
	# Local: front of the paws at z = 0, body toward -z, y up from the sand.
	var parts: Array = [
		# [centre, size, colour]
		[Vector3(0, 0.6, -23), Vector3(18, 1.2, 48), stone.darkened(0.08)],      # bedrock ledge
		[Vector3(-3.2, 2.5, -8.5), Vector3(3.2, 2.6, 17), stone],               # paws
		[Vector3(3.2, 2.5, -8.5), Vector3(3.2, 2.6, 17), stone],
		[Vector3(-3.2, 2.0, -0.6), Vector3(3.4, 1.6, 1.2), stone.lightened(0.04)],  # toes
		[Vector3(3.2, 2.0, -0.6), Vector3(3.4, 1.6, 1.2), stone.lightened(0.04)],
		[Vector3(0, 6.6, -17), Vector3(9.5, 10.8, 7), stone],                    # chest
		[Vector3(0, 5.2, -29), Vector3(9, 8, 26), stone],                        # body
		[Vector3(0, 4.6, -39.5), Vector3(11, 6.8, 9), stone.darkened(0.04)],     # haunches
		[Vector3(-5.4, 2.4, -34), Vector3(1.4, 2.4, 11), stone.darkened(0.06)],  # hind legs
		[Vector3(5.4, 2.4, -34), Vector3(1.4, 2.4, 11), stone.darkened(0.06)],
		[Vector3(0, 13, -15.2), Vector3(5.8, 2.6, 4.6), stone],                  # neck
		[Vector3(0, 15.1, -12.5), Vector3(4.4, 5.4, 2.4), stone],                # face
		[Vector3(-2.7, 11.4, -12.6), Vector3(1.2, 3.6, 1.2), lappet],            # lappets
		[Vector3(2.7, 11.4, -12.6), Vector3(1.2, 3.6, 1.2), lappet],
		[Vector3(0, 3.0, -12.4), Vector3(2.6, 3.6, 0.8), stone.darkened(0.45)],  # stele between the paws
		[Vector3(-1.1, 16.0, -11.28), Vector3(1.1, 0.38, 0.06), dark],           # eyes
		[Vector3(1.1, 16.0, -11.28), Vector3(1.1, 0.38, 0.06), dark],
		[Vector3(0, 14.7, -11.15), Vector3(0.8, 1.1, 0.3), stone.darkened(0.1)], # the broken nose
		[Vector3(0, 13.6, -11.28), Vector3(1.6, 0.22, 0.06), dark],              # mouth
	]
	var front := sphinx_front_z(radius)
	for part: Array in parts:
		var c: Vector3 = part[0]
		var size: Vector3 = part[1]
		m.block(Vector3(c.x * s, c.y * hs, front + c.z * s), Vector3(size.x * s, size.y * hs, size.z * s), part[2])
	# The headdress flares from the crown down to the shoulders.
	_frustum(m, Vector3(0, 10.6 * hs, front - 15.6 * s), Vector2(4.0, 2.6) * s,
			Vector3(0, 17.8 * hs, front - 15.4 * s), Vector2(2.7, 2.2) * s, lappet)
	# The spine's rounded back, and the tail curled along its right flank.
	m.rod(Vector3(0, 9.0 * hs, front - 42 * s), Vector3(0, 9.6 * hs, front - 18 * s), 3.4 * s, 3.8 * s, 8, stone)
	m.tube(PackedVector3Array([Vector3(5.2 * s, 2.0 * hs, front - 44 * s), Vector3(5.2 * s, 2.0 * hs, front - 44 * s),
			Vector3(6.2 * s, 1.6 * hs, front - 38 * s), Vector3(6.0 * s, 1.7 * hs, front - 31 * s),
			Vector3(5.6 * s, 2.1 * hs, front - 28 * s)]),
			PackedFloat32Array([0.0, 0.6 * s, 0.6 * s, 0.5 * s, 0.0]), 6, stone.darkened(0.06))
	_add_stone("Sphinx", m.commit())
	# Built up from y = 0; it lies on the sand below the court.
	(_props.get_node("Sphinx") as Node3D).position.y = ground_height(0.0, front, radius)


## A four-sided frustum (open at the bottom) from a `bottom` centre of
## half extents (x, z) up to a `top` centre of half extents.
static func _frustum(m: PropMesh, bottom: Vector3, half_bottom: Vector2, top: Vector3, half_top: Vector2,
		color: Color) -> void:
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		lo.append(bottom + Vector3(c.x * half_bottom.x, 0.0, c.y * half_bottom.y))
		hi.append(top + Vector3(c.x * half_top.x, 0.0, c.y * half_top.y))
	var mid := (bottom + top) * 0.5
	for k in 4:
		var e := (k + 1) % 4
		var outward := (lo[k] + lo[e] + hi[k] + hi[e]) * 0.25 - mid
		GreatWallArena._face(m, lo[k], lo[e], hi[e], hi[k], color.darkened(0.03 * k), outward)
	GreatWallArena._face(m, hi[0], hi[1], hi[2], hi[3], color, Vector3.UP)


## Fallen blocks, amphorae and baskets in the rings around the rope: low
## enough for the camera to pass over.
func _build_low_props() -> void:
	var g := Tuning.arena_giza
	var blocks: Array = []
	var jars: Array = []
	var baskets: Array = []
	for spot in low_prop_spots(radius):
		if _rng.randf() < g.prop_skip_chance:
			continue
		var pos := Vector3(spot.x, 0.0, spot.y)
		var pick := _rng.randf()
		if pick < 0.4:
			var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), pos)
			blocks.append([xf, Color.WHITE.darkened(_rng.randf_range(0.0, 0.1))])
			if _rng.randf() < 0.3:  # a second one leaning on it
				var lean := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, 0.35)
				blocks.append([Transform3D(lean.scaled(Vector3.ONE * 0.7), pos + Vector3(0.6, 0.0, 0.3)), Color.WHITE])
		elif pick < 0.75:
			for n in _rng.randi_range(1, 3):
				var off := Vector3(_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4))
				var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), pos + off)
				if _rng.randf() < 0.2:  # knocked over in the fight
					xf.basis = xf.basis * Basis(Vector3.RIGHT, PI * 0.5)
					xf.origin.y += 0.24
				jars.append([xf, Color.WHITE.darkened(_rng.randf_range(0.0, 0.15))])
		else:
			for n in _rng.randi_range(1, 2):
				var off := Vector3(_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4))
				baskets.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), pos + off), Color.WHITE])
	var stone := _batch("FallenBlocks", _block_mesh(), blocks, false)
	if stone != null:
		stone.material_override = _stone_mat
	_batch("Amphorae", _amphora_mesh(), jars)
	_batch("Baskets", _basket_mesh(), baskets)


func _build_braziers() -> void:
	var g := Tuning.arena_giza
	var stands: Array = []
	var flames: Array = []
	for spot in brazier_spots(radius):
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(spot.x, 0.0, spot.y))
		stands.append([xf, Color.WHITE])
		flames.append([xf.translated(Vector3.UP * (g.brazier_height - 0.1)), Color.WHITE])
	_batch("Braziers", _brazier_mesh(), stands)
	var flame := PropMesh.new()
	flame.tube(PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.UP * FLAME_HEIGHT * 0.3,
			Vector3.UP * FLAME_HEIGHT * 0.7, Vector3.UP * FLAME_HEIGHT]),
			PackedFloat32Array([0.0, 0.32, 0.3, 0.14, 0.0]), 7, Color.WHITE)
	var mat := _shader_material(FLAME_SHADER)
	mat.set_shader_parameter("core", g.flame_core)
	mat.set_shader_parameter("tip", g.flame_tip)
	mat.set_shader_parameter("height", FLAME_HEIGHT)
	var flames_mi := _batch("Flames", flame.commit(), flames, false)
	flames_mi.material_override = mat
	flames_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Groves of palms in the sand off the court's sides and its +Z edge, never
## between the court and the Sphinx.
func _build_palms() -> void:
	var g := Tuning.arena_giza
	var variants: Array[ArrayMesh] = [BeachArena._palm_mesh(0.7, 8.5), BeachArena._palm_mesh(-0.9, 10.5),
			BeachArena._palm_mesh(1.2, 7.0)]
	var items: Array = [[], [], []]
	var edge := court_half(radius)
	for k in g.grove_count:
		# Around +Z, from the -X side to the +X side.
		var a := lerpf(-0.15 * PI, 1.15 * PI, (k + _rng.randf_range(0.2, 0.8)) / g.grove_count)
		var dist := edge + _rng.randf_range(g.grove_min_gap, g.grove_max_gap)
		var centre := Vector2(cos(a), sin(a)) * dist
		for n in _rng.randi_range(g.palms_per_grove.x, g.palms_per_grove.y):
			var at := centre + Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * g.grove_spread
			if not palm_spot_ok(at, radius):
				continue
			var s := _rng.randf_range(0.85, PALM_MAX_SCALE)
			var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s),
					Vector3(at.x, _mesh_height(at.x, at.y) - 0.3, at.y))
			items[n % variants.size()].append([xf, Color.WHITE])
	for i in variants.size():
		_batch("Palms", variants[i], items[i])


## Where a palm may stand: off the court, clear of the camera and the
## camels, and on the court's +Z side of the Sphinx.
static func palm_spot_ok(at: Vector2, play_radius: float) -> bool:
	var edge := court_half(play_radius)
	if maxf(absf(at.x), absf(at.y)) < edge + PALM_EDGE_CLEAR:
		return false
	if at.length() - PALM_REACH * PALM_MAX_SCALE <= play_radius + Tuning.camera.radius_margin:
		return false
	for c in camel_spots(play_radius):
		if at.distance_to(Vector2(c.x, c.y)) < PALM_REACH * PALM_MAX_SCALE:
			return false
	return at.y > -edge


func _build_caravan() -> void:
	var g := Tuning.arena_giza
	var by_color: Array = []
	for i in g.saddle_colors.size():
		by_color.append([])
	var spots := camel_spots(radius)
	for i in spots.size():
		var c := spots[i]
		# Walking along the arc, toward +Z.
		var xf := Transform3D(Basis(Vector3.UP, -c.z), Vector3(c.x, _mesh_height(c.x, c.y), c.y))
		by_color[i % by_color.size()].append([xf, Color.WHITE.darkened(_rng.randf_range(0.0, 0.12))])
	for i in by_color.size():
		_batch("Camels", _camel_mesh(g.saddle_colors[i]), by_color[i])


func _add_stone(node_name: String, mesh: ArrayMesh) -> void:
	_add_static(node_name, mesh, _stone_mat)


# --- prop meshes (local origin on the ground) --------------------------------

## A fallen limestone block, chipped at one corner.
static func _block_mesh() -> ArrayMesh:
	var g := Tuning.arena_giza
	var m := PropMesh.new()
	m.block(Vector3(0.0, 0.3, 0.0), Vector3(1.1, 0.6, 0.75), g.limestone)
	m.block(Vector3(0.48, 0.62, 0.3), Vector3(0.3, 0.06, 0.3), g.limestone.darkened(0.1))
	return m.commit()


## A two-handled clay amphora.
static func _amphora_mesh() -> ArrayMesh:
	var g := Tuning.arena_giza
	var m := PropMesh.new()
	m.tube(PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.UP * 0.08, Vector3.UP * 0.3,
			Vector3.UP * 0.52, Vector3.UP * 0.62, Vector3.UP * 0.72]),
			PackedFloat32Array([0.0, 0.08, 0.2, 0.25, 0.17, 0.08, 0.1]), 9, g.clay_color)
	for sx: float in [-1.0, 1.0]:
		m.rod(Vector3(sx * 0.08, 0.66, 0.0), Vector3(sx * 0.2, 0.5, 0.0), 0.025, 0.025, 4, g.clay_color.darkened(0.15))
	return m.commit()


## A woven basket with a darker rim.
static func _basket_mesh() -> ArrayMesh:
	var g := Tuning.arena_giza
	var m := PropMesh.new()
	m.rod(Vector3.ZERO, Vector3.UP * 0.4, 0.24, 0.3, 9, g.basket_color)
	m.rod(Vector3.UP * 0.38, Vector3.UP * 0.45, 0.31, 0.31, 9, g.basket_color.darkened(0.25))
	return m.commit()


## A bronze bowl on three legs, embers in it.
static func _brazier_mesh() -> ArrayMesh:
	var g := Tuning.arena_giza
	var m := PropMesh.new()
	var h := g.brazier_height
	for k in 3:
		var a := TAU * k / 3.0
		var foot := Vector3(cos(a), 0.0, sin(a)) * 0.45
		m.rod(foot, Vector3(cos(a), 0.0, sin(a)) * 0.18 + Vector3.UP * (h - 0.35), 0.04, 0.035, 5, g.bronze_color)
	m.rod(Vector3.UP * (h - 0.4), Vector3.UP * (h - 0.35), 0.18, 0.18, 8, g.bronze_color)
	m.tube(PackedVector3Array([Vector3.UP * (h - 0.4), Vector3.UP * (h - 0.4), Vector3.UP * (h - 0.25),
			Vector3.UP * h]), PackedFloat32Array([0.0, 0.2, 0.42, BRAZIER_REACH]), 10, g.bronze_color)
	m.rod(Vector3.UP * (h - 0.12), Vector3.UP * (h - 0.06), BRAZIER_REACH - 0.06, BRAZIER_REACH - 0.08, 10,
			g.flame_tip.darkened(0.4))
	return m.commit()


## A dromedary under a saddle blanket of `saddle`, facing +Z.
static func _camel_mesh(saddle: Color) -> ArrayMesh:
	var g := Tuning.arena_giza
	var fur := g.camel_color
	var m := PropMesh.new()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var hip := Vector3(sx * 0.25, 1.25, sz * 0.6)
			m.rod(Vector3(sx * 0.25, 0.0, sz * 0.62 + 0.05 * sz), hip, 0.07, 0.11, 5, fur.darkened(0.08))
	m.tube(PackedVector3Array([Vector3(0, 1.45, -0.95), Vector3(0, 1.45, -0.95), Vector3(0, 1.5, -0.6),
			Vector3(0, 1.55, 0.0), Vector3(0, 1.5, 0.6), Vector3(0, 1.45, 0.85)]),
			PackedFloat32Array([0.0, 0.3, 0.42, 0.45, 0.4, 0.0]), 8, fur)
	m.tube(PackedVector3Array([Vector3(0, 1.7, -0.45), Vector3(0, 1.7, -0.45), Vector3(0, 2.05, -0.05),
			Vector3(0, 1.7, 0.4)]), PackedFloat32Array([0.0, 0.32, 0.22, 0.0]), 8, fur)
	m.block(Vector3(0, 1.85, 0.42), Vector3(0.95, 0.06, 0.55), saddle)
	m.block(Vector3(0, 1.6, 0.42), Vector3(0.97, 0.5, 0.5), saddle.darkened(0.15))
	m.tube(PackedVector3Array([Vector3(0, 1.5, 0.75), Vector3(0, 1.5, 0.75), Vector3(0, 1.7, 1.15),
			Vector3(0, 2.15, 1.35), Vector3(0, 2.3, 1.4)]),
			PackedFloat32Array([0.0, 0.2, 0.13, 0.11, 0.0]), 6, fur)
	m.block(Vector3(0, 2.25, 1.55), Vector3(0.22, 0.24, 0.5), fur.darkened(0.05))
	m.rod(Vector3(0, 1.45, -0.95), Vector3(0, 0.95, -1.05), 0.04, 0.02, 4, fur.darkened(0.2))
	return m.commit()
