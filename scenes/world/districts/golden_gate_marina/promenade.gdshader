shader_type spatial;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm;
varying vec3 p;
varying vec2 st;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(6548., 0., 1288.);
	st = abs(NORMAL.y) > .5 ? p.xz : vec2(p.x + p.z, p.y);
}

void fragment() {
	vec2 cell = st / vec2(1.6, 1.2) + vec2(0.5, 0.);
	vec2 joint = abs(fract(cell + .5) - .5) * vec2(1.6, 1.2);
	float gap = min(joint.x, joint.y);
	float variation = fract(dot(floor(cell), vec2(.7549, .5698)));
	vec2 uv = st * .41 + variation;
	vec3 base = texture(stone, uv).rgb;
	vec3 orm = texture(arm, uv).rgb;
	float wear = texture(stone, st * .13).r;
	float seam = 1. - smoothstep(.003, .012 + length(fwidth(st)) * .25, gap);
	float stain = 1. - smoothstep(.0, .16 + .23 * wear, gap);
	// Salt and sand settle at the joints. The sloped apron stays damp.
	float spray = texture(stone, st * .61).r;
	float damp = smoothstep(5.7, 11., -p.z + wear * 4. + spray);
	float grit = smoothstep(.12, .35, spray) * (.12 + .61 * stain) * (1. - seam);
	vec3 dry = base * mix(vec3(.72, .66, .58), vec3(1.05, 1.03, .98), variation);
	ALBEDO = mix(dry, vec3(.32, .23, .14), grit) * (1. - .27 * stain - .53 * seam) * (1. - damp * .38);
	NORMAL_MAP = texture(relief, uv).rgb;
	NORMAL_MAP_DEPTH = .7;
	AO = orm.r * (1. - .5 * seam);
	ROUGHNESS = mix(max(.74, orm.g), .33 + .26 * wear, damp * (1. - seam));
	SPECULAR = mix(.25, .45, damp);
	METALLIC = orm.b;
}
