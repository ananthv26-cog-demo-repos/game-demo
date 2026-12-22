shader_type spatial;
render_mode cull_disabled, depth_draw_never;

uniform sampler2D ripples : hint_normal, repeat_enable;
uniform sampler2D albedo : source_color, repeat_enable;
uniform sampler2D arm : repeat_enable;
uniform bool spray = false;
varying vec2 basin;
varying float sparkle;

void vertex() {
	if (spray) {
		// Each group of 32 drops feeds 16 outlets on each of two bowls.
		float i = float(INSTANCE_ID);
		float upper = mod(floor(i / 16.0), 2.0);
		float angle = mod(i, 16.0) * 0.392699;
		vec3 seed = fract(i * vec3(0.618034, 0.78913, 0.35358)) - 0.5;
		float phase = fract(seed.x + TIME * (1.78 + upper * 0.42 + seed.z * 0.06));
		float travel = min(phase * 1.18, 1.0);
		float splash = max(phase * 1.18 - 1.0, 0.0) / 0.18;
		float spread = 0.022 + travel * travel * 0.12 + splash * 0.18;
		angle += seed.y * spread;
		float radius = mix(1.1, 0.54, upper) + travel * mix(0.54, 0.28, upper) + seed.z * spread;
		float height = mix(1.795, 2.65, upper) + travel * 0.14
				- travel * travel * mix(1.45, 0.97, upper) + splash * (1.0 - splash) * (0.46 + seed.y * 0.45);
		vec3 center = vec3(cos(angle) * radius, height, sin(angle) * radius);
		float length_scale = mix(0.006 + 0.047 * travel, 0.009, step(0.001, splash));
		vec3 right = (inverse(MODELVIEW_MATRIX) * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
		VERTEX = center + right * VERTEX.x * (0.019 + seed.z * 0.014)
				+ vec3(0.0, VERTEX.y * length_scale, 0.0);
		sparkle = 0.5 + 0.5 * sin(46.0 * phase + i);
		basin = center.xz;
	} else {
		basin = VERTEX.xz + vec2(0.0, 24.0);
		sparkle = 0.0;
	}
}

void fragment() {
	vec2 uv = basin * 0.72;
	vec3 maps = texture(arm, uv).rgb;
	vec3 bump = texture(ripples, uv + TIME * vec2(-0.12, 0.16)).rgb;
	ALBEDO = texture(albedo, uv).rgb;
	METALLIC = maps.b;
	ROUGHNESS = maps.g * 0.28;
	NORMAL_MAP = bump;
	if (spray) {
		float edge = 1.0 - smoothstep(0.16, 0.5, length(UV - 0.5));
		ALPHA = edge * (0.22 + 0.48 * sparkle);
		EMISSION = vec3(0.73, 0.89, 1.0) * (0.24 + sparkle * sparkle * 0.94);
	} else {
		float angle = round(atan(basin.y, basin.x) / 0.392699) * 0.392699;
		vec2 impact = vec2(cos(angle), sin(angle)) * (COLOR.r > 0.1 ? 0.82 : 1.64);
		float distance_to_jet = distance(basin, impact);
		float foam = 1.0 - smoothstep(0.03, 0.17, distance_to_jet + bump.x * 0.07);
		float rings = cos(64.0 * distance_to_jet - TIME * 12.0 + bump.y * 6.0);
		ALBEDO = mix(ALBEDO * COLOR.rgb, vec3(0.8, 0.93, 0.97), foam * bump.y);
		NORMAL_MAP_DEPTH = 1.0 + rings * 0.65;
		ALPHA = 0.87;
	}
}
