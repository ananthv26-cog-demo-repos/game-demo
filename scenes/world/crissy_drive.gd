extends RefCounted
## The federal park is outside the city's traffic and parking inventories.
## Join the plaza access loop to the surveyed road east to Marina Boulevard.

const NW := Vector2(-6588, -1306)
const NE := Vector2(-6510, -1306)
const SE := Vector2(-6510, -1268)
const SW := Vector2(-6588, -1268)
const MARINA := Vector2(-4723.66, -1137.35)
const World := preload("res://scenes/world/sf_world.gd")
const Surface := preload("res://scenes/world/crissy_drive.gdshader")


static func install(world: World) -> void:
	var traffic := world.get_node("StreetTraffic")
	var walkers := world.get_node("FootTraffic")
	var parking := world.get_node("CurbParking")
	var material := ShaderMaterial.new()
	material.shader = Surface
	var ground: ShaderMaterial = world.get_node("Terrain").material
	for key in ["concrete", "concrete_normal", "concrete_arm", "asphalt", "asphalt_normal", "asphalt_arm"]:
		material.set_shader_parameter(key, ground.get_shader_parameter(key))
	var corners := [NW, NE, SE, SW]
	var apron := Curve2D.new()
	# Sample more finely than the 1 m paving rows so the inner curb
	# doesn't fold back on itself around the 9 m bends.
	apron.bake_interval = 0.5
	for i in corners.size():
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % corners.size()]
		var axis := a.direction_to(b)
		# Route arrivals around the plaza before they head back to the city.
		traffic.add_lane(PackedVector2Array([b, a]))
		for side in [-1, 1]:
			var offset: Vector2 = axis.orthogonal() * side * 7.15
			walkers.add_sidewalk(a + axis * 11 + offset, b - axis * 11 + offset, 12 if i == 0 else 20)
		apron.add_point(a + axis * 9, -axis * 5)
		apron.add_point(b - axis * 9, Vector2.ZERO, axis * 5)
	apron.add_point(apron.get_point_position(0), apron.get_point_in(0))
	_pave(world, apron, material).name = "BreakwaterApron"
	for x in [-6564, -6540, -6533, -6526]:
		parking.add_space(Vector2(x, -1310.8), PI / 2, abs(x) % 4, abs(x) % 16)
	for x in [-6570, -6563, -6525]:
		parking.add_space(Vector2(x, -1301.2), -PI / 2, abs(x) % 4, abs(x) % 16)

	var route := approach(world)
	if not route:
		return
	# Split the long park links into streamable blocks. Keep the survey bends
	# between junctions, including the reverse curve at the marsh.
	var blocks := maxi(1, roundi(route.get_baked_length() / 86))
	var step := route.get_baked_length() / blocks
	for i in blocks:
		var lane := PackedVector2Array()
		for j in 9:
			lane.append(route.sample_baked(step * (i + j / 8.0)))
		if i == blocks - 1:
			lane[-1] = MARINA
		_link(traffic, lane)
		var section := Curve2D.new()
		for point in lane:
			section.add_point(point)
		_pave(world, section, material)
		for j in range(0, 8, 2):
			var a := lane[j]
			var b := lane[j + 2]
			var axis := a.direction_to(b)
			for side in [-1, 1]:
				var offset: Vector2 = axis.orthogonal() * side * 7.15
				walkers.add_sidewalk(a + axis * 3 + offset, b - axis * 3 + offset, 24)
		if i % 3 == 1 and i < blocks - 1:
			for j in [2, 3, 5]:
				var along := lane[j - 1].direction_to(lane[j + 1])
				parking.add_space(lane[j] + along.orthogonal() * 4.7,
						atan2(along.x, along.y), (i + j) % 4, (i * 3 + j) % 16)


static func approach(world: World) -> Curve2D:
	var route := Curve2D.new()
	route.bake_interval = 2.0
	route.add_point(SE)
	var roads := world.roads_in(Rect2(-6550, -1250, 1840, 400))
	var at := Vector2(-6520.47, -1232.77)
	for end in [Vector2(-6408.72, -980.06), Vector2(-5547.14, -998.01),
			Vector2(-5272.54, -1044.48), Vector2(-5132.03, -1067.78),
			Vector2(-5017.16, -1086.41), Vector2(-4952.23, -1097.05),
			Vector2(-4883.93, -1108.24), Vector2(-4744.34, -1133.56), MARINA]:
		for line in roads:
			if not line.has(at) or not line.has(end):
				continue
			var index := line.find(at)
			var stop := line.find(end)
			for j in range(index, stop, signi(stop - index)):
				route.add_point(line[j])
			at = end
			break
		if at != end:
			push_error("Crissy Field road disconnected at %s" % at)
			return null
	route.add_point(MARINA)
	return route


static func _link(traffic: Node, lane: PackedVector2Array) -> void:
	traffic.add_lane(lane)
	var reverse := lane.duplicate()
	reverse.reverse()
	traffic.add_lane(reverse)


static func _pave(world: World, road: Curve2D, material: Material) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	var steps := ceili(road.get_baked_length())
	for i in steps + 1:
		var distance := road.get_baked_length() * i / steps
		var center := road.sample_baked(distance)
		var side := road.sample_baked(maxf(0, distance - 1)).direction_to(
				road.sample_baked(minf(road.get_baked_length(), distance + 1))).orthogonal()
		for j in 17:
			var p := center + side * (j - 8)
			surface.set_uv(Vector2(j - 8, distance))
			surface.add_vertex(Vector3(p.x, world.ground_height(p) + 0.036, p.y))
			if i and j:
				var n := i * 17 + j
				for index in [n - 18, n - 17, n, n - 18, n, n - 1]:
					surface.add_index(index)
	surface.generate_normals()
	surface.generate_tangents()
	var strip := MeshInstance3D.new()
	strip.mesh = surface.commit()
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip.visibility_range_end = 360
	world.add_child(strip)
	return strip
