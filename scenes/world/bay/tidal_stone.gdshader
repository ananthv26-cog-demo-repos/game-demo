shader_type spatial;

uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm : filter_linear_mipmap_anisotropic;
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
uniform float sea_level = -2.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 maps = texture(arm, UV).rgb;
	float height = world.y - sea_level;
	float wet = 1.0 - smoothstep(0.08, 0.31, height + 0.12 * (maps.r - 0.5));
	float below = smoothstep(0.0, 0.18, -height);
	// Project crossing wave crests onto the stones, not the surface.
	float a = texture(ripples, world.xz / 7.8 - TIME * vec2(0.036, 0.012)).b;
	float b = texture(ripples, world.zx / 3.4 + TIME * vec2(-0.039, 0.022)).b;
	float caustic = below * smoothstep(0.37, 1.5, a + b) * exp(min(height, 0.0));
	ALBEDO = texture(albedo, UV).rgb * (1.0 - 0.32 * wet + 0.36 * below + caustic);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	AO = maps.r;
	ROUGHNESS = maps.g * mix(1.0, 0.38, wet - below);
	METALLIC = maps.b;
}
