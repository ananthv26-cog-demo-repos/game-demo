global uniform mat4 grass_steps;
global uniform mat4 grass_axes;
global uniform sampler2D grass_tracks : filter_nearest, repeat_disable;
global uniform vec4 grass_region;

// Convert absolute expiry to remaining pressure before filtering across empty cells.
vec3 track_sample(ivec2 cell, float height) {
	vec4 track = texelFetch(grass_tracks, cell, 0);
	float remaining = abs(height - track.z) < .32 ? max(0., track.w - grass_region.w) : 0.;
	return vec3(track.xy * remaining, remaining);
}

// xy: lay direction in the horizontal plane; z: compression. Short blades
// take a shoe-shaped impression; taller blades brush against the lower leg.
vec3 grass_pressure(vec3 p, float reach) {
	vec3 result = vec3(0.0);
	vec2 tracks_uv = (p.xz - grass_region.xy) * grass_region.z;
	if (min(tracks_uv.x, tracks_uv.y) > 0. && max(tracks_uv.x, tracks_uv.y) < 1.) {
		ivec2 last = textureSize(grass_tracks, 0) - ivec2(1);
		vec2 coord = clamp(tracks_uv * vec2(last + ivec2(1)) - .5, vec2(0.), vec2(last));
		ivec2 lo = ivec2(coord);
		ivec2 hi = min(lo + ivec2(1), last);
		vec2 f = fract(coord);
		vec3 track = mix(
			mix(track_sample(lo, p.y), track_sample(ivec2(hi.x, lo.y), p.y), f.x),
			mix(track_sample(ivec2(lo.x, hi.y), p.y), track_sample(hi, p.y), f.x), f.y);
		if (track.z > 0.) {
			float weight = smoothstep(0., 1.6, track.z);
			result = vec3(track.xy / track.z, mix(weight * weight, sqrt(weight), min(1., reach * 3.)));
		}
	}
	for (int i = 0; i < 4; i++) {
		vec4 sole = grass_steps[i];
		vec3 d = p - sole.xyz;
		if (sole.w <= 0.0 || abs(d.y) > .32 || dot(d.xz, d.xz) > .55) {
			continue;
		}
		vec4 axis = grass_axes[i];
		vec2 shoe = vec2(dot(d.xz, axis.xy), dot(d.xz, axis.zw));
		vec2 uv = shoe / (vec2(.255, .155) + reach);
		float pressure = smoothstep(0., 1., sole.w) * (1. - smoothstep(.14, 1., dot(uv, uv)));
		if (pressure > result.z) {
			vec2 push = axis.xy * .18 + axis.zw * shoe.y;
			result = vec3(normalize(push), pressure);
		}
	}
	return result;
}

vec3 bend_grass(vec3 vertex, mat4 model, float reach) {
	vec3 root = model[3].xyz;
	vec3 stem = mat3(model) * vertex;
	vec3 load = grass_pressure(root + vec3(stem.x, 0., stem.z) * .48, reach);
	float height = max(stem.y, 0.);
	float bend = load.z * smoothstep(0., .18, height);
	vec3 offset = vec3(load.x * .74, -.73, load.y * .74) * height * bend;
	// Instance transforms are rotations and uniform scales.
	return vertex + (offset * mat3(model)) / dot(model[1].xyz, model[1].xyz);
}

void press_turf(vec3 point, float coverage, inout vec3 pigment, inout vec3 surface_normal) {
	vec3 load = grass_pressure(point, 0.);
	float press = coverage * load.z;
	pigment *= 1. - .43 * press;
	surface_normal.xy = mix(surface_normal.xy, vec2(.5) + load.xy * .08, .85 * press);
}
