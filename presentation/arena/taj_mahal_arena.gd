class_name TajMahalArena
extends PropArena
## Golden hour in the Taj Mahal's garden: a white marble dais where the
## charbagh's two canals cross. Visual only, like every Arena: the play area
## is the chain circle of `radius` inlaid in the dais, and everything else
## stands outside it, so the fighters never meet a prop. Looking at -Z: the
## canal with its fountains and cypress rows, the riverfront terrace and the
## mausoleum between its minarets, the mosque and its twin either side.
## Looking at +Z: the red sandstone great gate. Along +X and -X: the cross
## canal and the garden walls' pavilions.
## Reads Tuning.arena_taj_mahal (data/tuning/arena_taj_mahal.tres). Marble is
## PropMesh's material, red sandstone SANDSTONE_SHADER's (white inlay lines);
## repeated props are MultiMeshes of one PropMesh each.

const DAIS_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 marble : source_color;
uniform vec4 vein : source_color;
uniform vec4 inlay_dark : source_color;
uniform vec4 inlay_red : source_color;
uniform vec4 inlay_green : source_color;
uniform vec4 gold : source_color;
uniform float radius = 18.0;
varying vec3 world_pos;

//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float line(float d, float w) {
	return 1.0 - smoothstep(w, w + 0.05, abs(d));
}
void fragment() {
	vec2 p = world_pos.xz;
	float near = 1.0 - smoothstep(20.0, 60.0, length(world_pos - CAMERA_POSITION_WORLD));
	// Slabs with veins.
	vec2 q = p / 1.6;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	vec3 c = marble.rgb * (0.86 + 0.06 * hash(cell));
	float v = abs(sin(p.x * 0.6 + p.y * 0.25 + fbm(p * 0.35) * 7.0));
	c = mix(c, vein.rgb, (1.0 - smoothstep(0.0, 0.07, v)) * 0.5 * near);
	float e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * 1.6;
	c = mix(c, vein.rgb, (1.0 - smoothstep(0.01, 0.03, e)) * near * 0.45);
	float r = length(p);
	// Outside the ring: a diagonal grid of dark inlay.
	float dg = abs(fract((p.x + p.y) / 4.0) - 0.5) * 4.0;
	float dg2 = abs(fract((p.x - p.y) / 4.0) - 0.5) * 4.0;
	float grid = max(line(dg - 2.0, 0.06), line(dg2 - 2.0, 0.06));
	c = mix(c, inlay_dark.rgb, grid * smoothstep(radius + 0.4, radius + 0.9, r) * 0.8);
	// The ring: a dark band with red and green threads.
	c = mix(c, inlay_dark.rgb, line(r - (radius - 0.4), 0.24));
	c = mix(c, inlay_red.rgb, line(r - (radius - 0.4), 0.04));
	c = mix(c, inlay_green.rgb, line(r - (radius - 1.0), 0.05));
	// An eight-pointed star of two squares.
	float s1 = max(abs(p.x), abs(p.y));
	float s2 = (abs(p.x) + abs(p.y)) * 0.7071;
	float star = min(s1, s2) - radius * 0.5;
	c = mix(c, inlay_dark.rgb, line(star, 0.1) * 0.85);
	c = mix(c, inlay_green.rgb, line(star - 0.45, 0.04));
	// A lotus rosette in the middle, gold rings around it.
	float a = atan(p.y, p.x);
	float petal = 2.2 * (0.55 + 0.45 * abs(cos(a * 4.0)));
	float in_petal = 1.0 - smoothstep(petal - 0.05, petal, r);
	c = mix(c, mix(inlay_red.rgb, inlay_green.rgb, step(0.5, fract(a * 4.0 / 6.2832 + 0.25))), in_petal * 0.7);
	c = mix(c, gold.rgb, max(line(r - 2.6, 0.05), line(r - 3.0, 0.08)));
	ALBEDO = c;
	// Honed, not mirror polished: a low sun would blow the floor out.
	ROUGHNESS = 0.8;
	SPECULAR = 0.15;
}
"""

const GARDEN_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 lawn : source_color;
uniform vec4 lawn_dark : source_color;
uniform vec4 hedge : source_color;
uniform vec4 path : source_color;
uniform vec4 marble : source_color;
uniform vec4 water_shallow : source_color;
uniform vec4 water_deep : source_color;
uniform vec4 river : source_color;
uniform vec4 outer : source_color;
uniform float garden_half = 115.0;
uniform float canal_half = 3.0;
uniform float canal_start = 35.0;
uniform float edge = 1.0;
uniform float walk = 7.0;
uniform float path_half = 2.0;
uniform float river_from = 240.0;
uniform float river_to = 370.0;
varying vec3 world_pos;

//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz;
	float near = 1.0 - smoothstep(25.0, 90.0, length(world_pos - CAMERA_POSITION_WORLD));
	float ax = abs(p.x);
	float az = abs(p.y);
	float gh = garden_half;
	// Lawn, mown in stripes, hedged round each bed.
	vec3 c = mix(lawn.rgb, lawn_dark.rgb, fbm(p * 0.06));
	c *= 0.95 + 0.06 * step(0.5, fract(p.x / 3.0)) * near;
	float canal_d = min(ax, az);
	float bed_d = min(canal_d - canal_half - edge - walk, min(abs(ax - gh * 0.5), abs(az - gh * 0.5)) - path_half);
	bed_d = min(bed_d, gh - walk - max(ax, az));
	c = mix(c, hedge.rgb, 1.0 - smoothstep(0.6, 0.9, bed_d));
	// Sandstone paths and walks, in flags.
	vec2 cell = floor(p / vec2(1.4, 0.9));
	vec3 flag = path.rgb * (0.9 + 0.16 * hash(cell));
	vec2 fp = fract(p / vec2(1.4, 0.9));
	float joint = 1.0 - smoothstep(0.02, 0.06, min(min(fp.x, 1.0 - fp.x), min(fp.y, 1.0 - fp.y)));
	flag = mix(flag, path.rgb * 0.7, joint * near);
	c = mix(c, flag, 1.0 - step(0.0, bed_d));
	// The canals, a marble lip round them.
	float along = max(ax, az);
	float in_lip = (1.0 - step(canal_half + edge, canal_d)) * step(canal_start - edge, along);
	c = mix(c, marble.rgb, in_lip);
	float water = (1.0 - step(canal_half, canal_d)) * step(canal_start, along) * (1.0 - step(gh - walk, along));
	// Outside the walls: dust; behind the terrace, the river.
	float outside = step(gh, max(ax, az));
	c = mix(c, outer.rgb * (0.85 + 0.3 * fbm(p * 0.02)), outside);
	float in_river = step(river_from, -p.y) * (1.0 - step(river_to, -p.y));
	water = max(water, in_river);
	float rough = 0.9;
	if (water > 0.0) {
		vec3 w = mix(water_shallow.rgb, water_deep.rgb, noise(p * 0.15));
		w = mix(w, river.rgb, in_river);
		c = w;
		rough = 0.05;
		float e = 0.3;
		vec2 s = p * 0.9 + vec2(TIME * 0.2, TIME * 0.35);
		float h0 = noise(s);
		vec2 slope = vec2(noise(s + vec2(e, 0.0)) - h0, noise(s + vec2(0.0, e)) - h0);
		vec3 wn = normalize(vec3(-slope.x * 0.25, 1.0, -slope.y * 0.25));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = mix(0.3, 0.6, water);
}
"""

## Red sandstone with white marble inlay lines on its vertical faces, by
## world position; vertex colour times the instance colour is the paint, and
## only red paint gets the lines.
const SANDSTONE_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 inlay : source_color;
uniform float panel = 3.0;
varying vec3 world_pos;
varying vec3 world_n;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));  // vertex colours are sRGB, as on PropMesh.material()
	float side = 1.0 - abs(world_n.y);
	vec2 t = normalize(vec2(-world_n.z, world_n.x) + vec2(0.0001));
	vec2 uv = vec2(dot(world_pos.xz, t), world_pos.y) / panel;
	vec2 f = fract(uv);
	float lines = 1.0 - smoothstep(0.015, 0.035, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
	float red = clamp((paint.r - paint.b) * 3.0, 0.0, 1.0);
	float near = 1.0 - smoothstep(60.0, 220.0, length(world_pos - CAMERA_POSITION_WORLD));
	ALBEDO = mix(paint, inlay.rgb, lines * side * red * mix(0.35, 0.8, near));
	ROUGHNESS = 0.85;
}
"""

## Fountain jets: translucent, flickering, fading toward the top (local y 0..1).
const JET_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 jet : source_color;
varying float height;
varying float phase;
void vertex() {
	height = VERTEX.y;
	phase = MODEL_MATRIX[3].z * 0.7;
}
void fragment() {
	float flicker = 0.7 + 0.3 * sin(TIME * 13.0 + height * 18.0 + phase);
	ALBEDO = jet.rgb;
	ALPHA = jet.a * (1.0 - height * height) * flicker;
}
"""

## Footprint radius of a low prop (urn, oil lamp).
const LOW_PROP_REACH := 1.0
const URN_HEIGHT := 0.62
const DIYA_HEIGHT := 0.5
const CHAIN_POINTS_PER_POST := 5
const CHAIN_SAG := 0.07
const CHAIN_RADIUS := 0.03
## Rise over half width of a two-centred (pointed) arch whose centres sit 0.4
## of the half width either side of the middle: sqrt(1.4^2 - 0.4^2).
const ARCH_RISE := 1.3416
const ARCH_CENTER := 0.4
const ARCH_PARTS := 6
## Half width of the gate's portal, as a share of the gate's width.
const GATE_PORTAL_SHARE := 0.27
## How far inside the camera's far plane the last tree stands.
const FAR_MARGIN := 30.0

var _stone_mat: ShaderMaterial


func look() -> ArenaTuning:
	return Tuning.arena_taj_mahal


func _make_sky_material() -> Material:
	var t := Tuning.arena_taj_mahal
	var mat := _shader_material(BeachArena.SKY_SHADER)
	mat.set_shader_parameter("top", t.sky_top_color)
	mat.set_shader_parameter("horizon", t.sky_horizon_color)
	mat.set_shader_parameter("cloud_lit", t.cloud_lit)
	mat.set_shader_parameter("cloud_shade", t.cloud_shade)
	mat.set_shader_parameter("sun_glow", t.sun_glow)
	mat.set_shader_parameter("cover", t.cloud_cover)
	mat.set_shader_parameter("cloud_scale", t.cloud_scale)
	return mat


func _build_environment() -> void:
	super()
	var t := Tuning.arena_taj_mahal
	var env: Environment = (get_node("WorldEnvironment") as WorldEnvironment).environment
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_sun.light_energy *= t.compatibility_light_scale
		env.ambient_light_energy *= t.compatibility_light_scale
		env.tonemap_exposure *= t.compatibility_exposure_scale
		return
	env.ssr_enabled = t.ssr_enabled


# --- layout (no nodes, so tests can check it against the play circle) ---------

## The dais's edge (its balustrade's outer face), on every side.
static func platform_half(play_radius: float) -> float:
	return play_radius + Tuning.arena_taj_mahal.platform_margin


## The garden's level (the dais's top is y = 0).
static func garden_y() -> float:
	return -Tuning.arena_taj_mahal.platform_height


## Where the canals start, along their axis: past the steps and the landing.
static func canal_start(play_radius: float) -> float:
	var t := Tuning.arena_taj_mahal
	return platform_half(play_radius) + t.step_count * t.step_run + t.landing_depth


## Half width of a canal with its marble lip and both walks.
static func canal_band(play_radius: float) -> float:
	var t := Tuning.arena_taj_mahal
	return t.canal_width * 0.5 + t.canal_edge + t.walk_width


## Low prop spots (x, z): rings around the play circle, inside the camera's
## reach, so nothing on them may stand taller than an urn.
static func low_prop_spots(play_radius: float) -> PackedVector2Array:
	var t := Tuning.arena_taj_mahal
	var out := PackedVector2Array()
	for row in t.prop_row_gaps.size():
		var r := play_radius + t.prop_row_gaps[row]
		var count := maxi(int(TAU * r / t.prop_spacing), 1)
		for i in count:
			var a := TAU * (i + 0.5 * (row % 2)) / count
			out.append(Vector2(cos(a), sin(a)) * r)
	return out


## Lamp post spots (x, z) along the inside of the balustrade, clear of the
## steps' openings and of the corner kiosks.
static func lamp_spots(play_radius: float) -> PackedVector2Array:
	var t := Tuning.arena_taj_mahal
	var at := platform_half(play_radius) - 0.9
	var corner := at - t.kiosk_radius * 2.0
	var out := PackedVector2Array()
	var count := int(at * 2.0 / t.lamp_spacing)
	for i in count + 1:
		var u := -at + at * 2.0 * i / maxf(count, 1)
		if absf(u) < t.opening_width * 0.5 + 1.0 or absf(u) > corner:
			continue
		for spot: Vector2 in [Vector2(u, at), Vector2(u, -at), Vector2(at, u), Vector2(-at, u)]:
			out.append(spot)
	return out


## The kiosks on the dais's four corners.
static func kiosk_spots(play_radius: float) -> PackedVector2Array:
	var at := platform_half(play_radius) - Tuning.arena_taj_mahal.kiosk_radius - 0.6
	return PackedVector2Array([Vector2(at, at), Vector2(-at, at), Vector2(at, -at), Vector2(-at, -at)])


## Fountain jets (x, z) down the middle of the Z canal, both ways.
static func fountain_spots(play_radius: float) -> PackedVector2Array:
	var t := Tuning.arena_taj_mahal
	var out := PackedVector2Array()
	var z := canal_start(play_radius) + t.fountain_spacing * 0.5
	while z < t.garden_half - t.walk_width - t.fountain_spacing * 0.5:
		out.append(Vector2(0.0, z))
		out.append(Vector2(0.0, -z))
		z += t.fountain_spacing
	return out


## Cypresses (x, z) in rows along both canals, on the lawn's edge.
static func cypress_spots(play_radius: float) -> PackedVector2Array:
	var t := Tuning.arena_taj_mahal
	var out := PackedVector2Array()
	var off := canal_band(play_radius) + 1.2
	var u := canal_start(play_radius)
	while u < t.garden_half - t.walk_width - 2.0:
		for s: float in [-1.0, 1.0]:
			for side: float in [-1.0, 1.0]:
				out.append(Vector2(side * off, s * u))
				out.append(Vector2(s * u, side * off))
		u += t.cypress_spacing
	return out


## The great gate's face toward the garden (z), past the end of the canal.
static func gate_front() -> float:
	var t := Tuning.arena_taj_mahal
	return t.garden_half - t.walk_width * 0.5


## Whether (x, z) is within `margin` of the gate's footprint (it stands
## out past the +Z wall).
static func gate_covers(x: float, z: float, margin: float) -> bool:
	var s := Tuning.arena_taj_mahal.gate_size
	var front := gate_front()
	return absf(x) < s.x * 0.5 + 2.4 + margin and z > front - margin and z < front + s.z + 2.4 + margin


## The plinth's face toward the garden (z).
static func plinth_front() -> float:
	var t := Tuning.arena_taj_mahal
	return -t.garden_half - t.plinth_setback


## The plinth's centre (z); the mausoleum stands on it, at x = 0.
static func plinth_center_z() -> float:
	return plinth_front() - Tuning.arena_taj_mahal.plinth_size * 0.5


## Top of the mausoleum's finial, above the dais.
static func mausoleum_top() -> float:
	var t := Tuning.arena_taj_mahal
	return garden_y() + t.terrace_height + t.plinth_height + t.body_height + t.drum_height \
			+ t.dome_height + t.finial_height


# --- stage ----------------------------------------------------------------------

func _build_ground() -> void:
	var t := Tuning.arena_taj_mahal
	_stone_mat = _shader_material(SANDSTONE_SHADER)
	_stone_mat.set_shader_parameter("inlay", t.marble)

	var dais := _shader_material(DAIS_SHADER)
	dais.set_shader_parameter("marble", t.marble)
	dais.set_shader_parameter("vein", t.marble_vein)
	dais.set_shader_parameter("inlay_dark", t.inlay_dark)
	dais.set_shader_parameter("inlay_red", t.inlay_red)
	dais.set_shader_parameter("inlay_green", t.inlay_green)
	dais.set_shader_parameter("gold", t.gold_color)
	dais.set_shader_parameter("radius", radius)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * platform_half(radius) * 2.0
	plane.material = dais
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "Dais"
	floor_mi.mesh = plane
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)

	var garden := _shader_material(GARDEN_SHADER)
	garden.set_shader_parameter("lawn", t.lawn_color)
	garden.set_shader_parameter("lawn_dark", t.lawn_dark)
	garden.set_shader_parameter("hedge", t.hedge_color)
	garden.set_shader_parameter("path", t.path_color)
	garden.set_shader_parameter("marble", t.marble)
	garden.set_shader_parameter("water_shallow", t.water_shallow)
	garden.set_shader_parameter("water_deep", t.water_deep)
	garden.set_shader_parameter("river", t.river_color)
	garden.set_shader_parameter("outer", t.outer_ground_color)
	garden.set_shader_parameter("garden_half", t.garden_half)
	garden.set_shader_parameter("canal_half", t.canal_width * 0.5)
	garden.set_shader_parameter("canal_start", canal_start(radius))
	garden.set_shader_parameter("edge", t.canal_edge)
	garden.set_shader_parameter("walk", t.walk_width)
	garden.set_shader_parameter("path_half", t.path_width * 0.5)
	garden.set_shader_parameter("river_from", t.garden_half + t.terrace_depth)
	garden.set_shader_parameter("river_to", t.garden_half + t.terrace_depth + t.river_width)
	var ground := PlaneMesh.new()
	ground.size = Vector2.ONE * t.outer_ground_size
	ground.material = garden
	var ground_mi := MeshInstance3D.new()
	ground_mi.name = "Garden"
	ground_mi.mesh = ground
	ground_mi.position.y = garden_y()
	ground_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground_mi)
	_build_floor_body()


## The play boundary: short marble posts with a brass chain, in place of the
## energy wall.
func _build_ring() -> void:
	var t := Tuning.arena_taj_mahal
	var post := PropMesh.new()
	post.rod(Vector3.ZERO, Vector3.UP * t.post_height, 0.12, 0.09, 8, t.marble)
	post.rod(Vector3.UP * t.post_height, Vector3.UP * (t.post_height + 0.14), 0.1, 0.0, 8, t.gold_color)
	var posts: Array = []
	var ring_at := radius + 0.15
	var count := maxi(int(TAU * ring_at / t.post_spacing), 3)
	for i in count:
		var a := TAU * i / count
		posts.append([Transform3D(Basis.IDENTITY, Vector3(cos(a), 0.0, sin(a)) * ring_at), Color.WHITE])
	_batch("Posts", post.commit(), posts)

	var chain := PropMesh.new()
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var chain_y := t.post_height - 0.05
	for i in count * CHAIN_POINTS_PER_POST + 1:
		var k := float(i) / CHAIN_POINTS_PER_POST
		var a := TAU * k / count
		var u := 2.0 * fmod(k, 1.0) - 1.0
		points.append(Vector3(cos(a) * ring_at, chain_y - CHAIN_SAG * (1.0 - u * u), sin(a) * ring_at))
		radii.append(CHAIN_RADIUS)
	chain.tube(points, radii, 5, t.gold_color)
	_add_static("Chain", chain.commit())


func _build_scenery() -> void:
	_rng.seed = look().scenery_seed
	_build_dais()
	_build_low_props()
	_build_lamps()
	_build_garden()
	_build_walls()
	_build_gate()
	_build_mausoleum()
	_build_mosques()


## The dais's sides down to the garden, its balustrade, the steps in the
## middle of each side and the kiosks on its corners.
func _build_dais() -> void:
	var t := Tuning.arena_taj_mahal
	var ph := platform_half(radius)
	var gy := garden_y()
	var m := PropMesh.new()
	var ow := t.opening_width * 0.5
	for k in 4:
		var n: Vector3 = [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][k]
		var along := Vector3.UP.cross(n)
		var c := n * ph
		_face(m, c - along * ph + Vector3.UP * gy, c + along * ph + Vector3.UP * gy, c + along * ph, c - along * ph, t.marble, n)
		# A course of inlay just under the top, blind arches below it.
		_face(m, c + n * 0.01 - along * ph + Vector3.UP * -0.22, c + n * 0.01 + along * ph + Vector3.UP * -0.22,
				c + n * 0.01 + along * ph + Vector3.UP * -0.12, c + n * 0.01 - along * ph + Vector3.UP * -0.12, t.inlay_dark, n)
		var bays := int(ph * 2.0 / 2.6)
		for b in bays:
			var u := -ph + ph * 2.0 * (b + 0.5) / bays
			if absf(u) < ow + 0.6:
				continue
			_arch_panel(m, _face_xf(c + n * 0.02 + along * u + Vector3.UP * (gy + 0.15), n), 0.45, 0.35, t.marble_shade)
		# Balustrade either side of the opening.
		var rail := c - n * 0.15
		for s: float in [-1.0, 1.0]:
			var a := rail + along * s * ow
			var b := rail + along * s * ph
			_balustrade(m, a, b)
		# Steps down to the landing.
		var rise := -gy / (t.step_count + 1)  # the last step stands a rise above the garden
		for i in t.step_count:
			var top := -rise * (i + 1)
			var out := ph + t.step_run * (i + 0.5)
			var xf := Transform3D(Basis(along, Vector3.UP, n), n * out + Vector3.UP * (top + gy) * 0.5)
			m.box(xf, Vector3(t.opening_width, top - gy, t.step_run), t.marble.darkened(0.03 * (i % 2)))
		for s: float in [-1.0, 1.0]:
			var newel := c + along * s * (ow + 0.2) - n * 0.15
			m.block(newel + Vector3.UP * t.balustrade_height * 0.6, Vector3(0.4, t.balustrade_height * 1.2, 0.4), t.marble)
			m.rod(newel + Vector3.UP * t.balustrade_height * 1.2, newel + Vector3.UP * (t.balustrade_height * 1.2 + 0.35), 0.16, 0.0, 8, t.gold_color)
	# The landings at the foot of the steps.
	var foot := ph + t.step_count * t.step_run
	for n: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]:
		var along := Vector3.UP.cross(n)
		var xf := Transform3D(Basis(along, Vector3.UP, n), n * (foot + t.landing_depth * 0.5) + Vector3.UP * (gy + 0.03))
		m.box(xf, Vector3(t.canal_width + t.canal_edge * 2.0 + 2.0, 0.06, t.landing_depth), t.marble.darkened(0.04))
	_add_static("DaisBody", m.commit())

	var kiosk := PropMesh.new()
	_chhatri(kiosk, Vector3.ZERO, t.kiosk_radius, t.kiosk_height, t.marble)
	var kiosks: Array = []
	for spot in kiosk_spots(radius):
		kiosks.append([Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_batch("Kiosks", kiosk.commit(), kiosks)


## A marble balustrade along the floor from `a` to `b` (its centre line).
func _balustrade(m: PropMesh, a: Vector3, b: Vector3) -> void:
	var t := Tuning.arena_taj_mahal
	var length := (b - a).length()
	if length < 0.3:
		return
	var dir := (b - a) / length
	var basis := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
	var h := t.balustrade_height
	var mid := (a + b) * 0.5
	m.box(Transform3D(basis, mid + Vector3.UP * (h - 0.06)), Vector3(length, 0.12, 0.34), t.marble)
	m.box(Transform3D(basis, mid + Vector3.UP * 0.07), Vector3(length, 0.14, 0.3), t.marble)
	# The screen between: a pale lattice panel with darker openings.
	m.box(Transform3D(basis, mid + Vector3.UP * h * 0.5), Vector3(length, h - 0.26, 0.06), t.marble_vein)
	var count := maxi(int(length / t.baluster_spacing), 1)
	for i in count + 1:
		var at := a + dir * (length * i / count)
		m.box(Transform3D(basis, at + Vector3.UP * h * 0.5), Vector3(0.16, h, 0.2), t.marble)


## Marigold urns and brass oil lamps in the rings around the chain: low
## enough for the camera to pass over.
func _build_low_props() -> void:
	var t := Tuning.arena_taj_mahal
	var urns: Array = []
	var diyas: Array = []
	for spot in low_prop_spots(radius):
		if _rng.randf() < t.prop_skip_chance:
			continue
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(spot.x, 0.0, spot.y))
		if _rng.randf() < 0.55:
			urns.append([xf, Color.WHITE])
		else:
			diyas.append([xf, Color.WHITE])
	_batch("Urns", _urn_mesh(), urns)
	_batch("Diyas", _diya_mesh(), diyas)


func _build_lamps() -> void:
	var lamps: Array = []
	for spot in lamp_spots(radius):
		lamps.append([Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.y)), Color.WHITE])
	_batch("Lamps", _lamp_mesh(), lamps)


## Fountains, cypress rows, shade trees on the lawns and the belt of trees
## outside the walls.
func _build_garden() -> void:
	var t := Tuning.arena_taj_mahal
	var gy := garden_y()
	var jets: Array = []
	for spot in fountain_spots(radius):
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, t.fountain_height, 1.0)), Vector3(spot.x, gy - 0.05, spot.y))
		jets.append([xf, Color.WHITE])
	var jet_mi := _batch("Fountains", _jet_mesh(), jets, false)
	if jet_mi != null:
		var mat := _shader_material(JET_SHADER)
		mat.set_shader_parameter("jet", t.fountain_color)
		jet_mi.material_override = mat
		jet_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var cypresses: Array = []
	for spot in cypress_spots(radius):
		var h := _rng.randf_range(t.cypress_height.x, t.cypress_height.y)
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(h, h, h)), Vector3(spot.x, gy, spot.y))
		cypresses.append([xf, t.cypress_color.lightened(_rng.randf_range(0.0, 0.12))])
	_batch("Cypresses", _cypress_mesh(), cypresses)

	var trees: Array = []
	var gh := t.garden_half
	var band := canal_band(radius) + 4.0
	var attempts := 0
	while trees.size() < t.garden_tree_count and attempts < t.garden_tree_count * 10:
		attempts += 1
		var x := _rng.randf_range(-gh + t.walk_width + 4.0, gh - t.walk_width - 4.0)
		var z := _rng.randf_range(-gh + t.walk_width + 4.0, gh - t.walk_width - 4.0)
		if minf(absf(x), absf(z)) < band:
			continue
		if maxf(absf(x), absf(z)) < canal_start(radius) + 3.0:
			continue  # the dais, its steps and landings
		if minf(absf(absf(x) - gh * 0.5), absf(absf(z) - gh * 0.5)) < t.path_width * 0.5 + 3.0:
			continue
		trees.append([_tree_xf(x, z, gy), t.tree_colors[_rng.randi() % t.tree_colors.size()]])
	# From the far side of the camera's reach too.
	var reach := Tuning.camera.far - FAR_MARGIN - (radius + Tuning.camera.radius_margin)
	var river_from := gh + t.terrace_depth
	attempts = 0
	var belt := 0
	while belt < t.belt_tree_count and attempts < t.belt_tree_count * 10:
		attempts += 1
		var x := _rng.randf_range(-gh - t.belt_depth, gh + t.belt_depth)
		var z := _rng.randf_range(-river_from, gh + t.belt_depth)
		if maxf(absf(x), absf(z)) < gh + 6.0 or Vector2(x, z).length() > reach:
			continue
		if z < -gh and absf(x) < gh + 6.0:
			continue  # the terrace
		if gate_covers(x, z, 3.0):
			continue
		belt += 1
		trees.append([_tree_xf(x, z, gy), t.tree_colors[_rng.randi() % t.tree_colors.size()].darkened(0.1)])
	_batch("Trees", _tree_mesh(), trees)


func _tree_xf(x: float, z: float, y: float) -> Transform3D:
	var t := Tuning.arena_taj_mahal
	var h := _rng.randf_range(t.tree_height.x, t.tree_height.y)
	var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(h * _rng.randf_range(0.9, 1.2), h, h))
	return Transform3D(basis, Vector3(x, y - 0.1, z))


## The garden's walls on +X, -X and +Z (the gate stands in the last), blind
## arcades on their inner faces, towers on the corners and a pavilion in the
## middle of each side wall.
func _build_walls() -> void:
	var t := Tuning.arena_taj_mahal
	var gh := t.garden_half
	var gy := garden_y()
	var wt := t.wall_thickness
	var wh := t.garden_wall_height
	var m := PropMesh.new()
	var gate_half := t.gate_size.x * 0.5
	# Runs: centre-line start and end, inward normal.
	var runs: Array = [
		[Vector3(gh + wt * 0.5, 0, -gh), Vector3(gh + wt * 0.5, 0, gh), Vector3.LEFT],
		[Vector3(-gh - wt * 0.5, 0, -gh), Vector3(-gh - wt * 0.5, 0, gh), Vector3.RIGHT],
		[Vector3(-gh, 0, gh + wt * 0.5), Vector3(-gate_half, 0, gh + wt * 0.5), Vector3.FORWARD],
		[Vector3(gate_half, 0, gh + wt * 0.5), Vector3(gh, 0, gh + wt * 0.5), Vector3.FORWARD],
	]
	for run: Array in runs:
		var a: Vector3 = run[0]
		var b: Vector3 = run[1]
		var n: Vector3 = run[2]
		var length := (b - a).length()
		var dir := (b - a) / length
		var basis := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
		var mid := (a + b) * 0.5
		m.box(Transform3D(basis, mid + Vector3.UP * (gy + wh * 0.5)), Vector3(length, wh, wt), t.sandstone)
		m.box(Transform3D(basis, mid + Vector3.UP * (gy + wh + 0.15)), Vector3(length, 0.3, wt + 0.4), t.sandstone_light)
		var bays := int(length / t.arcade_spacing)
		for i in bays:
			var at := a + dir * (length * (i + 0.5) / bays) + n * (wt * 0.5 + 0.03)
			_arch_panel(m, _face_xf(at + Vector3.UP * (gy + 0.6), n), t.arcade_spacing * 0.3, wh * 0.35, t.sandstone_dark)
	# Corner towers and the side pavilions.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var at := Vector3(sx * (gh + wt * 0.5), gy, sz * (gh + wt * 0.5))
			var h := wh * (2.3 if sz < 0.0 else 2.0)
			m.rod(at, at + Vector3.UP * h, 4.2, 3.8, 8, t.sandstone)
			m.rod(at + Vector3.UP * h, at + Vector3.UP * (h + 0.4), 4.6, 4.6, 8, t.sandstone_light)
			_chhatri(m, at + Vector3.UP * (h + 0.4), 3.0, 4.2, t.marble)
		var pc := Vector3(sx * (gh - 3.0), gy, 0.0)
		var inward := Vector3(-sx, 0.0, 0.0)
		var size := Vector3(10.0, wh * 1.9, 24.0)
		m.block(pc + Vector3.UP * size.y * 0.5, size, t.sandstone)
		m.block(pc + Vector3.UP * (size.y + 0.2), size + Vector3(0.6, 0.4 - size.y, 0.6), t.sandstone_light)
		_portal(m, _face_xf(pc + inward * (size.x * 0.5 + 0.02), inward), 12.0, size.y + 1.5, t.sandstone, t.sandstone_dark)
		for sz: float in [-1.0, 1.0]:
			_chhatri(m, pc + Vector3(0.0, size.y + 0.4, sz * 8.0), 2.2, 3.4, t.marble)
	_add_static("Walls", m.commit(), _stone_mat)


## The great gate astride the +Z wall: a red sandstone block with a marble
## framed portal toward the garden, a row of little domed kiosks along its
## top and an octagonal tower on each corner.
func _build_gate() -> void:
	var t := Tuning.arena_taj_mahal
	var s := t.gate_size
	var gy := garden_y()
	var zc := gate_front() + s.z * 0.5
	var m := PropMesh.new()
	m.block(Vector3(0.0, gy + s.y * 0.5, zc), s, t.sandstone)
	m.block(Vector3(0.0, gy + s.y + 0.25, zc), Vector3(s.x + 0.6, 0.5, s.z + 0.6), t.sandstone_light)
	var face := zc - s.z * 0.5
	var pw := s.x * GATE_PORTAL_SHARE
	_portal(m, _face_xf(Vector3(0.0, gy, face - 0.02), Vector3.FORWARD), pw, s.y + 3.0, t.sandstone, t.sandstone_dark)
	# Stacked side bays.
	for sx: float in [-1.0, 1.0]:
		for row in 2:
			var at := Vector3(sx * (pw + (s.x * 0.5 - pw) * 0.5), gy + 1.5 + row * s.y * 0.45, face - 0.03)
			_arch_panel(m, _face_xf(at, Vector3.FORWARD), (s.x * 0.5 - pw) * 0.3, s.y * 0.2, t.sandstone_dark)
	# The kiosks on the roof behind the portal's top, peeking over it.
	var roof := gy + s.y + 0.5
	var pedestal := 2.6
	for i in t.gate_kiosk_count:
		var x := -pw + pw * 2.0 * (i + 0.5) / t.gate_kiosk_count
		var at := Vector3(x, roof, face + 1.4)
		m.block(at + Vector3.UP * pedestal * 0.5, Vector3(pw * 2.0 / t.gate_kiosk_count * 0.8, pedestal, 1.4), t.marble)
		_onion(m, at + Vector3.UP * pedestal, 0.7, 1.4, 10, t.marble)
		m.rod(at + Vector3.UP * (pedestal + 1.3), at + Vector3.UP * (pedestal + 1.9), 0.06, 0.0, 5, t.gold_color)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var at := Vector3(sx * s.x * 0.5, gy, zc + sz * s.z * 0.5)
			var h := s.y + 4.0
			m.rod(at, at + Vector3.UP * h, 2.4, 2.1, 8, t.sandstone)
			_chhatri(m, at + Vector3.UP * h, 2.6, 3.8, t.marble)
	_add_static("Gate", m.commit(), _stone_mat)


## The riverfront terrace, the plinth, the mausoleum and its minarets.
func _build_mausoleum() -> void:
	var t := Tuning.arena_taj_mahal
	var gh := t.garden_half
	var gy := garden_y()
	var ty := gy + t.terrace_height
	var stone := PropMesh.new()
	var depth := t.terrace_depth
	var tw := gh + t.wall_thickness
	stone.block(Vector3(0.0, gy + t.terrace_height * 0.5 - 1.0, -gh - depth * 0.5), Vector3(tw * 2.0, t.terrace_height + 2.0, depth), t.sandstone_light)
	stone.block(Vector3(0.0, ty + 0.1, -gh - 0.4), Vector3(tw * 2.0, 0.2, 0.8), t.sandstone)
	var bays := int(tw * 2.0 / 5.0)
	for i in bays:
		var x := -tw + tw * 2.0 * (i + 0.5) / bays
		_arch_panel(stone, _face_xf(Vector3(x, gy + 0.15, -gh + 0.03), Vector3.BACK), 0.8, 0.2, t.sandstone_dark)
	_add_static("Terrace", stone.commit(), _stone_mat)

	var m := PropMesh.new()
	var ps := t.plinth_size * 0.5
	var zc := plinth_center_z()
	var py := ty + t.plinth_height
	m.block(Vector3(0.0, (ty + py) * 0.5, zc), Vector3(ps * 2.0, t.plinth_height, ps * 2.0), t.marble)
	m.block(Vector3(0.0, py - 0.3, zc), Vector3(ps * 2.0 + 0.4, 0.6, ps * 2.0 + 0.4), t.marble.darkened(0.04))
	for n: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT]:
		var along := Vector3.UP.cross(n)
		var count := int(ps * 2.0 / 4.0)
		for i in count:
			var u := -ps + ps * 2.0 * (i + 0.5) / count
			var at := Vector3(0.0, ty + 0.8, zc) + n * (ps + 0.03) + along * u
			_arch_panel(m, _face_xf(at, n), 1.2, 2.2, t.marble_shade)

	# The body: a square with chamfered corners, a portal on each face.
	var bh := t.body_half
	var ch := t.body_chamfer
	var top := py + t.body_height
	var corners: Array[Vector3] = []
	for k in 4:
		var a := k * PI * 0.5
		var u := Vector3(cos(a), 0.0, sin(a))
		var v := Vector3(-sin(a), 0.0, cos(a))
		corners.append(u * bh - v * (bh - ch))
		corners.append(u * bh + v * (bh - ch))
	var centre := Vector3(0.0, 0.0, zc)
	for i in corners.size():
		var a := centre + corners[i]
		var b := centre + corners[(i + 1) % corners.size()]
		var n := ((a + b) * 0.5 - centre).normalized()
		_face(m, a + Vector3.UP * py, b + Vector3.UP * py, b + Vector3.UP * top, a + Vector3.UP * top, t.marble, n)
		var along := (b - a).normalized()
		var length := (b - a).length()
		var mid := (a + b) * 0.5
		# Inlay band under the parapet.
		_face(m, a + n * 0.05 + Vector3.UP * (top - 1.6), b + n * 0.05 + Vector3.UP * (top - 1.6),
				b + n * 0.05 + Vector3.UP * (top - 1.1), a + n * 0.05 + Vector3.UP * (top - 1.1), t.inlay_dark, n)
		if i % 2 == 0:
			# A main face: the portal, two stacked bays either side.
			var pw := length * 0.36
			_portal(m, _face_xf(mid + Vector3.UP * py, n), pw, t.body_height + 3.0, t.marble, t.marble_shade)
			for s: float in [-1.0, 1.0]:
				var bay := mid + along * s * (pw + (length * 0.5 - pw) * 0.5) + n * 0.05
				for row in 2:
					var at := bay + Vector3.UP * (py + 1.5 + row * t.body_height * 0.47)
					_arch_panel(m, _face_xf(at, n), (length * 0.5 - pw) * 0.32, t.body_height * 0.2, t.marble_shade)
		else:
			for row in 2:
				var at := mid + n * 0.05 + Vector3.UP * (py + 1.5 + row * t.body_height * 0.47)
				_arch_panel(m, _face_xf(at, n), length * 0.3, t.body_height * 0.2, t.marble_shade)
		# Pinnacles on the corners.
		m.rod(a + Vector3.UP * top, a + Vector3.UP * (top + 5.0), 0.55, 0.4, 8, t.marble)
		m.rod(a + Vector3.UP * (top + 5.0), a + Vector3.UP * (top + 6.2), 0.5, 0.0, 8, t.marble)
	# Roof cap.
	for i in corners.size():
		_tri_facing(m, centre + Vector3.UP * top, centre + corners[i] + Vector3.UP * top,
				centre + corners[(i + 1) % corners.size()] + Vector3.UP * top, t.marble, Vector3.UP)
	# Drum, onion dome, finial.
	var dome_base := Vector3(0.0, top + t.drum_height, zc)
	m.rod(Vector3(0.0, top, zc), dome_base, t.drum_radius, t.drum_radius, 24, t.marble)
	m.rod(dome_base - Vector3.UP * 0.5, dome_base, t.drum_radius + 0.4, t.drum_radius + 0.4, 24, t.marble.darkened(0.04))
	_onion(m, dome_base, t.dome_radius, t.dome_height, 24, t.marble)
	_finial(m, dome_base + Vector3.UP * (t.dome_height - 0.4), t.finial_height)
	# The four kiosks round the dome.
	for k in 4:
		var a := PI * 0.25 + k * PI * 0.5
		var at := Vector3(cos(a), 0.0, sin(a)) * bh * 0.88
		_chhatri(m, centre + at + Vector3.UP * top, 3.4, 5.0, t.marble)
	# Minarets on the plinth's corners.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var at := Vector3(sx * (ps - 3.5), py, zc + sz * (ps - 3.5))
			var r := t.minaret_radius
			var h := t.minaret_height
			m.rod(at, at + Vector3.UP * h, r, r * 0.72, 12, t.marble)
			for f: float in [0.33, 0.64, 0.92]:
				var ry := at + Vector3.UP * h * f
				var rr := lerpf(r, r * 0.72, f)
				m.rod(ry, ry + Vector3.UP * 0.6, rr * 1.65, rr * 1.65, 12, t.marble.darkened(0.03))
				m.rod(ry - Vector3.UP * 0.8, ry, rr, rr * 1.65, 12, t.marble_shade)
			_chhatri(m, at + Vector3.UP * h, r * 1.3, 3.6, t.marble)
	_add_static("Mausoleum", m.commit())


## The mosque (-X) and its twin (+X) on the terrace, facing the mausoleum:
## red sandstone halls with a marble framed portal and three white domes.
func _build_mosques() -> void:
	var t := Tuning.arena_taj_mahal
	var ty := garden_y() + t.terrace_height
	var s := t.mosque_size
	var zc := plinth_center_z()
	var m := PropMesh.new()
	for sx: float in [-1.0, 1.0]:
		var face_x := sx * (t.plinth_size * 0.5 + t.mosque_gap)
		var xc := face_x + sx * s.x * 0.5
		var inward := Vector3(-sx, 0.0, 0.0)
		m.block(Vector3(xc, ty + s.y * 0.5, zc), s, t.sandstone)
		m.block(Vector3(xc, ty + s.y + 0.2, zc), Vector3(s.x + 0.6, 0.4, s.z + 0.6), t.sandstone_light)
		var face := Vector3(face_x - sx * 0.02, ty, zc)
		_portal(m, _face_xf(face, inward), s.z * 0.18, s.y + 3.5, t.sandstone, t.sandstone_dark)
		for side: float in [-1.0, 1.0]:
			for k in 2:
				var at := face + Vector3(-sx * 0.03, 1.0, side * (s.z * 0.18 + 4.5 + k * 9.0))
				_arch_panel(m, _face_xf(at, inward), 2.8, s.y * 0.38, t.sandstone_dark)
		# The end toward the garden.
		_arch_panel(m, _face_xf(Vector3(xc, ty + 1.0, zc + s.z * 0.5 + 0.03), Vector3.BACK), 3.0, s.y * 0.4, t.sandstone_dark)
		for k in 3:
			var at := Vector3(xc, ty + s.y + 0.4, zc + (k - 1) * s.z * 0.3)
			var r := t.mosque_dome_radius * (1.0 if k == 1 else 0.8)
			m.rod(at, at + Vector3.UP * 2.0, r * 0.82, r * 0.82, 16, t.marble)
			_onion(m, at + Vector3.UP * 2.0, r, r * 1.7, 16, t.marble)
			_finial(m, at + Vector3.UP * (2.0 + r * 1.7 - 0.2), r * 0.6)
		for side_x: float in [-1.0, 1.0]:
			for side_z: float in [-1.0, 1.0]:
				var at := Vector3(xc + side_x * s.x * 0.5, ty, zc + side_z * s.z * 0.5)
				m.rod(at, at + Vector3.UP * (s.y + 5.0), 1.3, 1.1, 8, t.sandstone)
				_chhatri(m, at + Vector3.UP * (s.y + 5.0), 1.6, 2.8, t.marble)
	_add_static("Mosques", m.commit(), _stone_mat)


# --- helpers ------------------------------------------------------------------

## A frame on a wall at `xf` (origin on the floor, facing its local +Z):
## upright, its local X along the wall.
static func _face_xf(origin: Vector3, outward: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP.cross(outward), Vector3.UP, outward), origin)


## A quad facing `outward`, whatever order its corners come in.
static func _face(m: PropMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
	if (b - a).cross(d - a).dot(outward) >= 0.0:
		m.quad(a, b, c, d, color)
	else:
		m.quad(d, c, b, a, color)


static func _tri_facing(m: PropMesh, a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
	if (b - a).cross(c - a).dot(outward) >= 0.0:
		m.tri(a, b, c, color)
	else:
		m.tri(a, c, b, color)


## Height of a pointed arch panel of half width `w` springing at `spring`.
static func arch_height(w: float, spring: float) -> float:
	return spring + ARCH_RISE * w


## A flat pointed (two-centred) arch on xf's local XY plane, facing local +Z,
## its sill's middle at the origin: upright sides up to `spring`, then two
## arcs meeting in a point.
static func _arch_panel(m: PropMesh, xf: Transform3D, w: float, spring: float, color: Color) -> void:
	var out := xf.basis.z
	_face(m, xf * Vector3(-w, 0.0, 0.0), xf * Vector3(w, 0.0, 0.0), xf * Vector3(w, spring, 0.0), xf * Vector3(-w, spring, 0.0), color, out)
	var c := w * ARCH_CENTER
	var r := w + c
	var apex := acos(-c / r)
	var hub := xf * Vector3(0.0, spring, 0.0)
	for side: float in [-1.0, 1.0]:
		for i in ARCH_PARTS:
			var a0 := lerpf(PI, apex, float(i) / ARCH_PARTS)
			var a1 := lerpf(PI, apex, float(i + 1) / ARCH_PARTS)
			var p0 := Vector3(side * -(c + r * cos(a0)), spring + r * sin(a0), 0.0)
			var p1 := Vector3(side * -(c + r * cos(a1)), spring + r * sin(a1), 0.0)
			_tri_facing(m, hub, xf * p0, xf * p1, color, out)


## A pishtaq: a proud rectangular frame `half_w` wide either side and `h` tall
## standing on xf's origin, an inlay border, the great pointed arch recessed
## in it, and a door and a window in the recess.
static func _portal(m: PropMesh, xf: Transform3D, half_w: float, h: float, color: Color, shade: Color) -> void:
	var t := Tuning.arena_taj_mahal
	var depth := 0.8
	m.box(Transform3D(xf.basis, xf * Vector3(0.0, h * 0.5, depth * 0.5 - 0.3)), Vector3(half_w * 2.0, h, depth), color)
	var front := depth - 0.3
	var at := func(x: float, y: float, z: float) -> Transform3D:
		return Transform3D(xf.basis, xf * Vector3(x, y, front + z))
	var border := maxf(half_w * 0.06, 0.15)
	# The arch and its border stay under the frame's top inlay, however
	# squat the frame.
	var aw := minf(half_w * 0.72, (h * 0.75 - 1.4 - border * 3.0) / ARCH_RISE - border)
	var spring := maxf(h - 1.4 - ARCH_RISE * aw - h * 0.08, h * 0.25)
	spring = minf(spring, h - border * 3.0 - ARCH_RISE * (aw + border))
	# Inlay frame round the whole face, then the arch's border and recess.
	_face(m, xf * Vector3(-half_w + border, h - border * 2.0, front + 0.04), xf * Vector3(half_w - border, h - border * 2.0, front + 0.04),
			xf * Vector3(half_w - border, h - border, front + 0.04), xf * Vector3(-half_w + border, h - border, front + 0.04), t.inlay_dark, xf.basis.z)
	for s: float in [-1.0, 1.0]:
		var x0 := s * (half_w - border)
		var x1 := s * (half_w - border * 2.0)
		_face(m, xf * Vector3(x0, 0.0, front + 0.04), xf * Vector3(x1, 0.0, front + 0.04),
				xf * Vector3(x1, h - border, front + 0.04), xf * Vector3(x0, h - border, front + 0.04), t.inlay_dark, xf.basis.z)
	_arch_panel(m, at.call(0.0, 0.0, 0.08), aw + border, spring, t.inlay_dark)
	_arch_panel(m, at.call(0.0, 0.0, 0.12), aw, spring, shade)
	var dark := shade.darkened(0.45)
	_arch_panel(m, at.call(0.0, 0.0, 0.16), aw * 0.34, spring * 0.45, dark)
	_arch_panel(m, at.call(0.0, spring * 0.62, 0.16), aw * 0.3, spring * 0.4, dark)


## An onion dome standing on `base`: `r` at its widest, `h` tall to its tip.
static func _onion(m: PropMesh, base: Vector3, r: float, h: float, sides: int, color: Color) -> void:
	var profile: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.0, 0.8), Vector2(0.08, 0.92), Vector2(0.2, 1.02),
			Vector2(0.34, 1.0), Vector2(0.5, 0.84), Vector2(0.64, 0.58), Vector2(0.78, 0.3), Vector2(0.9, 0.11),
			Vector2(1.0, 0.0)]
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	for p in profile:
		points.append(base + Vector3.UP * (p.x * h))
		radii.append(p.y * r)
	m.tube(points, radii, sides, color)


## A gilt finial `h` tall: knobs on a rod, a spike on top.
static func _finial(m: PropMesh, base: Vector3, h: float) -> void:
	var gold := Tuning.arena_taj_mahal.gold_color
	m.rod(base, base + Vector3.UP * h * 0.85, h * 0.05, h * 0.025, 6, gold)
	for f: float in [0.2, 0.42, 0.62]:
		var c := base + Vector3.UP * h * f
		m.tube(PackedVector3Array([c, c, c + Vector3.UP * h * 0.06, c + Vector3.UP * h * 0.12, c + Vector3.UP * h * 0.12]),
				PackedFloat32Array([0.0, h * 0.05, h * 0.1, h * 0.05, 0.0]), 8, gold)
	m.rod(base + Vector3.UP * h * 0.85, base + Vector3.UP * h, h * 0.04, 0.0, 6, gold)


## A chhatri: a domed kiosk on eight columns, its eave overhanging, `r`
## across its columns and `h` tall to the dome's tip, standing on `base`.
static func _chhatri(m: PropMesh, base: Vector3, r: float, h: float, color: Color) -> void:
	var col_h := h * 0.45
	m.rod(base, base + Vector3.UP * h * 0.06, r * 1.08, r * 1.08, 8, color)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var at := base + Vector3(cos(a), 0.0, sin(a)) * r * 0.85
		m.rod(at, at + Vector3.UP * col_h, r * 0.07, r * 0.07, 6, color)
	var eave := base + Vector3.UP * col_h
	m.rod(eave, eave + Vector3.UP * h * 0.05, r * 1.25, r * 1.1, 8, color)
	m.rod(eave + Vector3.UP * h * 0.05, eave + Vector3.UP * h * 0.08, r * 0.95, r * 0.95, 12, color)
	_onion(m, eave + Vector3.UP * h * 0.08, r * 0.95, h * 0.37, 12, color)
	_finial(m, eave + Vector3.UP * (h * 0.44), h * 0.12)


# --- prop meshes (local origin on the ground) --------------------------------

## A marble urn of marigolds.
static func _urn_mesh() -> ArrayMesh:
	var t := Tuning.arena_taj_mahal
	var m := PropMesh.new()
	var h := URN_HEIGHT * 0.75
	m.tube(PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.UP * 0.06, Vector3.UP * h * 0.3,
			Vector3.UP * h * 0.55, Vector3.UP * h * 0.85, Vector3.UP * h]),
			PackedFloat32Array([0.0, 0.18, 0.12, 0.1, 0.24, 0.3, 0.32]), 10, t.marble)
	var top := Vector3.UP * h
	m.tube(PackedVector3Array([top, top, top + Vector3.UP * 0.08, top + Vector3.UP * (URN_HEIGHT - h)]),
			PackedFloat32Array([0.0, 0.3, 0.26, 0.0]), 9, t.marigold)
	for i in 5:
		var a := TAU * i / 5.0
		var at := top + Vector3(cos(a) * 0.2, 0.06, sin(a) * 0.2)
		m.rod(at, at + Vector3.UP * 0.09, 0.08, 0.02, 5, t.marigold.darkened(0.15))
	return m.commit()


## A brass oil lamp on a short stand, its flame lit.
static func _diya_mesh() -> ArrayMesh:
	var t := Tuning.arena_taj_mahal
	var m := PropMesh.new()
	var h := DIYA_HEIGHT
	m.rod(Vector3.ZERO, Vector3.UP * 0.05, 0.2, 0.18, 8, t.gold_color.darkened(0.2))
	m.rod(Vector3.UP * 0.05, Vector3.UP * (h - 0.08), 0.04, 0.035, 6, t.gold_color)
	m.rod(Vector3.UP * (h - 0.08), Vector3.UP * (h - 0.02), 0.06, 0.18, 8, t.gold_color)
	m.rod(Vector3.UP * (h - 0.03), Vector3.UP * h, 0.18, 0.16, 8, t.gold_color.darkened(0.1))
	m.rod(Vector3.UP * h, Vector3.UP * (h + 0.12), 0.04, 0.0, 5, t.flame_color)
	return m.commit()


## A lamp post: marble plinth and shaft, a brass lantern under a little dome.
static func _lamp_mesh() -> ArrayMesh:
	var t := Tuning.arena_taj_mahal
	var m := PropMesh.new()
	var h := t.lamp_height
	m.block(Vector3(0.0, 0.2, 0.0), Vector3(0.6, 0.4, 0.6), t.marble)
	m.rod(Vector3.UP * 0.4, Vector3.UP * h * 0.72, 0.12, 0.1, 8, t.marble)
	m.block(Vector3(0.0, h * 0.74, 0.0), Vector3(0.5, 0.08, 0.5), t.gold_color.darkened(0.2))
	m.rod(Vector3.UP * h * 0.75, Vector3.UP * h * 0.9, 0.18, 0.22, 6, t.flame_color)
	for i in 6:
		var a := TAU * i / 6.0
		var at := Vector3(cos(a) * 0.22, 0.0, sin(a) * 0.22)
		m.rod(at + Vector3.UP * h * 0.75, at * 1.1 + Vector3.UP * h * 0.9, 0.025, 0.025, 4, t.gold_color)
	_onion(m, Vector3.UP * h * 0.9, 0.28, h * 0.1, 8, t.gold_color)
	return m.commit()


## A fountain jet, 1 m tall (scaled per instance), with its splash ring.
static func _jet_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.tube(PackedVector3Array([Vector3.ZERO, Vector3.UP * 0.5, Vector3.UP * 1.0]), PackedFloat32Array([0.04, 0.06, 0.14]), 6, Color.WHITE)
	m.tube(PackedVector3Array([Vector3.UP * 0.02, Vector3.UP * 0.12]), PackedFloat32Array([0.3, 0.12]), 8, Color.WHITE)
	return m.commit()


## A cypress, 1 m tall (scaled per instance): a narrow flame of foliage.
static func _cypress_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.rod(Vector3.ZERO, Vector3.UP * 0.12, 0.02, 0.018, 5, Color(0.36, 0.28, 0.2))
	m.tube(PackedVector3Array([Vector3.UP * 0.08, Vector3.UP * 0.08, Vector3.UP * 0.2, Vector3.UP * 0.45,
			Vector3.UP * 0.75, Vector3.UP * 1.0]),
			PackedFloat32Array([0.0, 0.06, 0.1, 0.1, 0.065, 0.0]), 7, Color.WHITE)
	return m.commit()


## A broad shade tree, 1 m tall (scaled per instance), crown tinted.
static func _tree_mesh() -> ArrayMesh:
	var m := PropMesh.new()
	m.rod(Vector3.ZERO, Vector3.UP * 0.45, 0.05, 0.035, 5, Color(0.4, 0.33, 0.26))
	m.tube(PackedVector3Array([Vector3.UP * 0.3, Vector3.UP * 0.3, Vector3.UP * 0.45, Vector3.UP * 0.66,
			Vector3.UP * 0.88, Vector3.UP * 1.0]),
			PackedFloat32Array([0.0, 0.25, 0.42, 0.44, 0.3, 0.0]), 7, Color.WHITE)
	return m.commit()
