shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_macro_noise : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float micro_scale = 0.95;
uniform float secondary_scale = 1.37;
uniform float macro_scale_a = 0.073;
uniform float macro_scale_b = 0.031;
uniform float normal_strength = 0.72;
uniform float ao_affect = 0.35;
uniform float fresnel_sheen = 0.045;

varying vec3 v_world_pos;

vec2 rotate2d(vec2 p, float c, float s) {
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

instance uniform float field_gain = 1.0;

void fragment() {
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);

	// Dual non-harmonic rotated UV sampling eliminates orthogonal square tiling.
	vec2 uv_a = v_world_pos.xz * micro_scale;
	const float cos37 = 0.79863551;
	const float sin37 = 0.60181502;
	vec2 uv_b = rotate2d(v_world_pos.xz, cos37, sin37) * (micro_scale * secondary_scale) + vec2(0.41, 0.73);

	float blend_noise = texture(tex_macro_noise, v_world_pos.xz * 0.19 + vec2(0.17, 0.53)).r;
	float w_b = smoothstep(0.28, 0.72, blend_noise);

	vec3 col_a = texture(tex_albedo, uv_a).rgb;
	vec3 col_b = texture(tex_albedo, uv_b).rgb;
	vec3 base_col = mix(col_a, col_b, w_b);

	vec3 n_a = texture(tex_normal, uv_a).rgb * 2.0 - 1.0;
	vec3 n_b = texture(tex_normal, uv_b).rgb * 2.0 - 1.0;
	// Counter-rotate Layer B normal back to world tangent alignment.
	n_b.xy = rotate2d(n_b.xy, cos37, -sin37);
	vec3 norm_map = normalize(mix(n_a, n_b, w_b)) * 0.5 + 0.5;

	float rough_micro = mix(texture(tex_roughness, uv_a).r, texture(tex_roughness, uv_b).r, w_b);
	float ao_val = mix(texture(tex_ao, uv_a).r, texture(tex_ao, uv_b).r, w_b);

	// Non-repeating macro nap/pile-direction patches across rooms and chunk seams.
	float m_a = texture(tex_macro_noise, v_world_pos.xz * macro_scale_a).r;
	float m_b = texture(tex_macro_noise, v_world_pos.xz * macro_scale_b + vec2(0.37, 0.61)).r;
	float macro = m_a * 0.6 + m_b * 0.4;

	float tone_shift = mix(0.89, 1.09, macro);
	vec3 warm_shift = mix(vec3(0.985, 0.99, 1.012), vec3(1.022, 1.0, 0.972), m_b);

	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float sheen = pow(1.0 - ndotv, 3.0) * fresnel_sheen * mix(0.75, 1.25, macro);

	ALBEDO = base_col * albedo_tint.rgb * tone_shift * warm_shift + vec3(sheen);
	NORMAL_MAP = norm_map;
	NORMAL_MAP_DEPTH = mix(normal_strength, 0.08, smoothstep(3.0, 16.0, cam_dist));
	ROUGHNESS = clamp(mix(rough_micro, 0.96, 0.40 * (1.0 - macro)), 0.90, 0.96);
	AO = ao_val;
	AO_LIGHT_AFFECT = ao_affect;
	ALBEDO *= field_gain;
}
