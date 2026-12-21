shader_type spatial;

uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D brick_normal : hint_normal;
uniform sampler2D brick_arm;
uniform sampler2D steel;
uniform sampler2D rooms : source_color, repeat_disable;
uniform sampler2D shops : source_color, repeat_disable;
uniform sampler2D enamel : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform float night;
varying flat int kind;
varying float height;

void vertex() {
	kind = int(round(COLOR.a * 255.0));
	height = VERTEX.y;
}

void fragment() {
	// Blender: architectural UVs in metres, normalized UVs on glazing and enamel.
	bool masonry = kind == 1;
	vec2 tile = UV * (masonry ? 0.32 : 0.47);
	vec3 maps = masonry ? texture(brick_arm, tile).rgb : texture(arm, tile).rgb;
	vec3 paint = masonry ? texture(brick, tile).rgb : texture(plaster, tile).rgb;
	vec3 color = paint * COLOR.rgb * (masonry ? 1.6 : 1.95);
	float metal = texture(steel, tile).r;
	NORMAL_MAP = masonry ? texture(brick_normal, tile).rgb : texture(relief, tile).rgb;
	NORMAL_MAP_DEPTH = 0.44;
	ROUGHNESS = maps.g;
	METALLIC = maps.b;
	AO = maps.r;
	if (kind >= 32) {
		float i = float(kind-32);
		vec2 uv = clamp(UV, 0.006, 0.994);
		vec2 label = i < 8.0 ? vec2(uv.x, (i+uv.y)/16.0) : vec2((i-8.0+uv.x)/8.0, 0.5+uv.y*0.5);
		if (i == 12.0) { label = vec2(0.5) + uv*vec2(0.5,0.25); }
		if (i >= 13.0) { label = vec2(0.5+(i-13.0)*0.25,0.75) + uv*0.25; }
		vec3 art = texture(enamel, label).rgb;
		color = art*(0.72+paint*0.57);
		EMISSION = art * (0.15 + night*(i >= 8.0 && i < 12.0 ? 2.9 : 0.68));
		if (i == 12.0) { EMISSION *= 0.16; }
		NORMAL_MAP_DEPTH = 0.09;
		ROUGHNESS = 0.31;
	} else if (kind >= 8) {
		float slot = mod(float(kind), 8.0);
		bool shop = kind >= 16;
		vec2 ray = vec2(dot(VIEW,TANGENT),dot(VIEW,BINORMAL));
		vec2 scale = kind >= 24 ? vec2(0.19,0.79) : vec2(0.81);
		vec2 p = clamp(0.5+(UV-0.5)*scale-ray*0.135, 0.018, 0.982);
		vec2 atlas = (vec2(mod(slot,2.0), floor(slot*0.5)) + p) / vec2(2.0,4.0);
		vec3 inside = shop ? texture(shops,atlas).rgb : texture(rooms,atlas).rgb;
		float phase = fract(slot*0.619 + floor((height-4.0)/3.33)*0.29);
		float lit = smoothstep(0.22, 0.49, phase);
		float slats = smoothstep(0.6, 0.9, fract(UV.y*24.0));
		if (!shop && UV.y < phase*0.82) {
			inside = mix(inside,vec3(0.24,0.17,0.095),0.63+0.32*slats);
		}
		float light = shop ? 0.32+night*0.37 : 0.085+night*lit*0.65;
		if (kind >= 24) { light *= 0.52; }
		vec2 edge = min(UV, 1.0-UV);
		float shade = smoothstep(0.0, 0.065, min(edge.x,edge.y));
		EMISSION = inside * light * shade;
		color = vec3(0.021,0.044,0.052);
		NORMAL_MAP_DEPTH = 0.022;
		ROUGHNESS = 0.105;
		METALLIC = metal*0.34;
	} else if (kind == 3) {
		EMISSION = COLOR.rgb * (1.45 + night*3.0);
	} else if (kind == 2) {
		METALLIC = metal;
		ROUGHNESS = maps.g*0.54;
	} else if (kind == 4 || kind == 5) {
		vec2 grid = UV * (kind == 4 ? vec2(6.0) : vec2(0.0, 5.25));
		vec2 seam = abs(fract(grid)-0.5);
		float joint = kind == 4 ? max(seam.x, seam.y) : seam.y;
		color *= 1.0-0.53*smoothstep(0.44,0.5,joint)*(1.0-smoothstep(0.15,0.5,fwidth(grid.y)));
		if (kind == 4) { ROUGHNESS = 0.25; }
	}
	ALBEDO = color * mix(0.46+paint.r*0.32, 1.0, smoothstep(0.0,0.68,height));
}
