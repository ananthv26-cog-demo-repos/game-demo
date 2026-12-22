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
	var block := north.build(data.footprints_in_cell(Vector2i(-7, -4)))
	_check(not block.is_empty(), "Columbus lots")
	if not block.is_empty():
		_check_faces(north.frontages, true)
		_check_shop_layer(north.frontages)
		_check_tile(north, block)
	var mission := South.new()
	mission.build(data, data.footprints_in_cell(Vector2i(-9, 12)))
	_check_faces(mission.frontages, false)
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


func _bake(lots: Array, north: bool) -> Array:
	var faces := Faces.new()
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
