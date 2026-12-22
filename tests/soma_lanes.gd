extends SceneTree
## Full survey-shell sweep: godot --headless --fixed-fps 60 -s tests/soma_lanes.gd
const Blocks := preload("res://scenes/world/districts/soma_mission/blocks.gd")
const Traffic := preload("res://scripts/core/traffic/street_stream.gd")
var world := preload("res://scenes/world/sf_world.tscn").instantiate()


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var material := Blocks.material()
	var cells := {}
	var lots := 0
	var floating := 0
	var hillside := {}
	for cell in world.data._blocks:
		var blocks := Blocks.new()
		blocks.build(world.data, world.data.footprints_in_cell(cell))
		if blocks.frontages.is_empty():
			continue
		var shell := blocks.shell(material)
		root.add_child(shell)
		lots += blocks.frontages.size()
		for i in blocks.vertices.size():
			if blocks.uv[i].y <= 0 or blocks.normals[i].y != 0:
				continue
			var corner := blocks.vertices[i]
			var ground: float = world.data.height_at(Vector2(corner.x, corner.z))
			if corner.y > ground:
				push_error("Wall at %s floats %.2f m above grade" % [corner, corner.y - ground])
				floating += 1
		for lot in blocks.frontages:
			if lot.key in ["201006.0162709".hash(), "201006.0107696".hash()]:
				hillside[lot.key] = lot.ring
			for key in world.data._cells(lot.bounds.grow(20)):
				cells[key] = true
	var distinct := hillside.size() == 2 and Geometry2D.intersect_polygons(
			hillside["201006.0162709".hash()], hillside["201006.0107696".hash()]).is_empty()
	if not distinct:
		push_error("Hillside shell missing or buried in the building behind it")
	await physics_frame
	var stream := Traffic.new(world)
	var car := Traffic.Driver.new()
	car.setup(1, Color.WHITE)
	root.add_child(car)
	var routes := 0
	var blocked := 0
	for start in stream.exits:
		for lane: PackedVector2Array in stream.exits[start]:
			var bounds := Rect2(start, Vector2.ZERO)
			for p in lane:
				bounds = bounds.expand(p)
			if not world.data._cells(bounds).any(func(key): return cells.has(key)):
				continue
			var choices: Array = stream.exits[lane[-1]]
			var first := true
			for outgoing: PackedVector2Array in choices:
				if outgoing[-1] == start:
					continue
				# Force each legal fork without depending on the driver's random choice.
				stream.exits[lane[-1]] = [outgoing]
				stream._route(car, lane, 0)
				stream.exits[lane[-1]] = choices
				routes += 1
				# The incoming path is identical up to the heading sample at the turn.
				var begin := 0 if first else maxi(0, floori(car.stop_line) - 2)
				first = false
				for meter in range(begin, ceili(car.path.get_baked_length())):
					car.distance = meter
					car.place(world)
					var probe := -car.basis.z * 1.15
					var road := car.xz() + Vector2(probe.x, probe.z)
					probe.y = world.ground_height(road) + 0.035 - car.position.y
					if car.test_move(car.global_transform, probe, null, 0.001, true):
						push_error("Shell at %s on %s -> %s -> %s" % [car.xz(), start, lane[-1], outgoing[-1]])
						blocked += 1
						break
	print("SoMa: %d lots, %d routes, %d blocked" % [lots, routes, blocked])
	car.free()
	stream.free()
	world.free()
	quit(int(routes == 0 or blocked != 0 or floating != 0 or not distinct))
