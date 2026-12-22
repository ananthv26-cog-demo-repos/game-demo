shader_type spatial;

uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D brick_normal : hint_normal;
uniform sampler2D brick_arm;
uniform sampler2D alloy;
uniform sampler2D shops : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D rooms : source_color, filter_linear_mipmap_anisotropic;
uniform float darkness = 0.0;

varying vec2 metres;
varying flat int style;

void vertex() {
	metres = vec2(dot(VERTEX, TANGENT), -VERTEX.y);
	style = int(round(COLOR.a * 10.0));
}

// Independent room, suite and floor samples avoid diagonal runs of lit windows.
float noise_at(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.103, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float bar(float d, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, abs(d));
}

void fragment() {
	bool mill = style == 3;
	bool stone = style == 4;
	bool deco = style == 5;
	bool office = style == 6 || style == 7;
	bool future = style == 7 || style == 9;
	vec2 tile = style == 0 ? UV : metres * (mill ? 0.84 : 0.28);
	vec3 finish = mill ? texture(brick_arm, tile).rgb : texture(arm, tile).rgb;
	vec3 paint = mill ? texture(brick, tile).rgb : texture(plaster, tile).rgb;
	NORMAL_MAP = mill ? texture(brick_normal, tile).rgb : texture(relief, tile).rgb;
	AO = finish.r;
	ROUGHNESS = finish.g;
	METALLIC = finish.b;
	ALBEDO = paint * COLOR.rgb * (mill ? 1.45 : 2.05);
	vec2 aa = clamp(fwidth(UV), vec2(0.0005), vec2(0.12));
	float id = round(UV2.x);
	float elevation = noise_at(vec2(id, 17.0));
	vec3 accent = mix(vec3(0.035,0.82,1.0),vec3(1.0,0.24,0.075),step(0.56,elevation));
	float floors = round(UV2.y);
	if (style > 0 && style != 8 && UV.y < abs(floors)) {
		vec2 cell = floor(UV);
		vec2 p = fract(UV);
		vec2 d = abs(p - 0.5);
		bool base = UV.y >= floors - 1.0 && floors > 0.0;
		bool retail = base && style >= 3 && style <= 7 && (mill ? elevation > 0.53 : true);
		float room = noise_at(cell + vec2(id, 73.0));
		float suite = noise_at(vec2(floor(cell.x / 3.0) + id, cell.y));
		float floor_use = noise_at(vec2(id, cell.y + 105.0));
		float width = 0.285 + 0.07 * elevation;
		float height = 0.305;
		float sash = bar(p.y - 0.47, 0.011, aa.y);
		if (mill) {
			width = 0.379;
			height = 0.347;
			sash = max(bar(fract(p.x*8.0)-0.5,0.033,aa.x*8.0),bar(fract(p.y*6.0),0.04,aa.y*6.0));
		} else if (stone || deco) {
			width = stone ? 0.352 : 0.306;
			height = stone ? 0.32 : 0.419;
			sash = max(bar(d.x,0.013,aa.x), bar(p.y-0.345,0.01,aa.y));
		} else if (office || future) {
			width = future ? 0.483 : 0.468;
			height = future ? 0.425 : 0.34;
			sash = bar(p.y-0.265,0.007,aa.y);
		}
		if (retail) {
			width = 0.439;
			height = 0.34;
			sash = max(bar(d.x,0.009,aa.x),bar(p.y-0.32,0.012,aa.y));
		}
		// Segmental lintels in converted warehouses; round heads on the attic of the Rialto type.
		float arch = mill ? 0.174 : (stone && cell.y == 0.0 ? 0.26 : 0.0);
		float rise = arch * (1.0-sqrt(max(0.0,1.0-pow(d.x/width,2.0))));
		float opening = max(d.x-width, max(p.y-0.5-height, 0.5-height+rise-p.y));
		float blend = max(aa.x,aa.y)*0.65;
		float trim = bar(opening,0.024,blend);
		float pane = (1.0-smoothstep(-blend,blend,opening+0.012)) * (1.0-sash);
		float course = bar(p.y-0.903,0.018,aa.y);
		vec3 casing = paint * (mill || office ? 0.19 : 2.65);
		if (style == 1) {
			float joint = bar(fract(metres.y*6.0)-0.5,0.065,min(0.45,aa.y*19.0));
			ALBEDO *= 1.0-0.29*joint;
		}
		if (stone || mill || deco) {
			float pier = smoothstep(0.391,0.415,d.x);
			ALBEDO *= 1.0+0.23*pier-0.43*bar(d.x-0.394,0.009,aa.x);
			if (deco) ALBEDO *= 0.53+0.47*pier;
			if (stone) ALBEDO *= 1.0-0.22*bar(fract(p.y*6.0)-0.5,0.035,aa.y*6.0);
		}
		if (office) ALBEDO *= 0.28+course;
		else ALBEDO *= 1.0 + course*0.42 - 0.41*bar(p.y-0.946,0.018,aa.y);
		ALBEDO *= 0.59 + 0.41*smoothstep(0.0,0.16,UV.y);
		ALBEDO = mix(ALBEDO,casing,max(trim,sash*step(opening,0.0)));
		vec2 eye = vec2(dot(TANGENT,VIEW),dot(BINORMAL,VIEW));
		vec2 inner = p - eye * 0.127 / max(0.22,abs(dot(NORMAL,VIEW)));
		float reveal = smoothstep(0.0,0.055,min(width-abs(inner.x-0.5),height-abs(inner.y-0.5)));
		float shade = step(inner.y,room*0.95-0.1);
		float slat = bar(fract(inner.y*27.0)-0.5,0.09,min(0.45,aa.y*27.0));
		float detail = (0.18+0.82*reveal)*(1.0-shade*(0.52+0.21*slat));
		detail *= 0.58+0.42*smoothstep(0.04,0.13,abs(inner.x-suite));
		float occupancy = office ? 0.33*floor_use+0.46*suite+0.21*room : 0.57*room+0.43*suite;
		float lit = smoothstep(0.84-0.37*darkness,0.94-0.37*darkness,occupancy);
		vec3 lamp = mix(vec3(1.0,0.49,0.19),vec3(0.51,0.78,1.0),office ? suite : 0.55*room);
		vec3 glow = lamp * lit * detail * (0.14+0.49*darkness);
		if (retail) {
			// Each mill arch spans a shop; narrower windows share a storefront in pairs.
			float bays = mill ? 1.0 : 2.0;
			float shop = floor(cell.x / bays);
			float stride = elevation < 0.5 ? 3.0 : 5.0;
			float slot = mod(floor(elevation * 16.0) + shop * stride, 8.0);
			vec2 origin = vec2(mod(slot, 2.0), floor(slot * 0.5));
			// Stop at the first wall instead of stretching the photo's edge.
			vec2 entry = vec2((mod(cell.x, bays) + p.x) / bays, p.y);
			vec2 ray = -eye * vec2(0.36 / bays, 0.36) / max(0.08, abs(dot(NORMAL, VIEW)));
			vec2 travel = (0.5 - sign(ray) * (entry - 0.5)) / max(abs(ray), vec2(0.0001));
			float depth = min(1.0, min(travel.x, travel.y));
			vec2 hit = entry + ray * depth;
			float lod = max(0.0, log2(length(VERTEX) * 0.26));
			vec2 display = vec2(0.5 + (0.5 - hit.x) * bays * 0.5, hit.y);
			// Light the return walls with a diffuse sample of the same shop.
			vec2 image = depth < 1.0 ? mix(vec2(0.25), vec2(0.75), display) : mix(vec2(0.025), vec2(0.975), display);
			vec2 atlas = (origin + image) / vec2(2.0, 4.0);
			float level = depth < 1.0 ? 7.0 : min(lod, 5.0);
			// Replace the lounge row with the gear store's shelves in the rooms atlas.
			vec3 interior = origin.y == 1.0 ? textureLod(rooms, atlas + vec2(0.0, 0.25), level).rgb
				: textureLod(shops, atlas, level).rgb;
			if (depth < 1.0) {
				vec2 wall = travel.x < travel.y ? vec2(depth * 0.36, hit.y) : vec2(hit.x * bays, depth * 0.36);
				vec3 masonry = textureLod(brick, wall * 1.6, lod).rgb;
				interior = (interior + vec3(0.13, 0.06, 0.025)) * (0.48 + 2.4 * masonry) * (0.56 + 0.44 * depth);
			}
			float open = smoothstep(0.19, 0.52, noise_at(vec2(id, shop + 139.0)));
			glow = interior
				* (0.19 + darkness * mix(-0.13, 0.53, open)) * (0.48 + 0.52*reveal);
		}
		ALBEDO = mix(ALBEDO,vec3(0.026,0.067,0.095)*(0.4+detail),pane);
		EMISSION = glow*pane;
		if (mill || stone || deco) {
			float uplight = exp(-6.0 * (1.0-p.y)) * smoothstep(0.25,0.47,d.x);
			EMISSION += darkness * ALBEDO * vec3(1.0,0.51,0.21) * (0.14+uplight);
		}
		NORMAL_MAP_DEPTH = mix(0.61,0.025,pane);
		METALLIC = mix(METALLIC,texture(alloy,tile).r * 0.66,pane);
		ROUGHNESS = mix(ROUGHNESS,0.105+room*0.067,pane);
		if (future) {
			float ribbon = bar(UV.y-0.062,0.021,aa.y);
			float blade = bar(d.x,0.038,aa.x) * step(0.55,room);
			EMISSION += accent * (0.36+darkness*1.9) * (style==9 ? blade+0.25*pane : ribbon);
		}
	}
}
