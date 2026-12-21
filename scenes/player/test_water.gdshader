shader_type spatial;

void fragment() {
	vec2 p = UV * 2000.0;
	float a = sin(3.0 * p.x + sin(p.y * 4.0) + TIME);
	float b = cos(7.0 * p.y + 2.0 * a + 1.3 * TIME);
	float c = sin(21.0 * p.y + b - p.x * 5.0 - TIME);
	ALBEDO = vec3(0.016, 0.137, 0.178) * (0.86 + 0.14 * b);
	NORMAL_MAP = vec3(0.5 + 0.04 * a, 0.5 + 0.06 * b + 0.03 * c, 1.0);
	ROUGHNESS = 0.18 + 0.05 * c;
	METALLIC = 0.0;
	SPECULAR = 0.7;
}
