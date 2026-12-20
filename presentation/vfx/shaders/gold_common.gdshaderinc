// Shared stylized metallic gold shading (used by gold.gdshader for story coins
// and other gold objects, and by toon.gdshader for the dragon generals' gold
// regalia). Works identically on Forward+ and Compatibility (WebGL 2): no
// cubemap dependency, plain uniforms only, respects toon_sun_scale.

// 3-stop metallic gold ramp: deep warm bronze shadow -> broad rich 24k gold
// midtone -> tight pale champagne highlight peak (never washes out to flat cream).
vec3 gold_ramp(vec3 base_col, vec3 shadow_col, vec3 highlight_col, float t) {
	float x = clamp(t, 0.0, 1.0);
	vec3 lo = mix(shadow_col, base_col, smoothstep(0.0, 0.46, x));
	return mix(lo, highlight_col, smoothstep(0.74, 1.0, x));
}

// Synthetic metallic environment reflection + grazing Fresnel sheen (called in fragment()).
// Built from world reflection elevation (deep bronze horizon trough + crisp upper
// horizon gleam + warm ground bounce), tight studio key/fill reflections in view
// space, and a sleek local diagonal luster band so flat low-poly plates and coin
// faces gleam like polished metal instead of washing out uniformly.
vec3 gold_env(
		vec3 base_col,
		vec3 shadow_col,
		vec3 highlight_col,
		vec3 n_view,
		vec3 v_view,
		mat4 inv_view,
		vec3 local_pos,
		float fresnel_strength,
		float fresnel_power,
		float sheen_band_strength) {
	vec3 r_view = reflect(-v_view, n_view);
	vec3 r_world = normalize((inv_view * vec4(r_view, 0.0)).xyz);
	float ry = r_world.y;

	// World-space metallic reflection: deep bronze trough just below the horizon,
	// lustrous gold sky above, crisp horizon gleam ribbon, warm bronze ground bounce.
	float sky = smoothstep(0.04, 0.65, ry);
	float hg = (ry - 0.28) * 8.5;
	float horizon_gleam = exp(-(hg * hg)) * 0.36;
	float tr = (ry + 0.08) * 6.5;
	float trough = exp(-(tr * tr));
	float ground = smoothstep(0.08, 0.55, -ry) * 0.26;
	float env_t = clamp(0.20 + sky * 0.42 + horizon_gleam + ground - trough * 0.20, 0.0, 1.0);

	// Tight view-space studio key and opposing fill reflections.
	vec3 r_vn = normalize(r_view);
	float studio = pow(max(dot(r_vn, normalize(vec3(0.42, 0.72, 0.55))), 0.0), 18.0);
	float studio_crisp = smoothstep(0.45, 0.80, studio);
	float fill_gleam = pow(max(dot(r_vn, normalize(vec3(-0.62, 0.22, 0.75))), 0.0), 12.0) * 0.28;
	env_t = clamp(env_t + studio * 0.32 + studio_crisp * 0.26 + fill_gleam, 0.0, 1.0);

	// Sleek diagonal polished-metal luster sweep across flat faces (coins, armour bosses).
	float diag = dot(local_pos, vec3(0.65, 0.72, 0.24));
	float wave = sin(diag * 13.5 + r_vn.x * 2.8 + r_vn.y * 1.4);
	float band = pow(0.5 + 0.5 * wave, 4.0);
	env_t = clamp(env_t + (band - 0.25) * sheen_band_strength, 0.0, 1.0);

	float ndv = clamp(dot(n_view, v_view), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, fresnel_power);
	vec3 col = gold_ramp(base_col, shadow_col, highlight_col, env_t);
	return mix(col, highlight_col, fresnel * fresnel_strength);
}

// Direct light metallic contribution (added to SPECULAR_LIGHT in light(), leaving DIFFUSE_LIGHT
// untouched for gold so shadowed gold shifts to deep warm bronze instead of muddy darkened yellow).
vec3 gold_light(
		vec3 base_col,
		vec3 shadow_col,
		vec3 highlight_col,
		vec3 n_view,
		vec3 v_view,
		vec3 l_view,
		vec3 light_col,
		float attenuation,
		bool is_directional,
		float sun_scale,
		float threshold,
		float softness,
		float shade_floor,
		float direct_strength,
		float sheen_strength,
		float sheen_power,
		float spec_strength,
		float spec_power) {
	float ndl = dot(n_view, l_view);
	float lit = smoothstep(threshold - softness, threshold + softness, ndl);
	float shadow = is_directional ? step(0.5, attenuation) : attenuation;
	vec3 energy = light_col / PI * (is_directional ? sun_scale : 1.0);

	// 1. Warm bronze shadow -> lustrous gold lit surface.
	float lit_s = lit * shadow;
	vec3 base_lit = is_directional
			? mix(shadow_col * shade_floor, base_col, lit_s) * direct_strength
			: base_col * lit_s * direct_strength;

	// 2. Broad metallic sheen + crisp stylized white-gold specular glint.
	vec3 hv = l_view + v_view;
	float hv_len = length(hv);
	vec3 h_view = hv_len > 1e-4 ? hv / hv_len : n_view;
	float ndh = max(dot(n_view, h_view), 0.0);
	float facing = smoothstep(-0.10, 0.16, ndl) * shadow;
	float ndv = clamp(dot(n_view, v_view), 0.0, 1.0);
	float fresnel_boost = 1.0 + pow(1.0 - ndv, 3.0) * 0.5;

	float sheen = pow(ndh, sheen_power) * facing;
	vec3 sheen_col = mix(base_col, highlight_col, 0.55) * sheen * sheen_strength;

	float raw_spec = pow(ndh, spec_power);
	float crisp_spec = mix(raw_spec, smoothstep(0.32, 0.70, raw_spec), 0.55) * facing;
	vec3 spec_col = highlight_col * crisp_spec * spec_strength * fresnel_boost;

	return (base_lit + sheen_col + spec_col) * energy;
}
