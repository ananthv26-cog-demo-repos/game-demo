shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/grass_steps.gdshaderinc"

uniform sampler2D leaves : source_color, repeat_disable;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;

void vertex() {
	VERTEX = bend_grass(VERTEX, MODEL_MATRIX, .24);
}

void fragment() {
	vec4 leaf = texture(leaves, UV);
	ALBEDO = leaf.rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.43;
	// Both sides of the thin fronds collect light from above.
	vec3 up = VIEW_MATRIX[1].xyz;
	NORMAL = normalize(mix(faceforward(NORMAL, -up, NORMAL), up, 0.32));
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.58;
	vec3 surface = texture(arm, UV).rgb;
	AO = surface.r;
	ROUGHNESS = surface.g;
	METALLIC = surface.b;
	SPECULAR = 0.2;
}
