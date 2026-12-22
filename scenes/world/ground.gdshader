shader_type spatial;

#include "res://shaders/road_rain.gdshaderinc"
#include "res://shaders/grass_steps.gdshaderinc"

instance uniform float wetness : hint_range(0, 1) = 1.0;
uniform sampler2D cover : filter_linear_mipmap, repeat_disable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_normal : hint_normal;
uniform sampler2D asphalt_arm;
uniform sampler2D concrete : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete_normal : hint_normal;
uniform sampler2D concrete_arm;
uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_n : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_arm : filter_linear_mipmap;
uniform sampler2D streets : filter_nearest, repeat_disable;
uniform vec2 market_axis;
uniform vec3 market_junctions;
varying vec2 xz;
varying vec2 square;
varying float height;

void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	height = VERTEX.y;
	square = VERTEX.xz / 4.0;
}

// A capsule per block. Min distance cuts the curb out across every intersecting
// carriageway. Retain the winning block's transverse and longitudinal metres.
struct Street {
	vec2 outward;
	vec2 from_corner;
	float edge;
	float across;
	float cross_axis;
	float along;
	float end_dist;
	float width;
	float crossing;
	bool one_way;
	bool approaching;
};

// A single longitudinal coordinate keeps the paint phase continuous through
// bends and across tiles. The two carriageways share one curb envelope.
vec2 section_at(int offset, float t) {
	vec3 previous = vec3(6.5, 0.0, 0.0);
	int count = 1;
	for (int i = 0; i < count; i++) {
		int pos = offset + i;
		vec4 knot = texelFetch(streets, ivec2(pos % 64, pos / 64), 0);
		if (i == 0) { count = int(knot.w); }
		if (t <= knot.x) {
			return mix(previous.yz, knot.yz, max(0.0, (t - previous.x) / (knot.x - previous.x)));
		}
		previous = knot.xyz;
	}
	return vec2(0.0);
}

Street street_at(vec2 p, out float cover_edge) {
	cover_edge = 100.0;
	Street s = Street(vec2(0.0), vec2(0.0), 100.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false);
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
		float axis = dot(d, vec2(-line.w, line.z));
		float x = axis;
		float width = abs(profile.y);
		float end_dist = min(t, profile.x - t);
		if (profile.w >= 4.0) {
			int offset = int(profile.w) / 4;
			vec2 section = section_at(offset, t);
			// The coarse asphalt mask follows the original splay beyond the
			// new curb. Replace it over the whole surveyed footprint.
			int pos = offset + 1;
			float reach = texelFetch(streets, ivec2(pos % 64, pos / 64), 0).w;
			// End the 3 m fade at the junction, not on the next block.
			cover_edge = min(cover_edge, max(abs(axis) - width - reach, 3.0 - end_dist));
			x -= section.x;
			width += section.y;
			profile.w = mod(profile.w, 4.0);
		}
		float distance_to_line = length(vec2(x, min(end_dist, 0.0)));
		float edge = distance_to_line - width;
		if (profile.z < 0.0) {
			if (edge < 0.0) {
				mask_dist = min(mask_dist, distance_to_line);
			}
			continue;
		}
		if (edge < s.edge) {
			bool start = t < profile.x * 0.5;
			s = Street(sign(x) * vec2(-line.w, line.z), start ? line.zw : -line.zw,
					edge, abs(x), abs(axis), t, end_dist, width, start ? profile.z : profile.w,
					profile.y < 0.0, profile.y < 0.0 ? !start : (start ? x < 0.0 : x > 0.0));
		}
	}
	// Where corridors overlap, keep the closer centreline's paint, never a curb.
	if (mask_dist < 100.0 && (mask_dist < s.edge + s.width || s.edge >= -0.4)) {
		s.edge = 100.0;
		cover_edge = 100.0;
	}
	return s;
}

float stripe(float x, float radius, float aa) {
	return 1.0 - smoothstep(radius - aa, radius + aa, abs(x));
}

void fragment() {
	vec3 mask = texture(cover, (xz + vec2(8192.0, 4096.0)) / 9216.0).rgb;
	float road = smoothstep(0.36, 0.64, mask.r);
	// Break the four-metre crack pattern without sliding the street markings.
	vec2 warp = vec2(noise2(xz * 0.23), noise2(xz.yx * 0.29));
	vec2 tile = (xz + 0.85 * warp) / 4.0;
	vec3 base = texture(concrete, tile).rgb;
	float waterfront = 1.0 - smoothstep(240.0, 460.0, length(xz));
	vec3 tint = vec3(0.83, 0.79, 0.76) * (1.0 - mask.b * 0.24);

	float cover_edge;
	Street s = street_at(xz, cover_edge);
	float aa = clamp(0.48 * length(fwidth(xz)), 0.003, 0.23);
	float detail = 1.0 - smoothstep(1.6, 3.0, s.edge);
	float ramp = stripe(s.end_dist - 8.5, 1.6, aa + 0.45) * step(0.5, s.crossing);
	float gutter = stripe(s.edge + 0.19, 0.23, aa);
	float curb = stripe(s.edge - 0.09, 0.11, aa);
	float pavement = 1.0 - smoothstep(-0.40 - aa, -0.40 + aa, s.edge);
	road = mix(road, pavement, 1.0 - smoothstep(1.6, 3.0, min(s.edge, cover_edge)));
	tint = mix(tint, vec3(0.82, 0.79, 0.72), detail);
	vec3 tar = texture(asphalt, tile).rgb;
	vec3 arm = mix(texture(concrete_arm, tile).rgb, texture(asphalt_arm, tile).rgb, road);
	vec3 normal_map = mix(texture(concrete_normal, tile).rgb, texture(asphalt_normal, tile).rgb, road);
	// Low spots stay in world space even where the winning street changes.
	vec2 bed = vec2(xz.x + xz.y * 0.45, xz.y - xz.x * 0.45);
	float low = noise2(bed * 0.69) * 0.56 + noise2(xz * 3.5) * 0.31 + warp.x * 0.13;
	float film = wetness * smoothstep(0.40, 0.86, low + 0.30 * gutter + (0.74 - arm.r) * 0.30);
	vec3 albedo = mix(base * tint, tar * (0.73 - 0.22 * wetness), road);
	albedo *= 1.0 - 0.26 * film * max(road, gutter);
	float rough = arm.g * (1.0 - wetness * road * 0.28);
	rough = mix(rough, 0.26, film * max(road, gutter));
	normal_map.xy = mix(normal_map.xy, vec2(0.5), 0.46 * film * road);

	if (detail > 0.0) {
		float x = s.across;
		float d = s.end_dist;
		float spread = max(0.0, s.width - 6.05);
		float median = spread > 4.0 ? (spread - 3.75) * smoothstep(11.2, 21.0, d) : 0.0;
		float approach = spread > 0.0 ? smoothstep(11.3, 11.5, d) : smoothstep(10.9, 11.1, d);
		float parking = step(5.5, s.width);
		float rub = stripe(abs(x - median - 1.75) - 0.84, 0.24, aa + 0.19);
		if (spread > 3.0) {
			rub = max(rub, stripe(abs(x - spread - 1.75) - 0.84, 0.24, aa + 0.19));
		}
		albedo *= 1.0 - 0.20 * rub * road * smoothstep(3.0, 10.0, d);
		rough *= 1.0 - 0.09 * rub * road;

		// Cast concrete gutter pan, jointed sidewalk, dark toe and sunlit curb nose.
		float joint = stripe(mod(s.along + 0.75, 1.5) - 0.75, 0.012, aa);
		float seam = stripe(mod(s.edge + 0.57, 1.5) - 0.75, 0.012, aa);
		float slab = hash2(floor(vec2(s.along, s.edge - 0.18) / 1.5));
		albedo *= 1.0 + (0.22 * (slab - 0.5) - 0.52 * max(joint, seam)) * (1.0 - road) * detail;
		albedo *= 1.0 - (0.26 + 0.38 * low) * gutter;
		albedo *= 1.0 - 0.55 * stripe(s.edge + 0.40, 0.022, aa);
		float lip = curb * (1.0 - ramp);
		float red = smoothstep(9.9, 10.4, d) * (1.0 - smoothstep(15.9, 16.0, d));
		float spall = smoothstep(0.10, 0.22, tar.r) * stripe(s.edge - 0.025, 0.035, aa + 0.05);
		vec3 curb_tint = mix(vec3(1.02), vec3(1.0, 0.065, 0.035), red * (1.0 - spall));
		albedo = mix(albedo, base * curb_tint * (1.0 - 0.48 * joint), lip);
		albedo *= 1.0 - 0.82 * stripe(s.edge + 0.034, 0.048, aa + 0.015) * (1.0 - ramp);
		float bevel = stripe(s.edge - 0.016, 0.026, aa) * (1.0 - ramp);
		normal_map.xy -= s.outward * bevel * 0.34;

		// Truncated domes on the flush ramp. Fade sub-pixel bumps, not the panel.
		float panel = stripe(d - 8.5, 1.20, aa) * stripe(s.edge - 0.50, 0.30, aa) * ramp;
		vec2 dome = mod(vec2(d - 7.3, s.edge - 0.20), 0.06) - 0.03;
		float ring = stripe(length(dome) - 0.009, 0.004, aa) * (1.0 - smoothstep(0.005, 0.025, aa));
		normal_map.xy += (dome.x * s.from_corner + dome.y * s.outward) * (ring * panel * 28.0);
		albedo = mix(albedo, base * vec3(2.35, 1.48, 0.14) * (1.0 - ring * 0.24), panel);

		// Opposing traffic gets double yellow; one-way blocks get broken white.
		// Divided blocks add a through lane per side and, where space
		// permits, a striped median. Keep parking along the outside curb.
		float yellow = s.one_way ? 0.0 : stripe(abs(x - median) - 0.113, 0.052, aa) * approach;
		if (median > 0.0) {
			float hatch = stripe(mod(s.along - x, 3.0) - 1.5, 0.095, aa);
			yellow = max(yellow, hatch * step(x + 0.25, median));
		}
		float white = s.one_way ? stripe(x, 0.066, aa) * stripe(mod(s.along, 9.0) - 4.5, 1.5, aa) * approach : 0.0;
		if (spread > 3.0) {
			white = stripe(x - spread, 0.066, aa) * stripe(mod(s.along, 9.0) - 4.5, 1.5, aa) * approach;
		}
		float ticks = stripe(mod(s.along, 6.25) - 3.125, 0.056, aa) * stripe(x - spread - 3.64, 0.34, aa);
		float boundary = stripe(x - spread - 3.36, 0.054, aa);
		white = max(white, max(ticks, boundary) * parking * smoothstep(13.0, 13.2, d));
		if (s.crossing > 0.5) {
			float crosswalk = s.crossing > 1.5
					? stripe(mod(s.cross_axis + 0.5, 1.0) - 0.5, 0.27, aa) * stripe(d - 8.5, 1.52, aa)
					: stripe(abs(d - 8.5) - 1.42, 0.115, aa);
			float stop = s.approaching ? stripe(d - 10.98, 0.20, aa) * step(x, parking > 0.0 ? 3.4 + spread : 3.7) : 0.0;
			white = max(white, max(crosswalk, stop));
		}
		float wear = smoothstep(0.28, 0.79, arm.r - rub * 0.08);
		float paint = max(yellow, white) * wear * pavement;
		albedo = mix(albedo, mix(vec3(0.74, 0.73, 0.66), vec3(0.94, 0.54, 0.035), yellow), paint);
		// Coarse aggregate through the braking zone; keep glossy pools out of the paint gaps.
		float crossing = step(0.5, s.crossing) * stripe(d - 9.0, 2.75, 2.0) * road;
		rough = mix(rough, max(rough, 0.524 + 0.18 * arm.g), crossing);
		rough = mix(rough, 0.52 + 0.16 * arm.g, paint);
	}
	// The two Market carriageways use the road mask, not a single winning street profile.
	float along = dot(xz, market_axis);
	if (along > market_junctions.x - 15.0 && along < market_junctions.z) {
		float across = dot(xz, vec2(market_axis.y, -market_axis.x));
		vec3 offsets = abs(market_junctions - vec3(along));
		float nearest = min(offsets.x, min(offsets.y, offsets.z));
		float bars = stripe(abs(nearest - 12.5) - 1.5, 0.11, aa);
		float paint = bars * stripe(across, 11.6, aa) * road * smoothstep(0.28, 0.79, arm.r);
		albedo = mix(albedo, vec3(0.74, 0.73, 0.66), paint);
		rough = mix(rough, 0.52 + 0.16 * arm.g, paint);
	}
	// Keep surveyed pavement, building footprints and the ferry apron clear.
	float built = max(max(mask.g, mask.b), waterfront);
	float turf = (1.0 - smoothstep(0.07, 0.86, built + (warp.y - 0.5) * 0.18))
			* (1.0 - max(road, detail));
	vec2 uv = (xz + 0.68 * warp) / 5.0;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	if (turf > 0.0) {
		// Dry swaths cross tile boundaries independently of the five-metre blade repeat.
		float dry = smoothstep(0.25, 0.76, 0.57 * noise2(xz * 0.034) + 0.29 * warp.x + 0.14 * low);
		vec3 rye = textureGrad(meadow, uv, dx, dy).rgb;
		rye *= mix(vec3(0.35, 0.65, 0.47), vec3(0.96, 0.82, 0.55), dry);
		float bank = 1.0 - smoothstep(-1.5, -0.15, height + 0.48 * warp.y);
		rye = mix(rye, rye.rrr * vec3(0.68, 0.51, 0.37), bank);
		vec3 soil = textureGrad(meadow_arm, uv, dx, dy).rgb;
		albedo = mix(albedo, rye * (1.0 - wetness * 0.11), turf);
		normal_map = mix(normal_map, textureGrad(meadow_n, uv, dx, dy).rgb, turf);
		rough = mix(rough, soil.g, turf);
		arm = mix(arm, soil, turf);
		press_turf(vec3(xz.x, height, xz.y), turf, albedo, normal_map);
	}
	SPECULAR = mix(0.5, 0.18, turf);
	ALBEDO = albedo;
	NORMAL_MAP = normal_map;
	AO = arm.r;
	ROUGHNESS = rough;
	METALLIC = arm.b;
}
