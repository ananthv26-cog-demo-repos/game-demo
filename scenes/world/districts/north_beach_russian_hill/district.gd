extends Node3D

const World := preload("res://scenes/world/sf_world.gd")
const Streets := preload("streets.gd")
const Blocks := preload("blocks.gd")
const Frontages := preload("frontages.gd")
const Fitout := preload("res://scenes/interiors/fitout.gd")
const CableCar := preload("cable_car.gd")
const TOP := Streets.TOP
const EAST := Streets.EAST
const NORTH := Streets.HYDE
const SQUARE := Blocks.SQUARE
const TREE := preload("res://assets/models/props/street_tree.glb")
const LAMP := preload("res://assets/models/props/coastal_wayfinder_lamp.glb")
const PLANTER := preload("res://assets/models/props/coastal_pocket_planter.glb")
const CAST := "res://scripts/npc/crowd.gd"
const CELL := 256
const YAW := 0.164
var world: World
var streets: Streets
var blocks: Blocks
var frontages := Frontages.new()
var tiles: Dictionary[Vector2i, Node3D] = {}
var zones := {}
var pending := -1
var cast_requested := false
var cast: Script
var loading_cell: Vector2i
var baked: Array


func _ready() -> void:
	world = get_tree().get_first_node_in_group(&"sf_world") as World
	if not world:
		set_process(false)
		return
	streets = Streets.new(world.data)
	blocks = Blocks.new(streets)
	streets.ridgeline(self, world.get_node("Terrain").material)
	frontages.tower(self, streets.at(Blocks.COIT))
	_process(0.0)


func _process(_delta: float) -> void:
	_stream(TOP + EAST * 74, _lombard)
	# Prefetch the nine resident models on approach, not for every hill crossing.
	if not cast and not cast_requested and world.focus.distance_to(SQUARE) < 620:
		cast_requested = ResourceLoader.load_threaded_request(CAST, "GDScript") == OK
	_stream(SQUARE, _square)
	_stream(Blocks.COIT, _pioneer)
	_stream(TOP, _hyde, 555)
	_stream(Vector2(-1559.4, -576.45), _mason, 440)
	_stream(Vector2(-1730, -897), _valley, 565)
	if pending != -1:
		if not WorkerThreadPool.is_task_completed(pending):
			return
		WorkerThreadPool.wait_for_task_completion(pending)
		pending = -1
		tiles[loading_cell] = blocks.install(baked, loading_cell)
		add_child(tiles[loading_cell])
		baked = []
	var center := Vector2i((world.focus / CELL).floor())
	for cell in tiles.keys():
		if (cell - center).length_squared() > 13:
			tiles[cell].queue_free()
			tiles.erase(cell)
	var next := Vector2i.MAX
	var nearest := 10
	for x in range(-3, 4):
		for z in range(-3, 4):
			var offset := Vector2i(x, z)
			var d := offset.length_squared()
			if d < nearest and not tiles.has(center + offset):
				nearest = d
				next = center + offset
	if next != Vector2i.MAX:
		# Only the main thread reads the shared, seekable city archive.
		loading_cell = next
		var records := world.data.footprints_in_cell(next)
		pending = WorkerThreadPool.add_task(_bake.bind(records), true)


func _bake(records: Array[Dictionary]) -> void:
	baked = blocks.build(records)


func _exit_tree() -> void:
	if cast_requested:
		ResourceLoader.load_threaded_get(CAST)
	if pending != -1:
		WorkerThreadPool.wait_for_task_completion(pending)


func _stream(p: Vector2, create: Callable, radius := 310.0) -> void:
	var distance := world.focus.distance_to(p)
	if zones.has(p):
		if distance > radius + 100:
			zones[p].queue_free()
			zones.erase(p)
	elif distance < radius:
		var zone := Node3D.new()
		zone.name = create.get_method()
		zones[p] = zone
		add_child(zone)
		create.call(zone)


func _model(parent: Node3D, scene: PackedScene, point: Vector2, yaw := 0.0, size := 1.0) -> Node3D:
	var prop := scene.instantiate() as Node3D
	prop.position = streets.at(point)
	prop.rotation.y = yaw
	prop.scale *= size
	for part in prop.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = 175 if scene == TREE else 120
	parent.add_child(prop)
	return prop


func _light(parent: Node3D, pos: Vector3, color: String, radius := 8.0) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = pos
	lamp.omni_range = radius
	lamp.light_energy = 3.5
	lamp.light_color = Color(color)
	lamp.light_volumetric_fog_energy = 0.14
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 83
	parent.add_child(lamp)


func _lombard(parent: Node3D) -> void:
	var path := streets.crooked()
	streets.road(parent, path, true)
	streets.road(parent, streets.line(Vector2(-2339.02, -792.79), TOP))
	frontages.signpost(parent, streets.at(TOP - EAST * 6.4 + NORTH * 6.4), YAW)
	for side: int in [-1, 1]:
		for i in 7:
			var p := TOP - EAST * (14 + i * 14) + NORTH * side * 7.4
			_model(parent, TREE, p, i * 1.4, 2.55 - i * 0.13)
			_model(parent, LAMP, p - EAST * 6, YAW)
			_light(parent, streets.at(p - EAST * 6, 3.6), "ffca84")
		_model(parent, TREE, TOP + EAST * 9 + NORTH * side * 10, side, 2.42)
	streets.flower_beds(parent, path)
	var garden := Fitout.new(parent)
	var flowers := Fitout.new(parent)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2084
	for side: int in [-1, 1]:
		for i in 14:
			var p := TOP + EAST * (15 + i * 9) + NORTH * side * 15.4
			frontages.house(parent, streets.at(p, 0.48), YAW + (PI if side < 0 else 0), i * 3 + side, true)
			var tree := p - NORTH * side * 3.2
			if i % 3 == 1:
				_model(parent, TREE, tree, i, 1.65)
			elif i % 4 == 0:
				_model(parent, LAMP, tree, YAW)
				_light(parent, streets.at(tree, 3.7), "ffce8f")
		for i in 840:
			var p := TOP + EAST * rng.randf_range(10, 136) + NORTH * side * rng.randf_range(0, 11.8)
			if path.get_closest_point(p).distance_to(p) < 3.72:
				continue
			_shrub(garden, rng, p, flowers if i % 4 == 0 else null, (i / 4) % 4)
	_finish_leaves(parent, garden)
	flowers.finish()
	var petals := parent.get_child(-1) as MultiMeshInstance3D
	petals.multimesh.mesh.radial_segments = 7
	petals.multimesh.mesh.rings = 3


func _shrub(garden: Fitout, rng: RandomNumberGenerator, p: Vector2, flowers: Fitout = null, palette := 0) -> void:
	var bush := streets.at(p, rng.randf_range(0.13, 0.38))
	for leaf in 42:
		var angle := rng.randf() * TAU
		var tilt := Vector3(rng.randf_range(-1.2, 1.2), angle, rng.randf_range(-1.3, 1.3))
		var offset := Vector3(0, rng.randf_range(-0.05, 0.5), rng.randf_range(0.09, 0.65)).rotated(Vector3.UP, angle)
		var tint: String = ["b1ebbb", "cddd81", "fcfcba", "6baf76"][leaf % 4]
		garden.part("concrete", bush + offset, Vector3(0.5, 0.27, 1), tint, "quad", tilt)
		if not flowers or leaf % 6 != 0:
			continue
		var color: String = ["ac9aff", "ff94c2", "7db1ff", "faf2ed"][palette]
		for petal in 5:
			var petal_pos := Vector3(0.115, 0.42, 0).rotated(Vector3.UP, petal * 2.4)
			flowers.part("concrete", bush + offset + petal_pos, Vector3(0.17, 0.11, 0.16), color, "oval", tilt)


func _finish_leaves(parent: Node3D, garden: Fitout) -> void:
	garden.finish()
	var canopy := TREE.instantiate()
	var tree_mesh := canopy.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	for i in tree_mesh.mesh.get_surface_count():
		var mat := tree_mesh.get_active_material(i) as StandardMaterial3D
		if mat and mat.resource_name.ends_with("_leaves"):
			var leaves := mat.duplicate() as StandardMaterial3D
			leaves.vertex_color_use_as_albedo = true
			leaves.emission_enabled = false
			parent.get_child(-1).material_override = leaves
	canopy.free()


func _hyde(parent: Node3D) -> void:
	_park_slope(parent)
	_tracks(parent, TOP - NORTH * 432, TOP + NORTH * 505, 451)
	for side: int in [-1, 1]:
		for i in range(-7, 8):
			var p := TOP + EAST * side * 6.6 + NORTH * (i * 27 + 13)
			_model(parent, LAMP, p, YAW + side * PI / 2)
			_light(parent, streets.at(p, 3.5), "ffc775" if side > 0 else "72dfff")
			_model(parent, TREE, p + NORTH * 6, i, 1.41)


# The park above Hyde between Chestnut and Lombard rises behind a stepped wall.
func _park_slope(parent: Node3D) -> void:
	streets.hyde_park(parent)
	var wall := Node3D.new()
	wall.name = "HydeParkWall"
	wall.position = streets.at(TOP - EAST * 8.8)
	wall.rotation.y = YAW
	parent.add_child(wall)
	var masonry := Fitout.new(wall)
	var garden := Fitout.new(parent)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1899
	for i in 44:
		var p := TOP - EAST * 8.8 - NORTH * (97 - i * 2)
		var base := wall.to_local(streets.at(p))
		masonry.solid("concrete", base + Vector3.DOWN * 0.1, Vector3(0.46, 1.56, 2), "988474")
		masonry.solid("concrete", base + Vector3.UP * 0.75, Vector3(0.56, 0.14, 2), "e4cda4")
		if i % 4 == 0:
			masonry.part("diffuser", base + Vector3(0.25, 0.49, 0), Vector3(0.06, 0.07, 0.64), "ffdc96")
		for j in 9:
			var bush := p - EAST * rng.randf_range(0.5, 5.5) + NORTH * rng.randf_range(-1, 1)
			_shrub(garden, rng, bush)
	for i in 28:
		var p := TOP - EAST * rng.randf_range(12, 29) - NORTH * rng.randf_range(14, 95)
		_model(parent, TREE, p, rng.randf() * TAU, rng.randf_range(1.6, 3.1))
	for i in 160:
		var p := TOP - EAST * rng.randf_range(14, 25) - NORTH * rng.randf_range(13, 96)
		_shrub(garden, rng, p)
	masonry.finish()
	_finish_leaves(parent, garden)


func _mason(parent: Node3D) -> void:
	var start := Vector2(-1510.96, -284.66)
	_tracks(parent, start, Vector2(-1604.27, -844.57), 106)


func _tracks(parent: Node3D, a: Vector2, b: Vector2, offset: float) -> void:
	streets.road(parent, streets.line(a, b), false, true)
	var right := (b - a).normalized().orthogonal() * -1.85
	parent.add_child(CableCar.new(streets, a + right, b + right, offset))


func _valley(parent: Node3D) -> void:
	streets.road(parent, streets.line(Streets.BASE, Vector2(-1048.39, -1008.76)))
	streets.road(parent, streets.line(Vector2(-1550.56, -714.56), Vector2(-1124.38, -784.09)))
	for i in 23:
		var p := Streets.BASE + EAST * (19 + 27 * i)
		if absf(fmod((p - Streets.BASE).length(), 146) - 73) > 56:
			continue
		for side: int in [-1, 1]:
			var curb := p + NORTH * side * 6.4
			_model(parent, TREE, curb, i, 1.42)
			_model(parent, LAMP, curb + EAST * 6, YAW)
			_light(parent, streets.at(curb + EAST * 6, 3.5), "ffbb78")


func _pioneer(parent: Node3D) -> void:
	for i in 42:
		var p := Blocks.COIT + Vector2.from_angle(i * 2.4) * (20 + i % 7 * 2.7)
		_model(parent, TREE, p, i, 1.86 + sin(i) * 0.44)
	for i in 6:
		var p := Blocks.COIT + Vector2.from_angle(i * PI / 3) * 10
		_light(parent, streets.at(p, 8), "89faff" if i % 2 else "ffbd74", 18)


func _square(parent: Node3D) -> void:
	var plaza := Node3D.new()
	plaza.name = "UnionStreet"
	plaza.rotation.y = YAW + PI
	plaza.position = Vector3(SQUARE.x, 22.42, SQUARE.y) - Vector3(NORTH.x, 0, NORTH.y) * 10
	parent.add_child(plaza)
	var kit := Fitout.new(plaza)
	kit.solid("concrete", Vector3(0, -0.5, 0.85), Vector3(80, 1, 1.7), "ebdcc7")
	var ramp := StaticBody3D.new()
	# Align the upper edge with the landing; bury the toe under the street.
	var run := 4.2
	var rise := 0.84
	ramp.position = Vector3(0, -rise / 2, 1.7 + run / 2)
	ramp.rotation.x = atan2(rise, run)
	plaza.add_child(ramp)
	var slab := Fitout.new(ramp)
	slab.solid("concrete", Vector3(0, -0.1, 0), Vector3(80, 0.2, Vector2(run, rise).length()), "fff4dd")
	slab.finish()
	for i in 3:
		var id: String = ["shop", "bar", "office"][i]
		var venue := load("res://scenes/interiors/%s.tscn" % id).instantiate() as Node3D
		venue.name = "north_beach_russian_hill_" + id
		venue.position.x = (i - 1) * 10
		plaza.add_child(venue)
		var color: String = ["7fffea", "ff6184", "618eff"][i]
		_light(plaza, venue.position + Vector3(0, 3.1, 1.2), color)
		kit.part("diffuser", venue.position + Vector3(0, 3.94, 0.08), Vector3(9.83, 0.065, 0.1), color)
		kit.solid("concrete", venue.position + Vector3(0, 7.6, -4.5), Vector3(9.99, 7.2, 9), Blocks.PAINTS[i])
		for j in 2:
			for x: float in [-3.3, 0, 3.3]:
				var window := venue.position + Vector3(x, 5.75 + 3.4 * j, 0.08)
				kit.part("concrete", window, Vector3(2.36, 2.65, 0.34))
				kit.part("metal", window + Vector3.BACK * 0.2, Vector3(2.1, 2.44, 0.07), "2b424d")
				kit.part("diffuser", window + Vector3.BACK * 0.25, Vector3(2.14, 0.035, 0.04), color)
	kit.finish()
	for side: int in [-1, 1]:
		for i in 3:
			frontages.house(plaza, Vector3(side * (19.5 + i * 9), 0, 0), 0, i + side)
	for i in range(-3, 4):
		var p := SQUARE + EAST * (i * 10 + 5)
		_model(parent, TREE, p + NORTH * 9.2, i, 1.82)
		_model(parent, LAMP, p - NORTH * 6.2, YAW)
		_model(parent, PLANTER, p - NORTH * 8.7, YAW).position.y = 22.42
		_light(parent, streets.at(p - NORTH * 6.2, 3.6), "ffba88")
	_model(parent, preload("res://assets/models/props/neighborhood_newsrack.glb"), SQUARE + EAST * 17 - NORTH * 8, YAW)
	_model(parent, preload("res://assets/models/props/curbside_bike_dock.glb"), SQUARE - EAST * 19 - NORTH * 8, YAW)
	if not cast:
		cast = ResourceLoader.load_threaded_get(CAST) if cast_requested else load(CAST)
		cast_requested = false
	var crowd: Node3D = cast.new()
	# Keep the shared crowd's conversation history alive across district unloads.
	const REGULARS := &"north_beach_regulars"
	if world.has_meta(REGULARS):
		crowd._regulars = world.get_meta(REGULARS)
	else:
		world.set_meta(REGULARS, crowd._regulars)
	crowd.position = Vector3(-22, 0, 0.94)
	plaza.add_child(crowd)
