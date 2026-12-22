shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/grass_steps.gdshaderinc"

uniform sampler2D blades : source_color, repeat_disable;
uniform sampler2D blade_normal : hint_normal;
uniform sampler2D arm;
uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic;

varying vec2 turf;

void vertex() {
	// Pull the five card feet inward, keeping the spread of the seed heads.
	VERTEX.xz *= mix(1.0, 0.45, UV.y);
	turf = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / 5.0;
	VERTEX = bend_grass(VERTEX, MODEL_MATRIX, .36);
}

void fragment() {
	vec4 blade = texture(blades, UV);
	float root = smoothstep(0.48, 0.94, UV.y);
	// The atlas is solid at the bottom. Open gaps along the darker stems.
	float edge = smoothstep(0.25, 0.5, abs(UV.x - 0.5));
	float stems = smoothstep(0.025, 0.16, blade.g) * (1.0 - edge);
	ALPHA = blade.a * mix(1.0, stems, root);
	ALPHA_SCISSOR_THRESHOLD = 0.43;

	vec3 field = texture(meadow, turf).rgb * vec3(0.55, 0.86, 0.42);
	vec3 straw = blade.rgb * (vec3(0.18, 0.29, 0.13) + blade.rgb);
	ALBEDO = mix(straw, field * 0.72, root * 0.8);
	// Both faces belong to the same upward-facing tuft, not opposing walls.
	vec3 up = VIEW_MATRIX[1].xyz;
	NORMAL = normalize(mix(faceforward(NORMAL, -up, NORMAL), up, 0.22 + 0.7 * root));
	NORMAL_MAP = texture(blade_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 0.35;
	vec3 maps = texture(arm, UV).rgb;
	AO = maps.r;
	ROUGHNESS = maps.g;
	METALLIC = maps.b;
	SPECULAR = 0.2;
}
