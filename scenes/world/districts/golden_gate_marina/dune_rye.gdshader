shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform sampler2D blade : source_color;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform vec2 observer;
varying float wheat;
varying vec2 st;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	float gust = sin(dot(p.xz, vec2(.86, .49)) - TIME * 2.8);
	float ripple = sin(dot(p.xz, vec2(4.6, 2.3)) - TIME * 5.4);
	vec2 wind = vec2(.075, .024) * (1. + .77 * gust + .25 * ripple);
	vec2 away = p.xz - observer;
	vec2 push = away * (1. - smoothstep(.16, .83, length(away)));
	vec2 offset = (wind + push) * UV.y * UV.y;
	VERTEX += transpose(MODEL_NORMAL_MATRIX) * vec3(offset.x, -.45 * length(push) * UV.y, offset.y);
	wheat = clamp(.55 * COLOR.r + .25 + .24 * sin(p.x + p.z) + .13 * UV.y, 0., 1.);
	st = UV * vec2(.019, .24) + MODEL_MATRIX[3].xz * .25;
}

void fragment() {
	vec3 orm = texture(arm, st).rgb;
	vec3 gold = mix(vec3(.24, .46, .22), vec3(1., .64, .24), wheat);
	ALBEDO = gold * (.36 + texture(blade, st).rgb * 1.3) * (.28 + .72 * UV.y);
	BACKLIGHT = ALBEDO * .67;
	NORMAL_MAP = texture(relief, st).rgb;
	NORMAL_MAP_DEPTH = .19;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	AO = orm.r;
}
