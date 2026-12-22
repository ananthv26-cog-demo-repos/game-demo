shader_type spatial;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform vec2 origin;
uniform vec2 extent;
varying vec2 pos;

void vertex() {
	pos = VERTEX.xz - origin;
}

void fragment() {
	vec2 border = extent - abs(pos);
	float edge = min(border.x, border.y);
	if (edge < 0.0) discard;
	vec2 tile = pos / 3.8;
	vec3 grain = texture(stone, tile).rgb;
	vec3 wear = texture(arm, tile).rgb;
	vec2 block = pos / vec2(0.49, 0.245);
	block.x += mod(floor(block.y), 2.0) * 0.5;
	vec2 id = floor(block);
	float shade = fract(sin(dot(id,vec2(46.63, 28.71))) * 1543.972);
	vec2 bevel = (0.5 - abs(fract(block) - 0.5)) * vec2(2.0, 1.0);
	float joint = min(bevel.x, bevel.y);
	float aa = min(fwidth(joint), 0.18);
	float amount = smoothstep(0.002, 0.023 + aa * 0.38, joint);
	vec3 tint = mix(vec3(0.25, 0.25, 0.265), vec3(0.49, 0.43, 0.41), shade);
	if (edge < 0.36 || abs(abs(pos.y) - 1.47) < 0.122) {
		tint = vec3(0.22, 0.25, 0.26);
	}
	float damp = smoothstep(0.29, 0.63, texture(stone, pos / 14.0).r);
	ALBEDO = grain * tint * mix(0.55, 1.0, amount) * mix(0.58, 1.1, damp);
	vec3 normal = texture(relief, tile).rgb;
	normal.xy += sign(fract(block) - 0.5) * vec2(1.0, -1.0) * (1.0 - smoothstep(vec2(0.0), vec2(0.052), bevel)) * 0.19;
	NORMAL_MAP = normal;
	AO = wear.r * mix(0.5, 1.0, amount);
	SPECULAR = 0.23;
	ROUGHNESS = clamp(wear.g * mix(0.71, 1.0, damp), 0.51, 0.94);
	METALLIC = wear.b;
}
