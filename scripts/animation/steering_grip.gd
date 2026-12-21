extends RefCounted
## Apex wheel coordinates are car-local. The two T-pose meshes have wrists
## but no finger joints, so only the seated copy gets the grip geometry.

const CENTER := Vector3(0, 0.70, -1.005)
const COLUMN := Vector3(0, 0.39, 1)
const RADIUS := 0.032

var _knuckles: Vector3
var _skeleton: Skeleton3D
var _to_rig: Transform3D


func _init(skeleton: Skeleton3D, car: Node3D, suit: bool) -> void:
	_skeleton = skeleton
	_to_rig = skeleton.global_transform.affine_inverse() * car.global_transform
	_knuckles = Vector3(0.803, 1.422, -0.076) if suit else Vector3(0.804, 1.362, -0.033)
	var body := skeleton.find_child("Mesh_0", true, false) as MeshInstance3D
	if body:
		body.mesh = _wrap(body.mesh)
	steer(0)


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


func _wrap(source: Mesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	# Relaxed walking imports already bend at the knuckles. Don't fold twice.
	var open := source.get_aabb().end.x > _knuckles.x + 2 * RADIUS
	for i in vertices.size():
		var point := vertices[i]
		var length := absf(point.x) - _knuckles.x
		if length < -0.06:
			continue
		var side := signf(point.x)
		var thumb := smoothstep(0.045, 0.065, point.z - _knuckles.z) * smoothstep(-0.06, 0, length)
		var pivot := Vector3(side * _knuckles.x, _knuckles.y - RADIUS, _knuckles.z)
		var local := point - pivot
		var angle := maxf(0, length) / RADIUS if open else 0.0
		var curl := Basis(Vector3.BACK, -side * angle)
		if open and length > 0:
			local.x = 0
			local.z *= 1 - 0.2 * smoothstep(0, 0.08, length)
			local = curl * local
		# Oppose the thumb on the near side of the rim.
		local.x = lerpf(local.x, -side * 0.033 + local.x * 0.4, thumb)
		local.y -= (0.044 if open else 0.024) * thumb
		local.z -= (0.024 if open else 0.009) * thumb
		var radial := Vector2(local.x, local.y)
		if radial.length() < 0.021:
			radial = radial.normalized() * 0.021
			local.x = radial.x
			local.y = radial.y
		vertices[i] = pivot + local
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
