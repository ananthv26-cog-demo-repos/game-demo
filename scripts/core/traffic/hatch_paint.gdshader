shader_type spatial;
render_mode cull_disabled;

uniform sampler2D body : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normals : hint_normal, filter_linear_mipmap;
uniform sampler2D orm : filter_linear_mipmap;
uniform vec3 paint : source_color;

void fragment() {
	vec3 base = texture(body, UV).rgb;
	// The hatchback shares one atlas for vermilion paint, trim and glass.
	float panel = smoothstep(0.08, 0.35, base.r - max(base.g, base.b));
	ALBEDO = mix(base, paint * base.r, panel);
	NORMAL_MAP = texture(normals, UV).rgb;
	vec3 packed_map = texture(orm, UV).rgb;
	ROUGHNESS = mix(packed_map.g, clamp(packed_map.g * 0.78, 0.19, 0.39), panel);
	METALLIC = mix(packed_map.b, 0.51, panel);
	CLEARCOAT = panel;
	CLEARCOAT_ROUGHNESS = 0.13;
}
