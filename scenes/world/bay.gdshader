shader_type spatial;
uniform sampler2D albedo : source_color;
uniform sampler2D ripples : hint_normal;
uniform sampler2D arm;

void fragment() {
	vec2 drift = TIME * vec2(0.016, -0.009);
	vec2 uv = UV * 1120.0;
	vec3 pbr = texture(arm, uv + drift).rgb;
	ALBEDO = vec3(0.025, 0.26, 0.37) * texture(albedo, uv + drift).rgb;
	NORMAL_MAP = mix(texture(ripples, uv + drift).rgb, texture(ripples, uv * 0.37 - drift).rgb, 0.5);
	NORMAL_MAP_DEPTH = 0.42;
	ROUGHNESS = clamp(pbr.g * 0.17, 0.045, 0.21);
	METALLIC = pbr.b;
	SPECULAR = 0.32;
}
