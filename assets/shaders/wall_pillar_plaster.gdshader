shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_roughness : filter_linear_mipmap_anisotropic;
uniform sampler2D tex_ao : filter_linear_mipmap_anisotropic;

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float uv_scale = 0.65;
uniform float normal_strength = 0.35;
uniform float ao_strength = 0.25;
uniform float roughness_mult = 1.0;
uniform float subtle_variation = 0.04;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash31(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x + p.y) * p.z);
}

float smooth3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	return mix(
		mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
		mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y),
		u.z
	);
}

vec3 triplanar_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(6.0));
	return w / max(w.x + w.y + w.z, 0.0001);
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 w = triplanar_weights(n);

	vec2 uv_x = v_world_pos.zy * uv_scale;
	vec2 uv_y = v_world_pos.xz * uv_scale;
	vec2 uv_z = v_world_pos.xy * uv_scale;

	vec3 tex_alb =
		texture(tex_albedo, uv_x).rgb * w.x +
		texture(tex_albedo, uv_y).rgb * w.y +
		texture(tex_albedo, uv_z).rgb * w.z;

	float tex_rgh =
		texture(tex_roughness, uv_x).r * w.x +
		texture(tex_roughness, uv_y).r * w.y +
		texture(tex_roughness, uv_z).r * w.z;

	float tex_ao_val =
		texture(tex_ao, uv_x).r * w.x +
		texture(tex_ao, uv_y).r * w.y +
		texture(tex_ao, uv_z).r * w.z;

	vec3 blended_nrm = normalize(
		(texture(tex_normal, uv_x).xyz * 2.0 - 1.0) * w.x +
		(texture(tex_normal, uv_y).xyz * 2.0 - 1.0) * w.y +
		(texture(tex_normal, uv_z).xyz * 2.0 - 1.0) * w.z
	);

	// Quintic 3D smooth noise removes grid/stripe artifacts while keeping subtle organic depth
	float cloud = smooth3d(v_world_pos * 0.22);
	float tone_mod = mix(1.0 - subtle_variation, 1.0 + subtle_variation, cloud);

	ALBEDO = tex_alb * albedo_tint.rgb * tone_mod;
	AO = mix(1.0, tex_ao_val, ao_strength);
	AO_LIGHT_AFFECT = 0.20;
	ROUGHNESS = clamp(tex_rgh * roughness_mult, 0.80, 0.98);
	METALLIC = 0.0;
	NORMAL_MAP = blended_nrm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength;
}