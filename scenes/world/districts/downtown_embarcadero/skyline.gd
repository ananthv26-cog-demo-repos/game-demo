extends "kit.gd"

const Blocks := preload("blocks.gd")
const PEARL := "ccdae4"


func pyramid() -> void:
	var spire := preload("res://assets/models/landmarks/transamerica_spire.glb").instantiate() as Node3D
	parent.add_child(spire)
	block(Vector3(0, 1, 0), Vector3(47, 12, 47))
	for i in 4:
		var corner := Vector3(21, 12, 21).rotated(Vector3.UP, i * PI / 2)
		beam(corner, Vector3(0, 260, 0), 0.52, CYAN, LIGHT)
		beam(corner + Vector3.UP, corner.rotated(Vector3.UP, PI / 2), 0.42, AMBER, LIGHT)
	part(LIGHT, Vector3(0, 260, 0), Vector3.ONE * 1.75, "ff5931", "oval")
	finish()


func salesforce(facade: Material) -> void:
	# Rounded triangular glass envelope, tapered into a luminous crown.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for level in 80:
		var base := level * 4.0 + 6
		var r := 27.8 - pow(level / 80.0, 2.8) * 10.7
		if level % 4 == 0 or level >= 72:
			part(LIGHT if level >= 72 else METAL, Vector3(0, base, 0), Vector3(2 * r + 1, 0.43, 2 * r + 1),
				CYAN if level % 2 == 0 else "fb7c9b", "round")
		if level % 4 == 0:
			var ring := PackedVector2Array()
			for i in 36:
				var a := TAU * i / 36
				ring.append(Vector2.from_angle(a) * (r + 0.86 * cos(3 * a)))
			Blocks.shell(st, ring, 0, base + 16, Color("84c9ef"), 7, base)
	var glass := MeshInstance3D.new()
	glass.mesh = st.commit()
	glass.material_override = facade
	parent.add_child(glass)
	part(METAL, Vector3(0, 325, 0), Vector3(38, 2, 38), PEARL, "round")
	for side in [-1, 1]:
		solid(METAL, Vector3(side * 12, 2.3, 17.5), Vector3(14, 7.4, 9), "517086")
		for i in 7:
			part(METAL, Vector3(side * (6 + i * 2), 3, 22.1), Vector3(0.24, 6, 0.6), BRASS)
	solid(METAL, Vector3(0, 2, -5), Vector3(41, 8, 36), GUNMETAL)
	solid(METAL, Vector3(0, 5, 17.5), Vector3(10, 2, 9), GUNMETAL)
	room("lobby", Vector3(0, 0.28, 22))
	for side in [-1, 1]:
		prop("coastal_pocket_planter", Vector3(side * 6, 0.22, 22.5))
		prop("coastal_wayfinder_lamp", Vector3(side * 11, 0.22, 25))
		prop("bay_transit_bench", Vector3(side * 8, 0.22, 22.5))
	part(METAL, Vector3(0, 5.9, 23), Vector3(43, 0.22, 6), BRASS)
	part(LIGHT, Vector3(0, 5.7, 25.9), Vector3(43, 0.09, 0.12), CYAN)
	lettering("S A L E S F O R C E", Vector3(0, 7.5, 28.9), 14, CYAN)
	lamp(Vector3(0, 4.7, 24), 9, CYAN)
	finish()


const GUNMETAL := "405573"


func bridge() -> void:
	# West crossing: twin double-deck suspension spans and a shared anchorage.
	for x in [350, 1050, 1750, 2450]:
		for z in [-15, 15]:
			part(METAL, Vector3(x, 76, z), Vector3(6, 170, 5), PEARL)
			part(LIGHT, Vector3(x, 162, z), Vector3.ONE * 2, "ff5225", "oval")
		for y in range(18, 157, 28):
			for side in [-1, 1]:
				beam(Vector3(x, y, side * 13), Vector3(x, y + 28, side * -13), 2.1, PEARL)
			part(METAL, Vector3(x, y, 0), Vector3(5, 2.3, 30), PEARL)
		solid(STONE, Vector3(x, 1, 0), Vector3(17, 26, 41), PEARL)
	solid(STONE, Vector3(1400, 39, 0), Vector3(40, 98, 40), PEARL)
	for y in [58, 66]:
		solid(METAL, Vector3(1400, y, 0), Vector3(2800, 1.5, 29), "607784")
	for z in [-14, 14]:
		for x in range(0, 2800, 14):
			var a := Vector3(x, _cable(x), z)
			var b := Vector3(x + 14, _cable(x + 14), z)
			beam(a, b, 1.15, PEARL)
			beam(a, Vector3(x, 66, z), 0.28, PEARL)
			beam(Vector3(x, 58, z), Vector3(x + 7, 66, z), 0.72, PEARL)
			beam(Vector3(x + 7, 66, z), Vector3(x + 14, 58, z), 0.72, PEARL)
			part(LIGHT, Vector3(x, 67.5, z), Vector3.ONE * 1.25, "c2efff", "oval")
	finish()


func _cable(x: float) -> float:
	return 73 + 86 * pow((fposmod(x + 350, 700) - 350) / 350, 2)


func arcade() -> void:
	room("office", Vector3.ZERO)
	solid(STONE, Vector3(0, 7.8, -4.55), Vector3(79, 7.6, 9.1), "bb674f")
	for side in [-1, 1]:
		solid(STONE, Vector3(22.25 * side, 1.8, -4.55), Vector3(34.5, 4.4, 9.1), "dbb48a")
		for i in 6:
			var x: float = side * (8 + 5.7 * i)
			for y in [1.88, 5.92, 9.1]:
				part(METAL, Vector3(x, y, 0.03), Vector3(4.2, 2.6, 0.2), GUNMETAL)
				for dx in [-2.1, -0.7, 0.7, 2.1]:
					part(STONE, Vector3(x + dx, y, 0.18), Vector3(0.15, 2.7, 0.2), IVORY)
				part(STONE, Vector3(x, y - 1.36, 0.17), Vector3(4.7, 0.24, 0.52), IVORY)
				part(LIGHT, Vector3(x, y + 1.18, 0.15), Vector3(3.9, 0.06, 0.12), AMBER)
			part(HIDE, Vector3(x, 3.62, 1.12), Vector3(5.48, 0.14, 2.6), "24958a" if i % 2 == 0 else "d65941", "box", Vector3(0.31, 0, 0))
			if i % 2 == 0:
				prop("coastal_pocket_planter", Vector3(x, -0.02, 1.6))
			else:
				prop("bay_transit_bench", Vector3(x, -0.02, 0.86))
		for y in [4, 7.46, 11.4]:
			part(STONE, Vector3(20 * side, y, 0.18), Vector3(40, 0.3, 0.84), IVORY)
		hologram(Vector3(32 * side, 11.72, 0), side * 0.7, 6, side == -1)
	lettering("T I D A L    L A B", Vector3(0, 5.5, 0.5), 8, CYAN)
	lamp(Vector3(0, 4, 1), 8, CYAN)
	finish()
