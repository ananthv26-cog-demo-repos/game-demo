shader_type spatial;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D brick_normal : hint_normal;
uniform sampler2D brick_arm;
uniform sampler2D steel;
uniform sampler2D rooms : source_color, repeat_disable;
uniform sampler2D shops : source_color, repeat_disable;
uniform sampler2D signs : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D freight : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
instance uniform float night = 0.0;
varying flat int kind;
varying flat float phase;

void vertex() {
	kind = int(round(COLOR.a * 255.0));
	phase = fract(dot(VERTEX.xz - TANGENT.xz * UV.x, vec2(0.172,0.317)));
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
		slot = floor(8.0*fract(phase+dot(floor(p*count),vec2(0.41,0.62))));
	} else if (kind == 6 || kind == 7) {
		vec2 door = vec2(UV.x-0.54,UV2.y-UV.y);
		float length = kind == 6 ? 0.53 : 0.85;
		glass = pane(door-vec2(0.0,1.0),vec2(0.365,length),aa);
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
	if (kind >= 6 && kind < 32) {
		vec2 ray = vec2(dot(TANGENT,VIEW),dot(BINORMAL,VIEW));
		vec2 inset = clamp(0.5+(local-0.5)*0.79-ray*0.103,0.025,0.975);
		vec2 atlas = (vec2(mod(slot,2.0),floor(slot*0.5))+vec2(inset.x,1.0-inset.y))/vec2(2.0,4.0);
		vec3 inside = retail ? texture(shops,atlas).rgb : texture(rooms,atlas).rgb;
		float lit = step(fract(phase+slot*0.275),0.12+night*0.51);
		float light = retail ? 0.38+night*0.5 : 0.045+lit*(0.1+night*0.52);
		EMISSION = inside*glass*light;
		base = mix(base,vec3(0.018,0.036,0.05),glass);
	}
	ALBEDO = base;
	AO = maps.r;
	ROUGHNESS = mix(mix(maps.g,0.35,shine),0.115,glass);
	METALLIC = mix(maps.b,metal,max(shine,glass*0.36));
	NORMAL_MAP = masonry ? texture(brick_normal,tile).rgb : texture(relief,tile).rgb;
	NORMAL_MAP_DEPTH = mix(0.52,0.024,glass);
}
