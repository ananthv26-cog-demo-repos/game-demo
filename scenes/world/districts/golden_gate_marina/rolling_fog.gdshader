shader_type fog;

void fog() {
	vec3 q = WORLD_POSITION * vec3(.021, .085, .037);
	float t = TIME * 0.125;
	float curl = sin(q.x - t + sin(q.z + t)) + cos(q.x * 2.4 - t * 2.4 + q.y + q.z);
	float wisp = smoothstep(-1.2, 1.6, curl) * (1.0 - smoothstep(0.08, 0.5, abs(UVW.y - .5)));
	DENSITY = .017 * wisp;
	ALBEDO = vec3(.88, .91, 1.);
}
