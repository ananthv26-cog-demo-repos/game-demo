extends Node3D
## The view down from Broadway spans more than a kilometre. Keep the surveyed
## roofline continuous down to Marina Boulevard without spawning distant props.

const City := preload("res://scenes/world/city_data.gd")
const Blocks := preload("../north_beach_russian_hill/blocks.gd")
const Marina := preload("marina.gd")
const Fronts := preload("chestnut.gd")
const AREA := preload("coast.gd").DOWNHILL
const SHORE := Vector2(Marina.ORIGIN.x, Marina.ORIGIN.z)
# Blocks either side of Fillmore, in metres along the rotated Marina grid.
# Reserve both sidewalks, the split Lombard carriageway and the alley behind it.
const SETBACKS := [
	Rect2(601, 640, 125, 83), Rect2(747, 640, 127, 83),
	Rect2(601, 755, 125, 25), Rect2(747, 755, 127, 25),
	Rect2(601, 793, 125, 35), Rect2(747, 793, 127, 35),
]
var cells: Array[Vector2i]
var cell: Vector2i
var builder: Blocks
var job := -1
var baked: Array
var cover: Image
@onready var world := get_tree().get_first_node_in_group(&"sf_world")


class Detail extends "res://scenes/world/street_face_tile.gd":
	func _bake(data: City) -> void:
		var faces := Fronts.new()
		for lot in _lots:
			faces.dress(data, lot)
		_arrays = faces.bake()


func _ready() -> void:
	builder = Blocks.new(Blocks.Streets.new(world.data))
	builder.finish.set_shader_parameter("signs", preload("res://assets/textures/signs/chestnut.png"))
	builder.finish.set_shader_parameter("sign_energy", 3.5)
	cover = preload("res://assets/city/cover.png").get_image()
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
			if not builder.frontages.is_empty():
				tile.add_child(Detail.new(builder.frontages, cell, true, builder.finish))
			add_child(tile)
			baked = []
	if cells.is_empty():
		cover = null
		set_process(false)
		return
	# Only the main thread seeks in the shared survey file.
	cell = cells.pop_back()
	var records: Array[Dictionary] = world.data.footprints_in_cell(cell)
	job = WorkerThreadPool.add_task(_bake.bind(records))


func _exit_tree() -> void:
	if job != -1:
		WorkerThreadPool.wait_for_task_completion(job)


func _bake(records: Array[Dictionary]) -> void:
	builder.frontages = []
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
		var grid := (center - SHORE).rotated(Marina.GRID)
		var marina := Rect2(-145, 8, 1740, 825).has_point(grid)
		if not marina and center.y < -1190:
			continue
		if _blocks_road(ring):
			ring = _set_back(ring, grid)
			if ring.size() < 3 or _blocks_road(ring):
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
		if record.id in Fronts.ParkBuilding.HEIGHTS:
			var top: float = base + Fronts.ParkBuilding.HEIGHTS[record.id]
			builder.frontages.append(Fronts.ParkBuilding.new(ring, bounds, top, Fronts.IVORY, variant))
			# Use only the solid plinth below the roof, not the shell's shop windows.
			surface.set_color(Fronts.IVORY)
			builder._extrude(surface, ring, top, grades.x - 1.0, 0.0, Blocks.Style.DECO)
			empty = false
			continue
		var floors := 2 + variant % (4 if bounds.get_area() > 450 else 3)
		var style := Blocks.Style.DECO if variant % 5 else Blocks.Style.LODGING
		if center.distance_to(City.BAY_WALK) < 350:
			style = Blocks.Style.ITALIANATE if variant % 2 else Blocks.Style.CLAPBOARD
		var paint := Color(Blocks.PAINTS[(variant / 7) % Blocks.PAINTS.size()]).srgb_to_linear()
		if marina:
			if variant % 9 == 0:
				style = Blocks.Style.SOLAR
			elif variant % 3 == 0:
				style = Blocks.Style.SHOPHOUSE
			var top := grades.y + 0.12 + floors * 3.4
			builder.frontages.append(Fronts.Lot.new(ring, bounds, top, paint, variant))
		surface.set_color(paint)
		builder._extrude(surface, ring, grades.y + 0.12, grades.x - 1.0, floors * 3.4, style)
		empty = false
	baked = [] if empty else surface.commit_to_arrays()


func _set_back(ring: PackedVector2Array, center: Vector2) -> PackedVector2Array:
	# A single projecting bay touching a 2 m asphalt texel used to drop the entire lot.
	for block: Rect2 in SETBACKS:
		if not block.has_point(center):
			continue
		var plot := PackedVector2Array([block.position, Vector2(block.end.x, block.position.y),
			block.end, Vector2(block.position.x, block.end.y)])
		var boundary := Transform2D(-Marina.GRID, SHORE) * plot
		var pieces := Geometry2D.intersect_polygons(ring, boundary)
		if pieces.size() == 1:
			return pieces[0]
	return PackedVector2Array()


func _blocks_road(ring: PackedVector2Array) -> bool:
	# Sample the terrain's 2 m asphalt mask at metre intervals. The centerline
	# survey alone doesn't distinguish broad ramps from narrow side streets.
	for i in ring.size():
		var a := ring[i - 1]
		var b := ring[i]
		var steps := ceili(a.distance_to(b))
		for j in steps:
			var point := a.lerp(b, float(j) / steps)
			var pixel := Vector2i((point - City.FRAME.position) / 2.0)
			if cover.get_pixelv(pixel).r >= 0.5:
				return true
	return false


func _reserved(bounds: Rect2) -> bool:
	# Leave the Palace halls and rotunda, ridge, flats and berths to their own scenes.
	var point := bounds.get_center()
	if Rect2(-4830, -1050, 150, 280).has_point(point):
		return true
	var margin := bounds.size.length() * 0.5
	var ridge := (point - City.BAY_WALK).rotated(Marina.GRID)
	if Rect2(-87, -88, 144, 135).grow(margin).has_point(ridge):
		return true
	var shore := (point - SHORE).rotated(Marina.GRID)
	return shore.y < 8 or Rect2(-145, 8, 440, 24).grow(margin).has_point(shore)
