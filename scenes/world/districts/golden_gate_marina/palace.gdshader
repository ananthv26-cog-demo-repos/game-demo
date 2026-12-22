shader_type spatial;
render_mode cull_disabled;
uniform sampler2D limestone : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_normal;
uniform sampler2D arm;
uniform bool paving;
uniform bool bronze;
uniform bool lit;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec2 st = UV * 0.32;
	vec3 tex = texture(limestone, st).rgb;
	vec3 pbr = texture(arm, st).rgb;
	float damp = 1.0 - smoothstep(0.0, 1.2, local.y + tex.r * 0.8);
	ALBEDO = tex * COLOR.rgb * vec3(2.48, 2.57, 2.81) * (1.0 - damp * 0.42);
	ROUGHNESS = pbr.g * (bronze ? 0.54 : 0.92);
	AO = pbr.r;
	METALLIC = bronze ? 0.65 + 0.3 * pbr.b : pbr.b;
	NORMAL_MAP = texture(grain, st).rgb;
	NORMAL_MAP_DEPTH = 0.46;
	if (paving) {
		vec2 tile = local.xz * vec2(0.72, 1.44);
		tile.x += 0.5 * mod(floor(tile.y), 2.0);
		vec2 edge = abs(fract(tile) - 0.5);
		float grout = smoothstep(0.486, 0.5, max(edge.x, edge.y));
		float wet = smoothstep(0.18, 0.31, texture(limestone, UV * 0.089).g);
		ALBEDO *= (1.0 - 0.48 * grout) * (1.0 - wet * 0.26);
		ROUGHNESS = mix(ROUGHNESS, 0.23, wet * (1.0 - grout));
	}
	if (lit) {
		EMISSION = COLOR.rgb * 3.4;
	}
}
