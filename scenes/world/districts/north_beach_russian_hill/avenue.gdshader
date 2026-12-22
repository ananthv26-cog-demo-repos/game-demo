shader_type spatial;

uniform sampler2D diffuse : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm;
uniform sampler2D steel;
uniform bool brick;
varying float height;
uniform bool cable;

float stripe(float distance, float width) {
	float edge = max(fwidth(distance), 0.004);
	return 1.0 - smoothstep(width - edge, width + edge, abs(distance));
}

void vertex() {
	if (brick) {
		VERTEX.y += UV2.x;
	}
	height = VERTEX.y;
}

void fragment() {
	// UV is signed lateral offset and chainage in metres.
	float x = abs(UV.x);
	vec2 p = UV / (brick ? 2.5 : 4.0);
	// Vertical returns beyond the deck use level courses, not the lane UVs.
	if (brick && x > 3.0) {
		p = vec2(UV.y, -height) / 1.9;
	}
	vec3 base = texture(diffuse, p).rgb;
	vec3 properties = texture(arm, p).rgb;
	float edge = brick ? 2.64 : 3.25;
	float rub = stripe(abs(x - (brick ? 0.0 : 1.85)) - 0.83, 0.24);
	float median = brick ? 0.0 : stripe(x - 0.12, 0.054);
	float paint = max(median, stripe(x - edge, 0.069)) * smoothstep(0.2, 0.6, properties.r);
	float rail = cable ? stripe(abs(x - 1.85) - 0.545, 0.052) : 0.0;
	float slot = cable ? max(stripe(x - 1.85, 0.055), stripe(abs(x - 1.85) - 0.545, 0.109)) : 0.0;
	base *= brick ? vec3(1.6, 0.68, 0.6) : vec3(0.48);
	if (brick) {
		base *= mix(vec3(1.), vec3(0.6, 0.72, 0.65), step(2.8, x));
		float studs = stripe(x - 2.83, 0.042) * stripe(fract(UV.y * 0.5) - 0.5, 0.082);
		EMISSION = studs * vec3(0.58, 1.6, 2.2);
	}
	base *= 1.0 - rub * 0.16;
	base = mix(base, mix(vec3(0.76), vec3(0.93, 0.54, 0.045), median), paint * 0.75);
	ALBEDO = mix(base * (1.0 - 0.94 * slot), vec3(0.38), rail);
	NORMAL_MAP = texture(bump, p).rgb;
	NORMAL_MAP_DEPTH = (brick ? 0.92 : 0.55) * (1.0 - rail);
	AO = properties.r;
	ROUGHNESS = mix(clamp(properties.g * (0.54 - rub * 0.15), 0.13, 0.75), 0.15, rail);
	METALLIC = mix(properties.b, texture(steel, p).r, rail);
}
