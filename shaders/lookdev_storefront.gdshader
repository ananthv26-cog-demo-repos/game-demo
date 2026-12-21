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
	// Intersect a pane-sized room, then project its walls into the perspective atlas.
	float face_on = max(0.001, dot(NORMAL, VIEW));
	vec2 ray = -vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL)) / face_on;
	ray *= shop ? vec2(0.34, 0.5) : vec2(0.55, 0.5);
	vec2 to_wall = abs(step(vec2(0.0), ray) - UV) / max(abs(ray), vec2(0.0001));
	float depth = min(1.0, min(to_wall.x, to_wall.y));
	vec2 uv = 0.5 + (UV + ray * depth - 0.5) * 0.97 / (1.0 + depth * 0.42);
	float floor_id = floor((local_position.y - 0.65) / 3.4);
	floor_id = shop ? 0.0 : floor_id;
	float wing = step(0.0, local_position.x);
	float room = mod(variant + wing + floor_id * 3.0, 8.0);
	vec2 tile = vec2(mod(room, 2.0), floor(room * 0.5));
	vec3 interior = texture(interior_map, (tile + uv) / vec2(2., 4.)).rgb;
	float shade = fract((variant + floor_id * 2.79 + wing) * 0.618);
	float lit = shop ? 0.96 : 0.042 + 0.56 * step(0.48, shade);
	float blinds = step(UV.y, 0.25 + 0.56 * shade) * (shop ? 0.0 : 1.0);
	interior = mix(interior, vec3(0.52, 0.41, 0.33) * (0.7 + 0.25 * sin(UV.y * 130.)), blinds);
	EMISSION = interior * vec3(1., 0.78, 0.58) * lit * (0.35 + 0.65 * face_on)
		* mix(0.48, 1.0, smoothstep(0.0, 0.65, depth));
	ALBEDO = vec3(0.019, 0.039, 0.052) + interior * 0.045;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.035;
	ROUGHNESS = 0.11 + 0.16 * texture(rough_map, UV).r;
	METALLIC = 0.48 * texture(metal_map, UV).r;
}
