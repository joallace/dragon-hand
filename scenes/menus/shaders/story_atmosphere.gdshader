shader_type spatial;
render_mode unshaded, cull_front, blend_add, depth_draw_never, shadows_disabled;
// The glow around the story map's globe: the inside of a sphere of
// `outer` m around the world's centre, bright where the view passes close to
// the globe. The globe and whoever stands on it cover it.

uniform float radius = 10.0;
uniform float outer = 12.0;
uniform vec3 glow : source_color;
uniform float strength = 0.8;

void fragment() {
	vec3 centre = (VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float miss = length(cross(normalize(VERTEX), centre));
	float near = clamp((outer - miss) / (outer - radius), 0.0, 1.0);
	ALBEDO = glow * strength;
	ALPHA = near * near * near;
}
