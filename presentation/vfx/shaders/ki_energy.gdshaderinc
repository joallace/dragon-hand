// Body of the ki energy shaders (ki blasts, beams): ki_energy_core (opaque
// white-hot core with a tinted, dark-rimmed edge and streaming bright
// bands) and ki_energy_shell (#define ENERGY_SHELL: translucent ragged flame
// around it). Noise runs in world space, streaming along -fx_flow, so beam
// segments join without seams. Per material (one per mesh): tint, flow,
// wobble, seed.

#include "res://presentation/vfx/shaders/fx_common.gdshaderinc"

uniform vec4 fx_color : source_color = vec4(1.0);
// Travel direction * stream speed (m/s); noise scrolls against it.
uniform vec3 fx_flow = vec3(0.0);
// Shell only: vertex wobble (m) and noise frequency (1/m).
uniform float fx_wobble = 0.05;
uniform float fx_freq = 3.0;
uniform float fx_seed = 0.0;
// 0 = whole, 1 = gone: the energy breaking up as it dissipates (the shot
// ended). The core is eaten by the noise with a white-hot edge, the shell
// tears up and fades.
uniform float fx_dissolve = 0.0;
// 1 = fire (CharacterDef.ki_fx, the dragon generals): flames instead of ki,
// fx_color being the flame's body colour. The noise also rises (licks up),
// the shell is torn into tongues, the core runs from a yellow-white heart
// through the flame colour to a deep red edge.
uniform float fx_fire = 0.0;
// Fire: how fast the flame noise rises (m/s, world up) and the colours of
// the heart and the edge (FxMaterials.set_fire, from Tuning.vfx).
uniform float fx_fire_rise = 2.5;
uniform vec4 fx_fire_hot : source_color = vec4(1.0, 0.95, 0.6, 1.0);
uniform vec4 fx_fire_edge : source_color = vec4(0.55, 0.06, 0.02, 1.0);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef ENERGY_SHELL
	vec3 rise = vec3(0.0, TIME * fx_fire_rise * fx_fire, 0.0);
	vec3 q = v_world * fx_freq - fx_flow * TIME * 1.5 - rise * fx_freq + vec3(fx_seed * 17.0, TIME * 3.0, 0.0);
	// Fire: a little bigger licks, pushed up more than down.
	float w = fx_wobble * (1.0 + fx_fire * 0.25);
	VERTEX += NORMAL * (fx_noise3(q) - 0.35) * w;
	if (fx_fire > 0.0) {
		// World up, in model space (a beam segment's basis is stretched
		// along it, so local Y isn't up and isn't metres).
		float lift = max(fx_noise3(q * 1.7 + 3.0) - 0.45, 0.0) * w * 0.6;
		VERTEX += (inverse(MODEL_MATRIX) * vec4(0.0, lift * fx_fire, 0.0, 0.0)).xyz;
	}
#endif
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 tint = fx_color.rgb;
	vec3 rise = vec3(0.0, TIME * fx_fire_rise * fx_fire, 0.0);
	vec3 q = v_world * fx_freq - fx_flow * TIME - rise * fx_freq + vec3(fx_seed * 17.0, 0.0, 0.0);
	float n = fx_noise3(q) * 0.65 + fx_noise3(q * 2.3 + 7.0) * 0.35;
#ifdef ENERGY_SHELL
	// Visible toward the silhouette, torn up by the noise: a flame edge.
	// Fire tears it into tongues (stronger, finer noise).
	float n2 = fx_noise3(q * 3.1 + 11.0);
	float tear = 0.55 + fx_fire * (0.25 * n2 + 0.1);
	float e = (1.0 - facing) - 0.2 + fx_fire * 0.12 - tear * n - 0.6 * fx_dissolve;
	float soft = max(fwidth(e), 1e-4);
	ALPHA = fx_cut(0.0, e, soft) * fx_color.a * (0.45 + 0.5 * (1.0 - facing)) * (1.0 - fx_dissolve);
	vec3 ki = mix(tint * 1.1, tint * 0.7, fx_cut(0.22, e, soft));
	vec3 fire = mix(mix(tint, fx_fire_hot.rgb, 0.35), fx_fire_edge.rgb, fx_cut(0.22, e, soft));
	ALBEDO = mix(ki, fire, fx_fire);
#else
	// White-hot centre, a wide tint band and a thin dark rim; bright streaks flow.
	float f = facing * facing + (n - 0.5) * (0.45 + 0.25 * fx_fire);
	float soft = max(fwidth(f), 1e-4);
	ALBEDO = fx_bands(tint, f, 0.55, 0.1, soft);
	if (fx_fire > 0.0) {
		// Fire: yellow-white heart, the flame colour, a deep red edge.
		vec3 col = mix(fx_fire_edge.rgb, tint, fx_cut(0.12, f, soft));
		col = mix(col, fx_fire_hot.rgb, fx_cut(0.5, f, soft));
		ALBEDO = mix(ALBEDO, col, fx_fire);
	}
	if (fx_dissolve > 0.0) {
		// Holes open where the noise is low; their edges burn white-hot.
		float d = n - fx_dissolve * 1.1 + 0.05;
		if (d < 0.0) {
			discard;
		}
		ALBEDO = mix(ALBEDO, vec3(1.0), 1.0 - smoothstep(0.0, 0.12, d));
	}
#endif
}
