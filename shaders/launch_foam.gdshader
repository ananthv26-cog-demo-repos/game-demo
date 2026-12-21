shader_type spatial;
render_mode blend_mix, depth_draw_never;

uniform sampler2D foam : source_color, repeat_enable;
uniform sampler2D bump : hint_normal, repeat_enable;
uniform sampler2D arm : repeat_enable;

void fragment() {
	vec2 uv = UV * 0.65 + vec2(0.0, TIME * 0.14);
	float froth = texture(foam, uv).r;
	vec3 orm = texture(arm, uv).rgb;
	NORMAL_MAP = texture(bump, uv).rgb;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	ALBEDO = vec3(0.68, 0.92, 1.0) * (0.7 + froth);
	EMISSION = ALBEDO * 0.58;
	float falloff = 1.0 - smoothstep(0.05, 0.49, length(UV - 0.5));
	ALPHA = COLOR.a * falloff * clamp(froth * 2.0, 0.04, 0.7);
}
