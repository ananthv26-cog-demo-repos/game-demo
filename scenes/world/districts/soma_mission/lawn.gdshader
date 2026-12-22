shader_type spatial;
#include "res://shaders/grass_steps.gdshaderinc"
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_n : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_arm : filter_linear_mipmap;
uniform sampler2D paving_n : hint_normal;
uniform sampler2D paving : source_color;
uniform sampler2D arm;

void fragment() {
	vec2 uv = UV / 4.0;
	float path = min(abs(UV.x-sin(UV.y*0.025)*19.0),abs(UV.y+UV.x*0.6));
	// Shorter cut than the coast, with worn margins along the footpaths.
	vec2 turf = UV / 3.2;
	vec3 grass = texture(meadow, turf).rgb;
	float verge = path + .38 * (grass.g - .24);
	float lawn = smoothstep(1.7, 2.1, verge);
	float lush = smoothstep(1.95, 3.6, verge) * (.56 + texture(meadow, UV / 21.).g);
	vec3 soil = grass * mix(vec3(.91, .8, .49), vec3(.32, .78, .43), lush);
	vec3 finish = mix(texture(arm, uv).rgb, texture(meadow_arm, turf).rgb, lawn);
	ALBEDO = mix(texture(paving, uv).rgb * vec3(1.24, 1.07, .78), soil, lawn);
	NORMAL_MAP = mix(texture(paving_n, uv).rgb, texture(meadow_n, turf).rgb, lawn);
	press_turf(world, lawn, ALBEDO, NORMAL_MAP);
	NORMAL_MAP_DEPTH = .47 + .4 * lawn;
	AO = finish.r;
	SPECULAR = mix(.32, .18, lawn);
	METALLIC = finish.b;
	ROUGHNESS = finish.g;
}
