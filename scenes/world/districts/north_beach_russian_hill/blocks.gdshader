shader_type spatial;
render_mode cull_disabled;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal;
uniform sampler2D arm;
uniform sampler2D rooms : source_color, repeat_disable;
uniform sampler2D shops : source_color, repeat_disable;
uniform sampler2D steel;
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
	vec2 cell = UV / vec2(2.4, 3.4);
	vec2 pane = fract(cell);
	float seed = fract(dot(floor(cell), vec2(0.618, 0.327)) + COLOR.r + wall_seed);
	bool store = UV.y < 3.4;
	vec2 half_size = store ? vec2(0.432, 0.31) : vec2(0.28, 0.285);
	vec2 offset = abs(pane - 0.5);
	vec2 edge = offset - half_size;
	float d = max(edge.x, edge.y);
	float sill = 1.0 - smoothstep(0.01, 0.03, abs(pane.y - 0.04));
	float wall = (1.0 - roof) * step(0., UV.y);
	float trim = max(sill, 1.0 - smoothstep(0.018, 0.042, d)) * wall;
	float glass = (1.0 - smoothstep(-0.018, 0.0, d)) * wall;
	glass *= smoothstep(0.005, 0.013, min(offset.x, abs(pane.y - 0.37)));
	vec2 tile = vec2(mod(floor(seed * 8.), 2.), floor(seed * 4.));
	vec2 facing = vec2(dot(TANGENT, VIEW), dot(BINORMAL, VIEW));
	// Mesh UVs increase up the wall and towards the viewer’s left.
	vec2 inset = clamp(0.5 - (pane - 0.5) * 1.13 + facing * 0.15, 0.02, 0.98);
	vec2 picture = (tile + inset) / vec2(2., 4.);
	vec3 interior = store ? texture(shops, picture).rgb : texture(rooms, picture).rgb;
	vec3 stucco = base * mix(COLOR.rgb * 1.95, vec3(0.49), roof);
	float plinth = (1.0 - roof) * (1.0 - step(0., UV.y));
	float joint = smoothstep(0.46, 0.5, abs(fract(UV.y * 2.) - 0.5));
	stucco = mix(stucco, base * vec3(0.92, 0.84, 0.74) * (1. - 0.45 * joint), plinth);
	ALBEDO = mix(mix(stucco, base * 1.9, trim), vec3(0.025, 0.048, 0.067), glass);
	EMISSION = interior * glass * (store ? 0.11 + seed * 0.17 : 0.04 + step(0.65, seed) * 0.46);
	AO = props.r;
	ROUGHNESS = mix(props.g, 0.14, glass);
	METALLIC = mix(props.b, texture(steel, p).r * 0.38, glass);
	NORMAL_MAP = texture(bump, p).rgb;
	NORMAL_MAP_DEPTH = 0.68 - glass * 0.64;
}
