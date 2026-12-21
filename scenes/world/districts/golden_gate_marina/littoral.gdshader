shader_type spatial;
uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_n : hint_normal;
uniform sampler2D meadow_arm;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_n : hint_normal;
uniform sampler2D sand_arm;
uniform sampler2D cover : repeat_disable;
varying vec3 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 st = p.xz / 3.4;
	vec2 dst_dx = dFdx(st);
	vec2 dst_dy = dFdy(st);
	float grain = texture(sand, st * 0.27).g;
	float distance_to_trail = abs(UV.x + 0.43*sin(p.z*.23)) + 1.8 * grain;
	float path = 1.0 - smoothstep(1.8, 2.55, distance_to_trail);
	if (texture(cover, (p.xz + vec2(8192., 4096.)) / 9216.).r > .44 && path < 0.5) discard;
	float beach = (1.0 - smoothstep(-0.3, 0.6, p.y + grain)) * (1.0 - smoothstep(-1310., -1290., p.z));
	float amount = max(path, beach);
	vec2 turf = st * 0.68;
	vec2 dturf_dx = dst_dx * 0.68;
	vec2 dturf_dy = dst_dy * 0.68;
	vec3 field = textureGrad(meadow, turf, dturf_dx, dturf_dy).rgb * vec3(0.55, 0.86, 0.42);
	vec3 dirt = textureGrad(sand, st, dst_dx, dst_dy).rgb * mix(vec3(1.44, 1.21, 0.97), vec3(1.7, 1.5, 1.25), beach);
	ALBEDO = mix(field, dirt, amount) * (0.7 + grain * 1.3) * mix(0.35, 1., smoothstep(-2.1, -1.35, p.y));
	NORMAL_MAP = mix(textureGrad(meadow_n, turf, dturf_dx, dturf_dy).rgb, textureGrad(sand_n, st, dst_dx, dst_dy).rgb, amount);
	vec3 arm = mix(textureGrad(meadow_arm, turf, dturf_dx, dturf_dy).rgb, textureGrad(sand_arm, st, dst_dx, dst_dy).rgb, amount);
	ROUGHNESS = arm.g * mix(0.28, 1., smoothstep(-2., -1.28, p.y));
	AO = arm.r;
	METALLIC = arm.b;
}
