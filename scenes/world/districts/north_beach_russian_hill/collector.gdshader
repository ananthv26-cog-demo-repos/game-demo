shader_type spatial;

uniform sampler2D steel : source_color, filter_linear_mipmap;
uniform sampler2D bump : hint_normal, filter_linear_mipmap;
uniform sampler2D rough : filter_linear_mipmap;
uniform sampler2D metal : filter_linear_mipmap;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec2 st = vec2(local.x + local.z, local.y) * 0.65;
	ALBEDO = texture(steel, st).rgb * vec3(0.25, 0.39, 0.42);
	NORMAL_MAP = texture(bump, st).rgb;
	NORMAL_MAP_DEPTH = 0.22;
	ROUGHNESS = texture(rough, st).r;
	METALLIC = texture(metal, st).r;
	// A travelling wave runs down the collector ribs toward the roots.
	float phase = atan(local.z, local.x) * 3.0;
	float pulse = fract(local.y * 0.13 + TIME * 0.32 + sin(phase) * 0.21);
	vec3 tint = mix(vec3(1.0, 0.21, 0.035), vec3(0.02, 0.84, 1.0), smoothstep(-2.0, 2.0, -local.x));
	EMISSION = tint * (0.09 + 2.3 * pow(pulse, 12.0));
}
