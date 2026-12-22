extends "cluster.gd"

# Marina Boulevard, with the cross streets left open at Divisadero,
# Scott, Pierce and the turn onto the diagonal at Fillmore.
const GRID := 0.165
const ORIGIN := Vector3(-4488.77, 0, -1180.31)


var windows: Array[ShaderMaterial] = []


func _light_lamps(day: int, minute: int) -> void:
	super(day, minute)
	for glass in windows:
		glass.set_shader_parameter("night", world.clock.night_fraction())


func build() -> void:
	var east := Vector3.RIGHT.rotated(Vector3.UP, GRID)
	var south := Vector3.BACK.rotated(Vector3.UP, GRID)
	var pickup := ORIGIN + east * 10 + south * 7
	var first := ORIGIN + east * 19 + south * 23
	var second := first + east * 30.3
	add_child(preload("res://scripts/core/traffic/cargo_drone.gd").new(
		site(pickup.x, pickup.z), GRID, site(first.x, first.z) + Vector3.UP * 13,
		site(second.x, second.z) + Vector3.UP * 13))
	place("Boulevard", ORIGIN, GRID)
	var streets: Array[int] = [-146, 0, 149, 295]
	for i in streets.size():
		var post := ORIGIN + east * (streets[i] + 7) + south * 10
		var base := site(post.x, post.z)
		place("Street%d" % i, base, GRID, 1.0, 155)
		solid(base + Vector3.UP * 1.75, Vector3(0.13, 3.5, 0.13))
	var elevations := preload("../elevations.gd").new()
	for i in 9:
		var key := "Flat%d" % i
		var flat := elevations.marina(meshes[key], i)
		var glass := preload("res://shaders/city_windows.gd").frontage(i, false)
		if flat == meshes[key]:
			flat = flat.duplicate()
			glass.set_shader_parameter("marina", true)
		glass.resource_name = "Glass"
		windows.append(glass)
		for surface in flat.get_surface_count():
			if flat.surface_get_material(surface).resource_name == "Glass":
				flat.surface_set_material(surface, glass)
		meshes[key] = flat
	var previous := -1
	for block in range(-1, 2):
		for i in 12:
			var corner := ORIGIN + east * (block * 149 + 19 + i * 10.1)
			var point := corner + south * 17
			var door := site(point.x, point.z)
			var style := rng.randi_range(0, 8)
			while previous >= 0 and elevations.MARINA[style] == elevations.MARINA[previous]:
				style = (style + 1) % 9
			place("Flat%d" % style, door, PI + GRID, 1.0, 1650)
			previous = style
			var height := 9.8 + 0.27 * (style % 3)
			solid(door + south * 6 + Vector3.UP * (height * 0.5 - 1), Vector3(10, height + 2, 12), GRID)
			solid(door + south * 7 + east * 3.3 + Vector3.UP * (height + 0.72), Vector3(0.74, 1.44, 0.72), GRID)
			var curb := corner + south * 12
			place("Scrub", site(curb.x, curb.z), GRID, 0.97, 120)
			if i % 3 == 0:
				place("Cypress", site(curb.x, curb.z) + east * 2, rng.randf() * TAU, 0.62)
				solid(site(curb.x, curb.z) + east * 2 + Vector3.UP * 2, Vector3(0.48, 4, 0.48))
			if i % 4 == 1:
				furnishing(LAMP, site(curb.x, curb.z), GRID, Vector3(0.26, 5, 0.26))
		for i in 6:
			var p := ORIGIN + east * (block * 149 + 15 + i * 23) - south * 12
			furnishing(BENCH, site(p.x, p.z), PI + GRID, Vector3(1.9, 0.84, 0.62))
	place("Guide3", site(-4352, -1219), GRID)
	for i in range(8):
		var x := -4556 + 38 * i
		var z := -1196 - 0.167 * (x + 4560)
		var length := 62 + 10 * mini(3, i)
		slab(Vector3(x, -1.55, z - length / 2.0), Vector3(2, 0.88, length))
		var rise := site(x, z + 14).y + 1.11
		slab(Vector3(x, -1.29 + rise / 2, z + 7), Vector3(2, 0.36, 14.2), 0, -atan(rise / 14))
		for j in range(1, int(length / 13.0)):
			for side in [-1, 1]:
				var p := Vector3(x + side * 5.8, -2, z - j * 13)
				if site(p.x, p.z).y > -3.0 or rng.randf() < 0.12:
					continue
				place("Sloop%d" % (i % 3), p, side * PI / 2)
				solid(p, Vector3(9, 1.6, 3))
