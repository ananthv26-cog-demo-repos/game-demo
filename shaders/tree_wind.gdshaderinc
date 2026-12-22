// Wood and foliage sample the same travelling gust at branch junctions.
vec3 branch_sway(vec3 world, float height, float time) {
	float swell = sin(dot(world.xz, vec2(0.28, 0.13)) - time * 1.35);
	float gust = sin(dot(world.xz, vec2(0.86, 0.49)) - time * 2.8);
	float flex = smoothstep(1.6, 6.0, height) * min(height, 16.0);
	return vec3(0.008, 0.0, 0.003) * flex * (swell + 0.32 * gust);
}
