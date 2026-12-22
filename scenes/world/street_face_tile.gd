extends MeshInstance3D
## Detail streams independently so it never delays the district's Jolt shell.
const Faces := preload("street_faces.gd")
const City := preload("city_data.gd")

var _lots: Array[Faces.Lot]
var _center: Vector2
var _north: bool
var _job := -1
var _arrays: Array
@onready var world := get_tree().get_first_node_in_group(&"sf_world")


func _init(lots: Array[Faces.Lot], cell: Vector2i, north: bool, finish: Material) -> void:
	name = "StreetFaces"
	_lots = lots
	_center = (Vector2(cell) + Vector2.ONE * 0.5) * City.CELL
	_north = north
	material_override = finish


func _ready() -> void:
	world.clock.minute_changed.connect(_time)
	_time(world.clock.weekday, world.clock.minute)


func _time(_day: int, minute: int) -> void:
	set_instance_shader_parameter("night", smoothstep(300, 435, abs(minute - 720)))


func _process(_delta: float) -> void:
	var distance := _center.distance_to(world.focus)
	if _job != -1:
		if not WorkerThreadPool.is_task_completed(_job):
			return
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		if _arrays.is_empty():
			set_process(false)
			return
		if distance <= 420:
			mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
		_arrays = []
	if distance > 420 and mesh:
		mesh = null
	elif distance < 350 and not mesh:
		_job = WorkerThreadPool.add_task(_bake.bind(world.data))


func _bake(data: City) -> void:
	var faces := Faces.new(_center)
	for lot in _lots:
		faces.add_lot(data, lot, _north)
	_arrays = faces.bake()


func _exit_tree() -> void:
	if _job != -1:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		_arrays = []
