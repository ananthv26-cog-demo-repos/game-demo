shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

varying float splash;
varying float opacity;
varying float scatter;

void vertex() {
	splash = INSTANCE_CUSTOM.x;
	float strength = INSTANCE_CUSTOM.y;
	scatter = strength * 2.0 - 1.0;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(mat3(MODEL_MATRIX) * vec3(INSTANCE_CUSTOM.z, 1.0, INSTANCE_CUSTOM.w));
	vec3 eye = CAMERA_POSITION_WORLD - center;
	float dist = length(eye);
	vec3 side = normalize(cross(eye, axis));
	float width = 0.007 + 0.005 * strength;
	float stretch = 0.13 + 0.14 * strength;
	opacity = smoothstep(0.65, 2.8, dist) * (1.0 - smoothstep(20.0, 48.0, dist));
	if (splash >= 0.0) {
		width = (0.025 + 0.086 * splash) * (0.7 + strength * 0.6);
		stretch = 0.048 + strength * 0.026;
		opacity *= (1.0 - splash) * 0.47;
	} else {
		opacity *= 0.22 + strength * 0.28;
	}
	vec3 world = center + side * VERTEX.x * width + axis * VERTEX.y * stretch;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float profile = (1.0 - abs(q.x)) * (1.0 - q.y * q.y);
	if (splash >= 0.0) {
		vec2 spray = vec2(abs(q.x) - 0.54 + 0.18 * q.y, q.y - scatter * q.x);
		profile = max(0.0, 1.0 - dot(spray, spray * vec2(26.0, 2.8)));
		profile *= 0.7 + scatter * q.x * 0.5;
	}
	ALBEDO = vec3(0.56, 0.73, 0.83);
	EMISSION = vec3(0.15, 0.22, 0.30);
	ROUGHNESS = 0.28;
	ALPHA = opacity * profile;
}
