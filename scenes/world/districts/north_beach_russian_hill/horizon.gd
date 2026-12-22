extends Node3D
## Russian Hill and North Beach as seen from beyond the district's streaming radius.
## Stays resident like Supertalls. Streamed blocks replace the matching shells in place.

const CityData := preload("res://scenes/world/city_data.gd")
const Streets := preload("streets.gd")
const Blocks := preload("blocks.gd")
const ID := "north_beach_russian_hill"
# North shore to Pacific Heights. West and east it runs on until the hills reach the flats.
const ORIGIN := Vector2(-4000, -1536)
const COLUMNS := 226
const ROWS := 129
const STEP := 16

var _ground: Material
var _blocks: Blocks
var _cells: Array[Vector2i] = []
var _cell: Vector2i
var _arrays: Array = []
var _task := -1
var _shells: Dictionary[Vector2i, MeshInstance3D] = {}
var _streamed: Dictionary[Vector2i, bool] = {}


func _init(data: CityData, ground: Material) -> void:
	name = "RussianHillHorizon"
	_ground = ground
	_blocks = Blocks.new(Streets.new(data))
	for district in data.districts:
		if district.id == ID:
			_cells = data.block_cells(district.boundary)


func _ready() -> void:
	_task = WorkerThreadPool.add_task(_build_ridge)


func is_built() -> bool:
	return _task == -1


func is_shown(cell: Vector2i) -> bool:
	return _shells.has(cell) and _shells[cell].visible


## Hides a cell's shells for as long as its streamed blocks are in the tree.
func replace(cell: Vector2i, tile: Node3D) -> void:
	_streamed[cell] = true
	if _shells.has(cell):
		_shells[cell].hide()
	tile.tree_exiting.connect(_restore.bind(cell))


func _restore(cell: Vector2i) -> void:
	_streamed.erase(cell)
	if _shells.has(cell):
		_shells[cell].show()


func _process(_delta: float) -> void:
	if not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if not has_node("Ridge"):
		_install(_ground).name = "Ridge"
	elif not _arrays.is_empty():
		var shell := _install(_blocks.material)
		shell.visible = not _streamed.has(_cell)
		_shells[_cell] = shell
	_arrays = []
	if _cells.is_empty():
		set_process(false)
		return
	_cell = _cells.pop_front()
	_task = WorkerThreadPool.add_task(_build_shells)


func _install(material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _build_ridge() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in ROWS:
		for x in COLUMNS:
			var p := ORIGIN + Vector2(x, z) * STEP
			surface.set_uv(p / 4)
			# Drop the rim below the bay so no viewpoint sees under the sheet.
			var rim := x == 0 or z == 0 or x == COLUMNS - 1 or z == ROWS - 1
			surface.add_vertex(Vector3(p.x, -8.0 if rim else _ridge_height(p), p.y))
			if z > 0 and x > 0:
				var k := z * COLUMNS + x
				for i in [k - COLUMNS - 1, k - COLUMNS, k - 1, k - COLUMNS, k, k - 1]:
					surface.add_index(i)
	surface.generate_normals()
	surface.generate_tangents()
	_arrays = surface.commit_to_arrays()


## The lowest ground the coarse mesh spans, so it never shows through the 4 m terrain.
func _ridge_height(p: Vector2) -> float:
	var data := _blocks.street.data
	var grid := Vector2i((p - CityData.FRAME.position) / CityData.STEP)
	var reach := STEP / CityData.STEP - 1
	var height := data.sample(grid.x, grid.y) - 2.0
	for z in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			height = minf(height, data.sample(grid.x + x, grid.y + z))
	return height


func _build_shells() -> void:
	_arrays = _blocks.build(_blocks.street.data.footprints_in_cell(_cell), true)


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		set_process(false)
