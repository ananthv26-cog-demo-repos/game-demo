shader_type sky;

uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform float dusk_energy = 0.21;
uniform float night : hint_range(0.0, 1.0) = 1.0;
uniform float daylight : hint_range(0.0, 1.0) = 0.0;

void sky() {
	vec3 clouds = texture(panorama, SKY_COORDS).rgb;
	// Keep cloud detail without the HDR sunset hotspot in the sky radiance map.
	float luma = dot(clouds, vec3(0.2126, 0.7152, 0.0722));
	float cover = luma / (1.3 + luma);
	float horizon = exp(-abs(EYEDIR.y) * 8.0);
	vec3 moonlight = vec3(0.020, 0.046, 0.105) * cover;
	vec3 city_glow = vec3(0.091, 0.102, 0.125) * horizon * (0.6 + cover);
	// Twilight radiance falls faster than the lights come on.
	float twilight = 1.0 - night;
	vec3 evening = mix(moonlight + city_glow, clouds * dusk_energy, twilight * twilight);
	vec3 blue = mix(vec3(0.09, 0.32, 0.74), vec3(0.83, 0.91, 1.0), horizon);
	vec3 day = mix(blue, vec3(1.0), cover * 0.65);
	COLOR = mix(evening, day, daylight);
}
