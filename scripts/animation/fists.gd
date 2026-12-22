extends RefCounted
## These outfits have no weighted finger joints. Curl the fingers around
## the knuckles on a private mesh, or tighten an already curved hand.

var _body: MeshInstance3D
var _open: Mesh
var _closed: ArrayMesh


func close(rig: Skeleton3D) -> void:
	if not is_instance_valid(_body) or _body.get_parent() != rig:
		_body = rig.find_child("Mesh_0", true, false) as MeshInstance3D
		if not _body:
			return
		_open = _body.mesh
		_closed = _curl(_open, rig)
	if _closed and _body.mesh == _open:
		_body.mesh = _closed


func release() -> void:
	if is_instance_valid(_body) and _body.mesh == _closed:
		_body.mesh = _open


func _curl(mesh: Mesh, rig: Skeleton3D) -> ArrayMesh:
	if mesh.get_surface_count() != 1 or (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TANGENT) == 0:
		return null
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var pivots: Array[Vector3] = []
	var fingertip_span := 0.0
	const RADIUS := 0.023
	for side in ["Right", "Left"]:
		var wrist := rig.get_bone_global_rest(rig.find_bone("mixamorig_" + side + "Hand")).origin
		var tip := rig.get_bone_global_rest(rig.find_bone("mixamorig_" + side + "HandMiddle4")).origin
		fingertip_span += absf(tip.x)
		var pivot := wrist.lerp(tip, 0.45)
		pivot.y -= RADIUS
		pivots.append(pivot)
	# Relaxed blend shapes can extend beyond the curled base mesh.
	var span := 0.0
	for vertex in vertices:
		span = maxf(span, absf(vertex.x))
	var curled := 2 * span < fingertip_span
	for i in vertices.size():
		var v := vertices[i]
		var pivot := pivots[int(v.x > 0)]
		var distance := absf(v.x) - absf(pivot.x)
		if distance < -0.045:
			continue
		var local := v - pivot
		if curled:
			# Imported relaxed hands already wrap underneath the knuckles.
			var squeeze := smoothstep(-0.045, 0.0, distance)
			vertices[i] = pivot + local * (1 - 0.22 * squeeze)
			continue
		# Only the short digit branches out here. Keep the index in the knuckle arc.
		var thumb := smoothstep(0.044, 0.063, local.z) * smoothstep(-0.045, 0.0, distance)
		thumb *= 1 - smoothstep(0.035, 0.055, distance)
		var fold := Basis(Vector3.RIGHT, 2.25 * thumb)
		var hinge := Vector3(0, 0.012, 0.024)
		local = hinge + fold * (local - hinge)
		var arc := clampf(distance / RADIUS, 0, PI * 1.36)
		var angle := arc * (1 - thumb)
		var turn := Basis(Vector3.BACK, -signf(v.x) * angle)
		if distance > 0:
			local.x = lerpf(signf(v.x) * (distance - arc * RADIUS) * 0.2, local.x, thumb)
		local.z *= 1 - 0.23 * smoothstep(-0.02, 0.04, distance)
		local = turn * local
		# Keep the thumb pad against the folded fingers on longer hands.
		if local.y < -RADIUS:
			local.y = lerpf(local.y, -RADIUS, 0.85 * thumb)
		vertices[i] = pivot + local
		turn *= fold
		var tangent := Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])
		normals[i] = turn * normals[i]
		tangent = turn * tangent
		for axis in 3:
			tangents[i * 4 + axis] = tangent[axis]
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	var closed := ArrayMesh.new()
	closed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	closed.surface_set_material(0, mesh.surface_get_material(0))
	return closed
