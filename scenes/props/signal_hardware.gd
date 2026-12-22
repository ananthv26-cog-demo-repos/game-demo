extends Node3D

const MAST := preload("res://assets/models/props/broadway_mast.glb")
const CROSSING := preload("res://assets/models/props/broadway_crossing.glb")
const LENSES := ["Red", "Amber", "Green", "Stop", "Walk"]
const COLORS := ["ff1005", "ff9c04", "00ff53", "ff5805", "e2fff7"]
const METAL := preload("res://assets/textures/metal/metal.jpg")
const DIFF := preload("res://assets/textures/metal/diff.jpg")
const NORMAL := preload("res://assets/textures/metal/nor_gl.png")
const ROUGH := preload("res://assets/textures/metal/rough.jpg")

var heads := [[], [], [], []]
var active := [-1, -1, -1, -1]


func install(world: Node, junction: Vector2, corners: Array, directions: Array) -> void:
	var finishes := {}
	for i in 4:
		var at: Vector2 = junction + corners[i]
		var post := StaticBody3D.new()
		post.position = Vector3(at.x, world.ground_height(at), at.y)
		add_child(post)
		var shape := CollisionShape3D.new()
		var pole := CylinderShape3D.new()
		pole.height = 6.4
		pole.radius = 0.15
		shape.shape = pole
		shape.position.y = 3.2
		post.add_child(shape)
		_fit(post, MAST, -directions[i], 0.0, i % 2, finishes)
		for edge in [(i + 3) % 4, i]:
			var other: int = edge if edge != i else (i + 1) % 4
			_fit(post, CROSSING, corners[other] - corners[i], 2.55, 2 + edge % 2, finishes)


func _fit(post: Node3D, model: PackedScene, face: Vector2, height: float, group: int, finishes: Dictionary) -> void:
	var body := model.instantiate() as Node3D
	body.position.y = height
	body.rotation.y = atan2(face.x, face.y)
	post.add_child(body)
	var mesh := body.get_child(0) as MeshInstance3D
	mesh.visibility_range_end = 240
	heads[group].append(mesh)
	for i in mesh.mesh.get_surface_count():
		var base := mesh.get_active_material(i) as StandardMaterial3D
		if not finishes.has(base.resource_name):
			finishes[base.resource_name] = _finish(base)
		mesh.set_surface_override_material(i, finishes[base.resource_name])


func _finish(base: StandardMaterial3D) -> Material:
	var lens := LENSES.find(base.resource_name)
	if lens >= 0:
		var glass := ShaderMaterial.new()
		glass.shader = preload("signal_lens.gdshader")
		glass.set_shader_parameter("glass", DIFF)
		glass.set_shader_parameter("relief", NORMAL)
		glass.set_shader_parameter("rough", ROUGH)
		glass.set_shader_parameter("metal", METAL)
		glass.set_shader_parameter("light_color", Color(COLORS[lens]))
		glass.set_shader_parameter("lens", lens)
		return glass
	var finish := base.duplicate() as StandardMaterial3D
	finish.albedo_texture = DIFF
	finish.normal_enabled = true
	finish.normal_texture = NORMAL
	finish.roughness_texture = ROUGH
	finish.metallic_texture = METAL
	finish.metallic = 0.08 if base.resource_name in ["Rubber", "Tape"] else 0.8
	return finish


func display(group: int, lit: int) -> void:
	if active[group] != lit:
		active[group] = lit
		for mesh: MeshInstance3D in heads[group]:
			mesh.set_instance_shader_parameter(&"lit", lit)
