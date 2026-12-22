extends SceneTree

const Faces := preload("res://scenes/world/street_faces.gd")
const City := preload("res://scenes/world/city_data.gd")
const North := preload("res://scenes/world/districts/north_beach_russian_hill/blocks.gd")
const South := preload("res://scenes/world/districts/soma_mission/blocks.gd")
const Streets := preload("res://scenes/world/districts/north_beach_russian_hill/streets.gd")

var data := City.new()
var failed := false


func _initialize() -> void:
	var north := North.new(Streets.new(data))
	for texture in ["businesses", "specialists", "shop_walls", "chair", "window_layers", "window_returns"]:
		_check(north.finish.get_shader_parameter(texture) is Texture2D, "street glazing binds " + texture)
	for texture in ["window_layers", "window_returns"]:
		_check(north.material.get_shader_parameter(texture) == north.finish.get_shader_parameter(texture),
			"shell and detail reuse " + texture)
	var block := north.build(data.footprints_in_cell(Vector2i(-7, -4)))
	_check(not block.is_empty(), "Columbus lots")
	if not block.is_empty():
		_check_faces(north.frontages, true)
		_check_shop_layer(north.frontages)
		_check_tile(north, block)
	_check_businesses(north, Vector2i(-10, -2))
	_check_businesses(north, Vector2i(-5, -2))
	_check_across_street()
	_check_dense_block()
	_check_seam()
	var mission := South.new()
	mission.build(data, data.footprints_in_cell(Vector2i(-9, 12)))
	_check_faces(mission.frontages, false)
	_check_soma_shops()
	_check_freight()
	var reserved := South.new()
	var sites := 0
	for y in [12, 13]:
		for lot in data.footprints_in_cell(Vector2i(-9, y)):
			if lot.id in South.SITES:
				sites += 1
				reserved.build(data, [lot])
	_check(sites > 0 and reserved.frontages.is_empty(), "no trim on authored Mission lots")
	_check(north.reserved(North.SQUARE - Streets.HYDE * 16), "Union Street reservation")
	print("Street faces: ", "failed" if failed else "passed")
	quit(int(failed))


func _check_soma_shops() -> void:
	var faces := Faces.new()
	faces._right = Vector3.RIGHT
	faces._out = Vector3.BACK
	# Exercise all 16 fascia rows on both standard and narrow SoMa bays.
	for i in 16:
		var key := i
		while key % 7 >= 4 or key % 3 == 0:
			key += 16
		faces._unit(12.4, 8, 0, Color.WHITE, key, false, 3.5)
		faces._facet(3, 0, key, 0, false, 3.5)
	var arrays := faces.bake()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var rooms: PackedByteArray = arrays[Mesh.ARRAY_CUSTOM0]
	var signs := 0
	var panels := 0
	for i in range(0, colors.size(), 4):
		var kind := roundi(colors[i].a * 255)
		var slot := rooms[4 * i + 3] - 1
		var expected := 16 + signs / 2
		if kind in [Faces.GLASS_DOOR, Faces.WOOD, Faces.DISPLAY]:
			_check(slot == expected, "SoMa door and display use business %d" % expected)
			panels += 1
		else:
			_check(slot == -1, "no room outside the glass")
		if kind >= Faces.LETTERS:
			_check(kind == Faces.LETTERS + expected, "matching SoMa fascia")
			_check(panels == (2 if signs % 2 == 0 else 1), "continuous room on all signed panels")
			signs += 1
			panels = 0
	_check(signs == 32, "all SoMa trades including Mesa Roja and Mission Sound")


func _check_freight() -> void:
	var soma := South.new()
	soma.build(data, data.footprints_in_cell(Vector2i(-1, 6)))
	var arrays := _bake(soma.frontages, false)
	_check(not arrays.is_empty(), "SoMa warehouse frontages")
	if arrays.is_empty():
		return
	var marks := {}
	for i in range(0, arrays[Mesh.ARRAY_COLOR].size(), 4):
		var kind := roundi(arrays[Mesh.ARRAY_COLOR][i].a * 255)
		if kind >= Faces.FREIGHT:
			marks[kind] = marks.get(kind, 0) + 1
	_check(marks.size() >= 12, "at least four distinct SoMa dock treatments")
	for i in 8:
		var doors: int = marks.get(Faces.FREIGHT + i, 0)
		_check(doors == marks.get(Faces.GHOST + i, 0) and doors == marks.get(Faces.NEON + i, 0),
			"each roller door has matching old and new signage")
	_check(hash(_bake(soma.frontages, false)) == hash(arrays), "dock signs survive restreaming")


func _check_tile(north: North, block: Array) -> void:
	var shell := north.install(block, Vector2i(-7, -4))
	var detail := shell.get_node("StreetFaces") as North.Tile
	_check(detail.get_child_count() == 0, "visual layer has no collision")
	var original := north.frontages.size()
	north.build([])
	_check(detail._lots.size() == original, "next cell cannot clear a pending bake")
	var center := Vector2(-1664, -896)
	var world := preload("res://scenes/world/sf_world.gd").new()
	world.focus = center
	detail.world = world
	detail._process(0.0)
	var deadline := Time.get_ticks_msec() + 5000
	while detail._job != -1 and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		detail._process(0.0)
	_check(detail.mesh != null, "detail loads nearby")
	world.focus = center + Vector2(399, 0)
	detail._process(0.0)
	_check(detail.mesh != null, "detail stays in hysteresis band")
	world.focus = center + Vector2(430, 0)
	detail._process(0.0)
	_check(detail.mesh == null and shell.mesh != null, "shell stays when detail unloads")
	detail._exit_tree()
	shell.free()
	world.free()


func _bake(lots: Array, north: bool, center := Vector2.INF) -> Array:
	var faces := Faces.new(center)
	for lot in lots:
		faces.add_lot(data, lot, north)
	return faces.bake()


func _check_shop_layer(lots: Array) -> void:
	var modeled := lots.filter(func(lot): return is_finite(lot.shell_upper))
	var arrays := _bake(modeled, true)
	_check(not arrays.is_empty(), "modeled upper stories retain shopfronts")
	if arrays.is_empty():
		return
	var kinds := {}
	for c in arrays[Mesh.ARRAY_COLOR]:
		kinds[roundi(c.a * 255)] = true
	_check(kinds.has(Faces.GLASS_DOOR), "shop doors below modeled upper stories")
	_check(not kinds.has(Faces.BAY) and not kinds.has(Faces.FLAT), "no overlapping upper facades")


func _check_across_street() -> void:
	var traffic := preload("res://scripts/core/traffic/street_stream.gd").new(null)
	var north := North.new(Streets.new(data))
	north.lanes = traffic.exits.values()
	traffic.free()
	var cell := Vector2i(-5, -2)
	north.build(data.footprints_in_cell(cell))
	var arrays := _bake(north.frontages, true, (Vector2(cell) + Vector2.ONE * 0.5) * City.CELL)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var signs := {}
	for i in range(0, vertices.size(), 4):
		var kind := roundi(colors[i].a * 255)
		if kind < Faces.LETTERS:
			continue
		var center := (vertices[i] + vertices[i + 2]) * 0.5
		if Vector2(center.x, center.z).distance_to(Vector2(-1044, -330)) < 9:
			_check(not signs.has(kind), "different businesses facing the North Beach turn")
			signs[kind] = true
	_check(signs.size() >= 4, "both sides of the North Beach turn have signs")


func _check_dense_block() -> void:
	var faces := Faces.new()
	# All names occupied: the preferred shop is next door, another is 13 m away.
	for i in 16:
		faces._origin = Vector3(0, 0, 6.0 + 7.0 * i / 15.0)
		faces._business(2.0, i, true)
	faces._origin = Vector3.ZERO
	_check(faces._business(2.0, 0, true) == 15, "reuse the most distant name on a full block")


func _check_seam() -> void:
	var west := Faces.new(Vector2(-128, 128))
	var east := Faces.new(Vector2(128, 128))
	west._origin = Vector3(-3, 0, 128)
	east._origin = Vector3(3, 0, 128)
	for i in 8:
		_check(west._business(6, 8, true) != east._business(6, 8, true), "separate names across tiles")


func _check_businesses(north: North, cell: Vector2i) -> void:
	north.build(data.footprints_in_cell(cell))
	var arrays := _bake(north.frontages, true, (Vector2(cell) + Vector2.ONE * 0.5) * City.CELL)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var rooms: PackedByteArray = arrays[Mesh.ARRAY_CUSTOM0]
	var names := {}
	var last_room := -1
	var barber := false
	var pole := false
	var pair := {}
	var jamb := false
	for i in range(0, vertices.size(), 4):
		var kind := roundi(colors[i].a * 255)
		var slot := rooms[4 * i + 3] - 1
		var center := (vertices[i] + vertices[i + 2]) * 0.5
		var p := Vector2(center.x, center.z)
		if kind == Faces.PLASTER and p.distance_to(Vector2(-1092.67, -387.58)) < 0.04:
			jamb = true
		if kind in [Faces.WOOD, Faces.GLASS_DOOR, Faces.DISPLAY]:
			_check(slot >= 0 and slot < 16, "commercial room behind ground-floor glass")
			if kind == Faces.DISPLAY and p.distance_to(Vector2(-2404.53, -343.43)) < 0.5:
				barber = slot == Faces.BARBER
			last_room = slot
			continue
		_check(slot == -1, "room metadata confined to glazing")
		if kind == Faces.POLE and p.distance_to(Vector2(-2404.53, -343.43)) < 2.0:
			pole = true
		if kind < Faces.LETTERS:
			continue
		var sign := kind - Faces.LETTERS
		_check(sign == last_room, "fascia matches its glass")
		if p.distance_to(Vector2(-1092.36, -387.58)) < 1.5:
			pair[sign] = true
		if not names.has(sign):
			names[sign] = []
		for other: Vector2 in names[sign]:
			_check(p.distance_to(other) > 10.0, "no adjacent duplicate fascias")
		names[sign].append(p)
	if cell.x == -10:
		_check(barber and pole, "Polk and Green barber station and pole")
	else:
		_check(pair.size() == 2, "two distinct names on Columbus and Broadway")
		_check(jamb, "no squeezed shell window between the Columbus shops")


func _check_faces(lots: Array, north: bool) -> void:
	var arrays := _bake(lots, north)
	_check(not arrays.is_empty(), "street edges generated")
	if arrays.is_empty():
		return
	var results := PackedInt64Array()
	results.resize(4)
	var bake := func(i: int): results[i] = hash(_bake(lots, north))
	var group := WorkerThreadPool.add_group_task(bake, results.size())
	WorkerThreadPool.wait_for_group_task_completion(group)
	_check(results.count(hash(arrays)) == results.size(), "parallel bakes match")
	var kinds := {}
	for c in arrays[Mesh.ARRAY_COLOR]:
		kinds[roundi(c.a * 255)] = true
	for kind in [Faces.GLASS_DOOR, Faces.WOOD, Faces.SHUTTER, Faces.BAY if north else Faces.LOFT]:
		_check(kinds.has(kind), "district openings %d" % kind)
	var signs := 0
	for kind in kinds:
		_check(kind < Faces.FREIGHT, "no industrial signage on residential blocks")
		if kind >= Faces.LETTERS:
			_check((kind < Faces.LETTERS + 16) == north, "local signs only")
			signs += 1
	_check(signs > 3, "varied businesses")
	if not north:
		var rooms: PackedByteArray = arrays[Mesh.ARRAY_CUSTOM0]
		for i in range(0, rooms.size(), 16):
			var row := rooms[i + 3]
			if row != 0:
				_check(row > 16 and row <= 32, "Mission uses only its own fascia rows")
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in range(0, vertices.size(), 4):
		var a := vertices[i + 1] - vertices[i]
		var b := vertices[i + 3] - vertices[i]
		if a.cross(b).normalized().dot(normals[i]) > -0.99:
			_check(false, "quad winding")
			break


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true
