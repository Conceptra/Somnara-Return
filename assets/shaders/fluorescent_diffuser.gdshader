shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 panel_tint : source_color = vec4(1.0, 0.96, 0.85, 1.0);
uniform vec4 edge_tint : source_color = vec4(0.84, 0.86, 0.82, 1.0);
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool clay = false;
uniform float emission_strength = 2.4;
uniform float prism_density_x = 48.0;
uniform float prism_density_y = 24.0;
uniform float flicker_amount = 0.008;
uniform float flicker_seed = 0.0;
uniform bool is_lit = true;

void fragment() {
	vec3 tex_col = clay ? vec3(1.0) : texture(tex_albedo, UV).rgb;
	vec3 tex_norm = clay ? vec3(0.5, 0.5, 1.0) : texture(tex_normal, UV).rgb;
	float tex_rough = clay ? 0.38 : texture(tex_roughness, UV).r;

	float t1 = exp(-pow((UV.y - 0.31) / 0.115, 2.0));
	float t2 = exp(-pow((UV.y - 0.69) / 0.115, 2.0));
	float tubes = clamp(0.28 + 0.72 * (t1 + t2), 0.0, 1.0);

	float edge_x = 1.0 - 0.34 * pow(abs(UV.x - 0.5) * 2.0, 3.0);
	float edge_y = 1.0 - 0.30 * pow(abs(UV.y - 0.5) * 2.0, 2.4);
	float tube_mask = clamp(tubes * edge_x * edge_y, 0.18, 1.0);

	float gx = abs(sin(UV.x * prism_density_x * 3.14159265));
	float gy = abs(sin(UV.y * prism_density_y * 3.14159265));
	float prism = clay ? 1.0 : mix(0.92, 1.04, pow(gx * gy, 0.45));

	float f1 = sin(TIME * 37.0 + flicker_seed * 19.3) * 0.5 + 0.5;
	float f2 = sin(TIME * 11.7 + flicker_seed * 43.1) * 0.5 + 0.5;
	float ballast = 1.0 - flicker_amount * (0.4 + 0.6 * f1 * f2);

	vec3 lens_color = mix(edge_tint.rgb, panel_tint.rgb, tube_mask) * tex_col * prism;

	NORMAL_MAP = tex_norm;
	NORMAL_MAP_DEPTH = 0.75;
	ROUGHNESS = clamp(tex_rough, 0.20, 0.38);

	if (is_lit) {
		ALBEDO = lens_color;
		EMISSION = lens_color * emission_strength * (0.45 + 0.75 * tube_mask) * ballast;
	} else {
		ALBEDO = vec3(0.46, 0.45, 0.42) * prism;
		EMISSION = vec3(0.0);
	}
}
