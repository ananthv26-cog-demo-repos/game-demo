extends RefCounted
## Fit the back to the pavement separately from the four limb contacts.

static var _mask: ImageTexture


static func _ground(node: Node3D, point: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.65, point + Vector3.DOWN, 1)
	var hit := node.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit if hit and hit.normal.y > 0.72 else {}


static func landing(actor: CharacterBody3D, height: float, depth: float, yaw: float) -> Transform3D:
	var back := actor.global_basis.z.rotated(Vector3.UP, yaw)
	var hip := _ground(actor, actor.global_position + back * height * 0.54)
	var head := _ground(actor, actor.global_position + back * height * 0.9)
	if hip.is_empty():
		return Transform3D(Basis(Vector3.RIGHT, PI / 2).rotated(Vector3.UP, yaw), Vector3.UP * depth)
	var normal: Vector3 = hip.normal
	var along := back.slide(normal).normalized()
	if head and absf(head.position.y - hip.position.y) < height * 0.18:
		along = hip.position.direction_to(head.position)
		normal = normal.slide(along).normalized()
	var basis := Basis(normal.cross(along), along, -normal)
	var origin: Vector3 = hip.position - along * height * 0.54 + normal * (depth - 0.004)
	return actor.global_transform.affine_inverse() * Transform3D(basis, origin)


static func settle(visual: Node3D, rig: Skeleton3D) -> void:
	var tween := visual.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	for side in ["Left", "Right"]:
		_rest_limb(rig, tween, side + "UpLeg", side + "Foot", 0.124)
		_rest_limb(rig, tween, side + "Arm", side + "Hand", 0.048)
	_contact(visual, _ground(visual, visual.to_global(Vector3.UP * visual.height * 0.65)), 0.78, 1.34)
	_contact(visual, _ground(visual, visual.to_global(Vector3.UP * visual.height * 0.91)), 0.39, 0.44)


static func _rest_limb(rig: Skeleton3D, tween: Tween, root: String, end: String, radius: float) -> void:
	var joint := rig.find_bone("mixamorig_" + root)
	var tip := rig.find_bone("mixamorig_" + end)
	var pivot := rig.to_global(rig.get_bone_global_pose(joint).origin)
	var point := rig.to_global(rig.get_bone_global_pose(tip).origin)
	var hit := _ground(rig, point)
	if hit.is_empty():
		return
	# Rotate the whole chain without stretching the hand or shoe on a ramp.
	var normal: Vector3 = hit.normal
	var arm := point - pivot
	var offset := normal.dot(hit.position - pivot) + radius
	var angle := asin(clampf(offset / arm.length(), -1, 1)) - asin(clampf(normal.dot(arm.normalized()), -1, 1))
	var parent := rig.global_basis * rig.get_bone_global_pose(rig.get_bone_parent(joint)).basis
	var axis := (parent.inverse() * arm.cross(normal)).normalized()
	if axis.is_zero_approx():
		return
	var start := rig.get_bone_pose_rotation(joint)
	var finish := Quaternion(axis, clampf(angle, -0.55, 0.55)) * start
	var apply := func(q: Quaternion): rig.set_bone_pose_rotation(joint, q)
	tween.tween_method(apply, start, finish, 0.16 if end.ends_with("Hand") else 0.22)
	_contact(rig, hit, radius * 3.4, radius * 4.5)


static func _contact(node: Node3D, hit: Dictionary, width: float, length: float) -> void:
	if not hit or DisplayServer.get_name() == "headless":
		return
	if not _mask:
		var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in image.get_height():
			for x in image.get_width():
				var distance := Vector2(x - 31.5, y - 31.5).length()
				var alpha := 0.76 * (1.0 - smoothstep(4.0, 30.0, distance))
				image.set_pixel(x, y, Color(0.04, 0.02, 0.02, alpha))
		_mask = ImageTexture.create_from_image(image)
	var patch := Decal.new()
	patch.texture_albedo = _mask
	patch.size = Vector3(width, 0.10, length)
	patch.normal_fade = 0.65
	patch.distance_fade_enabled = true
	patch.distance_fade_begin = 15.0
	node.add_child(patch)
	var across := node.global_basis.x.slide(hit.normal).normalized()
	patch.global_transform = Transform3D(Basis(across, hit.normal, across.cross(hit.normal)), hit.position)
