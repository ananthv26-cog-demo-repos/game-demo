shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

uniform sampler2D botany : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : filter_linear_mipmap, repeat_disable;
uniform sampler2D dielectric;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float breeze = sin(dot(world.xz, vec2(0.37, 0.24)) + TIME * 1.65);
	VERTEX.xz += vec2(0.012, 0.018) * VERTEX.y * VERTEX.y * breeze;
	// Instance data holds the cultivar colour, not a tint over the whole plant.
	if (UV.x > 0.5 && UV.y < 0.5) {
		COLOR.rgb *= INSTANCE_CUSTOM.rgb;
	}
}

void fragment() {
	vec4 petal = texture(botany, UV);
	ALPHA = petal.a;
	ALPHA_SCISSOR_THRESHOLD = 0.43;
	vec3 detail = texture(relief, UV).rgb;
	ALBEDO = petal.rgb * COLOR.rgb;
	NORMAL_MAP = vec3(detail.rg, 1.);
	ROUGHNESS = detail.b;
	METALLIC = texture(dielectric, UV).r;
	BACKLIGHT = ALBEDO * vec3(0.54, 0.67, 0.38);
}
