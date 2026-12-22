shader_type spatial;
render_mode cull_disabled;

uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal;
uniform sampler2D arm;
uniform sampler2D alloy;
uniform sampler2D shops : source_color, filter_linear_mipmap_anisotropic;
varying float roof;
uniform float darkness = 0.0;

void vertex() {
	roof = NORMAL.y;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(27.17, 89.33))) * 23143.4);
}

void fragment() {
	vec2 tile = UV / 4.0;
	vec3 pbr = texture(arm, tile).rgb;
	vec3 masonry = texture(stone, tile).rgb * COLOR.rgb;
	float seed = round(UV2.y);
	float office = step(45.0, round(UV2.x));
	float variant = mod(seed, 5.0);
	float lobby = 1.0 - step(4.5, UV.y);
	vec2 grid = UV / vec2(2.3 + 0.28 * mod(seed, 4.0), 3.6 + 0.12 * mod(seed, 5.0));
	grid.y = mix(1.0 + (UV.y - 4.5) / (3.65 + 0.21 * variant), UV.y / 4.5, lobby);
	vec2 cell = floor(grid) + seed;
	vec2 f = fract(grid);
	vec2 frame = min(f, 1.0 - f);
	vec2 margin = mix(vec2(0.16, 0.18), vec2(0.023, 0.071), office);
	margin.x += (0.014 * variant) * office;
	margin.y += (0.023 * mod(seed, 3.0)) * office;
	margin = mix(margin, vec2(0.037,0.12), lobby);
	vec2 aa = min(fwidth(grid), vec2(0.12)) + 0.001;
	vec2 pane = smoothstep(margin-aa, margin+aa, frame);
	float glass = pane.x * pane.y * (1.0 - roof);
	float lit = mix(smoothstep(0.68, 0.9, hash(cell)) * (0.14 + darkness), 0.24, lobby) * glass;
	float shade = smoothstep(0.0, 0.16, 1.0-f.y) * smoothstep(0.0, 0.12, f.x);
	vec3 room = mix(vec3(1.0,0.55,0.23), vec3(0.34,0.71,1.0), hash(cell.yx));
	float blind = mix(smoothstep(0.16, 0.22, fract(f.y * 12.0)), 0.84, smoothstep(0.02,0.08,aa.y));
	// Recessed reveals. View-dependent inner edges and an overhead light strip.
	vec2 eye = vec2(dot(VIEW,TANGENT), -dot(VIEW,BINORMAL));
	vec2 inner = f - 0.17 * eye / max(abs(dot(VIEW,NORMAL)),0.22);
	vec2 edge = min(inner,1.0-inner);
	float reveal = smoothstep(-0.02,0.04,min(edge.x, edge.y));
	float strip = step(0.72,inner.y) * step(inner.y,0.78) * reveal;
	float awning = smoothstep(3.48,3.56,UV.y) * (1.0 - smoothstep(4.4,4.49,UV.y)) * (1.0 - roof);
	float band = step(0.95, f.y) * office;
	float cap = smoothstep(UV2.x - 1.4, UV2.x - 1.25, UV.y) * (1.0 - roof);
	ALBEDO = mix(masonry * (1.1 + band * 0.9), COLOR.rgb * (0.04 + 0.08 * shade), glass);
	ALBEDO = mix(ALBEDO, COLOR.rgb * 0.09, awning);
	NORMAL_MAP = texture(normal_map, tile).rgb;
	NORMAL_MAP_DEPTH = mix(0.42, 0.035, glass);
	AO = pbr.r * mix(1.0, 0.65 + 0.35 * shade, glass);
	ROUGHNESS = mix(pbr.g, 0.11 + 0.09 * pbr.g, glass);
	METALLIC = mix(pbr.b, texture(alloy, tile).r * 0.62, glass);
	if (lobby > 0.5) {
		vec2 display = vec2(fract(grid.x / 3.0), 1.0 - f.y);
		display -= vec2(0.09, 0.19) * eye / max(abs(dot(VIEW,NORMAL)),0.45);
		display = clamp(display, vec2(0.015), vec2(0.985));
		float row = floor(hash(vec2(seed,floor(grid.x / 3.0))) * 4.0);
		room = textureLod(shops, (display + vec2(0.0,row)) * vec2(1.0,0.25), max(0.0,log2(length(VERTEX) * 0.26))).rgb;
		lit = glass * (0.95 + darkness * 1.4);
		blind = 0.0;
		reveal = 1.0;
	}
	EMISSION = room * lit * (0.09 + 0.32 * shade + 0.16 * blind + strip) * (0.4 + 0.6 * reveal) * (1.0-awning)
		+ cap * office * (0.19 + darkness) * mix(vec3(0.12,0.86,1.0), vec3(1.0,0.27,0.09), step(18.0,seed));
}
