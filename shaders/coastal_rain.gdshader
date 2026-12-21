shader_type particles;
render_mode disable_velocity;

#include "road_rain.gdshaderinc"

void process() {
	// 44 x 148 cells span both sidewalks and the first 74 m of street.
	vec2 cell = vec2(float(INDEX % 44u) - 22.0, float(INDEX / 44u));
	float clock = rain_clock(cell, TIME);
	float age = fract(clock) * PERIOD;
	float strength = hash2(cell + 7.64);
	bool splash = age < 0.1 && abs(cell.x + 0.5) < 15.0;
	vec2 target = impact(cell, floor(clock) + (splash ? 0.0 : 1.0));
	float height = (PERIOD - age) * (8.0 + strength * 3.8);
	vec3 upwind = vec3(0.13 + strength * 0.055, 1.0, 0.21);
	vec3 center = vec3(target.x, 0.0, target.y);
	if (splash) {
		center.y = 0.01 + 0.03 * sin(age * 10.0 * PI);
	} else {
		center += upwind * height;
	}
	TRANSFORM[3] = vec4(center, 1.0);
	CUSTOM = vec4(splash ? age * 10.0 : -1.0, strength, upwind.x, upwind.z);
}
