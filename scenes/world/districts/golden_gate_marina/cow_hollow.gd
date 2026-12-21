extends Node3D
## The view down from Broadway spans more than a kilometre. Keep the surveyed
## roofline continuous down to Marina Boulevard without spawning distant props.

const City := preload("res://scenes/world/city_data.gd")
const Blocks := preload("../north_beach_russian_hill/blocks.gd")
const Marina := preload("marina.gd")
const AREA := Rect2(-5060, -1190, 2220, 1390)
var cells: Array[Vector2i]
var builder: Blocks
var job := -1
var baked: Array
@onready var world := get_tree().get_first_node_in_group(&"sf_world")


func _ready() -> void:
	builder = Blocks.new(Blocks.Streets.new(world.data))
	cells = City._cells(AREA)
	var focus_cell := Vector2i((world.focus / City.CELL).floor())
	cells.sort_custom(func(a, b): return a.distance_squared_to(focus_cell) > b.distance_squared_to(focus_cell))


func _process(_delta: float) -> void:
	if job != -1:
		if not WorkerThreadPool.is_task_completed(job):
			return
		WorkerThreadPool.wait_for_task_completion(job)
		job = -1
		if not baked.is_empty():
			var tile := MeshInstance3D.new()
			tile.mesh = ArrayMesh.new()
			tile.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, baked)
			tile.material_override = builder.material
			tile.create_trimesh_collision()
			add_child(tile)
			baked = []
	if cells.is_empty():
		set_process(false)
		return
	# Only the main thread seeks in the shared survey file.
	var records: Array[Dictionary] = world.data.footprints_in_cell(cells.pop_back())
	job = WorkerThreadPool.add_task(_bake.bind(records))


func _exit_tree() -> void:
	if job != -1:
		WorkerThreadPool.wait_for_task_completion(job)


func _bake(records: Array[Dictionary]) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var empty := true
	for record in records:
		var ring: PackedVector2Array = record.rings[0]
		if ring.size() < 4:
			continue
		var bounds := Rect2(ring[0], Vector2.ZERO)
		for point in ring:
			bounds = bounds.expand(point)
		var center := bounds.get_center()
		if not AREA.has_point(center) or bounds.get_area() < 24 or _reserved(bounds):
			continue
		if _blocks_road(bounds, ring):
			continue
		var base := builder.street.data.height_at(center)
		if base < -1.0:
			continue
		if ring[0].is_equal_approx(ring[-1]):
			ring.resize(ring.size() - 1)
		if Geometry2D.is_polygon_clockwise(ring):
			ring.reverse()
		var grades := builder._wall_grades(ring, base)
		var variant := absi(hash(record.id))
		var floors := 2 + variant % (4 if bounds.get_area() > 450 else 3)
		var style := Blocks.Style.DECO if variant % 5 else Blocks.Style.LODGING
		if center.distance_to(City.BAY_WALK) < 350:
			style = Blocks.Style.ITALIANATE if variant % 2 else Blocks.Style.CLAPBOARD
		surface.set_color(Color(Blocks.PAINTS[(variant / 7) % Blocks.PAINTS.size()]).srgb_to_linear())
		builder._extrude(surface, ring, grades.y + 0.12, grades.x - 1.0, floors * 3.4, style)
		empty = false
	baked = [] if empty else surface.commit_to_arrays()


func _blocks_road(bounds: Rect2, ring: PackedVector2Array) -> bool:
	# Some survey outlines span motorway ramps. The widest baked road is 13 m.
	const HALF_WIDTH := 6.5
	var area := bounds.grow(HALF_WIDTH)
	for road in builder.street.data.roads_in(area):
		for i in range(1, road.size()):
			var a := road[i - 1]
			var b := road[i]
			if not area.intersects(Rect2(a, Vector2.ZERO).expand(b), true):
				continue
			if Geometry2D.is_point_in_polygon(a, ring):
				return true
			for j in ring.size():
				var pair := Geometry2D.get_closest_points_between_segments(a, b, ring[j - 1], ring[j])
				if pair[0].distance_to(pair[1]) < HALF_WIDTH:
					return true
	return false


func _reserved(bounds: Rect2) -> bool:
	# Leave the hand-built ridge, Marina flats and berths to their own scenes.
	var point := bounds.get_center()
	var margin := bounds.size.length() * 0.5
	var ridge := (point - City.BAY_WALK).rotated(Marina.GRID)
	if Rect2(-87, -88, 144, 135).grow(margin).has_point(ridge):
		return true
	var shore := (point - Vector2(Marina.ORIGIN.x, Marina.ORIGIN.z)).rotated(Marina.GRID)
	return shore.y < 8 or Rect2(-145, 8, 440, 24).grow(margin).has_point(shore)
