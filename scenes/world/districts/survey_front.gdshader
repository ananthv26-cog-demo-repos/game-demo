shader_type spatial;

#include "res://shaders/city_windows.gdshaderinc"

uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D brick_normal : hint_normal;
uniform sampler2D brick_arm;
uniform sampler2D alloy;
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

float aperture(vec2 p, float width, float height, float arch) {
	float x = abs(p.x - 0.5);
	float rise = arch * (1.0 - sqrt(max(0.0, 1.0 - (x*x)/(width*width))));
	return max(x-width, max(p.y-0.5-height, 0.5-height+rise-p.y));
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
	float id = floor(round(UV2.x) / 8.0);
	float elevation = noise_at(vec2(id, 17.0));
	vec3 accent = mix(vec3(0.035,0.82,1.0),vec3(1.0,0.24,0.075),step(0.56,elevation));
	float floors = round(UV2.y);
	if (style > 0 && style != 8 && UV.y < abs(floors)) {
		vec2 cell = floor(UV);
		vec2 p = fract(UV);
		vec2 d = abs(p - 0.5);
		bool base = UV.y >= floors - 1.0 && floors > 0.0;
		bool retail = base && style >= 3 && style <= 7;
		float room = noise_at(cell + vec2(id, 73.0));
		float suite = noise_at(vec2(floor(cell.x / 3.0) + id, cell.y));
		float floor_use = noise_at(vec2(id, cell.y + 105.0));
		float width = 0.285 + 0.07 * elevation;
		float height = 0.305;
		vec2 eye = vec2(dot(TANGENT,VIEW),dot(BINORMAL,VIEW));
		float facing = abs(dot(NORMAL, VIEW));
		// Intersect the masonry opening, then the inset frame. The gap is
		// roughly 35 cm in a mill, shallower in curtain wall construction.
		float setback = mill ? 0.085 : (office || future ? 0.017 : 0.057);
		vec2 frame = p - eye * setback / max(0.105, facing);
		float sash = bar(frame.y - 0.47, 0.011, aa.y);
		if (mill) {
			width = 0.379;
			height = 0.347;
			sash = max(bar(fract(frame.x*8.0)-0.5,0.033,aa.x*8.0),bar(fract(frame.y*6.0),0.04,aa.y*6.0));
		} else if (stone || deco) {
			width = stone ? 0.352 : 0.306;
			height = stone ? 0.32 : 0.419;
			sash = max(bar(frame.x-0.5,0.013,aa.x), bar(frame.y-0.345,0.01,aa.y));
		} else if (office || future) {
			width = future ? 0.483 : 0.468;
			height = future ? 0.425 : 0.34;
			sash = bar(frame.y-0.265,0.007,aa.y);
		}
		if (retail) {
			width = 0.439;
			height = 0.34;
			sash = max(bar(frame.x-0.5,0.009,aa.x),bar(frame.y-0.32,0.012,aa.y));
		}
		// Segmental lintels in converted warehouses; round heads on the attic of the Rialto type.
		float arch = mill ? 0.174 : (stone && cell.y == 0.0 ? 0.26 : 0.0);
		float opening = aperture(p, width, height, arch);
		float inset = aperture(frame, width, height, arch);
		float blend = max(aa.x,aa.y)*0.65;
		float cut = 1.0 - smoothstep(-blend, blend, opening);
		float trim = bar(inset,0.018,blend);
		float pane = cut * (1.0-smoothstep(-blend,blend,inset+0.018)) * (1.0-sash);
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
		float edge_depth = clamp(-opening / max(0.001, inset-opening), 0.0, 1.0);
		float sill = step(0.5+height,frame.y);
		vec3 jamb = ALBEDO * mix(0.84,0.19,edge_depth) * (0.67+1.4*sill);
		ALBEDO = mix(ALBEDO, jamb, cut * smoothstep(-blend,blend,inset));
		ALBEDO = mix(ALBEDO,casing,cut*max(trim,sash*step(inset,0.0)));
		ALBEDO *= 1.0 + 0.42*bar(opening-0.009,0.007,blend);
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
		float distance_m = length(VERTEX);
		if (pane > 0.0 && (retail || distance_m < 104.0)) {
			vec2 sight = vec2(-eye.x, eye.y);
			vec2 glass_uv = 0.5 + (frame-0.5) / (2.0*vec2(width,height));
			if (retail) {
				float bays = mill ? 1.0 : 2.0;
				float shop = floor(cell.x / bays);
				float slot = mod((mod(round(UV2.x), 8.0) + shop) * 3.0, 8.0);
				float tenant = noise_at(vec2(id, shop + 139.0));
				vec2 entry = vec2(1.0 - (mod(cell.x, bays) + glass_uv.x) / bays, glass_uv.y);
				float light = 0.33 + darkness * mix(-0.27, 0.68, smoothstep(0.19, 0.52, tenant));
				glow = window_light(entry, sight, facing, distance_m, mill ? 1.42 : 1.66,
					slot, tenant, darkness, light);
			} else {
				bool work = office || stone || deco;
				float slot = (work ? 12.0 : 8.0) + mod(floor(elevation * 4.0) + cell.x + 3.0 * cell.y, 4.0);
				float light = 0.067 + lit * (0.23 + darkness * 1.08);
				vec3 near_room = window_light(vec2(1.0-glass_uv.x, glass_uv.y), sight, facing, distance_m,
					mill ? 1.38 : 0.78, slot, room, darkness, light);
				glow = mix(near_room, glow, smoothstep(60.0, 104.0, distance_m));
			}
		}
		ALBEDO = mix(ALBEDO,vec3(0.026,0.067,0.095)*(0.4+detail),pane);
		EMISSION = glow*pane;
		if (mill || stone || deco) {
			float uplight = exp(-6.0 * (1.0-p.y)) * smoothstep(0.25,0.47,d.x);
			EMISSION += darkness * ALBEDO * vec3(1.0,0.51,0.21) * (0.14+uplight);
		}
		NORMAL_MAP_DEPTH = mix(0.61,0.025,pane);
		METALLIC = mix(METALLIC,texture(alloy,tile).r * 0.09,pane);
		SPECULAR = mix(0.5,0.20,pane);
		ROUGHNESS = mix(ROUGHNESS,0.245+room*0.05,pane);
		if (future) {
			float ribbon = bar(UV.y-0.062,0.021,aa.y);
			float blade = bar(d.x,0.038,aa.x) * step(0.55,room);
			EMISSION += accent * (0.36+darkness*1.9) * (style==9 ? blade+0.25*pane : ribbon);
		}
	}
}
