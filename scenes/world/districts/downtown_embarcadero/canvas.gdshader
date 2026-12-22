shader_type spatial;
render_mode cull_disabled;
uniform sampler2D base : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D surface;
uniform vec3 stripe : source_color;
varying float canopy;

void vertex() {
	canopy = smoothstep(0.49, 0.56, VERTEX.y);
}

void fragment() {
	vec3 paint = texture(base, UV).rgb;
	vec3 fabric = mix(stripe, vec3(0.67, 0.6, 0.52), smoothstep(0.32, 0.64, paint.b));
	ALBEDO = mix(paint, fabric * paint.r, canopy);
	NORMAL_MAP = texture(relief, UV).rgb;
	vec3 arm = texture(surface, UV).rgb;
	ROUGHNESS = mix(arm.g, 0.88, canopy);
	METALLIC = arm.b * (1.0 - canopy);
}
