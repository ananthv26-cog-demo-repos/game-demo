shader_type spatial;

uniform sampler2D base : source_color, filter_linear_mipmap;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap;
uniform sampler2D orm : filter_linear_mipmap;
uniform vec3 jacket : source_color;
uniform float complexion;

void fragment() {
	vec3 c = texture(base, UV).rgb;
	// Bind-pose masks stay on the same garment as the rig moves.
	float skin = (1.0 - COLOR.r) * smoothstep(0.01, 0.08, c.r - c.g);
	float shell = COLOR.r * smoothstep(0.0, 0.014, c.g - c.b);
	vec3 dyed = mix(c * mix(1.0, complexion, skin), jacket * c.g * 1.9, shell);
	dyed *= mix(vec3(1.0), vec3(0.5) + jacket.bgr * 1.8, COLOR.b);
	ALBEDO = dyed * mix(vec3(1.0), vec3(0.45) + jacket * 1.5, COLOR.g);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	vec3 pbr = texture(orm, UV).rgb;
	ROUGHNESS = pbr.g;
	METALLIC = pbr.b;
}
