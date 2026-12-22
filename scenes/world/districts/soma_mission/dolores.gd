extends "site.gd"

func _ready() -> void:
	_lawn()
	var leaves := StandardMaterial3D.new()
	leaves.albedo_texture = preload("res://assets/textures/soma_mission/grass_diffuse.jpg")
	leaves.normal_enabled = true
	leaves.normal_texture = preload("res://assets/textures/soma_mission/grass_nor_gl.jpg")
	leaves.roughness_texture = preload("res://assets/textures/soma_mission/grass_rough.jpg")
	leaves.metallic_texture = preload("res://assets/textures/interiors/dielectric.png")
	leaves.vertex_color_use_as_albedo = true
	leaves.albedo_color = Color(2.3,2.6,1.8)
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	var crown := preload("palm.gd").crown()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1819
	for side in [-1,1]:
		for i in range(-8,9):
			var z := i*18.0
			_palm(crown,leaves,ground(side*82,z),rng.randf_range(8,16))
			if i%2 == 0:
				_palm(crown,leaves,ground(side*9+sin(z*0.025)*19,z),rng.randf_range(7,13))
	for z in [-105,0,105]:
		prop("bay_transit_bench",ground(4+sin(z*0.025)*19,z),1.12,-PI/2)
		prop("coastal_wayfinder_lamp",ground(4+sin(z*0.025)*19,z+3),1.5)
	var gate := ground(6,157)
	add_child(preload("aire.gd").new())
	trim.solid(STONE,gate+Vector3.UP*1.1,Vector3(5.5,2.45,0.45))
	poster("park",gate+Vector3(0,1.28,0.24),5.2,1.73,0.17)
	person(["Sol","gardener","steady",2,"Best view? Up the west slope.","The parrots come through at dusk."],ground(-3,6),Vector3(4,0,10))
	person(["Oli","skater","restless",4,"Meet you at the courts.","Don't let me keep you."],ground(5,150),Vector3(-3,0,-14))
	trim.finish()


func _palm(crown: ArrayMesh, leaves: Material, p: Vector3, h: float) -> void:
	var trunk := p + Vector3.UP*(h*0.5-0.25)
	trim.part("wood_table_001",trunk,Vector3(0.62,h+0.5,0.62),"aa966d","round")
	trim.block(trunk,Vector3(0.5,h+0.5,0.5))
	for i in 16:
		var pos := p+Vector3.UP*(h-i*0.23)
		trim.part("wood_table_001",pos,Vector3(0.84-i*0.012,0.31,0.84-i*0.012),"977861","pot")
	var foliage := MeshInstance3D.new()
	foliage.mesh = crown
	foliage.material_override = leaves
	foliage.position = p + Vector3.UP*h
	foliage.rotate_y(h)
	foliage.scale *= 0.58 + h*0.043
	foliage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(foliage)


func _in_lawn(corner: Vector3) -> bool:
	return absf(corner.x) <= 87 and absf(corner.z) <= 164


func ground_cover_at(point: Vector3) -> StringName:
	var corner := (point / 4.0).floor() * 4.0
	if not _in_lawn(to_local(corner)):
		return &""
	# Match the two paved trails blended into lawn.gdshader in site-local metres.
	var uv := to_local(point)
	var path := minf(absf(uv.x - sin(uv.z * 0.025) * 19.0), absf(uv.z + uv.x * 0.6))
	return &"grass" if path > 1.9 else &"paving"


func _lawn() -> void:
	add_to_group(&"terrain_cover")
	# Use the same grid and diagonal as the 4 m terrain; blend walking paths at grade.
	var lawn := Blocks.new()
	for x in range(-2932,-2704,4):
		for z in range(3676,4060,4):
			var p := to_local(Vector3(x,0,z))
			if not _in_lawn(p):
				continue
			var i := lawn.vertices.size()
			for v in [Vector2(x,z),Vector2(x+4,z),Vector2(x,z+4),Vector2(x+4,z+4)]:
				var pt := to_local(Vector3(v.x,city.ground_height(v)+0.032,v.y))
				lawn.vertices.append(pt)
				lawn.normals.append(Vector3.UP)
				lawn.tangents.append_array(PackedFloat32Array([1,0,0,-1]))
				lawn.uv.append(Vector2(pt.x,pt.z))
				lawn.colors.append(Color.WHITE)
			lawn.indices.append_array(PackedInt32Array([i,i+1,i+2,i+1,i+3,i+2]))
	var mat := ShaderMaterial.new()
	mat.shader = preload("lawn.gdshader")
	mat.set_shader_parameter("meadow", preload("res://assets/textures/presidio/meadow_diff.jpg"))
	mat.set_shader_parameter("meadow_n", preload("res://assets/textures/presidio/meadow_nor_gl.jpg"))
	mat.set_shader_parameter("meadow_arm", preload("res://assets/textures/presidio/meadow_arm.jpg"))
	mat.set_shader_parameter("paving_n", preload("res://assets/textures/concrete/nor_gl.png"))
	mat.set_shader_parameter("paving",preload("res://assets/textures/concrete/diff.jpg"))
	mat.set_shader_parameter("arm",preload("res://assets/textures/concrete/arm.jpg"))
	add_child(lawn.surface(mat))
