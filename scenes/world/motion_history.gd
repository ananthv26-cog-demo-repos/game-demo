extends CompositorEffect
## Reject history where a moving surface reveals a different surface behind it.
## Godot 4.4's TAA uses prev_velocity only for rejection, then replaces it from
## the real motion vectors. Never modify the current velocity or color buffers.

const SOURCE := """
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(rg16f, set = 0, binding = 0) uniform readonly image2D velocity;
layout(rg16f, set = 0, binding = 1) uniform image2D previous;

void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(velocity);
	if (any(greaterThanEqual(p, size))) return;

	vec2 prior = imageLoad(previous, p).xy;
	vec2 motion = imageLoad(velocity, p).xy;
	float difference = length((prior - motion) * size);
	if (difference < 0.75) return;

	// Work in history coordinates: one writer per texel. Godot motion
	// points backwards, so subtract it to predict each surface's position.
	ivec2 now = p - ivec2(round(motion * size));
	if (any(lessThan(now, ivec2(0))) || any(greaterThanEqual(now, size))) return;
	vec2 back = imageLoad(velocity, now).xy;
	if (length((back - motion) * size) > 0.75) return;

	// A change across the entire frame is camera acceleration, not an occluder.
	ivec2 ahead = p - ivec2(round(prior * size));
	if (any(lessThan(ahead, ivec2(0))) || any(greaterThanEqual(ahead, size))) return;
	vec2 front = imageLoad(velocity, ahead).xy;
	if (length((front - back) * size) < difference * 0.5) return;

	// Godot 4.4's resolve ramps from 2.5 to 102.5 pixels of velocity
	// difference. Reach full rejection at a 2-pixel discontinuity instead.
	float reject = smoothstep(0.75, 2.0, difference);
	vec2 adjusted = motion + (prior - motion) * max(1.0, 103.0 * reject / difference);
	imageStore(previous, p, vec4(adjusted, 0.0, 0.0));
}
"""

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID


func _init() -> void:
	# Forward+ invokes this after motion vectors are ready, just before TAA.
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT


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


func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers or not buffers.get_use_taa() or not buffers.has_texture(&"taa", &"prev_velocity"):
		return
	# This is a renderer-private texture. Fall back to stock TAA if its layout changes.
	var size := buffers.get_internal_size()
	var format := buffers.get_texture_format(&"taa", &"prev_velocity")
	if (format.format != RenderingDevice.DATA_FORMAT_R16G16_SFLOAT
			or not (format.usage_bits & RenderingDevice.TEXTURE_USAGE_STORAGE_BIT)
			or format.width != size.x or format.height != size.y
			or format.array_layers < buffers.get_view_count()):
		return
	if not _rd:
		_compile()
	if not _pipeline.is_valid():
		return
	for view in buffers.get_view_count():
		var previous := buffers.get_texture_slice(&"taa", &"prev_velocity", view, 0, 1, 1)
		var uniforms := UniformSetCacheRD.get_cache(_shader, 0, [
			_image(0, buffers.get_velocity_layer(view)), _image(1, previous),
		])
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, _pipeline)
		_rd.compute_list_bind_uniform_set(list, uniforms, 0)
		_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
		_rd.compute_list_end()
