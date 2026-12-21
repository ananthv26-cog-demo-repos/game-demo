extends "res://scenes/interiors/fitout.gd"

const BLACK := "171927"
const FACE := Vector3(PI / 2, 0, 0)


func build(platter: Node3D) -> void:
	solid(WALNUT, Vector3(0, 1.12, 0), Vector3(1.38, 2.24, 0.48))
	part(METAL, Vector3(0, 1.18, 0.245), Vector3(1.28, 2.06, 0.04), BRASS)
	part(HIDE, Vector3(0, 1.18, 0.27), Vector3(1.23, 2.02, 0.02), BLACK)
	for side in [-1, 1]:
		var x: float = side * 0.31
		part(LIGHT, Vector3(side * 0.67, 1.2, 0.25), Vector3(0.025, 2, 0.026), "ffad6a")
		for i in 4:
			var diameter: float = [0.54, 0.5, 0.45, 0.17][i]
			part(METAL if i in [0, 3] else HIDE, Vector3(x, 0.52, 0.29 + 0.012 * i),
				Vector3(diameter, 0.02, diameter), [BRASS, BLACK, INK, BLACK][i], "round", FACE)
		for y in [0.94, 1.035]:
			for col in 5:
				part(LIGHT if col == 0 else HIDE, Vector3(side * (0.064 + col * 0.118), y, 0.31),
					Vector3(0.094, 0.055, 0.056), "ff8660" if col == 0 else IVORY)
	for i in 31:
		part(OAK, Vector3(0.039 * (i - 15), 0.52, 0.36), Vector3(0.014, 0.63, 0.032))
	part(METAL, Vector3(0, 0.87, 0.32), Vector3(1.31, 0.042, 0.21), BRASS)
	for x in [-0.56, 0.56]:
		for i in 15:
			part(LIGHT if i < 10 else METAL, Vector3(x, 1.23 + 0.043 * i, 0.29),
				Vector3(0.065, 0.021, 0.015), "51d6bf" if i < 7 else "ff7554")
	platter.position = Vector3(0, 1.55, 0.32)
	var disc := preload("res://scenes/interiors/fitout.gd").new(platter)
	for i in 5:
		var diameter: float = [0.82, 0.78, 0.74, 0.27, 0.04][i]
		disc.part([METAL, LIGHT, HIDE, HIDE, METAL][i], Vector3(0, 0, 0.012 * i),
			Vector3(diameter, 0.018, diameter), [BRASS, "ff694d", "11121c", "cb3e2c", IVORY][i], "round", FACE)
	disc.part(HIDE, Vector3(0, 0.07, 0.05), Vector3(0.16, 0.034, 0.008), IVORY)
	disc.finish()
	part(METAL, Vector3(0.39, 1.75, 0.4), Vector3(0.1, 0.16, 0.1), BRASS, "round", FACE)
	part(METAL, Vector3(0.32, 1.58, 0.43), Vector3(0.027, 0.39, 0.027), IVORY, "round", Vector3(0, 0, -0.4))
	part(METAL, Vector3(0.24, 1.4, 0.416), Vector3(0.075, 0.087, 0.07), BRASS)
	finish()
