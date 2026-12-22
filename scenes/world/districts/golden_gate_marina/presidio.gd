extends "cluster.gd"

const UNDERSTORY := 1 << 8
const TRAIL := [
	Vector2(-6468, -800), Vector2(-6468, -884), Vector2(-6444, -940),
	Vector2(-6444, -984), Vector2(-6492, -1032), Vector2(-6508, -1104),
	Vector2(-6496, -1148), Vector2(-6540, -1196), Vector2(-6576, -1256),
	Vector2(-6576, -1304), Vector2(-6544, -1344), Vector2(-6544, -1408),
]
const LOCAL := preload("res://scripts/npc/resident.gd")
const CROWD := preload("res://scripts/npc/crowd.gd")
const RESIDENTS := [
	["Kai", "surfer", "bold", "Kit", "Launches are just past the beach, on the left.", "See the fog bank? Wind's picking up."],
	["Sage", "ranger", "steady", "June", "The trail south takes you up through the cypresses.", "Hear those gulls?"],
	["Eli", "visitor", "wary", "Lee", "We saw porpoises under the bridge today!", "Still looking for that perfect shot."],
]
const CLERK := ["Val", "outfitter", "steady", "Vera", "Headed up the trail? Take a layer.", "Still need gear? Try the counter."]
const GUIDE := ["Cal", "guide", "steady", "Dez", "Watch the tide on West Beach.", "Keep an eye out for harbor seals."]
@export var soil: ShaderMaterial
var locals: Array[Node] = []


func _understory(mesh: Mesh) -> ShaderMaterial:
	var source: StandardMaterial3D = mesh.surface_get_material(0)
	var material := ShaderMaterial.new()
	material.shader = preload("bracken.gdshader")
	material.set_shader_parameter("leaves", source.albedo_texture)
	material.set_shader_parameter("relief", source.normal_texture)
	material.set_shader_parameter("arm", source.roughness_texture)
	return material


func _ready() -> void:
	super()
	var fern := _understory(meshes["Bracken"])
	var grass := _understory(meshes["Grass"])
	var plants := [meshes["Grass"], meshes["Oats"], meshes["Bracken"], meshes["Scrub"]]
	for field in get_children():
		if field is MultiMeshInstance3D and field.multimesh.mesh in plants:
			field.layers |= UNDERSTORY
			if field.multimesh.mesh == meshes["Bracken"]:
				field.material_override = fern
			elif field.multimesh.mesh == meshes["Grass"]:
				field.material_override = grass
	# Soft sky bounce under the cypresses, not a second sun on the city or fog.
	var bounce := DirectionalLight3D.new()
	bounce.name = "UnderstoryBounce"
	bounce.light_cull_mask = UNDERSTORY
	bounce.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	bounce.light_indirect_energy = 0.0
	bounce.light_volumetric_fog_energy = 0.0
	bounce.light_specular = 0.0
	bounce.light_color = Color("d2e3ff")
	bounce.rotation_degrees.x = -84
	add_child(bounce)
	world.clock.minute_changed.connect(_sky_bounce.bind(bounce))
	_sky_bounce(0, 0, bounce)


func _sky_bounce(_day: int, _minute: int, bounce: DirectionalLight3D) -> void:
	bounce.light_energy = 0.28 * world.clock.daylight_fraction() + 0.12 * world.clock.sunset_fraction()
	bounce.visible = bounce.light_energy > 0.0


func build() -> void:
	_ground()
	_plant()
	_plaza()
	_wharf()
	_dunes()
	$Shop.room_loaded.connect(_staff.bind(CLERK))
	$Office.room_loaded.connect(_staff.bind(GUIDE))
	$Launches.docks[0].name = "WestBeach"
	$Launches.docks[1].name = "FortPoint"
	world.get_node("DistrictMap").visibility_changed.connect(_sync_launch_controls)
	_sync_launch_controls()
	for boat in $Launches.boats:
		boat.get_node("Locator").visibility_range_end = 38
	for z in [-864, -1024, -1144, -1244, -1320]:
		# At the crossing put the trail sign beyond the west sidewalk.
		var p := site(trail_x(z) + (-11.0 if z == -1144 else 3.6), z)
		place("Guide2" if z == -1320 else "Guide0", p)
		solid(p + Vector3.UP * 1.24, Vector3(2.4, 2.5, 0.24))
	place("Guide1", site(-6579, -1298), PI)


func _resident(profile: Array) -> LOCAL:
	var person := LOCAL.new()
	for cast in CROWD.STREET:
		if cast[0] == profile[3]:
			# Keep the cast's full appearance fields between the role and dialogue.
			person.configure(profile.slice(0, 3) + cast.slice(3, -2) + profile.slice(4))
			return person
	push_error("Unknown cast member: " + profile[3])
	person.free()
	return null


func _staff(room: Node3D, profile: Array) -> void:
	var host := _resident(profile)
	if not host:
		return
	var marker := room.get_node_or_null("Staff") as Marker3D
	host.position = marker.position + Vector3.RIGHT * 2 if marker else Vector3(1.34, 0, -3.4)
	host.rotation.y = PI
	room.add_child(host)


func _sync_launch_controls() -> void:
	var enabled: bool = not world.is_map_open()
	$Launches.set_physics_process(enabled)
	$Launches.set_process_unhandled_input(enabled)
	if not enabled:
		$Launches.toggle_pending = false
		$Launches.panel.hide()


func _process(_delta: float) -> void:
	var distance: float = world.focus.distance_to(Vector2(-6550, -1296))
	if distance < 140 and locals.is_empty():
		for i in RESIDENTS.size():
			var person := _resident(RESIDENTS[i])
			if not person:
				continue
			person.position = Vector3(-6569 + 16 * i, 1.19, -1292.3)
			add_child(person)
			person.destination = person.home + Vector3.RIGHT * 6
			locals.append(person)
	elif distance > 175 and not locals.is_empty():
		for person in locals:
			if is_instance_valid(person):
				person.queue_free()
		locals.clear()


static func trail_x(z: float) -> float:
	for i in range(1, TRAIL.size()):
		if z >= TRAIL[i].y:
			var a: Vector2 = TRAIL[i - 1]
			var b: Vector2 = TRAIL[i]
			return lerpf(a.x, b.x, inverse_lerp(a.y, b.y, z))
	return TRAIL.back().x


func _ground() -> void:
	# Match the city's 4 m triangle diagonal. Only the new intertidal shelf needs collision.
	var patch := PlaneMesh.new()
	patch.size = Vector2(624, 848)
	patch.subdivide_width = 155
	patch.subdivide_depth = 211
	var arrays := patch.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var beach := PackedVector3Array()
	for i in points.size():
		var p := points[i] + Vector3(-6588, 0, -1200)
		p.y = world.ground_height(Vector2(p.x, p.z)) + 0.024
		var offset := Vector2(p.x + 6544, p.z + 1372)
		var bank := -0.42 + (offset.y - offset.x) * 0.12 - 0.007 * pow(offset.x + offset.y, 2)
		points[i] = Vector3(p.x, maxf(minf(bank, -0.46), p.y) if offset.length() < 40 else p.y, p.z)
		uv[i] = Vector2(p.x - trail_x(p.z), p.z)
	var stride := patch.subdivide_width + 2
	for i in range(stride, points.size() - stride):
		if i % stride != 0 and i % stride != stride - 1:
			normals[i] = (points[i + stride] - points[i - stride]).cross(points[i + 1] - points[i - 1]).normalized()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0, indices.size(), 3):
		if points[indices[i]].distance_squared_to(Vector3(-6544, 0, -1372)) < 39 * 39:
			for j in 3:
				beach.append(points[indices[i + j]])
	var collider := CollisionShape3D.new()
	collider.shape = ConcavePolygonShape3D.new()
	collider.shape.set_faces(beach)
	add_child(collider)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = ArrayMesh.new()
	floor_mesh.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	floor_mesh.material_override = soil
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_mesh.layers |= UNDERSTORY
	add_child(floor_mesh)


func _wild_oats() -> Mesh:
	var oats: Mesh = meshes["Oats"].duplicate()
	var source := oats.surface_get_material(0) as StandardMaterial3D
	var material := ShaderMaterial.new()
	material.shader = preload("wild_oats.gdshader")
	material.set_shader_parameter("blades", source.albedo_texture)
	material.set_shader_parameter("blade_normal", source.normal_texture)
	material.set_shader_parameter("arm", source.roughness_texture)
	material.set_shader_parameter("meadow", soil.get_shader_parameter("meadow"))
	oats.surface_set_material(0, material)
	return oats


func _plant() -> void:
	meshes["Oats"] = _wild_oats()
	var road: Curve2D
	if not world.data.osm:
		road = preload("res://scenes/world/crissy_drive.gd").approach(world)
	var cover := preload("res://assets/city/cover.png").get_image()
	for i in 14700:
		var z := rng.randf_range(-1330, -811)
		var x := trail_x(z)
		var offset := rng.randf_range(-1, 1)
		offset *= 150 if i < 860 else 11
		var p := site(x + offset, z)
		var point := Vector2(p.x, p.z)
		if p.y < -0.1 or Rect2(-6598, -1316, 98, 58).has_point(point):
			continue
		if road and road.get_closest_point(point).distance_squared_to(point) < 9 * 9:
			continue
		if cover.get_pixel(int((p.x + 8192) / 2), int((p.z + 4096) / 2)).r > 0.14:
			continue
		var yaw := rng.randf() * TAU
		var size := rng.randf_range(0.69, 1.23)
		var colony := sin(z * 0.107 + offset * 0.47) + sin(z * 0.31 - offset)
		if i < 860 and absf(offset) > 4.4 and z > -1264:
			size *= 1.0 + 0.19 * colony
			place("Pine" if i % 3 else "Cypress", p, yaw, size, 260)
			solid(p + Vector3.UP * 2.6, Vector3(0.76 * size, 6, 0.76 * size))
		elif absf(offset) > 1.83:
			if i < 1200 and absf(offset) > 2.8:
				place("Scrub", p, yaw, size, 56)
			elif i < 4150 and colony > -0.4 and absf(offset) > 2.5:
				place("Bracken", p, yaw, size * (0.76 + colony * 0.37), 66)
			elif i % 5 == 1:
				place("Grass", p, yaw, size * 3.2, 32)
			else:
				place("Oats", p, yaw, size * (0.83 + colony * 0.22), 52)
	for i in 950:
		var p := site(rng.randf_range(-6624, -6556), rng.randf_range(-1440, -1328))
		if p.y > 0.16 and p.y < 0.9 and absf(p.x - trail_x(p.z)) > 2.0:
			place("Oats", p, rng.randf() * TAU, rng.randf_range(0.37, 0.86), 68)


func _plaza() -> void:
	var paving := ShaderMaterial.new()
	paving.shader = preload("promenade.gdshader")
	paving.set_shader_parameter("stone", preload("res://assets/textures/concrete/diff.jpg"))
	paving.set_shader_parameter("relief", preload("res://assets/textures/concrete/nor_gl.png"))
	paving.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	# Keep the plaza flush with the three 10 x 9 m oak floors, not underneath them.
	slab(Vector3(-6548, 0.52, -1291), Vector3(48, 1.1, 6), 0, 0, paving)
	slab(Vector3(-6548, 0.52, -1277.5), Vector3(48, 1.1, 3), 0, 0, paving)
	for side in [-1, 1]:
		slab(Vector3(-6548 + side * 8, 0.52, -1283.5), Vector3(6, 1.1, 9), 0, 0, paving)
		slab(Vector3(-6548 + side * 22.5, 0.52, -1283.5), Vector3(3, 1.1, 9), 0, 0, paving)
	slab(Vector3(-6548, 0.32, -1296), Vector3(48, 0.68, 4.2), 0, -0.20, paving)
	var terrace := preload("breakwater.gd").new()
	terrace.name = "Terrace"
	$Bar.add_child(terrace)
	terrace.plant(self)
	add_child(preload("res://scripts/core/traffic/cargo_drone.gd").new(
		Vector3(-6548, 1.07, -1291.8), 0, Vector3(-6548, 9.5, -1283.5), Vector3(-6532, 9.5, -1283.5)))
	for building in [$Shop, $Bar, $Office]:
		place("Barracks", building.position, PI)
		# Follow the two pitched tile planes above the portal's flat ceiling.
		for side in [-1, 1]:
			var roof := solid(building.position + Vector3(side * 2.75, 5.22, 4.5), Vector3(5.8, 0.2, 10.6))
			roof.rotation.z = -side * 0.31
		solid(building.position + Vector3(2, 6.1, 6), Vector3(1.06, 1.38, 0.88))
		var p: Vector3 = building.position + Vector3(6, 0, -2.2)
		furnishing(BENCH, p, PI, Vector3(1.9, 0.84, 0.59))
		furnishing(LAMP, p + Vector3.LEFT * 2, PI, Vector3(0.3, 5, 0.3))
		furnishing(BINS, p + Vector3.RIGHT * 1.85, PI, Vector3(1.3, 1.2, 0.44))


func _wharf() -> void:
	var kit := preload("res://assets/models/props/torpedo_wharf.glb").instantiate()
	for part in kit.get_children():
		var mesh: Mesh = part.mesh.duplicate()
		mesh.surface_set_material(0, preload("coastal_timber.tres"))
		meshes[String(part.name)] = mesh
	kit.free()
	# 6 m bays, with a wider fishing platform running across the end.
	var yaw := 1.026
	var frame := Transform3D(Basis(Vector3.UP, yaw), Vector3(-6694, 0.45, -1515))
	solid(frame * Vector3(51, -0.17, 0), Vector3(102, 0.34, 6), yaw)
	solid(frame * Vector3(108, -0.17, 27), Vector3(12, 0.34, 60), yaw)
	for x in range(3, 102, 6):
		place("Wharf", frame * Vector3(x, 0, 0), yaw)
		for side in [-1, 1]:
			solid(frame * Vector3(x, -3.4, side * 3.11), Vector3(0.44, 7.6, 0.44), yaw)
	for z in range(0, 60, 6):
		place("Mouth" if z == 0 else "Head", frame * Vector3(108, 0, z), yaw - PI / 2)
		for x in [101.89, 114.11]:
			if z != 0 or x > 108:
				solid(frame * Vector3(x, -3.4, z), Vector3(0.44, 7.6, 0.44), yaw)
	for side in [-1, 1]:
		solid(frame * Vector3(51, 0.53, side * 2.81), Vector3(102, 1.06, 0.16), yaw)
		var end := Vector3(108, 0, 27 + 29.81 * side)
		place("Guard", frame * end, yaw)
		solid(frame * (end + Vector3.UP * 0.53), Vector3(12, 1.06, 0.16), yaw)
	solid(frame * Vector3(113.81, 0.53, 27), Vector3(0.16, 1.06, 60), yaw)
	solid(frame * Vector3(102.19, 0.53, 30), Vector3(0.16, 1.06, 54), yaw)


func _dunes() -> void:
	# Keep the wharf kit for the pier, but root individual West Beach fans on the slope.
	meshes["BeachRye"] = $Bar/Terrace.rye.tuft
	var spread := RandomNumberGenerator.new()
	spread.seed = 8466
	for i in 5100:
		var x := rng.randf_range(-6810, -6590)
		var z := rng.randf_range(-1544, -1440)
		var p := site(x, z)
		if p.y < -0.24 or p.y > 2 or absf(z + 1447 - (x + 6615) * 0.82) < 2.6:
			continue
		var patch := sin(x * 0.4 - z * 0.23) + cos(z * 0.31 + x * 0.18)
		if patch > 0.32:
			var size := rng.randf_range(.88, 1.28) + patch * .16
			place("BeachRye", p, rng.randf_range(-0.91, 0.91), size, 61)
			for fan in 10:
				var radius := spread.randf()
				var offset := Vector2.from_angle(spread.randf() * TAU) * radius * .71
				var root := site(x + offset.x, z + offset.y)
				if root.y >= -0.24 and absf(root.y - p.y) < .18:
					place("BeachRye", root, spread.randf() * TAU, size * (1.04 - .47 * radius), 61)
