shader_type spatial;
// Opaque on purpose (it writes depth): drawn with the see-through things it
// would cover the glow around the globe.
render_mode unshaded, cull_front, shadows_disabled;
// The sky behind the story map's globe: the inside of a far sphere, fixed in
// the world so the stars drift as the view goes round. One star at most per
// cell of a grid laid through the unit sphere.

uniform vec3 sky : source_color;
uniform vec3 nebula : source_color;
uniform vec3 star : source_color;
uniform float cells = 22.0;
uniform float share = 0.16;
uniform float star_size = 0.0016;

varying vec3 dir;

vec3 hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

void vertex() {
	dir = VERTEX;
}

void fragment() {
	vec3 n = normalize(dir);
	// A faint band of dust, bent by a few slow waves.
	float bend = 0.25 * sin(n.x * 3.0 + 1.0) + 0.12 * sin(n.z * 7.0) + 0.06 * sin(n.x * 15.0 + n.y * 9.0);
	float band = 1.0 - smoothstep(0.0, 0.75, abs(dot(n, vec3(0.35, 0.85, 0.39)) + bend));
	float clumps = 0.6 + 0.4 * sin(n.x * 9.0 + 2.0 * sin(n.y * 6.0)) * sin(n.z * 8.0 + n.y * 5.0);
	vec3 col = sky + nebula * band * band * clumps;

	vec3 cell = floor(n * cells);
	vec3 h = hash(cell + 100.0);
	vec3 at = normalize((cell + 0.2 + 0.6 * h) / cells);
	float bright = fract(h.x * 57.0);
	float lit = step(fract(h.y * 91.0), share);
	float size = star_size * (0.6 + bright);
	float twinkle = 0.85 + 0.15 * sin(TIME * (0.6 + h.z) + h.x * TAU);
	col += star * lit * (0.25 + 0.75 * bright * bright) * twinkle * (1.0 - smoothstep(size * 0.4, size, distance(n, at)));
	ALBEDO = col;
}
