shader_type spatial;

uniform sampler2D print_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform sampler2D rough : filter_linear_mipmap;
uniform sampler2D dielectric;
uniform float night : hint_range(0.0, 1.0);

void fragment() {
	vec2 grain = UV * vec2(4.0, 1.25);
	vec3 ink = texture(print_map, UV).rgb;
	float tooth = texture(rough, grain).r;
	ALBEDO = ink * (0.81 + 0.14 * tooth);
	NORMAL_MAP = texture(relief, grain).rgb;
	NORMAL_MAP_DEPTH = 0.12;
	ROUGHNESS = 0.43 + 0.48 * tooth;
	METALLIC = texture(dielectric, UV).r;
	// Overlapping pools widen away from the three lamps under the apron.
	float across = cos(6.0 * PI * (UV.x - 0.5));
	float wash = 0.72 + UV.y * UV.y * (0.44 + 0.32 * across);
	EMISSION = ink * (0.19 + night * wash * vec3(1.0, 0.93, 0.84));
}
