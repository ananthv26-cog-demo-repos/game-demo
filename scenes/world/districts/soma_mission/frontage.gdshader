shader_type spatial;

uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform float lit_fraction = 0.36;
varying vec3 world_pos;
varying flat vec2 block_key;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	block_key = round(COLOR.rg * 255.0);
}

float random_cell(vec2 p) {
	return fract(52.982 * fract(dot(p, vec2(0.06711, 0.005837))));
}

void fragment() {
	vec2 tile = UV * vec2(0.86, 1.23);
	vec3 finish = texture(arm, tile).rgb;
	vec3 paint = texture(plaster, tile).rgb;
	NORMAL_MAP = texture(relief, tile).rgb;
	AO = finish.r;
	ROUGHNESS = finish.g;
	METALLIC = finish.b;
	ALBEDO = paint * COLOR.rgb * 1.55;
	if (COLOR.a > 0.1) {
		bool office = COLOR.a > 0.8;
		vec2 p = fract(UV);
		vec2 dist = abs(p - 0.5);
		float half_width = office ? 0.49 : 0.335;
		float half_height = office ? 0.435 : 0.304;
		float frame = max(dist.x - half_width, dist.y - half_height);
		float aa = clamp(fwidth(frame), 0.001, 0.025);
		float glass = 1.0 - smoothstep(-aa, aa, frame);
		float trim = 1.0 - smoothstep(0.018-aa, 0.018+aa, frame);
		float sash = smoothstep(0.006, 0.006+aa, min(dist.x, abs(p.y-0.66)));
		glass *= sash;
		float seed = random_cell(floor(UV) + block_key);
		vec2 inside = p + vec2(dot(TANGENT,VIEW),dot(BINORMAL,VIEW)) * 0.09;
		float blinds = smoothstep(0.72, 0.82, fract(inside.y * 25.0)) * step(inside.y,seed);
		float warm = step(seed, lit_fraction);
		vec3 interior = mix(vec3(0.34,0.76,1.0),vec3(1.0,0.48,0.18),fract(seed*21.0));
		float detail = (0.33 + 0.56 * inside.y) * (1.0 - 0.6 * blinds);
		detail *= mix(0.36, 1.0, smoothstep(0.08,0.2,abs(inside.x-seed)));
		float cornice = smoothstep(0.945,0.958,p.y) + 0.55 * step(p.y,0.024);
		float joints = smoothstep(0.9,0.97,fract(world_pos.y * 4.2));
		ALBEDO *= 1.0 + cornice * 0.6 - joints * 0.26 - 0.4 * step(0.9,p.y);
		ALBEDO = mix(ALBEDO, paint * (office ? 0.14 : 1.12), trim);
		ALBEDO = mix(ALBEDO, vec3(0.035,0.09,0.135)*detail, glass);
		EMISSION = glass * interior * warm * detail * 0.8;
		NORMAL_MAP_DEPTH = mix(0.54,0.025,glass);
		METALLIC = mix(METALLIC,0.48,glass);
		ROUGHNESS = mix(ROUGHNESS,0.13,glass);
	}
}
