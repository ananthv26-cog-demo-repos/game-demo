shader_type spatial;

uniform sampler2D paint : source_color;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform sampler2D letters : repeat_disable, filter_linear_mipmap_anisotropic;
varying vec3 panel;

void vertex() {
	panel = VERTEX;
}

void fragment() {
	vec3 navy = vec3(0.009, 0.023, 0.054);
	float seam = panel.z - 0.29 * (panel.y - 0.6);
	float door = step(abs(seam + 0.12), 0.88) * step(0.79, abs(panel.x)) * step(panel.y, 0.94);
	vec2 decal = vec2(-sign(panel.x) * (panel.z + 0.15) / 1.48, (0.643 - panel.y) / 0.37) + 0.5;
	float ink = texture(letters, decal).r;
	vec3 finish = mix(navy, vec3(0.86, 0.90, 0.94), door * (1.0 - ink));
	float trim = abs(panel.y - 0.43 - 0.055 * panel.z);
	finish = mix(finish, vec3(0.9, 0.53, 0.12), 1.0 - smoothstep(0.014, 0.021, trim));
	ALBEDO = finish * texture(paint, UV).rgb;
	vec3 coat = texture(arm, UV).rgb;
	METALLIC = coat.b * mix(0.59, 0.22, door);
	ROUGHNESS = coat.g * 0.24;
	NORMAL_MAP = texture(relief, UV).rgb;
	CLEARCOAT = 0.45;
	CLEARCOAT_ROUGHNESS = 0.18;
}
