shader_type spatial;
render_mode world_vertex_coords;

#include "res://shaders/tree_wind.gdshaderinc"

uniform sampler2D bark_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map : filter_linear_mipmap;

void vertex() {
	float height = VERTEX.y - MODEL_MATRIX[3].y;
	VERTEX += branch_sway(VERTEX, height, TIME);
	float damp = 1.0 - smoothstep(0.0, 0.58, height);
	COLOR.rgb *= mix(vec3(1.0), vec3(0.53, 0.63, 0.46), damp);
}

void fragment() {
	vec3 arm = texture(arm_map, UV).rgb;
	ALBEDO = texture(bark_map, UV).rgb * COLOR.rgb;
	AO = arm.r;
	ROUGHNESS = arm.g;
	METALLIC = 0.0;
	NORMAL_MAP = texture(normal_map, UV).rgb;
}
