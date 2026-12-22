shader_type spatial;

uniform sampler2D albedo : source_color;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform vec3 cloth : source_color;
uniform vec3 dye : source_color;

void fragment() {
	vec3 paint = texture(albedo, UV).rgb;
	// Key the original garment chroma, keeping the face, shadows and stitching.
	float value = max(max(paint.r, paint.g), paint.b);
	float match = distance(paint / max(0.001, value), cloth / max(max(cloth.r, cloth.g), cloth.b));
	float mask = (1.0 - smoothstep(0.12, 0.43, match)) * smoothstep(0.008, 0.045, value);
	vec3 recolored = dye * min(1.45, value / max(max(cloth.r, cloth.g), cloth.b));
	ALBEDO = mix(paint, recolored, mask);
	NORMAL_MAP = texture(relief, UV).rgb;
	vec3 finish = texture(arm, UV).rgb;
	ROUGHNESS = finish.g;
	METALLIC = finish.b;
}
