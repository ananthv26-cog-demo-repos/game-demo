shader_type spatial;
render_mode depth_draw_never;
uniform sampler2D reflection : filter_linear, repeat_disable;
uniform float strength;
uniform sampler2D bed : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D ripple : hint_normal;
uniform sampler2D albedo : source_color;
uniform sampler2D arm;

void fragment() {
	vec2 drift = TIME * vec2(0.009, 0.013);
	vec2 st = UV * 0.095;
	vec3 waves = mix(texture(ripple, st + drift).rgb, texture(ripple, st * 1.7 - drift).rgb, 0.45);
	vec3 pbr = texture(arm, st).rgb;
	vec2 bend = (waves.xy - 0.5) * vec2(0.033, 0.065);
	float fresnel = pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 3.0);
	vec3 mirror = texture(reflection, vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + bend).rgb;
	vec3 shallow = texture(bed, SCREEN_UV - bend * 0.32).rgb;
	ALBEDO = texture(albedo, st).rgb * vec3(0.78, 0.89, 0.62);
	EMISSION = mix(shallow * vec3(0.33, 0.54, 0.48), mirror * vec3(0.76, 0.91, 0.95), strength * (0.17 + 0.76 * fresnel));
	NORMAL_MAP = waves;
	NORMAL_MAP_DEPTH = 0.24;
	ROUGHNESS = clamp(pbr.g * 0.43, 0.18, 0.34);
	METALLIC = pbr.b;
	SPECULAR = 0.14;
	ALPHA = 1.0;
}
