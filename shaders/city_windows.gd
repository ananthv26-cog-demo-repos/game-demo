extends RefCounted


static func bind_to(material: ShaderMaterial) -> void:
	material.set_shader_parameter("window_layers", preload("res://assets/textures/interiors/window_layers.png"))
	material.set_shader_parameter("window_returns", preload("res://assets/textures/interiors/window_returns.jpg"))


static func frontage(index: int, shop: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/lookdev_storefront.gdshader")
	bind_to(mat)
	mat.set_shader_parameter("rough_map", preload("res://assets/textures/metal/rough.jpg"))
	mat.set_shader_parameter("normal_map", preload("res://assets/textures/metal/nor_gl.png"))
	mat.set_shader_parameter("metal_map", preload("res://assets/textures/metal/metal.jpg"))
	mat.set_shader_parameter("variant", float(index))
	mat.set_shader_parameter("shop", shop)
	return mat
