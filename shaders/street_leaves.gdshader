shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, world_vertex_coords;

#include "res://shaders/tree_wind.gdshaderinc"

uniform sampler2D leaf_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map : filter_linear_mipmap;
uniform float metallic_factor : hint_range(0.0, 1.0) = 0.0;
uniform bool conifer = false;

void vertex() {
	float height = VERTEX.y - MODEL_MATRIX[3].y;
	vec3 sway = branch_sway(VERTEX, height, TIME);
	float flutter = sin(dot(VERTEX, vec3(4.6, 2.3, 2.3)) - TIME * 5.4);
	// Street leaf stems are at U=0; the grove sprays grow from V=1.
	float tip = conifer ? 1.0 - UV.y : UV.x;
	VERTEX += sway + NORMAL * tip * flutter * (conifer ? 0.034 : 0.015);
	NORMAL = normalize(NORMAL + TANGENT * (0.2 * tip * flutter));
	float warmth = 0.5 + 0.5 * sin(MODEL_MATRIX[3].z * 2.9 + MODEL_MATRIX[3].x);
	COLOR.rgb *= conifer ? mix(vec3(0.34, 0.48, 0.45), vec3(0.61, 0.67, 0.47), warmth)
		: mix(vec3(0.94, 0.95, 0.82), vec3(1.9, 1.08, 0.48), warmth);
}

void fragment() {
	vec4 leaf = texture(leaf_map, UV);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.43;
	vec3 arm = texture(arm_map, UV).rgb;
	ALBEDO = leaf.rgb * COLOR.rgb;
	AO = arm.r;
	ROUGHNESS = arm.g;
	METALLIC = arm.b * metallic_factor;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.55;
	BACKLIGHT = ALBEDO * vec3(1.15, 0.85, 0.42) * (conifer ? 0.52 : 1.0);
}
