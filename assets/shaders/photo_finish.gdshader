shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float grain_amount = 0.032;
uniform float vignette_amount = 0.34;
uniform float ca_strength = 0.0028;
uniform float contrast_boost = 0.08;
uniform vec2 motion_vel = vec2(0.0);
uniform bool effect_enabled = true;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 sample_ca(vec2 uv, vec2 ca_offset) {
	float r = texture(screen_texture, clamp(uv + ca_offset, vec2(0.001), vec2(0.999))).r;
	float g = texture(screen_texture, clamp(uv, vec2(0.001), vec2(0.999))).g;
	float b = texture(screen_texture, clamp(uv - ca_offset, vec2(0.001), vec2(0.999))).b;
	return vec3(r, g, b);
}

void fragment() {
	vec4 base = texture(screen_texture, SCREEN_UV);
	if (effect_enabled) {
		vec2 centered = SCREEN_UV - vec2(0.5);
		float r2 = dot(centered, centered);
		vec2 ca_offset = centered * ca_strength * (0.25 + 2.4 * r2);

		// Small 5-tap directional camera motion blur combined with radial chromatic aberration.
		vec2 blur_step = clamp(motion_vel, vec2(-0.011), vec2(0.011)) * 0.25;
		vec3 accum = sample_ca(SCREEN_UV, ca_offset) * 0.36;
		accum += sample_ca(SCREEN_UV + blur_step, ca_offset) * 0.20;
		accum += sample_ca(SCREEN_UV - blur_step, ca_offset) * 0.20;
		accum += sample_ca(SCREEN_UV + blur_step * 2.0, ca_offset) * 0.12;
		accum += sample_ca(SCREEN_UV - blur_step * 2.0, ca_offset) * 0.12;

		// Subtle photographic S-curve & optical vignette.
		vec3 graded = mix(accum, smoothstep(vec3(0.0), vec3(1.0), accum), contrast_boost);
		float vig = 1.0 - vignette_amount * smoothstep(0.05, 0.56, r2);
		graded *= vig;

		// Subtle animated low-light sensor noise (weighted slightly higher in dim areas).
		vec2 seed_uv = FRAGCOORD.xy + vec2(fract(TIME * 21.7) * 257.0, fract(TIME * 31.3) * 419.0);
		float n_luma = hash12(seed_uv) - 0.5;
		float n_chroma_r = hash12(seed_uv + vec2(13.7, 5.1)) - 0.5;
		float n_chroma_b = hash12(seed_uv + vec2(29.3, 19.9)) - 0.5;
		vec3 grain_vec = vec3(n_luma + 0.18 * n_chroma_r, n_luma, n_luma + 0.18 * n_chroma_b);
		float luma = dot(graded, vec3(0.299, 0.587, 0.114));
		float shadow_weight = mix(1.15, 0.45, smoothstep(0.05, 0.75, luma));

		base.rgb = clamp(graded + grain_vec * grain_amount * shadow_weight, 0.0, 1.0);
	}
	COLOR = base;
}
