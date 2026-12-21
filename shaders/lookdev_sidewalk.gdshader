shader_type spatial;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shops : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float grade;
uniform bool wet;
uniform bool has_shop;
uniform vec2 threshold;
varying vec3 position;

void vertex() {
	position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (has_shop && position.x > 9.0) {
		// Ease into a level landing across the 2.4 m door, leaving the curb untouched.
		float offset = position.z - threshold.x;
		float span = 1.0 - smoothstep(1.5, 3.6, abs(offset));
		float weight = span * smoothstep(9.0, 10.65, position.x);
		float delta = (threshold.y - position.z * grade - 0.18 * sqrt(1.0 + grade * grade)) * weight;
		VERTEX += (inverse(MODEL_MATRIX) * vec4(0.0, delta, 0.0, 0.0)).xyz;
		position.y += delta;
	}
}

// Intersect the wet slab's reflected ray with the stepped shopfronts.
// Sample their atlas directly, including storefronts outside the screen.
vec3 shop_light(vec3 ray) {
	float side = sign(position.x);
	float travel = (11.11 - abs(position.x)) / max(ray.x * side, 0.001);
	vec3 hit = position + ray * travel;
	float row = round((7.0 - hit.z) / 9.0);
	float center = 7.0 - row * 9.0;
	float x = side * (hit.z - center);
	float height = hit.y - center * grade - 0.15;
	vec2 pane = vec2((x - sign(x) * 2.05) / 4.08, (1.94 - height) / 2.8);
	float frame = 1.0 - smoothstep(0.45, 0.51, max(abs(pane.x), abs(pane.y)));
	float room = mod((row + (side > 0.0 ? 3.0 : 0.0)) * 3.0 + step(0.0, x), 8.0);
	vec2 tile = vec2(mod(room, 2.0), floor(room * 0.5));
	vec2 uv = (tile + 0.5 + clamp(pane, vec2(-0.5), vec2(0.5)) * 0.69) / vec2(2.0, 4.0);
	vec3 light = textureLod(shops, uv, 3.5 + min(travel * 0.15, 2.5)).rgb;
	float visible = step(0.0, row) * step(row, 8.0) * step(0.0, ray.x * side);
	return light * vec3(1.0, 0.78, 0.58) * frame * visible;
}

void fragment() {
	vec2 p = vec2(abs(position.x) - 7.62, position.z);
	vec2 uv = p / 1.7;
	vec2 joint = abs(fract(p / vec2(1.74, 1.5) + 0.5) - 0.5);
	float seam = min(joint.x, joint.y);
	float slab = smoothstep(0.001, 0.006 + fwidth(seam), seam);
	vec3 stone = texture(base_map, uv).rgb;
	vec3 grain = texture(normal_map, uv).rgb;
	float rough = texture(rough_map, uv).r;
	float puddle = smoothstep(0.37, 0.62, texture(base_map, p * 0.29).r + stone.r * 0.25);
	float film = wet ? 0.55 + 0.45 * puddle : 0.0;
	ALBEDO = stone * vec3(0.42, 0.45, 0.48) * (0.4 + 0.6 * slab) * (1.0 - 0.54 * film);
	METALLIC = texture(arm_map, uv).b;
	ROUGHNESS = mix(0.47 + rough * 0.45, 0.065 + 0.06 * rough, film);
	NORMAL_MAP = grain;
	NORMAL_MAP_DEPTH = mix(0.75, 0.12, film);
	if (wet && (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y > 0.9) {
		vec3 eye = normalize(CAMERA_POSITION_WORLD - position);
		vec3 up = normalize(vec3(0.0, 1.0, -grade));
		vec3 ripple = vec3(grain.x - 0.5, 0.0, grain.y - 0.5) * (0.37 - 0.23 * puddle);
		vec3 ray = reflect(-eye, normalize(up + ripple));
		float fresnel = 0.1 + 0.55 * pow(1.0 - clamp(dot(eye, up), 0.0, 1.0), 4.0);
		EMISSION = shop_light(ray) * fresnel * film * slab;
	}
}
