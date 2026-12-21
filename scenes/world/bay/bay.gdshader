shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;

// Sample only the texel validated by scene_depth, never a dry neighbor.
uniform sampler2D scene_color : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D ripples : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap, repeat_enable;
instance uniform float refraction : hint_range(0.0, 1.0) = 1.0;
instance uniform float wave_time;

varying vec3 surface;

// Concentrate the fixed-size mesh around the viewer, fading displacement
// before the long triangles that reach the original bay boundary.
void vertex() {
	vec2 center = MODEL_MATRIX[3].xz;
	vec2 focus = clamp(floor(CAMERA_POSITION_WORLD.xz * 4.0) * 0.25 - center,
			vec2(-5950.0), vec2(5950.0));
	vec2 grid = VERTEX.xz / 6000.0;
	vec2 apron = smoothstep(vec2(0.94), vec2(1.0), abs(grid));
	VERTEX.xz = mix(focus + grid * 32.0, VERTEX.xz, apron);
	vec2 p = VERTEX.xz + center;
	float swell = 0.052 * sin(dot(p, vec2(1.06, -0.73)) - wave_time * 2.15)
			+ 0.028 * sin(dot(p, vec2(0.86, 2.34)) - wave_time * 3.24);
	VERTEX.y += swell * (1.0 - smoothstep(16.0, 29.0, length(p - CAMERA_POSITION_WORLD.xz)));
	surface = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 scene_position(vec2 uv, mat4 inverse_projection) {
	float depth = textureLod(scene_depth, uv, 0.0).r;
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return view.xyz / view.w;
}

void fragment() {
	vec2 p = surface.xz;
	vec2 uv = p / 7.8 - wave_time * vec2(0.036, 0.012);
	vec2 cross_uv = p.yx / 3.4 + wave_time * vec2(-0.039, 0.022);
	vec3 waves = texture(ripples, uv).rgb;
	vec3 chop = texture(ripples, cross_uv).rgb;
	vec2 slope = (waves.rg - 0.5) * 0.53 + (chop.gr - 0.5) * 0.27;
	slope += vec2(1.06, -0.73) * 0.052 * cos(dot(p, vec2(1.06, -0.73)) - wave_time * 2.15);
	slope += vec2(0.86, 2.34) * 0.028 * cos(dot(p, vec2(0.86, 2.34)) - wave_time * 3.24);
	vec3 normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 incident = mat3(INV_VIEW_MATRIX) * -VIEW;
	vec3 bottom = scene_position(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 delta = mat3(INV_VIEW_MATRIX) * (bottom - VERTEX);
	float depth = max(-delta.y, 0.0);
	vec2 sample_uv = SCREEN_UV;
	float distance_in_water = length(delta);
	if (FRONT_FACING && distance_in_water < 9.0) {
		// Reproject the Snell ray onto the first hit's horizontal plane.
		vec3 ray = refract(incident, normal, 1.0 / 1.333);
		vec3 offset = ray * (min(depth, 1.5) / max(-ray.y, 0.1));
		vec4 clip = PROJECTION_MATRIX * vec4(VERTEX + mat3(VIEW_MATRIX) * offset, 1.0);
		vec2 warped = clip.xy / max(clip.w, 0.001) * 0.5 + 0.5;
		float strength = refraction * (1.0 - smoothstep(3.0, 9.0, distance_in_water));
		vec2 shift = warped - SCREEN_UV;
		shift *= strength / (1.0 + length(shift) * 6.0);
		// Limit the warp to half the remaining margin so it can't flatten
		// the sampled image into bands as it returns to the screen edge.
		vec2 edge = min(SCREEN_UV, 1.0 - SCREEN_UV);
		float margin = 0.5 * min(edge.x, edge.y);
		warped = SCREEN_UV + shift * margin * inversesqrt(margin * margin + dot(shift, shift));
		vec3 hit = scene_position(warped, INV_PROJECTION_MATRIX);
		vec3 path = mat3(INV_VIEW_MATRIX) * (hit - VERTEX);
		// A displaced UV can hit a dry rock, boat or swimmer in front.
		if (path.y < 0.0 && hit.z < VERTEX.z && all(greaterThan(warped, vec2(0.0)))
				&& all(lessThan(warped, vec2(1.0)))) {
			sample_uv = warped;
			distance_in_water = length(path);
		}
	}

	vec3 maps = texture(arm, uv).rgb;
	vec3 transmitted = textureLod(scene_color, sample_uv, 0.0).rgb;
	float facing = max(dot(-incident, normal), 0.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	vec3 through = exp(-vec3(0.87, 0.42, 0.34) * distance_in_water) * (1.0 - fresnel);
	float foam = (1.0 - smoothstep(0.01, 0.09, depth)) * smoothstep(0.4, 1.3, waves.b + chop.b);
	foam *= texture(ripples, cross_uv * 4.5).r;
	if (!FRONT_FACING) {
		through = vec3(0.77, 0.91, 0.95);
		normal = -normal;
		foam = 0.0;
	}
	NORMAL = mat3(VIEW_MATRIX) * normal;
	ALBEDO = mix(texture(albedo, uv).rgb * (1.0 - through), vec3(0.74), foam);
	EMISSION = transmitted * through * (1.0 - foam);
	SPECULAR = 0.35;
	ROUGHNESS = mix(maps.g, 0.65, foam);
	METALLIC = maps.b;
	AO = maps.r;
	ALPHA = 1.0;
}
