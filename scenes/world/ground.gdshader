shader_type spatial;

uniform sampler2D cover : filter_linear_mipmap, repeat_disable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_normal : hint_normal;
uniform sampler2D asphalt_arm;
uniform sampler2D concrete : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete_normal : hint_normal;
uniform sampler2D concrete_arm;
uniform sampler2D streets : filter_nearest, repeat_disable;
varying vec2 xz;
varying vec2 square;

void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	square = VERTEX.xz / 4.0;
}

// A capsule per block. Min distance cuts the curb out across every intersecting
// carriageway. Retain the winning block's transverse and longitudinal metres.
struct Street {
	float edge;
	float across;
	float along;
	float end_dist;
	float width;
	float crossing;
	bool one_way;
	bool approaching;
};

Street street_at(vec2 p) {
	Street s = Street(100.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false);
	if (textureSize(streets, 0).y <= 64) {
		return s;
	}
	ivec4 ids = ivec4(texelFetch(streets, clamp(ivec2(square), ivec2(0), ivec2(63)), 0));
	int overflow = -ids.x;
	int count = overflow > 0 ? ids.y : 4;
	float mask_dist = 100.0;
	for (int i = 0; i < count; i++) {
		if (overflow > 0 && i % 4 == 0) {
			int offset = overflow + i / 4;
			ids = ivec4(texelFetch(streets, ivec2(offset % 64, offset / 64), 0));
		}
		int id = ids[i % 4] - 1;
		if (id < 0) { break; }
		ivec2 address = ivec2(2 * (id % 32), 64 + id / 32);
		vec4 line = texelFetch(streets, address, 0);
		vec4 profile = texelFetch(streets, address + ivec2(1, 0), 0);
		vec2 d = p - line.xy;
		float t = dot(d, line.zw);
		float x = dot(d, vec2(-line.w, line.z));
		float end_dist = min(t, profile.x - t);
		float distance_to_line = length(vec2(x, min(end_dist, 0.0)));
		float edge = distance_to_line - abs(profile.y);
		if (profile.z < 0.0) {
			if (edge < 0.0) {
				mask_dist = min(mask_dist, distance_to_line);
			}
			continue;
		}
		if (edge < s.edge) {
			bool start = t < profile.x * 0.5;
			s = Street(edge, abs(x), t, end_dist, abs(profile.y), start ? profile.z : profile.w,
					profile.y < 0.0, profile.y < 0.0 ? !start : (start ? x < 0.0 : x > 0.0));
		}
	}
	// Where corridors overlap, keep the closer centreline's paint, never a curb.
	if (mask_dist < 100.0 && (mask_dist < s.edge + s.width || s.edge >= -0.4)) {
		s.edge = 100.0;
	}
	return s;
}

float stripe(float x, float radius, float aa) {
	return 1.0 - smoothstep(radius - aa, radius + aa, abs(x));
}

void fragment() {
	vec3 mask = texture(cover, (xz + vec2(8192.0, 4096.0)) / 9216.0).rgb;
	float road = smoothstep(0.36, 0.64, mask.r);
	vec2 tile = xz / 4.0;
	vec3 base = texture(concrete, tile).rgb;
	float waterfront = 1.0 - smoothstep(240.0, 460.0, length(xz));
	vec3 tint = mix(vec3(0.23, 0.55, 0.22), vec3(0.83, 0.79, 0.76), max(mask.g, waterfront));
	tint *= 1.0 - mask.b * 0.24;

	Street s = street_at(xz);
	float aa = clamp(0.48 * length(fwidth(xz)), 0.003, 0.23);
	float detail = 1.0 - smoothstep(1.6, 3.0, s.edge);
	float ramp = stripe(s.end_dist - 8.5, 1.6, aa + 0.45) * step(0.5, s.crossing);
	float gutter = stripe(s.edge + 0.19, 0.23, aa);
	float curb = stripe(s.edge - 0.09, 0.11, aa);
	road = mix(road, 1.0 - smoothstep(-0.40 - aa, -0.40 + aa, s.edge), detail);
	tint = mix(tint, vec3(0.82, 0.79, 0.72), detail);
	vec3 tar = texture(asphalt, tile).rgb;
	vec3 arm = mix(texture(concrete_arm, tile).rgb, texture(asphalt_arm, tile).rgb, road);
	vec3 albedo = mix(base * tint, tar * 0.62, road);
	float rough = max(0.12, arm.g * (1.0 - 0.66 * road));

	if (detail > 0.0) {
		float x = s.across;
		float d = s.end_dist;
		float approach = smoothstep(10.9, 11.1, d);
		float parking = step(5.5, s.width);
		float rub = stripe(abs(x - 1.75) - 0.84, 0.24, aa + 0.19);
		albedo *= 1.0 - 0.20 * rub * road * smoothstep(3.0, 10.0, d);
		rough *= 1.0 - 0.14 * rub * road;

		// Cast concrete gutter pan, jointed sidewalk, dark toe and sunlit curb nose.
		float joint = stripe(mod(s.along + 0.75, 1.5) - 0.75, 0.012, aa);
		float seam = stripe(mod(s.edge + 0.57, 1.5) - 0.75, 0.012, aa);
		albedo *= 1.0 - 0.52 * max(joint, seam) * (1.0 - road) * detail;
		albedo *= 1.0 - 0.46 * gutter;
		albedo *= 1.0 - 0.55 * stripe(s.edge + 0.40, 0.022, aa);
		float lip = curb * (1.0 - ramp);
		float red = smoothstep(9.9, 10.4, d) * (1.0 - smoothstep(15.9, 16.0, d));
		albedo = mix(albedo, base * mix(vec3(1.18), vec3(1.0, 0.065, 0.035), red), lip);
		albedo *= 1.0 - 0.82 * stripe(s.edge + 0.034, 0.048, aa + 0.015) * (1.0 - ramp);

		// Opposing traffic gets double yellow; one-way blocks get broken white.
		float yellow = s.one_way ? 0.0 : stripe(x - 0.113, 0.052, aa) * approach;
		float white = s.one_way ? stripe(x, 0.066, aa) * stripe(mod(s.along, 9.0) - 4.5, 1.5, aa) * approach : 0.0;
		float ticks = stripe(mod(s.along, 6.25) - 3.125, 0.056, aa) * stripe(x - 3.64, 0.34, aa);
		float boundary = stripe(x - 3.36, 0.054, aa);
		white = max(white, max(ticks, boundary) * parking * smoothstep(13.0, 13.2, d));
		if (s.crossing > 0.5) {
			float crosswalk = s.crossing > 1.5
					? stripe(mod(x + 0.5, 1.0) - 0.5, 0.27, aa) * stripe(d - 8.5, 1.52, aa)
					: stripe(abs(d - 8.5) - 1.42, 0.115, aa);
			float stop = s.approaching ? stripe(d - 10.98, 0.20, aa) * step(x, parking > 0.0 ? 3.4 : 3.7) : 0.0;
			white = max(white, max(crosswalk, stop));
		}
		float wear = smoothstep(0.25, 0.91, arm.r) * (0.76 + 0.24 * arm.g);
		float paint = max(yellow, white) * wear * road * (1.0 - 0.28 * rub);
		albedo = mix(albedo, mix(vec3(0.74, 0.73, 0.66), vec3(0.94, 0.54, 0.035), yellow), paint);
		rough = mix(rough, arm.g * 0.64, paint);
	}
	ALBEDO = albedo;
	NORMAL_MAP = mix(texture(concrete_normal, tile).rgb, texture(asphalt_normal, tile).rgb, road);
	AO = arm.r;
	ROUGHNESS = rough;
	METALLIC = arm.b;
}
