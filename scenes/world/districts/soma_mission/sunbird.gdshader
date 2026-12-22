shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5);
	float scan = smoothstep(0.34, 0.48, fract(local.y*19.0 - TIME*2.2));
	float sweep = pow(max(0.0, cos(local.x*3.0 - TIME*4.0)), 12.0);
	ALBEDO = COLOR.rgb * (1.35 + scan + sweep) + vec3(0.12, 0.86, 1.0) * rim;
	ALPHA = 0.68 + scan*0.24;
}
