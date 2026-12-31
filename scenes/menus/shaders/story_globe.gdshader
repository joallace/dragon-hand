shader_type spatial;
render_mode cull_back;
// The story map's globe (StoryMapView): a plain sphere mesh, everything on
// it read from one small baked map (tools/generate_story_globe.tscn):
//   r = signed distance to the coast (0.5 = the coast, + on land)
//   g = relief (0..1), flat around the route
//   b = climate (0 wet forest, 0.5 grass, 1 desert)
// Land is flat-shaded, one colour per facet; the coast is cut per pixel.

uniform sampler2D map : repeat_enable, filter_linear, hint_default_black;
// Degrees of arc the coast distance spans to each side of 0.5.
uniform float coast_range = 10.0;
uniform float radius = 10.0;
// How far the sea lies under the land, and the highest peak over it (m).
uniform float sea_depth = 0.1;
uniform float relief = 0.6;
uniform float ice_lat = 70.0;

uniform vec3 grass : source_color;
uniform vec3 forest : source_color;
uniform vec3 desert : source_color;
uniform vec3 tundra : source_color;
uniform vec3 rock : source_color;
uniform vec3 sand : source_color;
uniform vec3 ice : source_color;
uniform vec3 sea : source_color;
uniform vec3 shallows : source_color;
uniform vec3 atmosphere : source_color;
uniform float rim_strength = 0.6;
uniform float shimmer = 0.06;

varying vec3 dir;
varying flat vec3 facet;

vec2 map_uv(vec3 n) {
	return vec2(atan(n.x, n.z + 1e-6) / TAU + 0.5, 0.5 - asin(clamp(n.y, -1.0, 1.0)) / PI);
}

float coast_at(vec3 n) {
	return (textureLod(map, map_uv(n), 0.0).r - 0.5) * 2.0 * coast_range;
}

float ripple(vec3 p) {
	return sin(p.x * 31.0 + p.y * 17.0 + TIME * 0.9) + sin(p.y * 37.0 - p.z * 23.0 - TIME * 0.7)
			+ sin(p.z * 41.0 + p.x * 13.0 + TIME * 1.1);
}

void vertex() {
	dir = normalize(VERTEX);
	vec3 m = textureLod(map, map_uv(dir), 0.0).rgb;
	float coast = (m.r - 0.5) * 2.0 * coast_range;
	float up = smoothstep(-1.2, 0.0, coast);
	VERTEX = dir * (radius - sea_depth * (1.0 - up) + m.g * relief);
	float lat = degrees(asin(clamp(dir.y, -1.0, 1.0)));
	vec3 col = m.b < 0.5 ? mix(forest, grass, smoothstep(0.2, 0.5, m.b)) : mix(grass, desert, smoothstep(0.5, 0.8, m.b));
	col = mix(col, tundra, smoothstep(ice_lat - 12.0, ice_lat - 4.0, abs(lat)));
	col = mix(col, rock, smoothstep(0.25, 0.5, m.g));
	facet = mix(col, ice, smoothstep(0.6, 0.75, m.g));
}

void fragment() {
	vec3 n = normalize(dir);
	float coast = coast_at(n);
	float aa = max(fwidth(coast), 0.001);
	float land = smoothstep(-aa, aa, coast);

	// Facets: the triangle's own normal, whichever way the renderer's y runs.
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	flat_n *= dot(flat_n, VIEW) < 0.0 ? -1.0 : 1.0;
	vec3 round_n = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float wave = ripple(n);
	vec3 water = mix(sea, shallows, 0.35 * smoothstep(-9.0, -2.5, coast) + 0.65 * smoothstep(-2.2, -0.2, coast));
	water *= 1.0 + shimmer * wave;
	// The raised coast shades the water away from the light (up and left).
	vec3 to_light = (INV_VIEW_MATRIX * vec4(-0.7, 0.7, 0.0, 0.0)).xyz;
	water *= 1.0 - 0.35 * smoothstep(-aa, aa, coast_at(normalize(n + to_light * 0.011)));
	// Surf, breathing along the shore.
	float surf = 0.45 + 0.06 * wave;
	water = mix(water, ice, 0.45 * (1.0 - smoothstep(surf, surf + aa, abs(coast + surf))) * step(coast, 0.0) * smoothstep(-0.9, -0.5, coast));

	vec3 ground = mix(sand, facet, smoothstep(0.3, 0.3 + aa, coast));
	vec3 col = mix(water, ground, land);

	float lat = degrees(asin(clamp(n.y, -1.0, 1.0)));
	float edge = abs(lat) - ice_lat - 1.3 * (sin(n.x * 23.0) + sin(n.z * 29.0 + 1.0));
	float frozen = smoothstep(-0.15, 0.15, edge);
	col = mix(col, ice, frozen);

	float dry = max(land, frozen);
	// Small crossing waves break the sun's glint up.
	vec2 chop = vec2(sin(n.y * 190.0 + wave + TIME * 1.3), sin((n.x + n.z) * 170.0 - wave - TIME));
	NORMAL = normalize(mix(round_n + shimmer * 0.6 * vec3(chop, 0.0), flat_n, dry));
	ALBEDO = col;
	ROUGHNESS = mix(0.45, 1.0, dry);
	SPECULAR = mix(0.35, 0.0, dry);
	EMISSION = atmosphere * rim_strength * pow(1.0 - clamp(dot(round_n, VIEW), 0.0, 1.0), 3.0);
}
