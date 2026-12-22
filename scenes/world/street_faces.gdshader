shader_type spatial;

#include "res://shaders/city_windows.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D brick_normal : hint_normal;
uniform sampler2D brick_arm;
uniform sampler2D steel;
uniform sampler2D businesses : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D specialists : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D shop_walls : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D chair : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D signs : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D freight : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
instance uniform float night = 0.0;
varying flat int kind;
varying flat float phase;
varying flat vec4 room;

void vertex() {
	kind = int(round(COLOR.a * 255.0));
	float span = CUSTOM0.w * 255.0 > 16.5 ? 12.0 : 10.0;
	room = CUSTOM0 * vec4(span, 5., span, 255.) - vec4(0., 2., 0., 1.);
	phase = fract(dot(VERTEX.xz - TANGENT.xz * UV.x, vec2(0.172,0.317)));
}

// SoMa fascia order. Rows 0–15 reuse matching neighborhood trades;
// 16–23 are paired back walls and foreground cutouts in the specialty atlas.
const int SOMA_ROOMS[16] = {
	2, 16, 3, 13,     // Cumbre Sur, Discoteca, Flor de Sal, Mercado
	4, 17, 18, 8,     // Pan Dulce, Lab 415, Cine Azul, La Cosecha
	19, 20, 21, 0,    // Taller Rayo, Óptica, Cycle Works, Café Paloma
	10, 22, 15, 23    // Mesa Roja, Llaves, Casa de Arte, Mission Sound
};

// Trace from the glass to the first wall, floor or ceiling. The aperture
// spans the whole tenancy, including a door on either end of the display.
vec3 shop_room(vec2 uv, vec2 ray) {
	vec2 size = vec2(room.z, 2.98);
	vec2 entry = clamp(uv + room.xy, vec2(0.001), size - 0.001);
	vec2 travel = abs(step(vec2(0.),ray)*size - entry) / max(abs(ray),vec2(0.0001));
	int sign_id = int(round(room.w));
	float slot = float(sign_id < 16 ? sign_id : SOMA_ROOMS[sign_id - 16]);
	bool custom = slot >= 16.;
	vec2 origin = vec2(mod(slot,4.),floor(mod(slot,16.)/4.));
	bool barber = slot == 12.;
	float depth = barber ? 2.35 : 1.65;
	float z = min(depth,min(travel.x,travel.y));
	vec2 hit = entry + ray*z;
	bool floor_hit = z < depth && travel.y <= travel.x && ray.y < 0.;
	vec3 inside;
	if (z == depth) {
		vec2 picture = vec2(hit.x/size.x,1.-hit.y/size.y);
		if (custom) {
			inside = texture(specialists,(origin+0.015+picture*0.97)/4.).rgb;
		} else {
			// Crop the photographed returns and floor; these are separate planes.
			picture = mix(vec2(0.105,0.04),vec2(0.895,0.895),picture);
			inside = texture(businesses,(origin+picture)/4.).rgb;
		}
	} else if (travel.x < travel.y) {
		vec2 wall = vec2(1.);
		if (barber) { wall = vec2(0.); }
		else if (slot == 1.) { wall = vec2(0.,1.); }
		else if (slot == 2. || slot == 8. || slot == 10.) { wall = vec2(1.,0.); }
		vec2 side = vec2(z/depth,1.-hit.y/size.y);
		inside = texture(shop_walls,(wall+0.015+side*0.97)/2.).rgb;
		inside *= 0.52 + 0.27 * sin(side.x*PI);
	} else {
		vec2 plane = vec2(hit.x,z);
		inside = texture(paint,plane*0.4).rgb * (floor_hit ? vec3(0.26,0.17,0.11) : vec3(0.43,0.36,0.25));
		inside *= mix(0.45,1.,smoothstep(0.,depth,z));
	}
	if (custom || sign_id == 28) {
		// Mesa Roja shares the pendant and bottle display with Discoteca.
		vec2 front = (entry + ray*0.52)/size;
		vec2 tile = (custom ? origin : vec2(0.)) + vec2(0.,2.);
		vec4 goods = texture(specialists,(tile+0.015+vec2(front.x,1.-front.y)*0.97)/4.);
		inside = mix(inside,goods.rgb,goods.a*step(0.52,z));
	}
	if (barber) {
		// Two staggered hydraulic chairs in front of the mirror stations.
		// Floor shadows stay attached to the bases as the angle changes.
		if (floor_hit) {
			vec2 squares = vec2(hit.x,z)*4.;
			float check = mod(dot(floor(squares),vec2(1.)),2.);
			float grout = max(abs(fract(squares.x)-0.5),abs(fract(squares.y)-0.5));
			inside = mix(vec3(0.23,0.19,0.14),vec3(0.021,0.033,0.038),check);
			inside *= 1. - 0.55*smoothstep(0.47,0.5,grout);
		}
		for (int i=0; i<2; i++) {
			float offset = (i==0 ? 0.68 : 0.32)*size.x;
			float seat_z = i==0 ? 1.31 : 1.02;
			if (floor_hit) {
				inside *= 0.2 + 0.8*smoothstep(0.28,0.65,length(vec2(hit.x-offset,z-seat_z)));
			}
			vec2 seat = (entry+ray*seat_z-vec2(offset,0.0))/vec2(1.1,1.45);
			seat.x = 0.5 + (i==0 ? -seat.x : seat.x);
			vec4 leather = texture(chair,vec2(seat.x,1.-seat.y));
			float visible = step(seat_z,z)*step(0.,seat.y)*step(seat.y,1.);
			inside = mix(inside,leather.rgb,leather.a*visible);
		}
	}
	return inside;
}

float pane(vec2 offset, vec2 radius, float aa) {
	vec2 edge = abs(offset) - radius;
	return 1.0 - smoothstep(-aa, aa, max(edge.x,edge.y));
}

void fragment() {
	// UV is in metres from bottom left. UV2 holds the panel dimensions.
	vec2 p = UV / UV2;
	vec2 tile = vec2(UV.x, -UV.y) * 0.38 + phase;
	bool masonry = kind == 1 || kind == 10;
	vec3 maps = masonry ? texture(brick_arm,tile).rgb : texture(arm,tile).rgb;
	vec3 surface = masonry ? texture(brick,tile).rgb : texture(paint,tile).rgb;
	vec3 tint = COLOR.rgb;
	vec3 base = surface * tint * (masonry ? 1.6 : 1.95);
	float metal = texture(steel,tile).r;
	float glass = 0.0;
	float shine = 0.0;
	float slot = 0.0;
	vec2 local = p;
	float aspect = UV2.x / UV2.y;
	bool retail = kind == 7 || (kind >= 16 && kind < 24);
	float aa = clamp(max(fwidth(UV.x), fwidth(UV.y))*0.48, 0.002, 0.06);
	vec2 edge = min(UV,UV2-UV);
	if (kind >= 64) {
		// Eight bays, each with a ghost sign, a replacement plate and a roller door.
		int bay = kind % 8;
		vec2 band = kind >= 80 ? vec2(87.0,177.0) :
			(kind >= 72 ? vec2(3.0,81.0) : vec2(184.0,508.0));
		vec2 pixel = vec2(mix(5.0,1019.0,p.x),mix(band.y,band.x,p.y));
		vec2 origin = vec2(float(bay%2)*1024.0,float(bay/2)*512.0);
		vec4 ink = texture(freight,(origin+pixel)/2048.0);
		base = ink.rgb * (0.68 + surface);
		shine = 0.46;
		if (kind >= 80) {
			// Only intact sections of the tube carry current.
			EMISSION = ink.rgb * ink.a * (1.2 + 3.2 * night);
		} else if (kind < 72) {
			float rib = fract(UV.y * 10.0);
			float ridge = smoothstep(0.0,0.21,rib) * (1.0 - smoothstep(0.85,1.0,rib));
			base *= mix(0.37+0.68*ridge,0.87,smoothstep(0.02,0.05,aa));
			base *= 0.65+0.35*smoothstep(0.0,0.17,edge.x);
			shine = mix(0.24,0.63,ridge);
		}
	} else if (kind >= 32) {
		vec2 label = vec2(p.x, (float(kind-32) + 1.0-p.y)/32.0);
		vec3 letters = texture(signs,label).rgb;
		base = letters * (0.73+surface*0.65);
		EMISSION = letters * (0.055 + night*0.37);
		shine = 0.32;
	} else if (kind >= 16) {
		// One continuous interior across a shop's mullions and transom.
		float count = max(2.0, round(UV2.x / (retail ? 1.32 : 0.94)));
		float post = abs(fract(p.x * count + 0.5)-0.5)*UV2.x/count;
		float bars = min(post,abs(UV2.y-UV.y-0.42));
		glass = smoothstep(0.03-aa,0.03+aa,bars)*smoothstep(0.07-aa,0.07+aa,min(edge.x,edge.y));
		slot = mod(float(kind-16),8.0);
		shine = 0.52;
	} else if (kind == 12) {
		float band = fract(UV.x / 0.65223 - UV.y * 2.55);
		vec3 enamel = mix(vec3(0.72,0.025,0.011),vec3(0.012,0.14,0.57),step(0.5,band));
		enamel = mix(enamel,vec3(0.95,0.86,0.68),step(0.5,fract(band*2.)));
		float drum = smoothstep(0.115,0.125,edge.y);
		base = mix(surface*1.5,enamel,drum);
		EMISSION = enamel*drum*(0.32+night*0.83);
		shine = 0.92 - drum*0.68;
	} else if (kind >= 8) {
		bool bay = kind == 9;
		bool loft = kind == 10;
		vec2 count = max(vec2(1.0),round(UV2/vec2(bay ? 1.15 : 2.34,3.36)));
		vec2 cell = fract(p*count);
		vec2 size = UV2/count;
		vec2 v = (cell-0.5)*size;
		vec2 opening = size * vec2(loft ? 0.38 : (kind == 8 ? 0.295 : 0.44),loft ? 0.365 : 0.315);
		float trim = pane(v,opening+0.085,aa);
		float sash = abs(v.y-0.17);
		if (loft || kind == 8) { sash = min(sash,abs(v.x)); }
		if (loft) { sash = min(sash,abs(v.y+0.65)); }
		glass = pane(v,opening,aa)*smoothstep(0.024-aa,0.024+aa,sash);
		float band = 1.0-smoothstep(0.05,0.09,abs(cell.y-0.08));
		base = mix(base,surface*(loft ? 0.17 : 1.85),max(trim,band));
		base *= 0.67+0.33*smoothstep(0.0,0.08,abs(cell.y-0.02));
		local = 0.5 + v / (2.0*opening);
		aspect = opening.x / opening.y;
		slot = floor(8.0*fract(phase+dot(floor(p*count),vec2(0.41,0.62))));
	} else if (kind == 6 || kind == 7) {
		vec2 door = vec2(UV.x-0.54,UV2.y-UV.y);
		float extent = kind == 6 ? 0.53 : 0.85;
		local = 0.5 + vec2(door.x, 1.0-door.y) / vec2(0.73, 2.0*extent);
		aspect = 0.73 / (2.0*extent);
		glass = pane(door-vec2(0.0,1.0),vec2(0.365,extent),aa);
		base *= 0.44 + 0.56*smoothstep(0.065,0.095,edge.x);
		base *= 1.0-0.55*pane(door-vec2(0.0,2.13),vec2(0.35,0.19),aa);
		shine = 0.26;
		slot = floor(phase*8.0);
	} else if (kind == 3) {
		float rib = fract(UV.y*12.0);
		base = mix(base,vec3(0.21),0.36) * (0.48+0.52*smoothstep(0.06,0.34,rib));
		shine = 0.73;
	} else if (kind == 5) {
		base = mix(base,surface*1.85,step(0.48,fract(UV.x*2.85)));
	} else if (kind == 2) {
		shine = 0.55;
	}
	if (room.w > -0.5) {
		float facing = max(dot(NORMAL,VIEW),0.001);
		vec2 ray = -vec2(dot(TANGENT,VIEW),dot(BINORMAL,VIEW))/facing;
		vec3 inside = shop_room(UV,ray);
		EMISSION = inside * glass * (0.68+night*0.57) * mix(0.4,1.,facing);
		EMISSION += glass * street_glint(vec2(-ray.x, ray.y) * facing, facing, length(VERTEX), night)
			* (1.0 - smoothstep(60.0, 104.0, length(VERTEX)));
		base = mix(base,vec3(0.009,0.017,0.022),glass);
	} else if (glass > 0.0) {
		vec2 eye = vec2(dot(TANGENT, VIEW), -dot(BINORMAL, VIEW));
		float seed = fract(phase + slot * 0.275);
		float lit = step(seed, 0.12 + night * 0.51);
		float light = retail ? 0.25 + night * 0.65 : 0.052 + lit * (0.13 + night * 0.84);
		if (!retail) slot = (kind == 10 ? 12.0 : 8.0) + mod(slot, 4.0);
		EMISSION = glass * window_light(vec2(local.x, 1.0-local.y), eye, abs(dot(NORMAL, VIEW)),
			length(VERTEX), aspect, slot, seed, night, light);
		base = mix(base,vec3(0.018,0.036,0.05),glass);
	}
	ALBEDO = base;
	AO = maps.r;
	ROUGHNESS = mix(mix(maps.g,0.35,shine),0.115,glass);
	METALLIC = mix(maps.b,metal,max(shine,glass*0.36));
	NORMAL_MAP = masonry ? texture(brick_normal,tile).rgb : texture(relief,tile).rgb;
	NORMAL_MAP_DEPTH = mix(0.52,0.024,glass);
}
