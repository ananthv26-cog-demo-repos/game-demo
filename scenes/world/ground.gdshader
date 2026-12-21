shader_type spatial;

uniform sampler2D cover : filter_linear_mipmap, repeat_disable;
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
	vec3 mask = texture(cover, (xz + vec2(8192.0, 4096.0)) / 9216.0).rgb;
	float road = smoothstep(0.36, 0.64, mask.r);
	vec2 tile = xz / 4.0;
	vec3 base = texture(concrete, tile).rgb;
	float waterfront = 1.0 - smoothstep(240.0, 460.0, length(xz));
	vec3 tint = mix(vec3(0.23, 0.55, 0.22), vec3(0.83, 0.79, 0.76), max(mask.g, waterfront));
	tint *= 1.0 - mask.b * 0.24;
	ALBEDO = mix(base * tint, texture(asphalt, tile).rgb * 0.62, road);
	NORMAL_MAP = mix(texture(concrete_normal, tile).rgb, texture(asphalt_normal, tile).rgb, road);
	vec3 arm = mix(texture(concrete_arm, tile).rgb, texture(asphalt_arm, tile).rgb, road);
	AO = arm.r;
	ROUGHNESS = max(0.12, arm.g * (1.0 - 0.66 * road));
	METALLIC = arm.b;
}
