shader_type spatial;

uniform sampler2D glass : source_color;
uniform sampler2D relief : hint_normal;
uniform sampler2D rough;
uniform sampler2D metal;
uniform vec3 light_color : source_color;
uniform int lens;
instance uniform int lit = 0;
varying vec2 axis;

void vertex() {
	axis = normalize(MODEL_MATRIX[2].xz);
}

void fragment() {
	// The hand and walking figure occupy the same display.
	if (lens >= 3 && lens != lit) {
		discard;
	}
	ALBEDO = texture(glass, UV).rgb * (0.012 + 0.045 * light_color);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.07;
	ROUGHNESS = 0.29 + texture(rough, UV).r * 0.36;
	METALLIC = texture(metal, UV).r * 0.04;
	if (lens == lit) {
		// Resolve individual diodes up close, one luminous disc at a distance.
		vec2 cell = UV * 62.0;
		float blur = smoothstep(0.15, 0.7, length(fwidth(cell)));
		float dot_mask = smoothstep(0.31, 0.49, length(fract(cell) - 0.5));
		// Screen out Columbus's diagonal traffic beyond 20 degrees in
		// azimuth, without dimming overhead lights on the steep approaches.
		vec2 sight = (mat3(INV_VIEW_MATRIX) * VIEW).xz;
		float cutoff = smoothstep(0.94, 0.966, dot(sight, axis) / max(length(sight), 0.001));
		EMISSION = light_color * (lens < 3 ? 5.0 * cutoff : 2.8)
			* mix(1.25 - dot_mask, 1.0, blur);
	}
}
