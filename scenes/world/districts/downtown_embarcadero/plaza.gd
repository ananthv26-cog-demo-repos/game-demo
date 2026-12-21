extends "kit.gd"

const STEUART := -1
const City := preload("res://scenes/world/city_data.gd")
const World := preload("res://scenes/world/sf_world.gd")


func build(world: World, hall: Node3D) -> void:
	_paving(world, Vector2(-10, -6), Vector2(19, 9.5))
	var offset := parent.to_local(hall.global_position)
	var clock := Vector2(offset.x, offset.z)
	# Mark the turn from the tree walk, the crossing, and the two aisle mouths.
	_steuart(world)
	var turn := Vector2(-13.5, -6)
	var start := _gateway(world, turn, true)
	var end := _gateway(world, turn + Vector2(0, -15), false)
	for side in [-2.7, 2.7]:
		var edge := Vector3(side, 0, 0)
		_festoons(start + edge + Vector3.FORWARD * 2.7, end + edge)
	for x in [-16.7, 16.7]:
		_gateway(world, clock + Vector2(x, 26.4), false, true)
	_paving(world, clock + Vector2(0, 20.9), Vector2(104, 4.9))
	_paving(world, clock + Vector2(111.2, -12), Vector2(6.15, 37.8))
	_paving(world, clock + Vector2(83, -67), Vector2(28, 14.9))
	for x in [52, 79, 104]:
		var base := offset + Vector3(x, 0, -47)
		block(base + Vector3.UP * 1.2, Vector3(0.25, 2.4, 0.25))
		beam(base, base + Vector3.UP * 5.2, 0.14)
		var hood := base + Vector3(0, 5.2, -3.5)
		beam(base + Vector3.UP * 5.2, hood, 0.1)
		part(METAL, hood, Vector3(0.75, 0.12, 0.48), INK)
		part(LIGHT, hood - Vector3.UP * 0.075, Vector3(0.65, 0.04, 0.38), IVORY)
		lamp(hood - Vector3.UP * 0.3, 16, IVORY, 85)
	var rng := RandomNumberGenerator.new()
	rng.seed = 516
	for i in 6:
		for side in [-1, 1]:
			var pos := Vector3(6.0 - 7.6 * i + side * 0.61, 0, -6 + side * 7.6)
			# Set the first two curb trees back from the driver's view of the turn.
			if side > 0 and i < 2:
				pos.z = -10.8
			var p := parent.to_global(pos)
			pos.y = world.ground_height(Vector2(p.x, p.z)) - parent.global_position.y
			_tree(pos, i * 2.4 + side, 1.85 + sin(i * 9.0 + side) * 0.42)
			block(pos + Vector3.UP * 0.72, Vector3(0.56, 1.44, 0.56))
			for j in range(-7, 8):
				part(METAL, pos + Vector3(0.093 * j, 0.022, 0), Vector3(0.074, 0.045, 1.42), "574e3d")
			for j in 36:
				var leaf := pos + Vector3(rng.randfn(0, 1.5), 0, rng.randfn(0, 1.85))
				var at := parent.to_global(leaf)
				leaf.y = world.ground_height(Vector2(at.x, at.z)) - parent.global_position.y + 0.016
				part(HIDE, leaf, Vector3(0.09, 0.006, 0.044), "b79248" if j % 3 else "826d35",
					"oval", Vector3(0.08, rng.randf() * TAU, 0.04))
			if i % 2 == 0:
				var bench := pos + Vector3.LEFT * 1.65
				prop("bay_transit_bench", bench, PI if side > 0 else 0.0)
				block(bench + Vector3.UP * 0.39, Vector3(1.87, 0.78, 0.63))
			else:
				prop("coastal_pocket_planter", pos + Vector3(-1.9, 0, 0))
				block(pos + Vector3(-1.9, 0.38, 0), Vector3(1.3, 0.76, 0.59))
	for x in [-21, -26]:
		var p := parent.to_global(Vector3(x, 0, -10.8))
		var spot := Vector3(x, world.ground_height(Vector2(p.x, p.z)) - parent.global_position.y, -10.8)
		_tree(spot, x, 2.32)
		prop("coastal_pocket_planter", spot)
		block(spot + Vector3.UP * 0.4, Vector3(1.2, 0.8, 1.2))
	finish()


func _gateway(world: World, at: Vector2, across: bool, entrance := false) -> Vector3:
	var center := Vector3(at.x, 0, at.y)
	var pos := parent.to_global(center)
	center.y = world.ground_height(Vector2(pos.x, pos.z)) - parent.global_position.y
	var yaw := PI / 2 if across else 0.0
	var basis := Basis(Vector3.UP, yaw)
	# The turn must clear the foreground canopy from the Embarcadero curb lane.
	var height := 5.8 if across else 4.0
	var top := center + Vector3.UP * height
	var feet := [center - basis.x * 2.7, center + basis.x * 2.7]
	if across:
		# Straddle the turn rather than planting a post in the crossing.
		var front := center + Vector3.FORWARD * 2.7
		feet = [front + Vector3.LEFT * 2.7, front + Vector3.RIGHT * 2.7, center + Vector3.BACK * 2.7]
		var crossbar := front + Vector3.UP * height
		beam(crossbar + Vector3.LEFT * 2.7, crossbar + Vector3.RIGHT * 2.7, 0.09, "22403f")
		beam(crossbar, crossbar - Vector3.UP * 1.29, 0.05)
	for foot: Vector3 in feet:
		var post := foot + Vector3.UP * (height + 0.1)
		block(foot + Vector3.UP * 1.2, Vector3(0.23, 2.4, 0.23))
		beam(foot - Vector3.UP * 0.15, post, 0.11, "22403f")
		var brace := foot + Vector3.UP * height
		var axis := Vector3.RIGHT if across and foot.z < center.z else basis.x
		beam(post - Vector3.UP * 0.64, brace + axis * signf((center - foot).dot(axis)) * 0.57, 0.054, BRASS)
		part(METAL, foot + Vector3.UP * 0.17, Vector3(0.29, 0.46, 0.29), INK, "round")
		part(LIGHT, post, Vector3.ONE * 0.19, IVORY, "oval")
	beam(top - basis.x * 2.75, top + basis.x * 2.75, 0.09, "22403f")
	beam(top - basis.x * 2.7 - Vector3.UP * 1.29, top + basis.x * 2.7 - Vector3.UP * 1.29, 0.05)
	var face := top - Vector3.UP * 0.66
	if across:
		_banner(face, yaw, 0)
		_banner(face, yaw + PI, 1)
	else:
		_banner(face, yaw, 3 if entrance else 2)
		_banner(face, yaw + PI, 3)
	return top


func _festoons(start: Vector3, end: Vector3) -> void:
	var last := start
	for i in range(1, 33):
		var t := i / 32.0
		var point := start.lerp(end, t) - Vector3.UP * (sin(t * PI) * 0.91)
		beam(last, point, 0.016)
		if i % 2:
			part(METAL, point - Vector3.UP * 0.065, Vector3(0.053, 0.14, 0.053), INK, "round")
			part(LIGHT, point - Vector3.UP * 0.18, Vector3(0.103, 0.13, 0.103), "ffd18c", "oval")
		last = point
	lamp(start.lerp(end, 0.5) - Vector3.UP * 1.15, 5.0)


func _steuart(world: World) -> void:
	var yaw := -PI / 4 - parent.global_rotation.y
	var axis := Basis(Vector3.UP, yaw)
	# Curbside mast, 11.2 m before Steuart and 10.6 m left of the tracks.
	var base := Vector3(-10.6, 0, 11.2).rotated(Vector3.UP, -PI / 4)
	base.y = world.ground_height(Vector2(base.x, base.z))
	var foot := parent.to_local(base)
	var top := foot + Vector3.UP * 6.25
	block(foot + Vector3.UP * 1.2, Vector3(0.3, 2.4, 0.3))
	beam(foot, top, 0.19, "22403f")
	beam(top, top + axis.x * 5.45, 0.13, "22403f")
	beam(top - Vector3.UP * 1.6, top + axis.x * 1.75, 0.085, BRASS)
	var center := top + axis.x * 2.9 - Vector3.UP * 0.71
	part(METAL, center, Vector3(4.95, 1.28, 0.09), INK, "box", Vector3(0, yaw, 0))
	_banner(center + axis.z * 0.05, yaw, STEUART)


func _banner(center: Vector3, yaw: float, row: int) -> void:
	var sign := MeshInstance3D.new()
	sign.name = "SteuartGuide" if row == STEUART else "MarketGuide"
	var quad := QuadMesh.new()
	quad.size = Vector2(4.88, 1.22)
	var mat := _finish_material(HIDE)
	mat.uv1_triplanar = false
	mat.uv1_world_triplanar = false
	if row == STEUART:
		mat.uv1_scale = Vector3.ONE
		mat.albedo_texture = preload("res://assets/textures/downtown/steuart.jpg")
	else:
		mat.uv1_scale = Vector3(1.0, 0.248, 1)
		mat.uv1_offset.y = row * 0.25 + 0.001
		mat.albedo_texture = preload("res://assets/textures/downtown/market_guide.jpg")
	mat.normal_scale = 0.18
	mat.metallic_specular = 0.04
	mat.emission_enabled = true
	mat.emission_texture = mat.albedo_texture
	mat.emission_energy_multiplier = 0.54
	quad.material = mat
	sign.mesh = quad
	sign.position = center + Basis(Vector3.UP, yaw).z * 0.012
	sign.rotation.y = yaw
	parent.add_child(sign, true)


func _tree(pos: Vector3, yaw: float, height: float) -> void:
	var tree := prop("street_tree", pos, yaw, 190)
	tree.scale *= height
	for mesh: MeshInstance3D in tree.find_children("*", "MeshInstance3D"):
		for s in mesh.mesh.get_surface_count():
			var mat: StandardMaterial3D = mesh.get_active_material(s)
			if mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				var leaves := mat.duplicate() as StandardMaterial3D
				leaves.albedo_color = Color("e1c9b1").darkened(0.1 + 0.09 * sin(yaw))
				leaves.emission_energy_multiplier *= 0.14
				mesh.set_surface_override_material(s, leaves)


# Match terrain's four-metre grid and diagonal so the pavers stay flush on the grade.
func _paving(world: World, origin: Vector2, extent: Vector2) -> void:
	var center := parent.to_global(Vector3(origin.x, 0, origin.y))
	var radius := ceili(extent.length() / City.STEP) + 1
	var start := (Vector2(center.x, center.z) / City.STEP).floor() - Vector2(radius, radius)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in radius * 2:
		for col in radius * 2:
			var mid := (start + Vector2(col + 0.5, row + 0.5)) * City.STEP
			var local_mid := parent.to_local(Vector3(mid.x, 0, mid.y))
			var delta := (Vector2(local_mid.x, local_mid.z) - origin).abs() - extent
			if maxf(delta.x, delta.y) > City.STEP:
				continue
			for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				var p: Vector2 = (start + Vector2(col, row) + corner) * City.STEP
				var v := parent.to_local(Vector3(p.x, world.ground_height(p) + 0.009, p.y))
				mesh.set_normal(Vector3.UP)
				mesh.set_uv(Vector2(v.x, v.z))
				mesh.add_vertex(v)
	mesh.generate_tangents()
	var surface := MeshInstance3D.new()
	surface.mesh = mesh.commit()
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("pavers.gdshader")
	mat.set_shader_parameter("origin", origin)
	mat.set_shader_parameter("extent", extent)
	mat.set_shader_parameter("stone", preload("res://assets/textures/concrete/diff.jpg"))
	mat.set_shader_parameter("relief", preload("res://assets/textures/concrete/nor_gl.png"))
	mat.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	surface.material_override = mat
	surface.visibility_range_end = 180 + extent.length()
	parent.add_child(surface)
