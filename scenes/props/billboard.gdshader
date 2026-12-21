shader_type spatial;

uniform sampler2D print_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform sampler2D rough : filter_linear_mipmap;
uniform sampler2D dielectric;
uniform float night : hint_range(0.0, 1.0);
uniform bool screen = false;

void fragment() {
	vec2 grain = UV * vec2(4.0, 1.25);
	vec3 ink = texture(print_map, UV).rgb;
	float tooth = texture(rough, grain).r;
	NORMAL_MAP = texture(relief, grain).rgb;
	METALLIC = texture(dielectric, UV).r;
	if (screen) {
		// Resolve the dark gasket between LED modules only at close range.
		vec2 tiles = UV * vec2(14.0, 4.0);
		vec2 edge = abs(fract(tiles) - 0.5);
		vec2 footprint = max(fwidth(tiles), vec2(0.001));
		vec2 seam = smoothstep(0.495 - footprint, 0.495 + footprint, edge)
			* min(vec2(1.0), 0.01 / footprint);
		ALBEDO = ink * 0.08;
		NORMAL_MAP_DEPTH = 0.035;
		// Matte anti-glare glass keeps dark creative readable against a low sun.
		SPECULAR = 0.16;
		ROUGHNESS = 0.39 + 0.24 * tooth;
		EMISSION = ink * mix(1.7, 1.25, night) * (1.0 - 0.65 * max(seam.x, seam.y));
	} else {
		// Salt streaks run down the vinyl from the upper flashing.
		float runoff = texture(rough, UV * vec2(6.0, 0.12)).r;
		float fade = (1.0 - UV.y) * (runoff - 0.5);
		ink *= 1.0 + 0.22 * fade;
		ALBEDO = ink * (0.81 + 0.14 * tooth);
		NORMAL_MAP_DEPTH = 0.12;
		SPECULAR = 0.26;
		ROUGHNESS = 0.43 + 0.48 * tooth;
		// Overlapping pools widen away from the three lamps under the apron.
		float across = cos(6.0 * PI * (UV.x - 0.5));
		float wash = 0.72 + UV.y * UV.y * (0.44 + 0.32 * across);
		EMISSION = ink * (0.19 + night * wash * vec3(1.0, 0.93, 0.84));
	}
}
