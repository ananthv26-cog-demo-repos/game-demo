extends RefCounted
## Apex wheel coordinates are car-local. The two T-pose meshes have wrists
## but no finger joints, so only the seated copy gets the grip geometry.

const CENTER := Vector3(0, 0.70, -1.005)
const COLUMN := Vector3(0, 0.39, 1)
const RADIUS := 0.032

var _knuckles: Vector3
var _suit: bool
var _skeleton: Skeleton3D
var _to_rig: Transform3D


func _init(skeleton: Skeleton3D, car: Node3D, suit: bool) -> void:
	_skeleton = skeleton
	_suit = suit
	_to_rig = skeleton.global_transform.affine_inverse() * car.global_transform
	_knuckles = Vector3(0.803, 1.422, -0.076) if suit else Vector3(0.804, 1.362, -0.033)
	var body := skeleton.find_child("Mesh_0", true, false) as MeshInstance3D
	if body:
		body.mesh = _wrap(body.mesh)


func steer(angle: float) -> void:
	var column := COLUMN.normalized()
	var wheel := Basis(column, angle)
	for side: int in [1, -1]:
		var prefix := "mixamorig_Left" if side == 1 else "mixamorig_Right"
		var arm := _skeleton.find_bone(prefix + "Arm")
		var forearm := _skeleton.find_bone(prefix + "ForeArm")
		var hand := _skeleton.find_bone(prefix + "Hand")
		var shoulder := _skeleton.get_bone_global_rest(arm).origin
		var elbow := _skeleton.get_bone_global_rest(forearm).origin
		var wrist := _skeleton.get_bone_global_rest(hand).origin
		var grip := Vector3(-side * 0.137, 0.72, -1.014)
		var target := _to_rig * (CENTER + wheel * (grip - CENTER))
		var grip_frame := Basis(-side * column, side * Vector3.LEFT, column.cross(Vector3.RIGHT))
		var palm := _to_rig.basis * wheel * grip_frame
		var pivot := Vector3(side * _knuckles.x, _knuckles.y - RADIUS, _knuckles.z)
		var end := target - palm * (pivot - wrist)

		# Solve the elbow triangle with an outward, downward bend. Keep both
		# bone lengths fixed and rotate the wrist with the rim.
		var upper := elbow - shoulder
		var lower := wrist - elbow
		var reach := end - shoulder
		var axis := reach.normalized()
		var along := (upper.length_squared() - lower.length_squared() + reach.length_squared()) / (2 * reach.length())
		var pole := Vector3(side * 0.45, -1, 0).slide(axis).normalized()
		var bend := axis * along + pole * sqrt(maxf(0, upper.length_squared() - along * along))
		_aim(arm, _to_rig.basis * grip_frame, shoulder, upper, bend)
		_aim(forearm, palm, shoulder + bend, lower, reach - bend)
		_pose(hand, palm, end)


func _aim(index: int, frame: Basis, origin: Vector3, rest: Vector3, target: Vector3) -> void:
	var swing := Quaternion((frame * rest).normalized(), target.normalized())
	_pose(index, Basis(swing) * frame, origin)


func _pose(index: int, turn: Basis, origin: Vector3) -> void:
	var rest := _skeleton.get_bone_global_rest(index)
	_skeleton.set_bone_global_pose(index, Transform3D(turn * rest.basis, origin))


# Bind-space thumb center and direction, measured before and after the
# walking import. Work in a mirrored frame so both thumbs have the same arc.
func _thumb_frame(open: bool) -> Transform3D:
	var center := Vector3(-0.002, 0.023, 0.071) if open else Vector3(-0.004, 0.009, 0.060)
	var axis := Vector3(0.83, -0.02, 0.56) if open else Vector3(0.78, -0.59, 0.20)
	if _suit:
		center = Vector3(-0.007, -0.006, 0.073) if open else Vector3(-0.013, -0.016, 0.062)
		axis = Vector3(0.88, -0.20, 0.43) if open else Vector3(0.36, -0.91, 0.22)
	axis = axis.normalized()
	var normal := Vector3.BACK.cross(axis).normalized()
	return Transform3D(Basis(axis, normal, axis.cross(normal)), center)


func _wrap(source: Mesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	# Relaxed walking imports already bend at the knuckles. Don't fold twice.
	# The AABB also covers the relaxed blend shape. Use the base pose only.
	var open := false
	for point in vertices:
		if point.x > _knuckles.x + 2 * RADIUS:
			open = true
			break
	var thumb_frame := _thumb_frame(open).affine_inverse()
	for i in vertices.size():
		var point := vertices[i]
		var length := absf(point.x) - _knuckles.x
		if length < -0.06:
			continue
		var side := signf(point.x)
		var mirror := Basis.from_scale(Vector3(side, 1, 1))
		var pivot := _knuckles - Vector3.UP * RADIUS
		var local := mirror * point - pivot
		var thumb := smoothstep(0.035, 0.054, local.z) * smoothstep(-0.060, -0.027, length)
		if _suit:
			thumb *= 1.0 - smoothstep(0.010, 0.029, local.y)
		if open:
			thumb *= 1.0 - smoothstep(0.024, 0.036, length)

		# Curl toward the inside of the tapered rim, keeping the pads thick.
		var angle := maxf(0, length) / RADIUS * 1.12
		var fingers := local
		if open:
			fingers.x = minf(length, 0)
			fingers.z *= 1 - 0.32 * smoothstep(0, 0.08, length)
		else:
			angle = atan2(maxf(local.x, 0), local.y) * 0.12
		var curl := Basis(Vector3.BACK, -angle)
		fingers = curl * fingers
		var radial := Vector2(fingers.x, fingers.y)
		var contact := smoothstep(-0.040, -0.012, length)
		var radius := maxf(0.014, radial.length() * 0.79)
		radial = radial.lerp(radial.normalized() * radius, contact)
		fingers.x = radial.x
		fingers.y = radial.y - contact * fingers.z * 0.15

		# Bend the whole thumb around the near side instead of pulling the tip.
		if thumb > 0:
			var digit := thumb_frame * local
			var width := 1.0 if open else 2.2
			var across := clampf(digit.z * width, -0.016, 0.016)
			var arc := clampf(-0.20 + (digit.x - across * 0.55) / 0.05, -1.1, 0.48)
			var turn := Basis(Vector3.BACK, arc - PI / 2)
			var height := 0.042 + digit.x * 0.48 + across
			var pad := turn * Vector3(0, clampf(-0.027 + digit.y, -0.042, -0.017), height)
			pad.y -= height * 0.19
			# Roll the last joint onto the face of the rim and round the tip.
			var tip := smoothstep(0.043, 0.066, height)
			pad.x = lerpf(pad.x, -0.015 + (pad.x + 0.028) * 0.55, tip)
			pad.y -= tip * 0.003
			var joint := Vector3(-0.025, -0.016, 0.052)
			pad = pad.lerp(joint + (pad - joint).limit_length(0.012), tip)
			fingers = fingers.lerp(pad, thumb)
			curl = curl.slerp(turn * thumb_frame.basis, thumb)
		vertices[i] = mirror * (pivot + fingers)
		curl = mirror * curl * mirror
		normals[i] = curl * normals[i]
		var j := i * 4
		var tangent := curl * Vector3(tangents[j], tangents[j + 1], tangents[j + 2])
		for axis in 3:
			tangents[j + axis] = tangent[axis]
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	var wrapped := ArrayMesh.new()
	wrapped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	wrapped.surface_set_material(0, source.surface_get_material(0))
	return wrapped
