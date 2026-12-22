shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/city_windows.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal;
uniform sampler2D arm;
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D brick_normal : hint_normal;
uniform sampler2D brick_arm;
uniform sampler2D steel;
uniform float night;
varying float roof;
varying flat float wall_seed;

void vertex() {
	roof = abs(NORMAL.y);
	wall_seed = fract(dot(NORMAL.xz, vec2(2.7, 1.3)));
}

void fragment() {
	vec2 p = UV * 0.33;
	vec3 base = texture(paint, p).rgb;
	vec3 props = texture(arm, p).rgb;
	vec3 normal_map = texture(bump, p).rgb;
	bool store = UV.y < 3.4;
	int style = int(round(UV2.x));
	bool upper = !store && roof < 0.5;
	vec2 cell = UV / vec2(2.4, 3.4);
	if (upper) {
		cell.x = UV2.y;
	}
	vec2 pane = fract(cell);
	float seed = fract(dot(floor(cell), vec2(0.618, 0.327)) + COLOR.r + wall_seed);
	vec2 half_size = store ? vec2(0.432, 0.31) : vec2(0.28, 0.285);
	// Narrow Italianate sashes, brick lodging houses, Deco ribbons, solar shades and projecting bays.
	if (upper) {
		if (style == 1) half_size = vec2(0.29, 0.33);
		if (style == 2) half_size = vec2(0.235, 0.31);
		if (style == 3) half_size = vec2(0.432, 0.25);
		if (style == 4) half_size = vec2(0.466, 0.36);
		if (style == 5) half_size = vec2(0.411, 0.32);
	}
	vec2 offset = abs(pane - 0.5);
	vec2 edge = offset - half_size;
	float d = max(edge.x, edge.y);
	if (upper && (style == 1 || style == 2)) {
		vec2 arch = vec2(offset.x, max(0., pane.y - 0.67) * 1.95);
		d = max(d, length(arch) - half_size.x);
	}
	float sill = 1.0 - smoothstep(0.01, 0.03, abs(pane.y - 0.04));
	if (upper && style == 3) {
		sill = 1.0 - smoothstep(0.008, 0.021, abs(offset.y - 0.357));
	}
	float wall = (1.0 - roof) * step(0., UV.y);
	float trim = max(sill, 1.0 - smoothstep(0.018, 0.042, d)) * wall;
	float glass = (1.0 - smoothstep(-0.018, 0.0, d)) * wall;
	float jamb = offset.x;
	if (upper && style >= 3) jamb = abs(offset.x - 0.146);
	if (upper && (style == 1 || style == 2)) jamb = 1.;
	glass *= smoothstep(0.005, 0.013, min(jamb, abs(pane.y - (upper ? 0.61 : 0.37))));
	vec3 stucco = base * mix(COLOR.rgb * 1.95, vec3(0.49), roof);
	vec3 frame = base * 1.9;
	if (upper) {
		if (style == 0 || style == 5) {
			float lap = fract(UV.y * 5.0);
			float fade = 1.0 - smoothstep(0.12, 0.52, fwidth(UV.y) * 5.0);
			stucco *= 1.0 - fade * (1.0 - smoothstep(0.0, 0.24, lap)) * 0.45;
		} else if (style == 2) {
			stucco = texture(brick, p).rgb * mix(vec3(0.69), vec3(1.35), COLOR.rgb);
			props = texture(brick_arm, p).rgb;
			normal_map = texture(brick_normal, p).rgb;
			frame = mix(frame, base * vec3(0.25, 0.21, 0.18), step(0., -d));
		} else if (style == 4) {
			frame = base * vec3(0.24, 0.38, 0.44);
			glass *= 1.0 - step(0.67, pane.y) * step(0.53, fract(pane.y * 18.0));
		}
	}
	float plinth = (1.0 - roof) * (1.0 - step(0., UV.y));
	float joint = smoothstep(0.46, 0.5, abs(fract(UV.y * 2.) - 0.5));
	stucco = mix(stucco, base * vec3(0.92, 0.84, 0.74) * (1. - 0.45 * joint), plinth);
	ALBEDO = mix(mix(stucco, frame, trim), vec3(0.025, 0.048, 0.067), glass);
	if (glass > 0.0) {
		bool work = upper && (style == 3 || style == 4);
		// Keep the floor plan independent of occupancy: all four layouts can light up.
		float layout_id = floor(4.0 * fract(COLOR.r + wall_seed)) + dot(floor(cell), vec2(1.0, 3.0));
		float slot = store ? floor(seed * 8.0) : (work ? 12.0 : 8.0) + mod(layout_id, 4.0);
		float light = store ? 0.21 + night * (0.13 + seed * 0.65)
			: 0.05 + step(0.72 - 0.26 * night, seed) * (0.18 + night * 0.81);
		// On these meshes both UV axes run opposite the pane coordinates.
		vec2 eye = vec2(-dot(TANGENT, VIEW), dot(BINORMAL, VIEW));
		vec2 opening = 0.5 - (pane - 0.5) / (2.0 * half_size);
		EMISSION = glass * window_light(opening, eye, abs(dot(NORMAL, VIEW)), length(VERTEX),
			work ? 1.33 : 0.76, slot, fract(seed * 3.73), night, light);
	}
	if (upper && style == 4) {
		EMISSION += vec3(0.12, 1.7, 2.4) * sill;
	}
	AO = props.r;
	ROUGHNESS = mix(props.g, 0.14, glass);
	METALLIC = mix(props.b, texture(steel, p).r * 0.38, glass);
	NORMAL_MAP = normal_map;
	NORMAL_MAP_DEPTH = 0.68 - glass * 0.64;
}
