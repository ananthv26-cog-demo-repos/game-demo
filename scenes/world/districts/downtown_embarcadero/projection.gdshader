shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform sampler2D poster : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D emboss : hint_normal;
uniform sampler2D arm;

void fragment() {
	vec4 image = texture(poster, UV);
	vec3 pbr = texture(arm, UV).rgb;
	float scan = 0.5 + 0.5 * cos(TAU * (UV.y * 88.0 + TIME * 0.65));
	float sweep = smoothstep(0.90, 1.0, fract(UV.y - TIME * 0.17));
	NORMAL_MAP = texture(emboss, UV).rgb;
	NORMAL_MAP_DEPTH = 0.13;
	ROUGHNESS = pbr.g * 0.45;
	METALLIC = pbr.b;
	ALBEDO = image.rgb;
	EMISSION = image.rgb * (1.35 + scan * 0.28 + sweep * 0.75);
	ALPHA = image.a * (0.74 + 0.16 * scan);
}
