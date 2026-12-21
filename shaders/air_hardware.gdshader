shader_type spatial;

uniform sampler2D metal : source_color;
uniform sampler2D relief : hint_normal;
uniform sampler2D rough;
uniform sampler2D metallic_map;
uniform sampler2D letters : repeat_disable, filter_linear_mipmap_anisotropic;
instance uniform vec2 flash = vec2(0.0);
varying vec3 panel;

void vertex() {
	panel = VERTEX;
}

void fragment() {
	vec3 alloy = texture(metal, UV).rgb;
	vec3 finish = vec3(0.21, 0.30, 0.41);
	vec2 decal = -vec2(panel.z / 2.30, panel.x / 0.68) + 0.5;
	float mark = texture(letters, decal).r;
	int band = int(round(UV2.x));
	if (band == 1) {
		EMISSION = vec3(0.30, 1.5, 2.6);
	} else if (band == 2) {
		bool red = panel.y > 1.0 ? panel.x < 0.0 : panel.x * panel.z > 0.0;
		vec3 lens = red ? vec3(1.0, 0.005, 0.016) : vec3(0.003, 0.07, 1.0);
		float pulse = red ? flash.x : flash.y;
		EMISSION = lens * (1.7 + 16.0 * pulse);
	} else if (band == 3) {
		finish = mix(finish, vec3(1.0), mark);
		EMISSION = vec3(0.55, 0.62, 0.67) * mark;
	} else if (band == 4) {
		EMISSION = vec3(6.0, 7.0, 8.0);
	}
	ALBEDO = alloy * finish;
	METALLIC = texture(metallic_map, UV).r * 0.68;
	ROUGHNESS = texture(rough, UV).r * 0.67;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.32;
}
