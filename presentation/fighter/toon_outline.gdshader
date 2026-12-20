shader_type spatial;
// Inverted-hull outline (next_pass of the toon material): back faces pushed
// out along the normal, flat colour. Hidden armour pieces as toon.gdshader.
render_mode unshaded, cull_front, shadows_disabled;

uniform vec3 outline_color : source_color = vec3(0.05, 0.04, 0.08);
uniform float width = 0.014;
uniform int hidden_pieces = 0;

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	int piece = int(round(abs(UV.y - 0.5) * 10.0));
	if (piece > 0 && ((hidden_pieces >> (piece - 1)) & 1) != 0) {
		discard;
	}
	ALBEDO = outline_color;
}
