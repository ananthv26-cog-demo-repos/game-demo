shader_type fog;

// Breaks above the Market corridor leave the sea-level fog bank intact.
void fog() {
	vec3 fade = smoothstep(vec3(0.0), vec3(0.105, 0.03, 0.105), min(UVW, 1.0 - UVW));
	vec3 q = WORLD_POSITION * vec3(0.15, 0.25, 0.10);
	float layer = sin(q.x + cos(q.y)) + cos(q.z + sin(q.y + q.x));
	DENSITY = -0.011 * fade.x * fade.y * fade.z * smoothstep(-1.8, 0.25, layer);
}
