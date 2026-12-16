shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// A single view-space clay capture modulates the room's own lighting.
// A small ambient contribution keeps silhouettes readable in unlit bays.
uniform sampler2D matcap : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color;
varying vec3 position_world;

void vertex() {
	position_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

instance uniform float field_gain = 1.0;

void fragment() {
	// Correct for perspective so flat faces stay even across the screen.
	vec3 n = normalize(NORMAL);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), VIEW));
	vec3 up = cross(VIEW, right);
	vec2 uv = vec2(dot(right, n), -dot(up, n)) * 0.495 + 0.5;
	float capture = texture(matcap, uv).r;
	vec2 paper_uv = vec2(position_world.x + 0.61 * position_world.y,
		position_world.z + 0.79 * position_world.y);
	float tooth = texture(grain, paper_uv * 1.5).r - 0.5;
	ALBEDO = tint * (0.62 + 0.50 * capture + 0.046 * tooth);
	ROUGHNESS = 1.0;
	EMISSION = tint * (0.009 + 0.036 * capture);
	ALBEDO *= field_gain;
}
