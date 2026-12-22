shader_type spatial;
render_mode cull_disabled;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal;
uniform sampler2D metal_rough;
uniform float phase;
uniform float power = 1.0;
uniform vec3 pivot;
uniform mat3 gimbal;
varying vec3 local;

void vertex() {
	// In the imported mesh the nose is -X and the fans straddle Z.
	local = VERTEX;
	// The spotlight and body share a single imported mesh. Turn the projector
	// below the mounting collar with the light, leaving the pylon in place.
	float weight = 1.0 - smoothstep(-0.11, -0.06, VERTEX.y);
	VERTEX = mix(VERTEX, pivot + gimbal * (VERTEX - pivot), weight);
	NORMAL = mix(NORMAL, gimbal * NORMAL, weight);
	TANGENT = mix(TANGENT, gimbal * TANGENT, weight);
	BINORMAL = mix(BINORMAL, gimbal * BINORMAL, weight);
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
	float side = step(0.0, local.z);
	float pulse = smoothstep(0.25, 0.85, sin(TIME * 5.0 + side * PI + phase));
	vec3 lamp = mix(vec3(1.0, 0.016, 0.035), vec3(0.015, 0.23, 1.0), side);
	EMISSION = lamp * strip * (1.8 + pulse * 16.0);
	float lens = 1.0 - smoothstep(0.10, 0.126, length(local.yz - vec2(-0.305, 0.0)));
	EMISSION += vec3(6.0, 9.0, 12.0) * power * lens * (1.0 - smoothstep(-0.73, -0.70, local.x));
}
