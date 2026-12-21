shader_type spatial;

uniform sampler2D glass : source_color;
uniform sampler2D relief : hint_normal;
uniform sampler2D rough;
uniform sampler2D metal;
uniform vec3 light_color : source_color;
uniform int lens;
instance uniform int lit = 0;
varying vec3 axis;

void vertex() {
	axis = normalize(MODELVIEW_MATRIX[2].xyz);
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
		float cutoff = smoothstep(0.64, 0.89, dot(VIEW, axis));
		EMISSION = light_color * (lens < 3 ? 7.0 * cutoff : 2.8)
			* mix(1.25 - dot_mask, 1.0, blur);
	}
}
