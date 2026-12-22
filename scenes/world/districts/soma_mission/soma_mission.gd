extends Node3D

const CityData := preload("res://scenes/world/city_data.gd")
const Blocks := preload("blocks.gd")
const Fronts := preload("mission_fronts.gd")
const SITES := {
	"Sixteenth": [Vector2(-2144, 3287.6), PI + 0.082, "sixteenth.gd"],
	"BartNE": [Vector2(-2154, 3259), 0.082, "bart_plaza.gd"],
	"BartSW": [Vector2(-2198, 3298), PI + 0.082, "bart_plaza.gd"],
	"Aurora": [Vector2(-2145.884, 3264.677), 0.082, "aurora.gd"],
	"Dolores": [Vector2(-2821, 3870), 0.082, "dolores.gd"],
	"Tidal": [Vector2(-959.16, 1834.91), -PI/4, "tidal.gd"],
	"Spool": [Vector2(-990.98, 1842.69), -3*PI/4, "spool.gd"],
}
var world: Node
var finish := Blocks.Faces.material()
var facade := Blocks.material()
var _center := Vector2i.MAX
var _cells := {}
var _pending: Array[Vector2i] = []
var _job := -1
var _working: Vector2i
var _builder: Blocks
var _steps: Array[Callable] = []


func _ready() -> void:
	world = get_tree().get_first_node_in_group(&"sf_world")
	if not world:
		set_process(false)
		return
	world.clock.minute_changed.connect(_time)
	_time(world.clock.weekday, world.clock.minute)


func _time(_day: int, minute: int) -> void:
	var night := smoothstep(960,1200,minute) + 1 - smoothstep(330,480,minute)
	facade.set_shader_parameter("lit_fraction", lerpf(0.04,0.63,night))


func _process(_delta: float) -> void:
	var focus: Vector2 = world.focus
	var center := Vector2i((focus / CityData.CELL).floor())
	if center != _center:
		var jumped := _distance(center) > 1
		_center = center
		_pending.clear()
		# A teleport drops the old area at once; driving frees it one block per frame.
		if jumped:
			for key in _cells.keys():
				_retire_cell()
			if not _cells.has(_working):
				_steps.clear()
		for x in range(-2,3):
			for y in range(-2,3):
				var cell := center + Vector2i(x,y)
				if not _cells.has(cell) and (_job == -1 or cell != _working):
					_pending.append(cell)
		_pending.sort_custom(func(a,b): return _distance(a) > _distance(b))
	else:
		# Terrain also recenters on a crossing frame, so start blocks on the next one.
		_stream_cell()
	for id in SITES:
		var spec: Array = SITES[id]
		var distance := focus.distance_to(spec[0])
		var live := get_node_or_null(id)
		if live and distance > 510:
			live.queue_free()
		elif not live and distance < 410:
			var site: Node3D = load("res://scenes/world/districts/soma_mission/" + spec[2]).new()
			site.name = id
			site.rotation.y = spec[1]
			site.position = Vector3(spec[0].x,world.ground_height(spec[0]),spec[0].y)
			add_child(site)


func _distance(cell: Vector2i) -> int:
	var d := (cell - _center).abs()
	return maxi(d.x,d.y)


# Distant blocks advance one step per frame; blocks around the player finish at once.
func _stream_cell() -> void:
	if _job != -1:
		if not WorkerThreadPool.is_task_completed(_job):
			return
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		if _distance(_working) <= 3:
			var block := Node3D.new()
			_cells[_working] = block
			add_child(block)
			_steps = _builder.steps(block, _working, facade, finish)
			if _working == Fronts.CELL:
				_steps.append(func(): block.add_child(Fronts.new(world, SITES.Sixteenth)))
		if _distance(_working) > 1:
			return
	if not _steps.is_empty():
		_steps.pop_front().call()
		if _distance(_working) > 1:
			return
		while not _steps.is_empty():
			_steps.pop_front().call()
	if _pending.is_empty():
		_retire_cell()
		return
	_working = _pending.pop_back()
	# CityData shares a file cursor: only the main thread may read the index.
	var lots: Array = world.data.footprints_in_cell(_working)
	if _working == Fronts.CELL:
		lots = lots.filter(func(lot): return lot.id not in Fronts.LOTS)
	_builder = Blocks.new()
	_job = WorkerThreadPool.add_task(_builder.bake.bind(world.data, lots))


func _retire_cell() -> void:
	for key in _cells:
		if _distance(key) > 3:
			_cells[key].queue_free()
			_cells.erase(key)
			return


func _exit_tree() -> void:
	if _job != -1:
		WorkerThreadPool.wait_for_task_completion(_job)
