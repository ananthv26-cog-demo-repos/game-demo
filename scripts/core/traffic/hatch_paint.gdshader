shader_type spatial;
render_mode cull_disabled;

uniform sampler2D body : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normals : hint_normal, filter_linear_mipmap;
uniform sampler2D orm : filter_linear_mipmap;
uniform vec3 paint : source_color;

varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	vec3 base = texture(body, UV).rgb;
	// The hatchback shares one atlas for vermilion paint, trim and glass.
	float panel = smoothstep(0.08, 0.35, base.r - max(base.g, base.b));
	float glass = smoothstep(0.97, 1.09, height) * smoothstep(0.009, 0.035, base.b - base.r);
	ALBEDO = mix(mix(base, paint * base.r, panel), base * vec3(0.66, 0.91, 1.1), glass);
	NORMAL_MAP = mix(texture(normals, UV).rgb, vec3(0.5, 0.5, 1.0), glass * 0.8);
	vec3 packed_map = texture(orm, UV).rgb;
	ROUGHNESS = mix(packed_map.g, clamp(packed_map.g * 0.78, 0.19, 0.39), panel);
	METALLIC = mix(packed_map.b, 0.51, panel);
	ROUGHNESS = mix(ROUGHNESS, 0.086, glass);
	METALLIC = mix(METALLIC, 0.21, glass);
	CLEARCOAT = max(panel, glass);
	CLEARCOAT_ROUGHNESS = mix(0.13, 0.065, glass);
}
