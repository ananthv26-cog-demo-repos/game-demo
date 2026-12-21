shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 repeats = vec2(7.5, 74.0);

varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash2(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 point) {
	vec2 cell = floor(point);
	vec2 f = fract(point);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(cell), hash2(cell + vec2(1, 0)), f.x),
		mix(hash2(cell + vec2(0, 1)), hash2(cell + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 surface_uv = UV * repeats;
	float pooling = noise2(ground_position * vec2(0.62, 0.38)) * 0.7
		+ noise2(ground_position * vec2(2.3, 1.5)) * 0.3;
	float wet = smoothstep(0.34, 0.65, pooling);
	vec3 base = texture(base_map, surface_uv).rgb;
	vec3 arm = texture(arm_map, surface_uv).rgb;
	float rough = texture(rough_map, surface_uv).r;
	ALBEDO = base * mix(0.47, 0.21, wet);
	NORMAL_MAP = texture(normal_map, surface_uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.72, 0.16, wet);
	ROUGHNESS = mix(mix(0.32, 0.54, rough), mix(0.085, 0.18, rough), wet);
	SPECULAR = mix(0.31, 0.48, wet);
	METALLIC = arm.b * 0.25;
	AO = mix(0.65, 1.0, arm.r);
}
