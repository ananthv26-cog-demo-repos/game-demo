shader_type spatial;
#include "res://shaders/grass_steps.gdshaderinc"
uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_n : hint_normal;
uniform sampler2D meadow_arm;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_n : hint_normal;
uniform sampler2D sand_arm;
uniform sampler2D cover : repeat_disable;
uniform sampler2D concrete : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete_n : hint_normal;
uniform sampler2D concrete_arm;
varying vec3 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	SPECULAR = mix(.45, .18, smoothstep(-2., -1.28, p.y));
	vec2 st = p.xz / 3.4;
	vec2 dst_dx = dFdx(st);
	vec2 dst_dy = dFdy(st);
	float grain = texture(sand, st * 0.27).g;
	float distance_to_trail = abs(UV.x + 0.43*sin(p.z*.23)) + 1.8 * grain;
	// Broken sand at the trail margin; broader damp swaths under the rye.
	float grit = texture(sand, st * 1.73).r;
	distance_to_trail += clamp(grit - .22, -.17, .25);
	float drift = smoothstep(.10, .26, texture(sand, st * .057).g);
	grain *= mix(.55, 1.35, drift);
	float path = 1.0 - smoothstep(1.8, 2.55, distance_to_trail);
	vec3 mask = texture(cover, (p.xz + vec2(8192., 4096.)) / 9216.).rgb;
	if (mask.r > .44 && path < 0.5) discard;
	float beach = (1.0 - smoothstep(-0.3, 0.6, p.y + grain)) * (1.0 - smoothstep(-1310., -1290., p.z));
	float tide = textureGrad(meadow, st * .15, dst_dx * .15, dst_dy * .15).g;
	float west = smoothstep(1390., 1450., -p.z);
	beach = mix(beach, 1. - smoothstep(-.23, .72, p.y + .95*tide - grain), west);
	float amount = max(path, beach);
	vec2 turf = st * 0.68;
	vec2 dturf_dx = dst_dx * 0.68;
	vec2 dturf_dy = dst_dy * 0.68;
	vec3 field = textureGrad(meadow, turf, dturf_dx, dturf_dy).rgb * vec3(0.55, 0.86, 0.42);
	vec3 dirt = textureGrad(sand, st, dst_dx, dst_dy).rgb * mix(vec3(1.44, 1.21, 0.97), vec3(1.7, 1.5, 1.25), beach);
	ALBEDO = mix(field, dirt, amount) * (0.7 + grain * 1.3) * mix(0.35, 1., smoothstep(-2.1, -1.35, p.y));
	NORMAL_MAP = mix(textureGrad(meadow_n, turf, dturf_dx, dturf_dy).rgb, textureGrad(sand_n, st, dst_dx, dst_dy).rgb, amount);
	press_turf(p, 1. - amount, ALBEDO, NORMAL_MAP);
	vec3 arm = mix(textureGrad(meadow_arm, turf, dturf_dx, dturf_dy).rgb, textureGrad(sand_arm, st, dst_dx, dst_dy).rgb, amount);
	ROUGHNESS = arm.g * mix(0.28, 1., smoothstep(-2., -1.28, p.y));
	AO = arm.r;
	METALLIC = arm.b;
	// Blend back to the city's ground material along the inland perimeter.
	float edge = min(min(p.x + 6900., -6276. - p.x), min(p.z + 1624., -776. - p.z));
	if (edge < 60.) {
		float skin = smoothstep(0., 30. + 30.*tide, edge);
		vec2 tile = p.xz / 4.;
		vec3 base = mix(vec3(.23,.55,.22), vec3(.83,.79,.76), mask.g) * (1. - mask.b*.24);
		ALBEDO = mix(textureGrad(concrete, tile, dst_dx * .85, dst_dy * .85).rgb * base, ALBEDO, skin);
		NORMAL_MAP = mix(textureGrad(concrete_n, tile, dst_dx * .85, dst_dy * .85).rgb, NORMAL_MAP, skin);
		vec3 city = textureGrad(concrete_arm, tile, dst_dx * .85, dst_dy * .85).rgb;
		ROUGHNESS = mix(city.g, ROUGHNESS, skin);
		AO = mix(city.r, AO, skin);
		METALLIC = mix(city.b, METALLIC, skin);
	}
}
