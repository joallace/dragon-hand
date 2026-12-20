shader_type spatial;
// Standalone metallic Gold material (story coins and other gold objects).
// Shares its shading with the dragon generals' gold regalia in toon.gdshader
// via gold_common.gdshaderinc. Works on Forward+ and Compatibility (WebGL 2).
render_mode ambient_light_disabled, cull_back;

#include "res://presentation/vfx/shaders/gold_common.gdshaderinc"

uniform vec4 gold_base : source_color = vec4(0.96, 0.74, 0.20, 1.0);
uniform vec4 gold_shadow : source_color = vec4(0.36, 0.19, 0.03, 1.0);
uniform vec4 gold_highlight : source_color = vec4(1.0, 0.96, 0.76, 1.0);
uniform float threshold = 0.15;
uniform float softness = 0.03;
uniform float gold_env_strength = 0.52;
uniform float gold_fresnel_strength = 0.42;
uniform float gold_fresnel_power = 3.0;
uniform float gold_direct_strength = 0.42;
uniform float gold_shade_floor = 0.22;
uniform float gold_sheen_strength = 0.48;
uniform float gold_sheen_power = 16.0;
uniform float gold_spec_strength = 1.15;
uniform float gold_spec_power = 64.0;
uniform float gold_sheen_band_strength = 0.34;
uniform float gold_glow_boost = 0.0;

global uniform float toon_sun_scale;

varying vec3 v_gold_pos;

void vertex() {
	v_gold_pos = VERTEX;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	ALBEDO = gold_base.rgb;
	METALLIC = 1.0;
	ROUGHNESS = 0.2;
	vec3 env = gold_env(
			gold_base.rgb, gold_shadow.rgb, gold_highlight.rgb,
			n, v, INV_VIEW_MATRIX, v_gold_pos,
			gold_fresnel_strength, gold_fresnel_power, gold_sheen_band_strength);
	EMISSION = env * (gold_env_strength + gold_glow_boost);
}

void light() {
	SPECULAR_LIGHT += gold_light(
			gold_base.rgb, gold_shadow.rgb, gold_highlight.rgb,
			normalize(NORMAL), normalize(VIEW), LIGHT, LIGHT_COLOR,
			ATTENUATION, LIGHT_IS_DIRECTIONAL, toon_sun_scale,
			threshold, softness, gold_shade_floor,
			gold_direct_strength, gold_sheen_strength, gold_sheen_power,
			gold_spec_strength, gold_spec_power);
}
