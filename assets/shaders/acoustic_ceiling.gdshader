shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float tile_size = 0.6;
uniform float texture_span_tiles = 4.0;
uniform float normal_strength = 0.55;
uniform float ao_affect = 0.25;

varying vec3 v_world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float world_repeat = tile_size * texture_span_tiles;
	vec2 uv_world = v_world_pos.xz / world_repeat;
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);

	vec3 base_col = texture(tex_albedo, uv_world).rgb;
	vec3 norm_map = texture(tex_normal, uv_world).rgb;
	float rough_tex = texture(tex_roughness, uv_world).r;
	float ao_val = texture(tex_ao, uv_world).r;

	// Analytical thin flat T-bar detection matching 0.6m acoustic tile grid.
	vec2 tile_uv = fract(v_world_pos.xz / tile_size);
	vec2 edge_dist = min(tile_uv, 1.0 - tile_uv);
	float tbar_mask = 1.0 - smoothstep(0.012, 0.020, min(edge_dist.x, edge_dist.y));

	// Deterministic per-tile subtle age/tone variation + occasional replacement tile.
	vec2 tile_id = floor(v_world_pos.xz / tile_size);
	float h_tone = hash12(tile_id);
	float h_replace = hash12(tile_id + vec2(17.3, 41.9));
	float tile_shift = mix(0.955, 1.035, h_tone);
	if (h_replace > 0.945) {
		tile_shift *= 0.91;
	} else if (h_replace < 0.045) {
		tile_shift *= 1.045;
	}
	vec3 tile_warmth = mix(vec3(0.99, 0.995, 1.005), vec3(1.015, 1.0, 0.98), h_tone);

	float tone_mul = mix(tile_shift, 1.0, tbar_mask);
	vec3 warmth_mul = mix(tile_warmth, vec3(1.0), tbar_mask);

	ALBEDO = base_col * albedo_tint.rgb * tone_mul * warmth_mul;
	NORMAL_MAP = norm_map;
	NORMAL_MAP_DEPTH = mix(normal_strength, 0.10, smoothstep(5.0, 20.0, cam_dist));
	ROUGHNESS = mix(clamp(rough_tex, 0.88, 0.95), 0.58, tbar_mask);
	METALLIC = mix(0.0, 0.18, tbar_mask);
	AO = ao_val;
	AO_LIGHT_AFFECT = ao_affect;
}
