shader_type spatial;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 paint : source_color;
uniform bool brick;
uniform bool enamel;
uniform float grade;

varying vec3 local;
varying vec3 world;

void vertex() {
	local = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Anchor weathering to the street, not to the repeating texture tiles.
	vec2 p = world.zy + world.x * vec2(0.53, 0.31);
	float flecks = texture(grain, p * 1.5).r;
	float streak = texture(grain, p * vec2(1.16, 0.056)).r;
	float stain = smoothstep(0.225, 0.322, streak + 0.5 * (flecks - 0.26));
	float height = world.y - world.z * grade - 0.18;
	float splash = 1.0 - smoothstep(0.04, 0.24 + 0.42 * stain, height);
	// Upper sills start at 4.6 m, repeating on the 3.4 m floor pitch.
	float fall = mod(4.60 - local.y, 3.4);
	float runoff = (1.0 - smoothstep(0.0, 0.95, fall)) * step(3.5, local.y);
	float pipe = 1.0 - smoothstep(0.04, 0.27, abs(abs(local.x) - 4.16));
	float wear = clamp(stain * (0.12 + 0.73 * runoff + 0.51 * pipe)
			+ splash * (0.42 + 0.42 * stain), 0.0, 1.0);
	vec2 uv = brick ? UV : p * 0.52;
	vec3 arm = texture(arm_map, uv).rgb;
	vec3 base = texture(base_map, uv).rgb * paint.rgb;
	float chip = smoothstep(0.316, 0.386, flecks + 0.049 * wear);
	if (enamel) {
		base = mix(base, vec3(0.18, 0.098, 0.055), chip * 0.65);
	}
	ALBEDO = base * mix(vec3(1.0), vec3(0.44, 0.30, 0.22), wear);
	AO = arm.r;
	ROUGHNESS = clamp(arm.g * (enamel ? 0.57 : 1.0) + 0.24 * chip - 0.16 * splash, 0.16, 1.0);
	METALLIC = arm.b;
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = enamel ? 0.48 : 1.0;
}
