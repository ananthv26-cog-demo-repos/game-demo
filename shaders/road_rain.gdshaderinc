// Half-meter cells in the sloped road's local XZ plane. Both the airborne
// drop and its surface wave use the same target and clock, without readback.
const float CELL = 0.5;
const float PERIOD = 1.6;

float hash2(vec2 point) {
	vec3 p = fract(point.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float rain_clock(vec2 cell, float time) {
	return time / PERIOD + hash2(cell + 21.93);
}

vec2 impact(vec2 cell, float cycle) {
	vec2 seed = cell + cycle * vec2(1.17, 0.36);
	return CELL * (cell + 0.24 + 0.52 * vec2(hash2(seed), hash2(seed.yx + 6.08)));
}
