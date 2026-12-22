shader_type spatial;
#include "res://shaders/grass_steps.gdshaderinc"

uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_n : hint_normal;
uniform sampler2D meadow_arm;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_n : hint_normal;
uniform sampler2D sand_arm;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

// The two boulevard crossings flare to different widths. Follow the surveyed
// north curb rather than leaving a straight strip of ground behind the ramps.
float curb(float x) {
	if (x < 197.25) {
		return min(clamp(6.1 + (x - 6.0) * 0.41, 6.1, 14.1),
				clamp(7.1 + (190.75 - x) * 1.24, 7.1, 14.1));
	}
	if (x < 423.55) {
		return min(clamp(7.2 + (x - 203.75) * 0.39, 7.2, 14.3),
				clamp(7.3 + (417.05 - x) * 0.59, 7.3, 14.3));
	}
	return clamp(max(7.3 - (x - 423.55) * 0.29, 5.6 + (x - 432.5) * 0.54), 5.6, 12.0);
}

// UV in metres: along the Green from Fillmore, then north towards the bay.
void fragment() {
	float edge = min(UV.x - 6.0, 558.0 - UV.x);
	float setback = UV.y - curb(UV.x);
	// Leave the harbor access loop on the shared terrain, including both bends.
	float verge = min(edge, min(setback - 1.15, 77.0 - UV.y));
	float shore = min(edge, min(UV.y - 88.3, 110.0 - UV.y));
	float harbor = min(UV.x - 572.0, 710.0 - UV.x);
	harbor = min(harbor, min(19.0 - UV.y, UV.y + 17.0 + 1.07 * (UV.x - 572.0)));
	if (max(max(verge, shore), harbor) < 0.0) discard;
	vec2 st = UV / 3.4;
	float grain = texture(sand, st * 0.29).r;
	float cross_trail = min(abs(UV.x - 197.25), abs(UV.x - 423.55));
	// Both ramp landings feed a common gravel fan which narrows to the trail.
	float flare = 8.5 * (1.0 - smoothstep(11.0, 22.0, UV.y));
	float path = min(abs(UV.y - 21.5), abs(UV.y - 94.0));
	path = min(path, min(cross_trail - flare, abs(edge - 4.5)));
	path = min(path, length(UV - vec2(197.0, 98.0)) - 3.2);
	if (harbor >= 0.0) path = abs(UV.y - 10.5);
	float fleck = texture(sand, st * 2.3).r;
	float worn = 1.0 - smoothstep(1.16, 2.16, path + grain * 0.8 + fleck * 0.35);
	float trail = max(worn, smoothstep(98.5, 103.0, UV.y + grain));
	vec2 turf = st * 0.71;
	float mow = 0.95 + 0.05 * smoothstep(-0.1, 0.1, sin(UV.x * 0.69 + grain));
	vec3 grass = texture(meadow, turf).rgb * vec3(0.59, 0.88, 0.47) * mow;
	vec3 fines = texture(sand, st).rgb * vec3(1.53, 1.31, 1.05);
	if (verge >= 0.0) {
		float lip = 1.0 - smoothstep(1.5, 2.8, setback + grain + fleck);
		trail = max(trail, lip);
		fines *= mix(vec3(1.0), vec3(0.82, 0.83, 0.87), lip);
	}
	ALBEDO = mix(grass, fines, trail) * (0.68 + 1.4 * grain);
	NORMAL_MAP = mix(texture(meadow_n, turf).rgb, texture(sand_n, st).rgb, trail);
	press_turf(world, 1. - trail, ALBEDO, NORMAL_MAP);
	vec3 arm = mix(texture(meadow_arm, turf).rgb, texture(sand_arm, st).rgb, trail);
	AO = arm.r;
	ROUGHNESS = arm.g;
	METALLIC = arm.b;
}
