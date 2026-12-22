shader_type spatial;

uniform sampler2D finish : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal;
uniform sampler2D metal_rough;
uniform bool vermilion;
varying vec3 paint;

void vertex() {
	paint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 base = texture(finish, UV).rgb;
	vec3 arm = texture(metal_rough, UV).rgb;
	// The hatch is vermilion; the other bodies are neutral metallics.
	// Preserve dark glazing, rubber, bright chrome and red lamp lenses.
	float body = vermilion
		? smoothstep(0.15, 0.4, base.r - base.g) * smoothstep(0.025, 0.075, base.g)
		: smoothstep(0.055, 0.18, min(base.g, base.r));
	float value = vermilion ? base.r / 0.8 : base.g / 0.46;
	ALBEDO = mix(base, paint * min(value, 1.25), body);
	NORMAL_MAP = texture(bump, UV).rgb;
	ROUGHNESS = mix(clamp(arm.g, 0.16, 0.94), 0.21 + 0.16 * arm.g, body);
	METALLIC = mix(arm.b, 0.38, body);
	CLEARCOAT = body * 0.7;
	CLEARCOAT_ROUGHNESS = 0.19;
}
