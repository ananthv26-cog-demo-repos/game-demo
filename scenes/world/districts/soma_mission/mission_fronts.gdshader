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
uniform sampler2D produce : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D enamel : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D pasteups : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable;
uniform float night;
instance uniform vec3 anchor_offset = vec3(0.0);
varying flat int kind;
varying vec3 local;

void vertex() {
	kind = int(round(COLOR.a * 255.0));
	local = VERTEX + anchor_offset;
}

// Project onto the original wall so the tags follow its siding and grout.
vec3 paste(vec3 base, vec2 at, vec4 rect) {
	vec4 ink = texture(pasteups, rect.xy + clamp(at, 0.005, 0.995)*rect.zw);
	vec2 edge = min(at, 1.0-at);
	return mix(base, ink.rgb, ink.a*0.92*smoothstep(0.0,0.014,min(edge.x,edge.y)));
}

void fragment() {
	// Blender: architectural UVs in metres, normalized UVs on glazing and enamel.
	float height = local.y;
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
	if (kind >= 48) {
		vec2 label = vec2(float(kind-48)*0.25, 0.625) + clamp(UV,0.005,0.995)*vec2(0.25,0.375);
		color = texture(pasteups,label).rgb * (0.75+paint);
		EMISSION = color * (0.16+night*0.41);
		ROUGHNESS = 0.85;
		NORMAL_MAP_DEPTH = 0.16;
	} else if (kind >= 32) {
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
		ROUGHNESS = 0.31 + 0.2 * maps.g;
	} else if (kind >= 8) {
		float slot = mod(float(kind), 8.0);
		bool shop = kind >= 16;
		vec2 ray = vec2(dot(VIEW,TANGENT),dot(VIEW,BINORMAL));
		vec2 scale = kind >= 24 ? vec2(0.19,0.79) : vec2(0.81);
		vec2 p = clamp(0.5+(UV-0.5)*scale-ray*0.135, 0.018, 0.982);
		vec2 atlas = (vec2(mod(slot,2.0), floor(slot*0.5)) + p) / vec2(2.0,4.0);
		vec3 inside;
		if (kind == 31) {
			// Continuous Blender bake behind all four display windows and both door panes.
			vec2 counter = vec2(local.x, 1.62-height) - ray*0.21;
			inside = texture(produce, 0.5+counter/vec2(16.4,2.81)).rgb;
		} else {
			inside = shop ? texture(shops,atlas).rgb : texture(rooms,atlas).rgb;
		}
		float phase = fract(slot*0.619 + floor((height-4.0)/3.33)*0.29);
		float lit = smoothstep(0.22, 0.49, phase);
		float slats = smoothstep(0.6, 0.9, fract(UV.y*24.0));
		if (!shop && UV.y < phase*0.82) {
			inside = mix(inside,vec3(0.24,0.17,0.095),0.63+0.32*slats);
		}
		float light = shop ? 0.32+night*0.37 : 0.085+night*lit*0.65;
		if (kind == 31) { light = 0.57+night*0.22; }
		else if (kind >= 24) { light *= 0.52; }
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
		METALLIC = metal * 0.39;
		ROUGHNESS = maps.g * 0.79;
	} else if (kind >= 4) {
		bool ceramic = kind == 4 || kind == 7;
		if (kind == 6 && local.x > 7.99) {
			vec2 wall = vec2(-local.z, 3.37-height);
			if (wall.x < 10.0) {
				color = paste(color, (wall-vec2(0.52,0.0))/vec2(9.2,3.45), vec4(0,0,1,0.375));
			} else if (wall.x > 12.0 && wall.x < 17.0) {
				color = paste(color, (wall-vec2(12.5,1.16))/vec2(3.7,2.0), vec4(0.717,0.375,0.283,0.25));
			}
		} else if (kind == 7) {
			vec2 wall = vec2(local.z, 3.0-height);
			if (wall.x > -3.0) {
				color = paste(color, (wall-vec2(-1.84,0.92))/vec2(1.18,0.91), vec4(0.411,0.375,0.306,0.25));
			} else if (wall.x > -7.0) {
				color = paste(color, (wall-vec2(-5.78,0.77))/vec2(2.26,1.37), vec4(0,0.375,0.411,0.25));
			} else if (wall.x > -11.0) {
				color = paste(color, (wall-vec2(-9.28,0.95))/vec2(0.81,1.2), vec4(0.75,0.625,0.25,0.375));
			}
		}
		vec2 grid = UV * (ceramic ? vec2(6.0) : vec2(0.0, 5.25));
		vec2 seam = abs(fract(grid)-0.5);
		float joint = ceramic ? max(seam.x, seam.y) : seam.y;
		color *= 1.0-0.53*smoothstep(0.44,0.5,joint)*(1.0-smoothstep(0.15,0.5,fwidth(grid.y)));
		if (ceramic) { ROUGHNESS = 0.31 + 0.18 * maps.g; }
	}
	if ((kind < 8 && kind != 3) || (kind >= 32 && kind < 48)) {
		// Runoff, damp patches, chips. Keep the glass and neon clean.
		vec3 age = texture(wear, vec2(local.x+local.z, height)*vec2(0.215,0.173)).rgb;
		float foot = 1.0-smoothstep(0.0,1.25,height);
		float sill = mod(4.89-height,3.33);
		float drip = age.r*(1.0-smoothstep(0.0,1.37,sill))*smoothstep(0.0,0.12,sill)*step(3.6,height);
		if (kind == 6 && local.x > 7.99) {
			float sash = abs(mod(-local.z-0.03,4.14)-2.07);
			drip *= 1.0-smoothstep(0.8,1.2,sash);
		}
		float grime = age.g*(0.29+0.52*foot) + drip*0.55;
		float chips = age.b*(0.14+0.46*foot+0.24*age.g);
		color = mix(color, kind == 2 ? vec3(0.21,0.055,0.013) : paint, chips);
		color *= 1.0-grime*vec3(0.79,0.89,0.96);
		ROUGHNESS = mix(ROUGHNESS,0.92,clamp(grime+chips,0.0,1.0));
		if (kind >= 32) { EMISSION *= (1.0-chips)*(1.0-grime); }
	}
	ALBEDO = color * mix(0.46+paint.r*0.32, 1.0, smoothstep(0.0,0.68,height));
}
