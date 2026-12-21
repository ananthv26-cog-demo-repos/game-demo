shader_type spatial;
render_mode world_vertex_coords;

uniform sampler2D leather : source_color, filter_linear_mipmap;
uniform sampler2D grain : hint_normal, filter_linear_mipmap;
uniform sampler2D rough : filter_linear_mipmap;
uniform sampler2D metal : filter_linear_mipmap;
instance uniform bool handle = false;

void vertex() {
	vec3 span = MODEL_MATRIX[1].xyz;
	float slack = 1.0 - smoothstep(0.55, 1.25, length(span));
	float t = dot(VERTEX - MODEL_MATRIX[3].xyz, span) / max(dot(span, span), 0.0001);
	if (!handle) {
		VERTEX.y -= 0.8 * slack * (0.25 - t * t);
	}
}

void fragment() {
	vec2 uv = UV * vec2(0.12, 1.5);
	ALBEDO = texture(leather, uv).rgb * vec3(1.0, 0.13, 0.045);
	NORMAL_MAP = texture(grain, uv).rgb;
	ROUGHNESS = texture(rough, uv).r;
	METALLIC = texture(metal, uv).r;
}
