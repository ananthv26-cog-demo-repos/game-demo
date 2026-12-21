shader_type spatial;

uniform sampler2D feathers : source_color, filter_linear_mipmap;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform sampler2D arm : filter_linear_mipmap;

// Both meshes face -Z. UV2.x labels rigid parts in tenths: body, head, feet, wings.
instance uniform bool gull = false;
instance uniform float tint = 1.0;
instance uniform vec4 pose; // spread, stroke phase, amplitude, peck
varying float bib;

mat2 turn(float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
}

void vertex() {
	float spread = pose.x;
	bib = 0.0;
	mat3 rotation = mat3(1.0);
	if (UV2.x > 0.25) {
		float side = sign(VERTEX.x);
		float reach = abs(VERTEX.x);
		float span = reach / (gull ? 0.71 : 0.345);
		// The wrist trails the shoulder at each reversal.
		float stroke = sin(pose.y - span * 1.15) * pose.z;
		mat2 beat = turn(side * (stroke + 0.13 - 0.12 * span));
		vec2 pivot = vec2(side * 0.034, gull ? 0.16 : 0.12);
		vec3 flying = vec3(pivot + beat * (VERTEX.xy - pivot), VERTEX.z);
		vec3 folded = vec3(
			side * (0.038 + (VERTEX.y - 0.12) * 0.78 - 0.018 * span),
			0.117 - 0.049 * span + 0.4 * VERTEX.z,
			-0.075 + 0.69 * reach + 0.3 * VERTEX.z);
		VERTEX = mix(folded, flying, spread);
		mat3 rest = mat3(vec3(0.0, 0.0, side), vec3(side, 0.0, 0.0), vec3(0.0, 1.0, 0.0));
		rotation = rest * (1.0 - spread) + mat3(beat) * spread;
	} else if (!gull && UV2.x > 0.15) {
		vec2 hip = vec2(0.058, 0.0);
		VERTEX.yz = hip + turn(-1.56 * spread) * (VERTEX.yz - hip);
	} else if (!gull) {
		bool head = UV2.x > 0.05;
		if (head) {
			bib = smoothstep(0.13, 0.16, VERTEX.y) * (1.0 - smoothstep(0.17, 0.19, VERTEX.y));
		}
		float pitch = -pose.w * 0.60;
		if (head) {
			pitch -= (0.52 * pose.w + 0.45 * spread) * smoothstep(0.09, 0.18, VERTEX.y);
		}
		vec2 pivot = vec2(0.092, -0.012);
		mat2 nod = turn(pitch);
		VERTEX.yz = pivot + nod * (VERTEX.yz - pivot);
		rotation[1].yz = nod[0];
		rotation[2].yz = nod[1];
	}
	NORMAL = normalize(rotation * NORMAL);
	TANGENT = normalize(rotation * TANGENT);
	BINORMAL = normalize(rotation * BINORMAL);
}

void fragment() {
	vec3 packed = texture(arm, UV).rgb;
	vec3 sheen = mix(vec3(1.7, 0.7, 1.4), vec3(0.75, 1.45, 1.2), abs(dot(NORMAL, VIEW)));
	ALBEDO = COLOR.rgb * mix(vec3(0.76), texture(feathers, UV).rgb, 0.46) * tint * mix(vec3(1.0), sheen, bib);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.55;
	AO = packed.r;
	ROUGHNESS = packed.g - 0.16 * bib;
	METALLIC = packed.b;
}
