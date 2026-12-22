shader_type spatial;

uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_normal : hint_normal;
uniform sampler2D asphalt_arm;
uniform sampler2D concrete : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete_normal : hint_normal;
uniform sampler2D concrete_arm;
varying vec2 xz;

void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 tile = xz / 3.8;
	float d = abs(UV.x);
	float aa = clamp(fwidth(d), 0.015, 0.45);
	float junction = smoothstep(8., 9., distance(xz, vec2(-6510., -1268.)));
	float walk = smoothstep(5.9-aa, 5.9+aa, d) * junction;
	vec3 paving = texture(concrete, tile).rgb;
	float joint = min(abs(fract(UV.y / 1.8) - 0.5) * 1.8, abs(d - 6.22));
	paving *= mix(0.55, 1., smoothstep(0., 0.022 + aa, joint));
	vec3 grain = texture(asphalt, tile).rgb;
	vec3 road = grain * (0.68 - 0.16 * (1. - smoothstep(0., 0.45, abs(abs(d - 1.85) - 0.86))));
	float center = 1. - smoothstep(0.042, 0.066+aa, abs(d - 0.12));
	float edge = 1. - smoothstep(0.045, 0.065+aa, abs(d - 3.55));
	float paint = (0.6 + grain.g * 1.7) * junction * (1. - smoothstep(0.04, 0.32, aa));
	road = mix(road, vec3(0.78, 0.48, 0.055), center * paint);
	road = mix(road, vec3(0.82, 0.8, 0.71), edge * paint);
	ALBEDO = mix(road, paving, walk);
	NORMAL_MAP = mix(texture(asphalt_normal, tile).rgb, texture(concrete_normal, tile).rgb, walk);
	vec3 arm = mix(texture(asphalt_arm, tile).rgb, texture(concrete_arm, tile).rgb, walk);
	AO = arm.r;
	ROUGHNESS = arm.g;
	METALLIC = arm.b;
}
