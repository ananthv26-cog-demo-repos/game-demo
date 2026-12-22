// Pane coordinates and eye direction are right/down. Keep this pass opaque:
// Forward+ can still reflect the live scene in the glass, without a screen copy.
uniform sampler2D window_layers : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D window_returns : source_color, filter_linear_mipmap, repeat_disable;

vec2 window_tile(float tile, vec2 uv, float lod) {
	vec2 border = exp2(lod) / vec2(512.0, 256.0);
	return vec2(mod(tile, 4.0), floor(tile * 0.25)) + clamp(uv, border, 1.0 - border);
}

// A low-frequency opposite street for off-screen rays, not a second scene render.
vec3 street_glint(vec2 eye, float facing, float distance_m, float night) {
	vec2 dir = eye / max(0.12, facing);
	vec2 uv = vec2(fract(0.45 - dir.x * 0.11), clamp(0.64 - dir.y * 0.48, 0.04, 0.96));
	float lod = clamp(log2(1.0 + 0.14 * distance_m + 2.0 * dot(dir, dir)), 1.1, 4.5);
	vec3 across = textureLod(window_returns, vec2(uv.x, 0.5 + uv.y * 0.5), lod).rgb;
	float fresnel = 1.0 - clamp(facing, 0.0, 1.0);
	float reflectance = 0.069 + 0.41 * fresnel * fresnel;
	return across * reflectance * mix(vec3(0.79, 0.93, 1.0), vec3(0.18, 0.24, 0.37), night);
}

// Slots 0–7: shops, 8–11: homes, 12–15: offices. The cutouts and the room
// envelope meet the view ray at independent depths behind the exterior sash.
vec3 window_light(vec2 pane_uv, vec2 eye, float facing, float distance_m,
		float aspect, float slot, float seed, float night, float light) {
	bool shop = slot < 8.0;
	bool office = slot >= 12.0;
	vec3 tint = mix(vec3(1.0, 0.76, 0.53), vec3(0.62, 0.86, 1.0), seed);
	float far = smoothstep(56.0, 104.0, distance_m);
	vec3 average = tint * (shop ? 0.20 : 0.32) * light;
	if (far >= 1.0) return average;

	vec2 entry = 0.5 + (pane_uv - 0.5) * vec2(clamp(aspect * 0.56, 0.42, 0.99), 0.97);
	vec2 ray = -eye * vec2(0.55, 1.0) * (0.78 + 0.25 * seed) / max(0.07, facing);
	vec2 travel = (0.5 - sign(ray) * (entry - 0.5)) / max(abs(ray), vec2(0.0001));
	float depth = min(1.0, min(travel.x, travel.y));
	vec2 hit = entry + ray * depth;
	float lod = clamp(log2((distance_m + 1.0) * 0.115 / max(0.32, facing)), 0.0, 4.5);
	vec3 room;
	if (depth >= 1.0) {
		room = textureLod(window_layers, window_tile(slot, hit, lod) / vec2(4.0, 8.0), lod).rgb;
	} else {
		bool side = travel.x < travel.y;
		float finish = side ? mod(slot + floor(seed * 4.0), 4.0)
			: (hit.y < 0.5 ? (office ? 7.0 : 6.0) : 4.0 + mod(slot, 2.0));
		vec2 surface = side ? vec2(depth, hit.y) : vec2(hit.x, depth);
		if (finish == 6.0) {
			// Eight residential ceilings share this tile with the shop ceiling on the right.
			float variant = slot - 8.0 + 4.0 * step(0.5, seed);
			vec2 origin = shop ? vec2(384.0, 0.0)
				: vec2(96.0 * mod(variant, 4.0), 128.0 * floor(variant * 0.25));
			vec2 size = shop ? vec2(128.0, 256.0) : vec2(96.0, 128.0);
			lod = clamp(lod - 1.5, 0.0, 3.0);
			vec2 pad = vec2(exp2(lod));
			surface = (origin + clamp(surface * size, pad, size - pad)) / vec2(512.0, 256.0);
		}
		room = textureLod(window_returns, window_tile(finish, surface, lod) * 0.25, lod).rgb;
		room *= 0.46 + 0.41 * smoothstep(0.0, 0.48, depth);
	}
	float front = 0.15 + 0.13 * seed;
	if (depth > front) {
		vec2 layer = entry + ray * front;
		if (seed > 0.56) layer.x = 1.0 - layer.x;
		vec4 objects = textureLod(window_layers, window_tile(slot + 16.0, layer, lod) / vec2(4.0, 8.0), lod);
		room = mix(room, objects.rgb * 1.24, objects.a);
	}
	// A blind close to the glass moves less than the furniture behind it.
	float valance = shop ? 0.04 + 0.13 * seed : seed * seed * 0.91;
	float y = entry.y + ray.y * 0.056;
	float blind = 1.0 - smoothstep(valance - 0.006, valance + 0.006, y);
	float slat = mix(0.7 + 0.3 * sin(169.65 * y), 0.7, smoothstep(18.0, 49.0, distance_m));
	room = mix(room, tint * (0.12 + 0.12 * seed) * slat, blind);
	float jamb = smoothstep(0.0, 0.08, depth);
	vec3 through = room * mix(vec3(1.0), tint, 0.44) * light * (0.22 + 0.78 * jamb);
	return mix(through * smoothstep(0.04, 0.50, facing) + street_glint(eye, facing, distance_m, night), average, far);
}
