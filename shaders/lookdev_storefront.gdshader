shader_type spatial;

#include "res://shaders/city_windows.gdshaderinc"

uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_map : filter_linear_mipmap_anisotropic;
uniform sampler2D metal_map : filter_linear_mipmap_anisotropic;
uniform float variant;
uniform bool shop;
uniform bool broadway;
uniform bool linen;
uniform bool marina;
uniform float night = 0.5;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec2 pane = UV;
	float level = floor(local_position.y / 3.3);
	float wing = step(0.0, local_position.x);
	float room = variant + wing + (shop ? 0.0 : level * 3.0);
	if (broadway) {
		// The original dormer UVs occupy a narrow central crop of each tile.
		vec2 atlas = UV * vec2(2.0, 4.0);
		pane = 0.5 + (fract(atlas) - 0.5) / vec2(0.34, 0.944);
		room = floor(atlas.x) + floor(atlas.y) * 2.0;
	}
	float shade = fract((room + 1.0) * 0.618);
	float slot = shop ? mod(room, 8.0) : 8.0 + mod(room, 4.0);
	float lit = shop ? 0.27 + 0.65 * night : 0.074 + step(0.4, shade) * (0.15 + night);
	if (broadway) lit = linen ? 0.06 + 0.14 * night : 0.26 + 0.95 * night;
	vec2 eye = vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL));
	if (marina) {
		// Original Marina kits unwrap up from the sill at three metres per tile.
		pane = vec2(UV.x * 3.0, 1.0 - UV.y / 0.69);
		eye.y = -eye.y;
	}
	EMISSION = window_light(pane, eye, abs(dot(NORMAL, VIEW)), length(VERTEX),
		shop ? 1.4 : 0.75, slot, shade, night, lit);
	ALBEDO = vec3(0.019, 0.039, 0.052);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.035;
	ROUGHNESS = 0.11 + 0.16 * texture(rough_map, UV).r;
	METALLIC = 0.48 * texture(metal_map, UV).r;
}
