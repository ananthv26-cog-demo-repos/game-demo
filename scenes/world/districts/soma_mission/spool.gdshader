shader_type spatial;

#include "res://shaders/city_windows.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D rough;
uniform sampler2D metal;

instance uniform bool hung_cloth = false;
uniform float night = 1.0;
varying float seed;
varying vec3 pos;

void vertex() {
	pos = VERTEX;
	if (hung_cloth) {
		float line = -0.87 * (1.0 - pos.x * pos.x * 0.04) + 0.1 + pos.x * 0.02;
		float loose = clamp(line - pos.y, 0.0, 1.0);
		VERTEX.z += loose * (0.16 * sin(TIME * 1.6 + pos.x) + 0.045 * sin(pos.x * 19.0 + TIME));
	}
	seed = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.237, 0.298, 0.731)));
}

// Blender vertex alpha encodes neon tubing, occupied windows, then painted steel.
void fragment() {
	float pane = 1.0 - step(0.8, COLOR.a);
	float neon = 1.0 - step(0.25, COLOR.a);
	vec3 wear = texture(paint, UV).rgb;
	ALBEDO = COLOR.rgb * (0.36 + 1.1 * wear);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = mix(0.45, 0.025, pane);
	METALLIC = texture(metal, UV).r * 0.36;
	ROUGHNESS = mix(texture(rough, UV).r, 0.18, pane);
	float blinds = smoothstep(0.66, 0.92, fract(pos.y * 12.0 + seed)) * step(pos.y, 2.4 * seed);
	float shade = smoothstep(0.6, 2.3, pos.y) * 0.46 + 0.54;
	float lit = mix(0.12, 1.0, smoothstep(0.38, 0.52, night + seed * 0.4));
	float window = shade * (1.0 - 0.35 * blinds) * lit * (0.55 + 0.58 * seed);
	EMISSION = COLOR.rgb * (pane * window + neon * 3.4) * (0.84 + wear * 0.25);
	if (pane > neon && length(VERTEX) < 104.0) {
		vec2 eye = vec2(dot(TANGENT, VIEW), dot(BINORMAL, VIEW));
		EMISSION += street_glint(eye, abs(dot(NORMAL, VIEW)), length(VERTEX), night)
			* (1.0 - smoothstep(60.0, 104.0, length(VERTEX)));
	}
	EMISSION += ALBEDO * vec3(0.17,0.22,0.3) * (0.6 + 0.4 * NORMAL.y);
}
