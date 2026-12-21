shader_type spatial;
render_mode cull_disabled;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal;
uniform sampler2D metal_rough;
uniform float phase;
varying float port;

void vertex() {
	// In the imported mesh the nose is -X and the fans straddle Z.
	port = VERTEX.z;
}

void fragment() {
	vec3 base = texture(paint, UV).rgb;
	vec2 properties = texture(metal_rough, UV).gb;
	ALBEDO = base;
	NORMAL_MAP = texture(bump, UV).rgb;
	ROUGHNESS = properties.x;
	METALLIC = properties.y;
	// Illuminate just the cyan running strips, not the navy paint or the badge.
	float strip = smoothstep(0.035, 0.22, min(base.g, base.b) - base.r);
	float side = step(0.0, port);
	float pulse = smoothstep(0.25, 0.85, sin(TIME * 5.0 + side * PI + phase));
	vec3 lamp = mix(vec3(1.0, 0.016, 0.035), vec3(0.015, 0.23, 1.0), side);
	EMISSION = lamp * strip * (1.8 + pulse * 16.0);
}
