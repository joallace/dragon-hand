shader_type spatial;
// Fighter body: flat palette colours (slot = UV.x * PALETTE_SIZE, see
// FighterModel), 2-tone light step, rim on silhouettes, glow via emission.
// When gold_metallic > 0.5 (the story dragon generals), Slot.GOLD renders with
// the shared metallic Gold shading (gold_common.gdshaderinc) instead of matte
// yellow. Works on every renderer (Compatibility included). Uniforms set by
// FighterModel / FighterVisual from Tuning.vfx.
render_mode ambient_light_disabled;

#include "res://presentation/vfx/shaders/gold_common.gdshaderinc"

const int PALETTE_SIZE = 8;
const int SLOT_GOLD = 6;
// UV.y tag of cut jewels (build_fighter.py GEM): a material, not a piece.
const int PIECE_GEM = 4;

uniform vec4 palette[PALETTE_SIZE] : source_color;
uniform float threshold = 0.15;
uniform float softness = 0.03;
uniform float shade_floor = 0.35;
uniform float rim_strength = 0.35;
uniform float rim_power = 3.0;
uniform vec3 glow_color : source_color = vec3(1.0);
uniform float glow_energy = 0.0;
// Metallic Gold slot toggle (0.0 = matte toon, 1.0 = metallic gold on SLOT_GOLD).
uniform float gold_metallic = 0.0;
uniform vec4 gold_shadow : source_color = vec4(0.36, 0.19, 0.03, 1.0);
uniform vec4 gold_highlight : source_color = vec4(1.0, 0.96, 0.76, 1.0);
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
// Jewels: body brightness, clear facets lit from inside, white glints.
uniform float gem_depth = 0.25;
uniform float gem_fire = 1.1;
uniform float gem_glint = 0.9;
// Armour pieces not drawn (bit p-1 = piece p, tagged in |UV.y - 0.5| / 0.1 by
// build_fighter.py: the Bulwark's broken plates; FighterModel.set_hidden_pieces).
uniform int hidden_pieces = 0;
// Sun on fighters = the stage's built sun: undoes Arena.set_light_factors'
// sun factor (a Compatibility fix for sun + sky ambient, which this shader
// doesn't take).
global uniform float toon_sun_scale;

varying vec3 v_gold_pos;

void vertex() {
	v_gold_pos = VERTEX;
}

void fragment() {
	int piece = int(round(abs(UV.y - 0.5) * 10.0));
	if (piece > 0 && ((hidden_pieces >> (piece - 1)) & 1) != 0) {
		discard;
	}
	int slot = clamp(int(UV.x * float(PALETTE_SIZE)), 0, PALETTE_SIZE - 1);
	vec3 col = palette[slot].rgb;
	ALBEDO = col;
	if (slot == SLOT_GOLD && gold_metallic > 0.5) {
		METALLIC = 1.0;
		ROUGHNESS = 0.2;
		vec3 env = gold_env(
				col, gold_shadow.rgb, gold_highlight.rgb,
				normalize(NORMAL), normalize(VIEW), INV_VIEW_MATRIX, v_gold_pos,
				gold_fresnel_strength, gold_fresnel_power, gold_sheen_band_strength);
		EMISSION = env * gold_env_strength + glow_color * glow_energy;
	} else if (piece == PIECE_GEM) {
		// Fixed studio lights (view space), like the gold's: sparkles turn with
		// the body and the camera on every stage and renderer.
		METALLIC = 0.0;
		ROUGHNESS = 1.0;
		vec3 n = normalize(NORMAL);
		vec3 r = reflect(-normalize(VIEW), n);
		float key = max(dot(r, normalize(vec3(0.42, 0.72, 0.55))), 0.0);
		float fill = max(dot(r, normalize(vec3(-0.62, 0.22, 0.75))), 0.0);
		float inner = pow(max(dot(n, normalize(vec3(-0.35, -0.55, 0.75))), 0.0), 3.0);
		EMISSION = col * (gem_depth + inner * gem_fire)
				+ vec3(smoothstep(0.80, 0.97, key) + 0.35 * pow(fill, 10.0)) * gem_glint + glow_color * glow_energy;
	} else {
		METALLIC = 0.0;
		ROUGHNESS = 1.0;
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power) * rim_strength;
		EMISSION = col * rim + glow_color * glow_energy;
	}
}

void light() {
	if (METALLIC > 0.5) {
		SPECULAR_LIGHT += gold_light(
				ALBEDO, gold_shadow.rgb, gold_highlight.rgb,
				normalize(NORMAL), normalize(VIEW), LIGHT, LIGHT_COLOR,
				ATTENUATION, LIGHT_IS_DIRECTIONAL, toon_sun_scale,
				threshold, softness, gold_shade_floor,
				gold_direct_strength, gold_sheen_strength, gold_sheen_power,
				gold_spec_strength, gold_spec_power);
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float lit = smoothstep(threshold - softness, threshold + softness, ndl);
		if (LIGHT_IS_DIRECTIONAL) {
			// ATTENUATION is the shadow term here: shadowed = shade.
			lit *= step(0.5, ATTENUATION);
			DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade_floor, 1.0, lit) * toon_sun_scale;
		} else {
			DIFFUSE_LIGHT += LIGHT_COLOR / PI * lit * ATTENUATION;
		}
	}
}
