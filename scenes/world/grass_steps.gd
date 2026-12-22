extends RefCounted

const Rig := preload("res://scenes/player/rig.gd")

# Each column is one planted sole: world centre and pressure, then heading and side.
# Global uniforms also reach street tiles duplicated after a district streams in.
var steps := Projection.ZERO
var axes := Projection.ZERO
var _skeleton: Skeleton3D
var _feet := PackedInt32Array()


func advance(player: Node3D, delta: float) -> void:
	var before := steps
	var pressed := 0
	var recovery := 0.77
	if player is CharacterBody3D and player.is_on_floor() and player.is_visible_in_tree() \
			and not player.has_meta(&"active_vehicle") \
			and not (player.has_method(&"is_swimming") and player.is_swimming()):
		var rig := player.get_node_or_null("Rig")
		if rig is Rig and is_instance_valid(rig.skeleton):
			# Brief running contacts let the blades recover before the next stride.
			var speed := Vector2(player.velocity.x, player.velocity.z).length()
			recovery = lerpf(recovery, 1.9, smoothstep(2., 6., speed))
			pressed = _sample(rig.skeleton, player.global_position.y)
	for i in 4:
		var contact: Vector4 = steps[i]
		if pressed & (1 << i):
			contact.w = minf(1.0, contact.w + delta * 18.0)
		else:
			contact.w = maxf(0.0, contact.w - delta * recovery)
		steps[i] = contact if contact.w > 0 else Vector4.ZERO
	if steps != before:
		RenderingServer.global_shader_parameter_set(&"grass_steps", steps)
		RenderingServer.global_shader_parameter_set(&"grass_axes", axes)


func _sample(sk: Skeleton3D, floor_y: float) -> int:
	if _skeleton != sk:
		_skeleton = sk
		_feet.clear()
		for side in ["Left", "Right"]:
			for joint in ["Foot", "ToeBase"]:
				_feet.append(sk.find_bone("mixamorig_" + side + joint))
	var pressed := 0
	for i in [0, 2]:
		if _feet[i] < 0 or _feet[i + 1] < 0:
			continue
		var heel := sk.to_global(sk.get_bone_global_pose(_feet[i]).origin)
		var toe := sk.to_global(sk.get_bone_global_pose(_feet[i + 1]).origin)
		if heel.y - floor_y > 0.18 or toe.y - floor_y > 0.068:
			continue
		var center := heel.lerp(toe, 0.65)
		center.y = floor_y
		var heading := Vector2(toe.x - heel.x, toe.z - heel.z).normalized()
		if not heading.is_zero_approx():
			pressed |= _plant(center, heading, i / 2)
	return pressed


func _plant(center: Vector3, heading: Vector2, side: int) -> int:
	# Reuse a planted shoe while the ankle rolls over it. Don't drag old marks along.
	var index := side
	for i in [side, side + 2]:
		var contact: Vector4 = steps[i]
		var previous := Vector3(contact.x, contact.y, contact.z)
		if contact.w > 0.0 and previous.distance_squared_to(center) < 0.28 * 0.28:
			return 1 << i
		if contact.w < steps[index].w:
			index = i
	if steps[index].w > 0.0:
		return 0
	steps[index] = Vector4(center.x, center.y, center.z, 0.0)
	axes[index] = Vector4(heading.x, heading.y, -heading.y, heading.x)
	return 1 << index


func clear() -> void:
	RenderingServer.global_shader_parameter_set(&"grass_steps", Projection.ZERO)
	RenderingServer.global_shader_parameter_set(&"grass_axes", Projection.ZERO)
