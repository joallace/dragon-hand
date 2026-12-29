// The shared stage shader (StageShader, presentation/arena/stage_shader.gd):
// every stage's props, plain materials, ground and city on one shader, so
// the first stage of a session compiles it once and every later stage
// compiles nothing new for them (each distinct shader is a blocking
// first-draw compile on the web build: docs/web_performance.md, item D).
// `stage_kind` picks the branch (a uniform: every pixel of a draw takes the
// same one); the KIND_ values match StageShader.Kind (tests check it).
// Each branch is its stage's old shader, unchanged but for locals renamed
// where another branch has a uniform of that name. Uniforms keep their
// stage's names; stages share one where name and meaning agree (radius,
// stone_light...). Only opaque, lit, cull_back looks belong here: a render
// mode or a `discard` would apply to every branch (Eiffel's deck and the
// unshaded / transparent / two-sided effects keep their own shaders).
shader_type spatial;
// The stage shaders' render mode, so grounds and cities light exactly as
// they did. StandardMaterial3D names diffuse_burley, which lights unlike
// the default diffuse here (tested on the web build), and one shader has one
// diffuse mode: the props and plain surfaces (PROP), StandardMaterial3Ds
// before, took the stage shaders' diffuse, a slight change at grazing light.
render_mode cull_back;

const int KIND_PROP = 0;
const int KIND_GROUND = 1;
const int KIND_BEACH = 2;
const int KIND_CRISTO_FLOOR = 3;
const int KIND_CRISTO_CITY = 4;
const int KIND_BEACH_TOWER = 5;
const int KIND_EIFFEL_FACADE = 6;
const int KIND_GIZA_COURT = 7;
const int KIND_GREAT_WALL_TERRACE = 8;
const int KIND_TAJ_DAIS = 9;
const int KIND_TAJ_GARDEN = 10;
const int KIND_TIMES_STREET = 11;
const int KIND_TIMES_BUILDING = 12;
const int KIND_HQ_FLOOR = 13;
const int KIND_HQ_LUXE = 14;
const int KIND_HQ_SEA = 15;

uniform int stage_kind = 0;

// PROP: what Godot builds for a StandardMaterial3D with vertex colour as
// albedo (sRGB) and nothing else (PropMesh.material(), Arena._flat_mat).
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 1.0;

// Shared by several grounds.
uniform float radius = 18.0;
uniform vec4 stone_light : source_color;
uniform vec4 stone_dark : source_color;
uniform vec4 water_shallow : source_color;
uniform vec4 water_deep : source_color;
uniform vec4 marble : source_color;
uniform vec4 gold : source_color;
uniform vec4 inlay_red : source_color;
uniform float road_width = 11.0;

// GROUND (Arena, the default stage).
uniform vec4 color_a : source_color;
uniform vec4 color_b : source_color;
uniform vec4 grout : source_color;
uniform vec4 mark : source_color;
uniform float tile_size = 2.0;

// BEACH.
uniform vec4 sand_light : source_color;
uniform vec4 sand_dark : source_color;
uniform vec4 sand_wet : source_color;
uniform vec4 grass : source_color;
uniform vec4 promenade : source_color;
uniform vec4 water_glint : source_color;
uniform vec4 foam : source_color;
uniform float shore_z = 35.0;
uniform float shore_bend = 0.001;
uniform float grass_z = -44.0;
uniform float grass_depth = 12.0;
uniform float promenade_width = 9.0;
uniform float road_lanes = 4.0;
uniform vec4 road_mark : source_color;
uniform vec4 road_centre : source_color;
uniform float swash_reach = 2.5;
uniform float swash_speed = 0.5;
uniform float wet_width = 3.5;
uniform float breaker_spacing = 17.0;
uniform float breaker_speed = 0.05;

// CRISTO_FLOOR.
uniform vec4 band : source_color;
uniform float wave_period = 1.7;
uniform float wave_length = 3.4;
uniform float wave_amplitude = 0.42;
uniform float stone_size = 0.16;

// CRISTO_CITY.
uniform vec4 glass : source_color;
uniform vec4 lit : source_color;

// EIFFEL_FACADE.
uniform vec4 window_color : source_color;
uniform float ground_y = -57.0;
// MultiMesh buildings: each one's street level is its INSTANCE_CUSTOM.r.
uniform bool per_instance = false;

// GIZA_COURT.
uniform vec4 sand : source_color;
uniform vec4 granite : source_color;
uniform float court_half = 28.0;

// GREAT_WALL_TERRACE.
uniform vec4 moss : source_color;
uniform vec4 inlay : source_color;

// TAJ_DAIS (vein, inlay_dark: the HQ looks too; HQ_LUXE's stone_dark = the
// shadow between coins, HQ_SEA's outer = the horizon).
uniform vec4 vein : source_color;
uniform vec4 inlay_dark : source_color;
uniform vec4 inlay_green : source_color;

// TAJ_GARDEN.
uniform vec4 lawn : source_color;
uniform vec4 lawn_dark : source_color;
uniform vec4 hedge : source_color;
uniform vec4 path : source_color;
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

// TIMES_STREET.
uniform vec4 paver_light : source_color;
uniform vec4 paver_dark : source_color;
uniform vec4 asphalt : source_color;
uniform vec4 lane_paint : source_color;
uniform vec4 curb : source_color;
uniform vec4 sidewalk : source_color;
uniform float curb_x = 27.0;
uniform float lane_count = 3.0;
uniform float sidewalk_width = 5.0;
uniform float cross_near = 39.0;
uniform float cross_width = 10.0;

// TIMES_BUILDING.
uniform vec4 window_lit : source_color;
uniform vec4 storefront : source_color;
uniform float storefront_height = 4.5;
uniform float energy = 3.0;

varying vec3 world_pos;
varying vec3 world_n;
// EIFFEL_FACADE: x = street level. TIMES_BUILDING: yz = the building's seed.
varying vec3 stage_extra;

// PropArena.NOISE_GLSL.
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.1 + 3.7) * 0.3 + noise(p * 4.3 + 9.1) * 0.15;
}

// BEACH: coverage of a painted line `w` wide at distance d from its middle,
// `aa` metres a pixel: thinner than a pixel, it fades instead of shimmering.
float paint_line(float d, float w, float aa) {
	return clamp((w * 0.5 + aa * 0.5 - d) / aa, 0.0, 1.0) * min(1.0, w / aa);
}
// CRISTO_FLOOR.
float floor_line(float d, float w, float aa) {
	return 1.0 - smoothstep(w - aa, w + aa, abs(d));
}
// TAJ_DAIS.
float dais_line(float d, float w) {
	return 1.0 - smoothstep(w, w + 0.05, abs(d));
}
// TIMES_STREET.
float in_band(float v, float lo, float hi) {
	return step(lo, v) * step(v, hi);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	stage_extra = vec3(0.0);
	if (stage_kind == KIND_PROP) {
		// As StandardMaterial3D's "vertex colour is sRGB".
		if (!OUTPUT_IS_SRGB) {
			COLOR.rgb = mix(
					pow((COLOR.rgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)),
					COLOR.rgb * (1.0 / 12.92),
					lessThan(COLOR.rgb, vec3(0.04045)));
		}
	} else if (stage_kind == KIND_EIFFEL_FACADE) {
		stage_extra.x = per_instance ? INSTANCE_CUSTOM.r : ground_y;
	} else if (stage_kind == KIND_TIMES_BUILDING) {
		stage_extra.yz = MODEL_MATRIX[3].xz;
	}
}

void fragment() {
	if (stage_kind == KIND_PROP) {
		ALBEDO = albedo.rgb * COLOR.rgb;
		ROUGHNESS = roughness;

	} else if (stage_kind == KIND_GROUND) {
		vec2 p = world_pos.xz / tile_size;
		vec2 cell = floor(p);
		vec2 f = fract(p);
		float checker = mod(cell.x + cell.y, 2.0);
		// per-tile brightness jitter
		float n = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		vec3 c = mix(color_a.rgb, color_b.rgb, checker) * (0.92 + 0.16 * n);
		float tile_e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float g = 1.0 - smoothstep(0.015, 0.04, tile_e);
		c = mix(c, grout.rgb, g);
		float r = length(world_pos.xz);
		// concentric markings: center circle + inner boundary line
		float ring1 = 1.0 - smoothstep(0.05, 0.12, abs(r - 2.5));
		float ring2 = 1.0 - smoothstep(0.08, 0.16, abs(r - (radius - 1.0)));
		c = mix(c, mark.rgb, max(ring1, ring2) * 0.85);
		ALBEDO = c;
		ROUGHNESS = 0.85;

	} else if (stage_kind == KIND_BEACH) {
		vec2 p = world_pos.xz;
		float view_dist = length(world_pos - CAMERA_POSITION_WORLD);
		float near_detail = 1.0 - smoothstep(25.0, 70.0, view_dist);
		float d = p.y - (shore_z - shore_bend * p.x * abs(p.x));
		float wobble = noise(vec2(p.x * 0.07, TIME * 0.05)) * 3.0;
		float swash = (sin(TIME * swash_speed + p.x * 0.035 + wobble) * 0.5 + 0.5) * swash_reach;

		// Dry sand: broad tone, wind ripples, grain, scuffed inside the rope.
		float tone = fbm(p * 0.13);
		float ripples = sin((p.y + fbm(p * 0.09) * 14.0) * 4.5) * 0.5 + 0.5;
		float grain = hash(floor(p * 38.0));
		vec3 dry = mix(sand_light.rgb, sand_dark.rgb, clamp(tone * 1.3 - 0.2, 0.0, 1.0));
		float scuff = (1.0 - smoothstep(radius - 1.5, radius + 0.5, length(p))) * smoothstep(0.35, 0.65, fbm(p * 0.5));
		dry = mix(dry, sand_dark.rgb, scuff * 0.45);
		dry *= 1.0 + (ripples - 0.5) * 0.09 * near_detail + (grain - 0.5) * 0.09 * near_detail;
		float wet = smoothstep(-wet_width - swash_reach, -swash_reach * 0.25, d);
		dry = mix(dry, sand_wet.rgb, wet * 0.85);
		float rough = mix(0.95, 0.3, wet);

		// Past the sand: grass, then the promenade, following the bay.
		float land = p.y + shore_bend * p.x * abs(p.x) - grass_z;
		float grass_edge = (fbm(vec2(p.x * 0.04, 1.3)) - 0.5) * 7.0;
		float on_grass = 1.0 - smoothstep(-0.5, 0.5, land - grass_edge);
		vec3 c = mix(dry, grass.rgb * (0.75 + tone * 0.55), on_grass);
		float on_walk = 1.0 - smoothstep(-0.2, 0.2, land + grass_depth);
		c = mix(c, promenade.rgb, on_walk);
		c = mix(c, promenade.rgb * 0.45, 1.0 - smoothstep(-0.2, 0.2, land + grass_depth + promenade_width));

		// The avenue's paint: edge lines, dashed lanes, the double centre line.
		float r = -(land + grass_depth + promenade_width);  // metres into the road
		float aa = max(fwidth(r), 0.001);  // outside the branch: derivatives need uniform control flow
		if (r > -1.0 && r < road_width + 1.0) {
			float lane_w = road_width / road_lanes;
			float mid = road_width * 0.5;
			float edges = paint_line(min(abs(r - 0.3), abs(r - road_width + 0.3)), 0.12, aa);
			float centre = paint_line(abs(abs(r - mid) - 0.13), 0.1, aa);
			float to_lane = abs(fract(r / lane_w + 0.5) - 0.5) * lane_w;
			float dash = step(fract(p.x / 9.0), 0.35) * step(0.5 * lane_w, abs(r - mid)) * step(0.5 * lane_w, r)
					* step(r, road_width - 0.5 * lane_w);
			float lanes = paint_line(to_lane, 0.12, aa) * dash;
			c = mix(c, road_mark.rgb, max(edges, lanes) * 0.85);
			c = mix(c, road_centre.rgb, centre * 0.85);
		}

		// The sea, skipped on dry land.
		float water = smoothstep(-0.25, 0.25, d + swash);
		if (d + swash > -1.0) {
		float depth = smoothstep(0.0, 130.0, d);
		vec3 sea = mix(water_shallow.rgb, water_deep.rgb, sqrt(depth));
		sea = mix(sea, water_glint.rgb, smoothstep(40.0, 260.0, d) * 0.42);
		float chop = noise(vec2(p.x * 0.22 + TIME * 0.2, p.y * 0.5 - TIME * 0.35));
		sea *= 0.9 + chop * 0.2;
		float wave_d = d + (noise(vec2(p.x * 0.03, 7.0)) - 0.5) * 9.0;
		float phase = fract(wave_d / breaker_spacing + TIME * breaker_speed);
		float crest = smoothstep(0.0, 0.03, phase) * (1.0 - smoothstep(0.03, 0.16, phase));
		float lacy = smoothstep(0.3, 0.6, fbm(vec2(p.x * 0.3, p.y * 0.9 + TIME * 0.2)));
		float breakers = crest * lacy * (1.0 - smoothstep(35.0, 75.0, d));
		float lip = smoothstep(-0.5, 0.0, d + swash) * (1.0 - smoothstep(0.0, 1.6, d + swash));
		lip *= 0.55 + 0.45 * lacy;
		float foamy = clamp(max(breakers, lip), 0.0, 1.0);
		c = mix(c, sea, water);
		c = mix(c, foam.rgb, foamy * water);
		rough = mix(rough, mix(0.16, 0.8, foamy), water);
		}

		// Ripple normals on the water and on the shine of wet sand.
		if (water + wet > 0.0) {
			float e = 0.35;
			float h0 = noise(p * 0.8 + TIME * 0.5);
			vec2 slope = vec2(noise(p * 0.8 + vec2(e, 0.0) + TIME * 0.5) - h0, noise(p * 0.8 + vec2(0.0, e) + TIME * 0.5) - h0);
			float bump = (water * 0.7 + wet * 0.08) * mix(0.15, 1.0, near_detail);
			vec3 wn = normalize(vec3(-slope.x * bump, 1.0, -slope.y * bump));
			NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		}
		ALBEDO = c;
		ROUGHNESS = rough;
		SPECULAR = 0.35;

	} else if (stage_kind == KIND_CRISTO_FLOOR) {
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
		float joints = 1.0 - smoothstep(0.03, 0.09, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
		c *= 1.0 - joints * 0.18 * fine;
		// Weathering.
		c *= 0.93 + 0.1 * fbm(p * 0.15);
		// The boundary: a dark band with light lines either side, at the curb.
		float raa = max(fwidth(r), 0.001);
		float b = floor_line(r - (radius - 0.45), 0.32, raa);
		float rim = max(floor_line(r - (radius - 0.95), 0.06, raa), floor_line(r - (radius + 0.05), 0.06, raa));
		c = mix(c, band.rgb, b);
		c = mix(c, stone_light.rgb, rim);
		// The compass star at the centre.
		float a = atan(p.y, p.x + 1e-5);  // atan(0, 0) is undefined
		float star_r = 2.6 * (0.45 + 0.55 * pow(abs(cos(a * 4.0)), 6.0));
		float inside_star = 1.0 - smoothstep(star_r - raa, star_r + raa, r);
		float halves = step(0.0, sin(a * 8.0));
		c = mix(c, mix(stone_light.rgb, band.rgb, halves), inside_star);
		c = mix(c, band.rgb, floor_line(r - 3.0, 0.08, raa));
		c = mix(c, stone_light.rgb, floor_line(r - 0.35, 0.35, raa));
		ALBEDO = c;
		ROUGHNESS = 0.8;

	} else if (stage_kind == KIND_CRISTO_CITY) {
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

	} else if (stage_kind == KIND_BEACH_TOWER) {
		float across = abs(world_n.x) > 0.5 ? world_pos.z : world_pos.x;
		float side = 1.0 - abs(world_n.y);
		float floors = smoothstep(0.35, 0.5, abs(fract(world_pos.y / 3.0) - 0.5));
		float bays = smoothstep(0.3, 0.42, abs(fract(across / 3.5) - 0.5));
		vec3 paint = pow(COLOR.rgb, vec3(2.2));  // instance colours are sRGB, as on PropMesh.material()
		ALBEDO = paint * (1.0 - side * 0.32 * floors * (0.4 + 0.6 * bays));
		ROUGHNESS = 0.75;

	} else if (stage_kind == KIND_EIFFEL_FACADE) {
		vec3 paint = pow(COLOR.rgb, vec3(2.2));  // vertex and instance colours are sRGB
		float side = 1.0 - abs(world_n.y);
		float across = abs(world_n.x) > 0.5 ? world_pos.z : world_pos.x;
		float y = world_pos.y - stage_extra.x;
		float storey = floor(y / 3.2);
		float fy = fract(y / 3.2);
		float fx = fract(across / 3.6);
		float win = step(0.3, fx) * step(fx, 0.7) * step(0.28, fy) * step(fy, 0.86) * step(1.0, storey);
		float shop = (1.0 - step(1.0, storey)) * step(0.1, fx) * step(fx, 0.9) * step(0.08, fy) * step(fy, 0.82);
		float balcony = (1.0 - step(0.5, abs(storey - 2.0)) + 1.0 - step(0.5, abs(storey - 5.0))) * step(0.2, fy) * step(fy, 0.28);
		float glazed = max(win, shop) * side;
		vec3 c = mix(paint, window_color.rgb, glazed);
		c = mix(c, window_color.rgb * 0.5, min(balcony, 1.0) * side);
		ALBEDO = c;
		ROUGHNESS = mix(0.85, 0.25, glazed);
		SPECULAR = mix(0.3, 0.7, glazed);

	} else if (stage_kind == KIND_GIZA_COURT) {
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
		float court_d = max(abs(p.x), abs(p.y));
		float drift = smoothstep(0.5, 0.8, fbm(p * 0.22 + 7.0) + smoothstep(court_half - 6.0, court_half, court_d) * 0.4);
		c = mix(c, sand.rgb, max(joint * 0.6, drift * 0.85));
		// The inlay: a granite band at the boundary with a gold line, and a
		// sun disc with its rays in the middle.
		float r = length(p);
		float ring_band = 1.0 - smoothstep(0.34, 0.4, abs(r - (radius - 0.5)));
		float gold_line = 1.0 - smoothstep(0.04, 0.08, abs(r - (radius - 0.5)));
		float disc = 1.0 - smoothstep(1.5, 1.56, r);
		float ring = 1.0 - smoothstep(0.12, 0.17, abs(r - 2.4));
		float a = atan(p.y, p.x);
		float rays = step(0.6, 0.5 + 0.5 * cos(a * 12.0)) * step(2.7, r) * (1.0 - step(4.2 - 0.3 * abs(sin(a * 6.0)), r));
		float worn = 0.75 + 0.25 * smoothstep(0.3, 0.7, fbm(p * 0.6));
		c = mix(c, granite.rgb, max(ring_band, ring) * worn);
		c = mix(c, gold.rgb, max(gold_line, max(disc, rays * 0.85)) * worn);
		// The court's edge: a coping course of darker stone.
		c = mix(c, stone_dark.rgb * 0.9, 1.0 - smoothstep(0.55, 0.6, court_half - court_d));
		ALBEDO = c;
		ROUGHNESS = 0.9;

	} else if (stage_kind == KIND_GREAT_WALL_TERRACE) {
		vec2 p = world_pos.xz;
		float near = 1.0 - smoothstep(20.0, 60.0, length(world_pos - CAMERA_POSITION_WORLD));
		// Flagstones in running bond.
		vec2 size = vec2(1.2, 0.8);
		vec2 q = p / size;
		q.x += mod(floor(q.y), 2.0) * 0.5;
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float tone = fbm(p * 0.12);
		vec3 c = mix(stone_light.rgb, stone_dark.rgb, clamp(hash(cell) * 0.6 + tone * 0.6 - 0.2, 0.0, 1.0));
		float e = min(min(f.x, 1.0 - f.x) * size.x, min(f.y, 1.0 - f.y) * size.y);
		float joint = 1.0 - smoothstep(0.015, 0.05, e);
		float mossy = smoothstep(0.58, 0.8, fbm(p * 0.3 + 4.0));
		c = mix(c, stone_dark.rgb * 0.7, joint * near);
		c = mix(c, moss.rgb, max(joint * 0.5 * mossy, mossy * 0.3));
		// Worn smooth inside the ring.
		float r = length(p);
		c *= 1.0 + (1.0 - smoothstep(radius - 2.0, radius, r)) * 0.06;
		// The inlay: the ring at the boundary, an octagon, the centre circles.
		float ring_band = 1.0 - smoothstep(0.28, 0.34, abs(r - (radius - 0.4)));
		float red = 1.0 - smoothstep(0.05, 0.1, abs(r - (radius - 0.4)));
		float oct = max(max(abs(p.x), abs(p.y)), (abs(p.x) + abs(p.y)) * 0.7071);
		float octl = 1.0 - smoothstep(0.1, 0.16, abs(oct - radius * 0.55));
		float hub = 1.0 - smoothstep(0.1, 0.15, abs(r - 3.0));
		float hub_red = 1.0 - smoothstep(0.04, 0.08, abs(r - 2.6));
		c = mix(c, inlay.rgb, max(ring_band, max(hub, octl) * 0.6));
		c = mix(c, inlay_red.rgb, max(red, hub_red));
		ALBEDO = c;
		ROUGHNESS = 0.9;

	} else if (stage_kind == KIND_TAJ_DAIS) {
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
		float grid = max(dais_line(dg - 2.0, 0.06), dais_line(dg2 - 2.0, 0.06));
		c = mix(c, inlay_dark.rgb, grid * smoothstep(radius + 0.4, radius + 0.9, r) * 0.8);
		// The ring: a dark band with red and green threads.
		c = mix(c, inlay_dark.rgb, dais_line(r - (radius - 0.4), 0.24));
		c = mix(c, inlay_red.rgb, dais_line(r - (radius - 0.4), 0.04));
		c = mix(c, inlay_green.rgb, dais_line(r - (radius - 1.0), 0.05));
		// An eight-pointed star of two squares.
		float s1 = max(abs(p.x), abs(p.y));
		float s2 = (abs(p.x) + abs(p.y)) * 0.7071;
		float star = min(s1, s2) - radius * 0.5;
		c = mix(c, inlay_dark.rgb, dais_line(star, 0.1) * 0.85);
		c = mix(c, inlay_green.rgb, dais_line(star - 0.45, 0.04));
		// A lotus rosette in the middle, gold rings around it.
		float a = atan(p.y, p.x);
		float petal = 2.2 * (0.55 + 0.45 * abs(cos(a * 4.0)));
		float in_petal = 1.0 - smoothstep(petal - 0.05, petal, r);
		c = mix(c, mix(inlay_red.rgb, inlay_green.rgb, step(0.5, fract(a * 4.0 / 6.2832 + 0.25))), in_petal * 0.7);
		c = mix(c, gold.rgb, max(dais_line(r - 2.6, 0.05), dais_line(r - 3.0, 0.08)));
		ALBEDO = c;
		// Honed, not mirror polished: a low sun would blow the floor out.
		ROUGHNESS = 0.8;
		SPECULAR = 0.15;

	} else if (stage_kind == KIND_TAJ_GARDEN) {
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

	} else if (stage_kind == KIND_TIMES_STREET) {
		vec2 p = world_pos.xz;
		float view_dist = length(world_pos - CAMERA_POSITION_WORLD);
		float near_detail = 1.0 - smoothstep(25.0, 70.0, view_dist);
		float ax = abs(p.x);
		float rx = ax - curb_x;  // 0..road_width on an avenue
		float cz = abs(p.y) - cross_near;  // 0..cross_width on a cross street
		float on_avenue = in_band(rx, 0.0, road_width);
		float on_cross = in_band(cz, 0.0, cross_width);
		float on_road = max(on_avenue, on_cross);
		float tone = fbm(p * 0.21);

		// Plaza: staggered dark pavers with silver discs set in them.
		vec2 tp = p / vec2(1.2, 0.6);
		tp.x += mod(floor(tp.y), 2.0) * 0.5;
		vec2 cell = floor(tp);
		vec2 f = fract(tp);
		vec3 c = mix(paver_light.rgb, paver_dark.rgb, hash(cell) * 0.6 + tone * 0.4);
		float joints = 1.0 - smoothstep(0.02, 0.06, min(min(f.x, 1.0 - f.x) * 1.2, min(f.y, 1.0 - f.y) * 0.6));
		c = mix(c, paver_dark.rgb * 0.5, joints * near_detail);
		vec2 dc = floor(p / 2.6);
		vec2 dp = (dc + vec2(hash(dc), hash(dc + 7.1)) * 0.8 + 0.1) * 2.6;
		float disc = 1.0 - smoothstep(0.05, 0.07, length(p - dp));
		c = mix(c, vec3(0.55, 0.57, 0.6), disc * near_detail);
		float rough = mix(0.8, 0.25, disc);
		float scuff = (1.0 - smoothstep(radius - 1.5, radius + 0.5, length(p))) * smoothstep(0.4, 0.7, fbm(p * 0.6));
		c *= 1.0 - scuff * 0.15;

		// Sidewalks: square concrete slabs.
		float on_walk = in_band(rx, road_width, road_width + sidewalk_width + 400.0) * (1.0 - on_cross);
		vec2 sf = fract(p / 1.5);
		vec3 slab = sidewalk.rgb * (0.9 + 0.2 * hash(floor(p / 1.5)));
		slab = mix(slab, slab * 0.6, (1.0 - smoothstep(0.01, 0.03, min(min(sf.x, 1.0 - sf.x), min(sf.y, 1.0 - sf.y)))) * near_detail);
		c = mix(c, slab, on_walk);

		// Asphalt, patched, with puddles that catch the screens.
		vec3 road = asphalt.rgb * (0.8 + 0.4 * tone);
		float puddle = smoothstep(0.58, 0.64, fbm(p * 0.09 + 3.0));
		road = mix(road, asphalt.rgb * 0.55, puddle);
		float lane_w = road_width / lane_count;
		float lane_line = 1.0 - smoothstep(0.06, 0.1, abs(mod(rx + lane_w * 0.5, lane_w) - lane_w * 0.5));
		lane_line *= in_band(rx, 0.5, road_width - 0.5) * step(0.5, fract(p.y / 6.0)) * (1.0 - on_cross);
		road = mix(road, lane_paint.rgb, lane_line);
		// Zebras: across the avenues at the cross streets' edges, across the
		// cross streets at the curbs.
		float zebra_a = on_avenue * (in_band(cz, 0.6, 3.6) + in_band(cz, cross_width - 3.6, cross_width - 0.6));
		zebra_a *= step(0.5, fract(p.x / 1.2));
		float zebra_c = on_cross * (in_band(rx, -3.6, -0.6) + in_band(rx, road_width + 0.6, road_width + 3.6));
		zebra_c *= step(0.5, fract(p.y / 1.2));
		road = mix(road, lane_paint.rgb, clamp(zebra_a + zebra_c, 0.0, 1.0) * (0.8 + 0.2 * tone));
		c = mix(c, road, on_road);
		rough = mix(rough, mix(0.75, 0.06, puddle), on_road);

		// Curbs where a road meets a walk.
		float curb_line = (in_band(rx, -0.3, 0.0) + in_band(rx, road_width, road_width + 0.3)) * (1.0 - on_cross)
				+ (in_band(cz, -0.3, 0.0) + in_band(cz, cross_width, cross_width + 0.3)) * (1.0 - on_avenue);
		c = mix(c, curb.rgb, clamp(curb_line, 0.0, 1.0));
		ALBEDO = c;
		ROUGHNESS = rough;
		SPECULAR = 0.5;

	} else if (stage_kind == KIND_TIMES_BUILDING) {
		vec3 paint = pow(COLOR.rgb, vec3(2.2));  // instance colours are sRGB, as on PropMesh.material()
		float side = 1.0 - abs(world_n.y);
		float across = abs(world_n.x) > 0.5 ? world_pos.z : world_pos.x;
		vec2 cell = vec2(floor(across / 3.2), floor(world_pos.y / 3.6));
		vec2 f = vec2(fract(across / 3.2), fract(world_pos.y / 3.6));
		float pane = step(0.28, f.x) * step(f.x, 0.72) * step(0.3, f.y) * step(f.y, 0.8);
		float lit_pane = step(0.66, hash(cell + stage_extra.yz * 0.37)) * pane;
		float shop = step(0.4, world_pos.y) * step(world_pos.y, storefront_height) * pane;
		vec3 dark_glass = vec3(0.02, 0.025, 0.04);
		ALBEDO = mix(paint, dark_glass, pane * side);
		ROUGHNESS = mix(0.85, 0.2, pane);
		vec3 glow = window_lit.rgb * lit_pane * (0.35 + 0.65 * hash(cell + 3.1));
		glow = world_pos.y < storefront_height ? storefront.rgb * shop : glow;
		EMISSION = glow * side * energy * 0.2;
	} else if (stage_kind == KIND_HQ_FLOOR) {
		vec2 p = world_pos.xz;
		float r = length(p);
		float aa = max(fwidth(r), 0.001);
		float near = 1.0 - smoothstep(20.0, 60.0, length(world_pos - CAMERA_POSITION_WORLD));
		// Big polished slabs, veined.
		vec2 q = p / 2.4;
		vec2 cell = floor(q);
		vec2 f = fract(q);
		vec3 c = marble.rgb * (0.88 + 0.1 * hash(cell));
		float v = abs(sin(p.x * 0.5 - p.y * 0.35 + fbm(p * 0.3 + hash(cell) * 9.0) * 8.0));
		c = mix(c, vein.rgb, (1.0 - smoothstep(0.0, 0.09, v)) * 0.55 * near);
		float e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * 2.4;
		c = mix(c, vein.rgb, (1.0 - smoothstep(0.01, 0.035, e)) * near * 0.6);
		float gilt = 0.0;
		// Outside the ring: porphyry lozenges in gold frames on the slabs' corners.
		vec2 k = abs(fract(q + 0.5) - 0.5) * 2.4;
		float loz = k.x + k.y;
		float outside = smoothstep(radius + 0.7, radius + 0.8, r);
		c = mix(c, inlay_red.rgb, (1.0 - smoothstep(0.42, 0.42 + aa, loz)) * outside);
		gilt = max(gilt, floor_line(loz - 0.46, 0.04, aa) * outside);
		// The boundary: a dark band with a gold meander between two gold lines.
		float into = radius - 0.25 - r;  // metres into the ring
		float in_key = smoothstep(-aa, aa, into) * (1.0 - smoothstep(1.4 - aa, 1.4 + aa, into));
		c = mix(c, inlay_dark.rgb, in_key);
		float a = atan(p.y, p.x + 1e-5);  // atan(0, 0) is undefined
		float turns = floor(6.2831853 * radius / 1.28);
		vec2 g = vec2(fract((a / 6.2831853 + 0.5) * turns) * 8.0, (into - 0.21) / 0.98 * 7.0);
		int gx = int(clamp(floor(g.x), 0.0, 7.0));
		int gy = int(clamp(floor(g.y), 0.0, 6.0));
		// One bit per cell of the key's 8 x 7 tile, a row at a time.
		int row = gy == 0 ? 255 : gy == 1 ? 1 : gy == 2 ? 125 : gy == 3 ? 69 : gy == 4 ? 93 : gy == 5 ? 65 : 127;
		float key = float((row >> gx) & 1) * step(0.0, g.y) * step(g.y, 7.0);
		float blur = clamp(aa * 6.0, 0.0, 1.0);  // far off it is an even tone, not a shimmer
		gilt = max(gilt, mix(key, 0.5, blur) * in_key);
		gilt = max(gilt, max(floor_line(into, 0.06, aa), floor_line(into - 1.4, 0.06, aa)));
		// Halfway: a porphyry ring edged in gold.
		float mid_r = r - radius * 0.6;
		c = mix(c, inlay_red.rgb, floor_line(mid_r, 0.2, aa));
		gilt = max(gilt, floor_line(abs(mid_r) - 0.26, 0.04, aa));
		// The middle: a sun, sixteen rays round a gold disc.
		float ray = abs(fract(a * 16.0 / 6.2831853) - 0.5) * 2.0;
		float tip = mix(4.6, 1.7, ray);
		float in_sun = 1.0 - smoothstep(4.9 - aa, 4.9 + aa, r);
		c = mix(c, inlay_dark.rgb, in_sun);
		gilt = max(gilt, 1.0 - smoothstep(tip - aa * 2.0, tip + aa * 2.0, r));
		float pupil = 1.0 - smoothstep(1.2 - aa, 1.2 + aa, r);
		c = mix(c, inlay_red.rgb, pupil);
		gilt *= 1.0 - pupil;
		// The dragon's eye in it: a gold slit.
		float slit = abs(p.x) + 0.16 * p.y * p.y;
		gilt = max(gilt, (1.0 - smoothstep(0.18 - aa, 0.18 + aa, slit)) * pupil);
		gilt = max(gilt, max(floor_line(r - 4.9, 0.08, aa), floor_line(r - 1.2, 0.06, aa)));
		ALBEDO = mix(c, gold.rgb * (0.85 + 0.15 * noise(p * 3.0)), gilt);
		METALLIC = gilt * 0.35;
		// Honed, not mirror polished: a low sun would blow the floor out.
		ROUGHNESS = mix(0.72, 0.62, gilt);
		SPECULAR = 0.2;

	} else if (stage_kind == KIND_HQ_LUXE) {
		// Vertex alpha picks the stuff: 1 marble, 0.7 plain paint (cloth,
		// gems), 0.4 gold, 0.1 heaped coins.
		vec3 paint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));  // vertex colours are sRGB
		float view_dist = length(world_pos - CAMERA_POSITION_WORLD);
		if (COLOR.a > 0.85) {
			float v = abs(sin(dot(world_pos, vec3(0.7, 0.45, 0.6)) + fbm(world_pos.xz * 0.35 + world_pos.y * 0.3) * 7.0));
			float near = 1.0 - smoothstep(25.0, 80.0, view_dist);
			ALBEDO = mix(paint, vein.rgb, (1.0 - smoothstep(0.0, 0.1, v)) * 0.45 * near);
			ROUGHNESS = 0.65;
			SPECULAR = 0.25;
		} else if (COLOR.a > 0.55) {
			ALBEDO = paint;
			ROUGHNESS = 0.85;
		} else if (COLOR.a > 0.25) {
			ALBEDO = paint * (0.86 + 0.14 * noise(world_pos.xz * 2.0 + world_pos.y * 2.7));
			METALLIC = 0.45;
			ROUGHNESS = 0.38;
		} else {
			// Coins: discs in a jittered grid over the slope, two layers, each
			// catching the light its own way; far off, a grainy sheen.
			vec2 s = world_pos.xz + vec2(world_pos.y * 0.7, -world_pos.y * 0.6);
			float near = 1.0 - smoothstep(18.0, 75.0, view_dist);
			vec3 c = stone_dark.rgb;
			float lit_coin = 0.0;
			for (int i = 0; i < 2; i++) {
				vec2 u = s * (i == 0 ? 2.1 : 2.7) + float(i) * 5.3;
				vec2 id = floor(u);
				vec2 o = fract(u) - 0.5 - (vec2(hash(id + 2.7), hash(id + 8.1)) - 0.5) * 0.25;
				float d = length(o * vec2(1.0, 1.0 + 0.6 * hash(id + 4.4)));
				float disc = 1.0 - smoothstep(0.38, 0.42, d);
				float rim = smoothstep(0.27, 0.3, d);
				float tone = 0.55 + 0.6 * hash(id + 1.3);
				c = mix(c, paint * tone * (0.8 + 0.3 * rim), disc);
				lit_coin = mix(lit_coin, hash(id + 6.6), disc);
			}
			float sheen = 0.62 + 0.4 * fbm(s * 0.9);
			c = mix(paint * sheen, c, near);
			// A few coins glint, others as the camera moves.
			vec3 look = normalize(world_pos - CAMERA_POSITION_WORLD);
			float turn = fract(lit_coin * 7.0 + dot(look, vec3(9.0, 13.0, 11.0)));
			float glint = smoothstep(0.96, 1.0, turn) * step(0.5, lit_coin);
			ALBEDO = c;
			EMISSION = paint * glint * 1.4 * near;
			METALLIC = 0.35;
			ROUGHNESS = 0.45;
		}

	} else if (stage_kind == KIND_HQ_SEA) {
		// Vertex red: 1 at the waterline of the rocks, 0 in deep water.
		vec2 p = world_pos.xz;
		float view_dist = length(world_pos - CAMERA_POSITION_WORLD);
		float shoal = COLOR.r;
		float chop = noise(vec2(p.x * 0.16 + TIME * 0.25, p.y * 0.3 - TIME * 0.3));
		vec3 sea = mix(water_deep.rgb, water_shallow.rgb, smoothstep(0.15, 0.9, shoal)) * (0.8 + 0.4 * chop);
		float surge = 0.5 + 0.5 * sin(TIME * 0.7 + shoal * 16.0 + noise(p * 0.08) * 6.0);
		float lace = smoothstep(0.38, 0.66, fbm(p * 0.45 + vec2(TIME * 0.12, -TIME * 0.08)));
		float foamy = smoothstep(0.5, 0.95, shoal) * mix(0.35, 1.0, surge) * lace;
		float caps = smoothstep(0.7, 0.8, fbm(p * vec2(0.09, 0.2) + TIME * 0.06)) * (1.0 - smoothstep(60.0, 220.0, view_dist));
		sea = mix(sea, foam.rgb, clamp(max(foamy, caps * 0.35), 0.0, 1.0));
		float haze = smoothstep(260.0, 470.0, view_dist);
		ALBEDO = mix(sea, outer.rgb, haze * 0.6);
		float e = 0.4;
		vec2 s = p * 0.5 + TIME * 0.3;
		float h0 = noise(s);
		vec2 slope = vec2(noise(s + vec2(e, 0.0)) - h0, noise(s + vec2(0.0, e)) - h0);
		float bump = 0.55 * (1.0 - smoothstep(30.0, 200.0, view_dist)) + 0.05;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x * bump, 1.0, -slope.y * bump)), 0.0)).xyz);
		ROUGHNESS = mix(0.45, 0.85, max(foamy, haze));
		SPECULAR = 0.2;
	}
}
