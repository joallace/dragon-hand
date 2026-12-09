class_name AnimatedBackground
extends ColorRect
## Cheap full-screen animated backdrop: black lacquer covered in drifting
## dragon scales, a slow jade glint sweeping across them, gold-rimmed vignette
## (single canvas shader, no textures). Pixel look (UiTheme.pixel_look):
## square cells, wider rims, colours dithered to a few levels.

## Scale rim half-width (scale cell units) of the smooth look.
const SMOOTH_RIM := 0.08

const SHADER_CODE := """
shader_type canvas_item;
uniform vec4 col_bg : source_color = vec4(0.043, 0.078, 0.071, 1.0);
uniform vec4 col_scale : source_color = vec4(0.184, 0.749, 0.561, 1.0);
uniform vec4 col_gold : source_color = vec4(0.914, 0.725, 0.286, 1.0);
uniform float speed = 0.25;
uniform float aspect = 1.777;
uniform float scale_count = 22.0;
uniform float rim_alpha = 0.22;
// Pixel look: the backdrop in cells_y rows of square cells, colours dithered
// (4x4 Bayer) down to `levels` per channel; 0 = off.
uniform float cells_y = 0.0;
uniform float levels = 0.0;
// Scale rim half-width (cell units); wider in cells so rims don't alias.
uniform float rim_width = 0.08;

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}

void fragment() {
	vec2 base_uv = UV;
	vec2 cell_id = vec2(0.0);
	if (cells_y > 0.0) {
		vec2 q = vec2(cells_y * aspect, cells_y);
		cell_id = floor(UV * q);
		base_uv = (cell_id + 0.5) / q;
	}
	vec2 uv = base_uv * vec2(aspect, 1.0);
	float t = TIME * speed;
	// Fish-scale tiling: rows offset by half a cell, each cell an arc open
	// downward (the scale above overlaps the one below).
	vec2 g = (uv + vec2(t * 0.08, -t * 0.05)) * vec2(scale_count, scale_count * 1.6);
	float row = floor(g.y);
	g.x += mod(row, 2.0) * 0.5;
	vec2 cell = fract(g) - vec2(0.5, 0.0);
	float d = length(cell * vec2(1.0, 1.6));
	float rim = smoothstep(rim_width, rim_width * 0.5 * step(0.001, cells_y), abs(d - 0.5));
	float body = smoothstep(0.5, 0.2, d);
	// Diagonal glint band crossing the screen.
	float band = uv.x * 0.7 + base_uv.y * 0.6 - fract(t * 0.15) * 3.0 + 0.6;
	float glint = exp(-band * band * 18.0);
	vec2 c = (base_uv - vec2(0.5, 0.42)) * vec2(aspect, 1.0);
	float r = length(c);
	float vis = smoothstep(1.15, 0.15, r);
	vec3 col = col_bg.rgb;
	col += col_scale.rgb * (rim * rim_alpha + body * 0.03) * (0.35 + 0.65 * vis);
	col += col_scale.rgb * rim * glint * 0.5 * vis;
	col += col_gold.rgb * exp(-r * 3.2) * 0.07;
	col *= 1.0 - smoothstep(0.55, 1.25, r) * 0.7;
	if (levels > 0.0) {
		col = floor(col * levels + bayer4(cell_id)) / levels;
	}
	COLOR = vec4(col, 1.0);
}
"""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var u := UiTheme.tuning()
	var sh := Shader.new()
	sh.code = SHADER_CODE
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col_bg", u.color_lacquer)
	m.set_shader_parameter("col_scale", u.color_jade)
	m.set_shader_parameter("col_gold", u.color_gold)
	m.set_shader_parameter("scale_count", u.background_scale_count)
	m.set_shader_parameter("rim_alpha", u.background_rim_alpha)
	m.set_shader_parameter("speed", u.background_speed)
	material = m
	resized.connect(_on_resized)
	Settings.video_applied.connect(_on_resized)
	_on_resized()


func _on_resized() -> void:
	if size.y > 0.0:
		var m := material as ShaderMaterial
		m.set_shader_parameter("aspect", size.x / size.y)
		# Pixel look: cells of pixel_background_unit canvas px.
		var u := UiTheme.tuning()
		UiTheme.sync_settings()  # may run before UiTheme's own video_applied handler
		var px := UiTheme.pixel_look()
		m.set_shader_parameter("cells_y", roundf(size.y / u.pixel_background_unit) if px else 0.0)
		m.set_shader_parameter("levels", u.pixel_background_levels if px else 0.0)
		m.set_shader_parameter("rim_width", u.pixel_background_rim if px else SMOOTH_RIM)
