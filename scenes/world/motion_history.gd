extends CompositorEffect
## Limit stale TAA history on moving surfaces before Godot resolves the frame.
## Keep the current motion vectors intact for reprojection and the next frame.

const SOURCE := """
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(rg16f, set = 0, binding = 0) uniform readonly image2D velocity;
layout(rgba16f, set = 0, binding = 1) uniform image2D history;
layout(rgba16f, set = 0, binding = 2) uniform image2D color;
layout(rg16f, set = 0, binding = 3) uniform image2D previous;
layout(rgba16f, set = 0, binding = 4) uniform image2D scratch;
layout(push_constant, std430) uniform Params { bool apply; };

const float FAST = 5.0; // Pixels per frame, twice Godot's disocclusion threshold.

// Godot samples previous velocity at floor(pixel + 0.5 + motion). Only
// hint in place if the background still samples this texel, not its neighbor.
bool stationary(vec2 motion) {
	return all(lessThan(abs(motion), vec2(0.5)));
}

// A fast silhouette can still need the same history as the exposed background.
// Allow a pixel of acceleration, but don't treat a camera stop as a silhouette.
bool shared_history(ivec2 p, ivec2 size, vec2 prior) {
	ivec2 predicted = p - ivec2(round(prior));
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 q = clamp(predicted + ivec2(x, y), ivec2(0), size - 1);
			if (length(imageLoad(velocity, q).xy * size - prior) < 2.5) return true;
		}
	}
	return false;
}

// Replace lost temporal smoothing with samples from the same moving surface.
vec4 spatial_sample(ivec2 p, ivec2 size, vec2 motion) {
	vec4 center = imageLoad(color, p);
	vec3 sum = center.rgb;
	float weight = 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 q = clamp(p + ivec2(x, y), ivec2(0), size - 1);
			if (length(imageLoad(velocity, q).xy * size - motion) > 1.0) continue;
			sum += imageLoad(color, q).rgb;
			weight += 1.0;
		}
	}
	return vec4(sum / weight, center.a);
}

// Separate brightness from chroma: noisy shadows on pavement can span a
// wide luminance range without making the old jacket color plausible.
vec3 to_ycocg(vec3 c) {
	return vec3(dot(c, vec3(0.25, 0.5, 0.25)), 0.5 * (c.r - c.b), dot(c, vec3(-0.25, 0.5, -0.25)));
}

vec3 to_rgb(vec3 c) {
	return vec3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z);
}

// Motion points backwards. Look for a surface moving away from p within
// a few pixels, even after both velocities at p have settled to zero.
bool receding_edge(ivec2 p, ivec2 size) {
	const int radius = 4;
	ivec2 dx = ivec2(radius, 0);
	ivec2 dy = ivec2(0, radius);
	return (p.x >= radius && imageLoad(previous, p - dx).x * size.x >= 0.25) ||
			(p.x < size.x - radius && imageLoad(previous, p + dx).x * size.x <= -0.25) ||
			(p.y >= radius && imageLoad(previous, p - dy).y * size.y >= 0.25) ||
			(p.y < size.y - radius && imageLoad(previous, p + dy).y * size.y <= -0.25);
}

void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(velocity);
	if (any(greaterThanEqual(p, size))) return;
	vec2 motion = imageLoad(velocity, p).xy * size;
	vec2 prior = imageLoad(previous, p).xy * size;
	bool exposed = stationary(motion) && length(prior) > FAST &&
			length(prior - motion) > FAST && shared_history(p, size, prior);
	ivec2 source = clamp(p + ivec2(floor(motion + 0.5)), ivec2(0), size - 1);
	bool moving = length(motion) > FAST && stationary(imageLoad(velocity, source).xy * size);
	if (apply) {
		if (exposed) {
			// Godot 4.4 TAA adds 0.01 current weight per pixel of velocity
			// disagreement, then overwrites prev_velocity after resolving.
			vec2 hint = prior + 100.0 * normalize(prior - motion);
			imageStore(previous, p, vec4(hint / size, 0.0, 0.0));
		}
		if (exposed || moving) imageStore(color, p, imageLoad(scratch, p));
		return;
	}
	if (exposed || moving) {
		bool match_prior = length(imageLoad(previous, source).xy * size - motion) < 2.5;
		imageStore(scratch, p, exposed || match_prior ? spatial_sample(p, size, motion) : imageLoad(color, p));
	}

	float delta = length(prior - motion);
	float speed = max(length(motion), delta);
	// The trailing-edge guard can preserve a shared sample for the foreground.
	// Recheck the exposed background once the edge has moved past it.
	bool wake = speed < 0.2 && receding_edge(p, size);
	if (speed < 0.75 && !wake) return;

	// One writer per history texel. Motion points backwards: predict its
	// current position and require the surface there to agree within a pixel.
	ivec2 now = p - ivec2(round(motion));
	if (any(lessThan(now, ivec2(1))) || any(greaterThanEqual(now, size - 1))) return;
	if (length(imageLoad(velocity, now).xy * size - motion) > 1.0) return;

	// A trailing edge and newly uncovered pixels can both reproject to p.
	// Preserve the old foreground sample if it still borders the background.
	ivec2 ahead = clamp(p - ivec2(round(prior)), ivec2(0), size - 1);
	vec2 front = imageLoad(velocity, ahead).xy * size;
	if (delta > 0.75 && length(front - prior) < 1.0) {
		ivec2 edge = clamp(ahead + ivec2(round(normalize(prior - motion))), ivec2(0), size - 1);
		if (length(imageLoad(velocity, edge).xy * size - front) > 0.75) return;
	}

	// Only gather samples moving with the center, not across the silhouette.
	vec3 total = vec3(0.0);
	vec3 square = vec3(0.0);
	float count = 0.0;
	float tolerance = wake ? 0.25 : 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 s = now + ivec2(x, y);
			if (length(imageLoad(velocity, s).xy * size - motion) > tolerance) continue;
			vec3 c = to_ycocg(imageLoad(color, s).rgb);
			total += c;
			square += c * c;
			count += 1.0;
		}
	}
	vec3 mean = total / count;
	vec3 dev = sqrt(abs(square / count - mean * mean));

	// Tighten to the local mean only at a motion boundary, not on camera
	// acceleration alone. Elsewhere keep history inside the variance bounds.
	float change = min(delta, length(front - motion));
	float reject = wake ? 0.5 : smoothstep(0.75, 2.0, change);
	vec3 margin = (1.0 - reject) * (0.003 + 0.02 * abs(mean) + 0.85 * dev);
	vec4 old = imageLoad(history, p);
	vec3 clipped = clamp(to_ycocg(old.rgb), mean - margin, mean + margin);
	// The resolve still uses history at high contrast. Avoid replacing a
	// shared sample entirely with background. Clip harder right at the edge,
	// where TAA's own 3x3 bounds include both surfaces and can let echoes through.
	if (exposed) clipped = mix(to_ycocg(old.rgb), clipped, count < 9.0 ? 0.5 : 0.33);
	imageStore(history, p, vec4(max(to_rgb(clipped), vec3(0.0)), old.a));
}
"""

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID


func _init() -> void:
	# Forward+ invokes this after motion vectors are ready, just before TAA.
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _shader.is_valid():
		_rd.free_rid(_shader)


func _compile() -> void:
	_rd = RenderingServer.get_rendering_device()
	var source := RDShaderSource.new()
	source.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(source)
	if not spirv.compile_error_compute.is_empty():
		push_error(spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)


func _image(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(texture)
	return uniform


func _compatible(buffers: RenderSceneBuffersRD, texture: StringName, expected: int) -> bool:
	if not buffers.has_texture(&"taa", texture):
		return false
	var size := buffers.get_internal_size()
	var format := buffers.get_texture_format(&"taa", texture)
	return (format.format == expected and format.usage_bits & RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
			and format.width == size.x and format.height == size.y
			and format.array_layers >= buffers.get_view_count())


func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers or not buffers.get_use_taa():
		return
	# Renderer-private textures: fall back to stock TAA if their layout changes.
	if not _compatible(buffers, &"history", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT):
		return
	if not _compatible(buffers, &"prev_velocity", RenderingDevice.DATA_FORMAT_R16G16_SFLOAT):
		return
	if not _compatible(buffers, &"temp", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT):
		return
	var size := buffers.get_internal_size()
	if not _rd:
		_compile()
	if not _pipeline.is_valid():
		return
	for view in buffers.get_view_count():
		var history := buffers.get_texture_slice(&"taa", &"history", view, 0, 1, 1)
		var previous := buffers.get_texture_slice(&"taa", &"prev_velocity", view, 0, 1, 1)
		var scratch := buffers.get_texture_slice(&"taa", &"temp", view, 0, 1, 1)
		var uniforms := UniformSetCacheRD.get_cache(_shader, 0, [
			_image(0, buffers.get_velocity_layer(view)), _image(1, history),
			_image(2, buffers.get_color_layer(view)), _image(3, previous),
			_image(4, scratch),
		])
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, _pipeline)
		_rd.compute_list_bind_uniform_set(list, uniforms, 0)
		# Finish all neighborhood reads before changing color or previous velocity.
		# TAA overwrites its temp image immediately after these passes.
		for phase in 2:
			if phase == 1:
				_rd.compute_list_add_barrier(list)
			var params := PackedInt32Array([phase, 0, 0, 0]).to_byte_array()
			_rd.compute_list_set_push_constant(list, params, params.size())
			_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
		_rd.compute_list_end()
