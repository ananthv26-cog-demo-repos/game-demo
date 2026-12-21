@tool
extends EditorScenePostImport

# These two T-posed outfits have no weighted finger joints. Curve the fingers
# from the knuckles at import, leaving the source mesh and skin weights intact.
const KNUCKLES := {
	"protagonist_casual": Vector3(0.804, 1.362, -0.033),
	"outfit_climbing_suit": Vector3(0.803, 1.422, -0.076),
}
const RADIUS := 0.032


func _post_import(scene: Node) -> Object:
	var center: Vector3 = KNUCKLES[get_source_file().get_file().get_basename()]
	var body := scene.find_children("*", "MeshInstance3D")[0] as MeshInstance3D
	var mesh := body.mesh
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	for i in vertices.size():
		var point := vertices[i]
		var length := absf(point.x) - center.x
		# Fold the thumb toward the index finger.
		var thumb := smoothstep(0.048, 0.09, point.z - center.z) * smoothstep(-0.06, 0, length)
		if length <= 0 and thumb == 0:
			continue
		var side := signf(point.x)
		var curl := Basis(Vector3.BACK, -side * maxf(0, length) / RADIUS)
		var base := Vector3(side * minf(absf(point.x), center.x), center.y - RADIUS, point.z)
		base.z = lerpf(point.z, center.z, 0.32 * smoothstep(0, 0.08, length))
		vertices[i] = base + curl * Vector3.UP * (point.y - base.y) + Vector3(0, -0.024, -0.019) * thumb
		normals[i] = curl * normals[i]
		var j := i * 4
		var tangent := curl * Vector3(tangents[j], tangents[j + 1], tangents[j + 2])
		for axis in 3:
			tangents[j + axis] = tangent[axis]
	var rebuilt := ImporterMesh.new()
	rebuilt.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_material(0))
	rebuilt.generate_lods(60, 25, [])
	body.mesh = rebuilt.get_mesh()
	return scene
