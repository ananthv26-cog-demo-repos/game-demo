shader_type spatial;

uniform sampler2D coating : repeat_enable;
uniform sampler2D bronze : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D plate : source_color;
uniform sampler2D relief : hint_normal;
uniform sampler2D metal;
uniform sampler2D rough;
uniform bool authored = false;
uniform float night;

varying vec3 local;
varying vec3 face;

void vertex() {
	local = VERTEX;
	face = NORMAL;
}

void fragment() {
	// Work in metres so the same vertical streak crosses adjacent ribs and plates.
	vec3 n = abs(face);
	vec2 uv = vec2(n.x > n.z ? local.z : local.x, -local.y);
	if (n.y > max(n.x, n.z)) { uv = local.xz; }
	vec3 age = texture(coating, uv / vec2(8.3, 13.5)).rgb;
	float chalk = texture(coating, uv / vec2(28.0, 42.0)).r;
	vec2 grain = uv * 1.43;
	vec3 iron = texture(plate, grain).rgb;
	vec3 base = authored ? COLOR.rgb : vec3(0.53, 0.052, 0.015);
	float tide = 1.0 - smoothstep(5.0, 14.0, local.y);
	float runoff = smoothstep(0.49, 0.93, age.g);
	float seam = 1.0 - smoothstep(0.1, 0.5, abs(mod(local.y - 65.52 + 2.14, 4.28) - 2.14));
	float chips = smoothstep(0.78, 0.95, age.b + runoff*0.08) * max(seam, tide);
	vec3 paint = base * (0.32 + age.r*0.22 + chalk*0.18 + iron*0.18);
	paint = mix(paint, vec3(0.13, 0.039, 0.014), chips*0.56);
	paint *= 1.0 - runoff*mix(0.33, 0.12, night) - tide*0.25;
	// Preserve orange under the night grade without making the steel emissive.
	paint.g += 0.12 * night * max(0.0, paint.r - 1.8 * paint.g);
	float exposed = chips;
	if (authored && COLOR.a > 0.9 && face.z > 0.9) {
		paint = texture(bronze, UV).rgb * (0.72 + age.r*0.4);
		exposed = 0.68;
	}
	ALBEDO = paint;
	ROUGHNESS = clamp(0.56 + texture(rough, grain).r*0.28 + age.r*0.13 - exposed*0.18, 0.48, 0.94);
	METALLIC = texture(metal, grain).r * exposed;
	SPECULAR = 0.29;
	NORMAL_MAP = texture(relief, grain).rgb;
	NORMAL_MAP_DEPTH = 0.12;
}
