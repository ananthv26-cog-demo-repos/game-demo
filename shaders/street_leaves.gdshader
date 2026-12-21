shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

uniform sampler2D leaf_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map : filter_linear_mipmap;
uniform float metallic_factor : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(dot(world.xz, vec2(0.37, 0.24)) + 1.65 * TIME);
	float flutter = sin(dot(world, vec3(2.4, 1.1, 1.5)) + TIME * 4.3);
	VERTEX.xz += vec2(0.006, 0.013) * UV.x * (gust + 0.45 * flutter);
	float warmth = 0.5 + 0.5 * sin(MODEL_MATRIX[3].z * 2.9 + MODEL_MATRIX[3].x);
	COLOR.rgb *= mix(vec3(0.94, 0.95, 0.82), vec3(1.9, 1.08, 0.48), warmth);
}

void fragment() {
	vec4 leaf = texture(leaf_map, UV);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.43;
	vec3 arm = texture(arm_map, UV).rgb;
	ALBEDO = leaf.rgb * COLOR.rgb;
	ROUGHNESS = arm.g;
	METALLIC = arm.b * metallic_factor;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.55;
	BACKLIGHT = ALBEDO * vec3(1.15, 0.85, 0.42);
}
