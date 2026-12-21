shader_type spatial;

uniform sampler2D interior_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_map : filter_linear_mipmap_anisotropic;
uniform sampler2D metal_map : filter_linear_mipmap_anisotropic;
uniform float variant;
uniform bool shop;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	// Each pane has complete UVs. Keep the virtual interior behind the moving frame.
	vec2 eye = vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL));
	vec2 uv = UV * 0.69 + 0.155 - eye * 0.147;
	float floor_id = floor((local_position.y - 0.65) / 3.4);
	floor_id = shop ? 0.0 : floor_id;
	float wing = step(0.0, local_position.x);
	float room = mod(variant + wing + floor_id * 3.0, 8.0);
	vec2 tile = vec2(mod(room, 2.0), floor(room * 0.5));
	vec3 interior = texture(interior_map, (tile + uv) / vec2(2., 4.)).rgb;
	float shade = fract((variant + floor_id * 2.79 + wing) * 0.618);
	float lit = shop ? 0.96 : 0.042 + 0.56 * step(0.48, shade);
	float blinds = step(uv.y, 0.25 + 0.56 * shade) * (shop ? 0.0 : 1.0);
	interior = mix(interior, vec3(0.52, 0.41, 0.33) * (0.7 + 0.25 * sin(UV.y * 130.)), blinds);
	float face_on = max(0., dot(NORMAL, VIEW));
	EMISSION = interior * vec3(1., 0.78, 0.58) * lit * (0.55 + 0.7 * face_on);
	ALBEDO = vec3(0.019, 0.039, 0.052) + interior * 0.045;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.035;
	ROUGHNESS = 0.11 + 0.16 * texture(rough_map, UV).r;
	METALLIC = 0.48 * texture(metal_map, UV).r;
}
