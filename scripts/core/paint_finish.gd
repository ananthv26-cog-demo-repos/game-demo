@tool
extends EditorScenePostImport

## Keep the embedded albedo, relief and metal masks on the shared mesh, so
## instanced street furniture and tinted traffic use the same finish.
const FINISHES := preload("res://assets/textures/metal/finishes.png")


func _post_import(scene: Node) -> Object:
	var coupe := get_source_file().get_file() == "apex_ev.glb"
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var mat := part.mesh.surface_get_material(i) as StandardMaterial3D
			if not mat:
				continue
			if coupe:
				if mat.resource_name not in ["California Copper", "Paint 2 Carmine"]:
					continue
				mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
				mat.metallic = 0.34
				mat.clearcoat = 0.43
				mat.clearcoat_roughness = 0.24
			else:
				mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
				mat.metallic_specular = 0.33
			mat.roughness = 1.0
			mat.roughness_texture = FINISHES
	return scene
