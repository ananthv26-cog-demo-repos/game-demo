shader_type spatial;

#include "res://shaders/city_windows.gdshaderinc"

uniform sampler2D alloy : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_map : filter_linear_mipmap_anisotropic;
uniform sampler2D metal_map : filter_linear_mipmap_anisotropic;
uniform float night : hint_range(0.0, 1.0);

float room(vec2 id) {
	vec3 p = fract(vec3(id.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec2 tile = UV / 7.5;
	vec3 brush = texture(alloy, tile).rgb;
	float polish = texture(roughness_map, tile).r;
	float metal = texture(metal_map, tile).r;
	NORMAL_MAP = texture(relief, tile).rgb;
	NORMAL_MAP_DEPTH = 0.32;
	ALBEDO = COLOR.rgb * (0.43 + brush);
	ROUGHNESS = 0.18 + 0.48 * polish;
	METALLIC = metal * 0.78;

	// Finish is constant across each triangle. Fade subpixel panes to their
	// average occupancy instead of letting distant floors flicker in motion.
	if (UV2.x < 0.5) {
		vec2 bay = UV / vec2(2.65, 4.0);
		vec2 aa = max(fwidth(bay), vec2(0.001));
		float distance_fade = smoothstep(0.4, 1.15, max(aa.x, aa.y));
		vec2 pane = fract(bay);
		vec2 edge = abs(pane - 0.5);
		vec2 frame = smoothstep(vec2(0.465, 0.375) - aa * 0.5,
								vec2(0.465, 0.375) + aa * 0.5, edge);
		float glass = mix((1.0 - frame.x) * (1.0 - frame.y), 0.70, distance_fade);
		vec2 id = floor(bay) + UV2.y;
		float tenant = room(vec2(floor(id.x / 4.0), id.y));
		float blind = room(id + 37.0);
		float lit = smoothstep(0.92 - night * 0.43, 1.0 - night * 0.43, tenant);
		vec3 lamp = mix(vec3(0.45, 0.79, 1.0), vec3(1.0, 0.54, 0.23), step(0.32, blind));
		vec2 recess = pane + vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL)) * 0.18;
		float shade = smoothstep(0.0, 0.07, recess.y - blind * 0.63);
		float jamb = smoothstep(0.0, 0.10, min(recess.x, 1.0 - recess.x));
		float office = (0.20 + shade * jamb * 0.80) * (0.55 + 0.45 * blind);
		// Dark mechanical floors between the occupied stacks.
		float stack = smoothstep(0.02, 0.085, fract(bay.y / 15.0));
		vec3 glow = mix(lamp * office * lit, vec3(0.39, 0.28, 0.20) * (0.04 + night * 0.43), distance_fade);
		EMISSION = glow * glass * stack * (0.32 + night * 1.65);
		if (glass > 0.0 && length(VERTEX) < 104.0) {
			vec2 eye = -vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL));
			vec3 inside = window_light(1.0 - pane, eye, abs(dot(NORMAL, VIEW)), length(VERTEX),
				0.88, 12.0 + mod(id.x + 3.0 * id.y, 4.0), blind, night, 0.08 + lit * (0.23 + night * 1.5));
			EMISSION = mix(inside * glass * stack, EMISSION, smoothstep(60.0, 104.0, length(VERTEX)));
		}
		ALBEDO *= mix(0.66, 0.14 + stack * 0.36, glass);
		ROUGHNESS = mix(ROUGHNESS, 0.095 + 0.15 * polish, glass);
		METALLIC = mix(METALLIC, metal * 0.42, glass);
		NORMAL_MAP_DEPTH = mix(0.32, 0.025, glass);
	} else if (UV2.x > 1.5) {
		float signal = 1.45 + 2.0 * night;
		if (UV2.x > 2.5) {
			signal = 0.25 + 6.0 * smoothstep(0.78, 0.98, sin(TIME * 3.1));
		}
		EMISSION = COLOR.rgb * signal;
	}
	// Coastal air softens the skyline beyond the local volumetric fog volume.
	float haze = smoothstep(180.0, 2750.0, length(VERTEX));
	EMISSION = mix(EMISSION, mix(vec3(0.33, 0.43, 0.55), vec3(0.066, 0.095, 0.17), night), haze * 0.42);
}
