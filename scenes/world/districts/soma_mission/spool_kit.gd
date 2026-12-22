extends RefCounted
## The GLB is a library of modules at a common origin, not a scene to display.
const MODEL := preload("res://assets/models/landmarks/spool.glb")
var batches := {}
var finish_material := ShaderMaterial.new()


func place(module: String, p: Vector3, yaw := 0.0) -> void:
	batches.get_or_add(module, []).append(Transform3D(Basis(Vector3.UP,yaw),p))


func finish(parent: Node3D, distance: float) -> void:
	var library := MODEL.instantiate()
	finish_material.shader = preload("spool.gdshader")
	preload("res://shaders/city_windows.gd").bind_to(finish_material)
	finish_material.set_shader_parameter("paint", preload("res://assets/textures/metal/diff.jpg"))
	finish_material.set_shader_parameter("relief", preload("res://assets/textures/metal/nor_gl.png"))
	finish_material.set_shader_parameter("rough", preload("res://assets/textures/metal/rough.jpg"))
	finish_material.set_shader_parameter("metal", preload("res://assets/textures/metal/metal.jpg"))
	for module: String in batches:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = library.get_node(module).mesh
		batch.instance_count = batches[module].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, batches[module][i])
		var instances := MultiMeshInstance3D.new()
		instances.name = module
		instances.multimesh = batch
		instances.material_override = finish_material
		if module.begins_with("Wash"):
			instances.set_instance_shader_parameter("hung_cloth",true)
		instances.visibility_range_end = distance
		parent.add_child(instances)
	library.free()
