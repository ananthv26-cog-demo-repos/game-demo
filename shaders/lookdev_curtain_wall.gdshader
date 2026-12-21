shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 facade_tint : source_color = vec4(0.28, 0.38, 0.48, 1);
uniform vec4 room_tint : source_color = vec4(0.39, 0.68, 0.83, 1);
uniform bool rounded;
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
	vec2 modules = vec2(across / 1.12, local_position.y / 2.1);
	if (rounded) {
		modules.x = UV.x * 36.;
		modules.y = (MODEL_MATRIX * vec4(local_position, 1.)).y / 1.83;
	}
	vec2 tile = fract(modules);
	vec2 cell = floor(modules);
	vec2 edge = min(tile, 1.0 - tile);
	vec2 frame = smoothstep(vec2(.017, .091), vec2(.063, .139), edge);
	float pane = frame.x * frame.y * (1.0 - abs(local_normal.y));
	float group = variation(floor(cell / vec2(3., 1.)));
	float blinds = 0.53 + 0.47 * smoothstep(group * .61, group * .61 + .04, tile.y);
	float ceiling = smoothstep(0.69, 0.78, tile.y) * smoothstep(0.13, 0.24, edge.x);
	float lights = smoothstep(0.46, 0.69, group) * (0.09 + 0.72 * variation(cell));
	vec3 lamp = mix(vec3(1., .64, .34), room_tint.rgb, variation(cell + 18.2));
	vec2 tex_uv = modules * 0.62;
	vec3 base = texture(base_map, tex_uv).rgb;
	ALBEDO = mix(base * facade_tint.rgb, facade_tint.rgb * 0.22, pane);
	NORMAL_MAP = texture(normal_map, tex_uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.26, 0.07, pane);
	ROUGHNESS = mix(0.25 + texture(rough_map, tex_uv).r * 0.47, 0.18, pane);
	METALLIC = mix(texture(metal_map, tex_uv).r, 0.43, pane);
	EMISSION = lamp * lights * pane * (blinds + ceiling * 1.3);
}
