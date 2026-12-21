shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "road_rain.gdshaderinc"

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness : hint_range(0, 1) = 1.0;
uniform sampler2D reflection_map : source_color, filter_linear, repeat_disable, hint_default_black;

varying vec2 ground_position;
const float UV_PER_METER = 0.28;

void vertex() {
	ground_position = VERTEX.xz;
}

vec2 wave_slope(vec2 p, float time) {
	vec2 cell = floor(p / CELL);
	float clock = rain_clock(cell, time);
	float age = fract(clock) * PERIOD;
	vec2 offset = p - impact(cell, floor(clock));
	float r = length(offset);
	float wave = r - 0.31 * age;
	float amplitude = exp(-abs(wave) * 50.0) * sin(wave * 235.0);
	amplitude *= (1.0 - smoothstep(0.08, 0.37, age)) * (1.0 - smoothstep(0.095, 0.12, r));
	return offset * (amplitude / max(0.001, r));
}

float noise2(vec2 point) {
	vec2 cell = floor(point);
	vec2 f = fract(point);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(cell), hash2(cell + vec2(1, 0)), f.x),
		mix(hash2(cell + vec2(0, 1)), hash2(cell + vec2(1, 1)), f.x), f.y);
}

// Small moving crests break up the long, stationary reflections between grates.
float curb_current(vec2 p, float time) {
	float along = p.y + time * 1.46;
	float across = abs(p.x) - 7.18;
	float bend = across * across * 2.9 + noise2(p * vec2(8.0, 0.8)) * 0.06;
	vec2 flow = vec2(p.x, along - bend);
	float swell = noise2(flow * vec2(6.0, 3.0));
	float edge = noise2(flow * vec2(11.0, 16.0));
	return (edge - 0.5) * smoothstep(0.25, 0.8, swell);
}

float stripe(float d, float half_width) {
	float aa = max(fwidth(abs(d)) * 0.5, 0.001);
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(d));
}

// Paint shares the aggregate, water film and normal field beneath it.
vec2 road_paint(vec2 p) {
	float x = abs(p.x);
	float row = p.y > 12.0 ? 36.0 : -9.0;
	float crossing = stripe(p.y - row, 1.17)
		* stripe(mod(p.x + 0.6, 1.2) - 0.6, 0.27) * stripe(x, 6.5);
	float stop = stripe(p.y - row - 2.3, 0.16) * stripe(x, 6.7);
	float dash = stripe(x - 3.82, 0.065) * stripe(mod(p.y + 3.0, 6.0) - 3.0, 1.22);
	float lanes = (1.0 - stripe(p.y - row, 2.5)) * stripe(p.y, 72.5);
	float white = max(crossing + stop, lanes * (stripe(x - 6.82, 0.055) + dash));
	return vec2(white, lanes * stripe(x - 0.2, 0.055));
}

void fragment() {
	vec2 p = ground_position;
	vec2 uv = vec2(p.x, -p.y) * UV_PER_METER;
	uv.x += 0.08 * noise2(p * 0.22);
	vec3 arm = texture(arm_map, uv).rgb;
	float rough = texture(rough_map, uv).r;
	vec2 stone = texture(normal_map, uv).rg * 2.0 - 1.0;
	float grain = noise2(p * 18.0);
	float patches = noise2(p * vec2(0.64, 0.4)) * 0.52
		+ noise2(p * vec2(1.7, 1.3)) * 0.27 + noise2(p * 5.6) * 0.14 + grain * 0.07;
	float lane = min(abs(abs(p.x) - 2.0), abs(abs(p.x) - 5.3));
	float tire = 1.0 - smoothstep(0.08, 0.28, abs(lane - 0.81 + (patches - 0.5) * 0.17));
	float gutter = smoothstep(6.65, 7.16, abs(p.x) + (patches - 0.5) * 0.36);
	float depth = patches + gutter * 0.33 - tire * 0.085 + (0.8 - rough) * 0.12;
	float water = wetness * smoothstep(0.38, 0.61, depth);
	float wear = smoothstep(0.09, 0.45, grain * 0.48 + arm.r * 0.27 + rough * 0.15 - tire * 0.11);
	vec2 paint = road_paint(p) * wear;
	vec3 pigment = paint.x * vec3(0.59, 0.57, 0.51) + paint.y * vec3(0.92, 0.48, 0.045);
	float coverage = paint.x + paint.y;
	vec2 slope = stone * mix(0.66, 0.055, water);
	// Sample two speeds separately so the curb flow doesn't stretch over time.
	vec2 stream = p * vec2(0.58, 0.12);
	vec2 film = texture(normal_map, stream + vec2(0.0, TIME * 0.033)).rg;
	vec2 flow = texture(normal_map, stream + vec2(0.0, TIME * 0.096)).rg;
	vec2 runoff = mix(film, flow, gutter) * 2.0 - 1.0;
	// Broader crests travel toward -Z, fastest in the channel by the drains.
	float sheet = noise2(vec2(p.x * 9.0, (p.y + TIME * 0.37) * 3.5));
	float channel = noise2(vec2(p.x * 14.0, (p.y + TIME * 1.38) * 4.5));
	float crest = mix(sheet, channel, gutter) - 0.5;
	vec2 wave = wave_slope(p, TIME) * water;
	slope += water * runoff * vec2(0.14, 0.055) + wave * 0.19;
	slope.y += water * crest * (0.036 + 0.04 * gutter);
	// A shallow current bends the view of the aggregate, without emitting light.
	vec2 bed_uv = uv;
	if (gutter * water > 0.0) {
		slope.y += 0.06 * curb_current(p, TIME) * gutter * water;
		vec3 eye = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL));
		vec3 ray = refract(-eye, normalize(vec3(slope, 1.0)), 1.0 / 1.333);
		float film_depth = 0.015 * gutter * water;
		bed_uv += ray.xy / max(-ray.z, 0.1) * film_depth * UV_PER_METER;
	}
	vec3 base = texture(base_map, bed_uv).rgb;
	vec3 asphalt = base * (0.93 - tire * 0.27 - patches * 0.28);
	ALBEDO = (asphalt * (1.0 - coverage) + pigment) * (1.0 - wetness * 0.44 - water * 0.2);
	NORMAL_MAP = vec3(slope * 0.5 + 0.5, 1.0);
	ROUGHNESS = mix(rough * 0.93, 0.16 + rough * 0.23 - coverage * 0.04, wetness);
	ROUGHNESS = mix(ROUGHNESS, 0.075 + 0.08 * rough, water);
	SPECULAR = mix(0.4, 0.32, water);
	METALLIC = arm.b;
	AO = mix(arm.r, 1.0, water);
	vec2 reflected_uv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + slope * vec2(0.16, 0.48);
	float fresnel = pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 4.0);
	float spread = 0.001 + 0.012 * (1.0 - water);
	vec2 blur = vec2(0.0, spread);
	vec3 reflection = texture(reflection_map, reflected_uv).rgb * 0.5
		+ (texture(reflection_map, reflected_uv + blur).rgb
		+ texture(reflection_map, reflected_uv - blur).rgb) * 0.25;
	EMISSION = reflection * wetness * (0.12 + 0.92 * fresnel) * mix(0.38, 1.0, water);
	EMISSION += (reflection + vec3(0.09, 0.13, 0.17)) * length(wave) * 0.64;
}
