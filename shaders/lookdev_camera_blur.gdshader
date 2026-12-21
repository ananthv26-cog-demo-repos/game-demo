shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 smear;

void fragment() {
	vec3 result = vec3(0.0);
	for (int tap = 0; tap < 7; tap++) {
		float t = float(tap) / 6.0 - 0.5;
		result += texture(scene_color, SCREEN_UV + smear * t).rgb;
	}
	COLOR = vec4(result / 7.0, 1.0);
}
