shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled;

varying vec2 footprint;

void vertex() {
	footprint = VERTEX.xz;
}

void fragment() {
	// Occlusion mask in metres, aligned to the EV's axles and pitched with the car.
	vec2 tread = vec2(abs(footprint.x) - 0.89, footprint.y - (footprint.y < 0.0 ? -1.60 : 1.42));
	float tire = 1.0 - smoothstep(0.36, 1.0, length(tread / vec2(0.31, 0.43)));
	vec2 edge = smoothstep(vec2(0.64, 1.39), vec2(1.52, 2.68), abs(footprint));
	float chassis = (1.0 - edge.x) * (1.0 - edge.y);
	ALBEDO = vec3(0.001, 0.002, 0.004);
	ALPHA = mix(0.66 * chassis, 0.97, tire);
}
