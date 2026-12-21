shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 facade_tint : source_color = vec4(0.28, 0.38, 0.48, 1);
uniform vec4 room_tint : source_color = vec4(0.39, 0.68, 0.83, 1);
uniform float phase = 0.0;

varying vec3 local_position;
varying vec3 local_normal;

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
}

float variation(vec2 cell) {
	return fract(sin(dot(cell, vec2(71.13, 283.41)) + phase) * 43571.3);
}

void fragment() {
	float across = abs(local_normal.z) > abs(local_normal.x) ? local_position.x : local_position.z;
	vec2 modules = vec2(across / 1.9, local_position.y / 3.0);
	vec2 tile = fract(modules);
	vec2 cell = floor(modules);
	float window_area = smoothstep(0.13, 0.17, tile.x) * (1.0 - smoothstep(0.83, 0.87, tile.x))
		* smoothstep(0.21, 0.24, tile.y) * (1.0 - smoothstep(0.75, 0.79, tile.y));
	float blinds = 0.72 + 0.28 * smoothstep(0.2, 0.47, fract(tile.y * 11.0));
	float lights = smoothstep(0.76, 0.95, variation(cell)) * window_area * blinds;
	vec2 tex_uv = modules * 0.62;
	vec3 base = texture(base_map, tex_uv).rgb;
	ALBEDO = mix(base * facade_tint.rgb, facade_tint.rgb * 0.115, window_area);
	NORMAL_MAP = texture(normal_map, tex_uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.26, 0.07, window_area);
	ROUGHNESS = mix(0.25 + texture(rough_map, tex_uv).r * 0.47, 0.18, window_area);
	METALLIC = mix(texture(metal_map, tex_uv).r, 0.43, window_area);
	EMISSION = room_tint.rgb * lights * 1.28;
}
