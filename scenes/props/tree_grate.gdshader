shader_type spatial;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_normal;
uniform sampler2D rough;
uniform sampler2D metal;
varying vec2 local;

void vertex() {
	local = VERTEX.xz;
}

void fragment() {
	float r = length(local);
	float angle = atan(local.y, local.x + 0.00001);
	float aa = clamp(fwidth(r), 0.001, 0.018);
	// Cast radial slots interrupted by reinforcing hoops and two panel seams.
	float slot = abs(sin(angle * 28.0)) * r;
	float hoop = abs(fract((r - 0.14) / 0.08) - 0.5);
	float opening = smoothstep(0.055 - aa, 0.055 + aa, slot)
		* smoothstep(0.04, 0.16, hoop) * step(0.15, r) * step(r, 0.45);
	float recess = max(opening, 1.0 - smoothstep(0.12, 0.14, r));
	recess = max(recess, 1.0 - smoothstep(0.001, 0.005, min(abs(local.x), abs(local.y))));
	vec2 uv = local + 0.5;
	float lip = smoothstep(0.476, 0.48, r);
	ALBEDO = texture(paint, uv).rgb * mix(vec3(0.25, 0.31, 0.29), vec3(0.56, 0.46, 0.33), lip)
		* (1.0 - 0.96 * recess);
	ROUGHNESS = mix(texture(rough, uv).r * (1.0 - lip * 0.3), 0.95, recess);
	METALLIC = texture(metal, uv).r * (1.0 - recess);
	NORMAL_MAP = texture(grain, uv).rgb;
}
