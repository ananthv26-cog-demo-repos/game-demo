extends "kit.gd"

const Kit := preload("kit.gd")
const PRODUCE := [
	["Ana", "DELTA  PEARS", "add645", "Golden pears. Picked yesterday in the Delta."],
	["Omar", "BLOOD  ORANGE", "ff6925", "Take a slice. The juice stains, though."],
	["Toni", "HEIRLOOMS", "ee3327", "Tomatoes like this won't last till noon."],
	["Roy", "SANTA  ROSA", "ad517a", "Best plums this side of the bridge."],
	["Rae", "GRAVENSTEINS", "e0c850", "My dad planted those apple trees."],
	["Ken", "MEYER  LEMON", "ffc32a", "Try the lemons with a little sea salt."],
]

var stalls: Node3D


func install(clock: Node) -> void:
	for x in [-1.32, 1.32]:
		part(METAL, Vector3(x, 0.91, 0), Vector3(0.09, 1.82, 0.09), PATINA_BLUE)
	solid(METAL, Vector3(0, 1.34, 0), Vector3(2.92, 0.96, 0.13), PATINA_BLUE)
	part(LIGHT, Vector3(0, 1.8, 0), Vector3(2.92, 0.035, 0.15), AMBER)
	for side in [-1, 1]:
		var angle := PI if side == -1 else 0.0
		lettering("FERRY PLAZA   /   FARMERS MARKET", Vector3(0, 1.53, side * 0.08), 2.65, IVORY, angle)
		lettering("SATURDAYS    8 AM – NOON", Vector3(0, 1.17, side * 0.08), 2.6, AMBER, angle)
	lamp(Vector3(0, 2.35, 0), 5)
	finish()
	clock.market_changed.connect(_toggle)
	_toggle(clock.market_open())


const PATINA_BLUE := "126071"


func _toggle(open: bool) -> void:
	if not open:
		if stalls:
			parent.remove_child(stalls)
			stalls.queue_free()
			stalls = null
		return
	if stalls:
		return
	stalls = Node3D.new()
	stalls.name = "SaturdayStalls"
	parent.add_child(stalls)
	for i in PRODUCE.size():
		var stand := Node3D.new()
		stand.position = Vector3(-4.8 - 4.6 * (i % 3), 0, -3 if i < 3 else -9)
		stand.rotation.y = PI if i < 3 else 0.0
		stalls.add_child(stand)
		var cart := Kit.new(stand)
		var local_ground: Vector3 = stand.global_position
		var world := parent.get_tree().get_first_node_in_group("sf_world")
		stand.global_position.y = world.ground_height(Vector2(local_ground.x, local_ground.z))
		var item: Array = PRODUCE[i]
		cart.prop("ferry_plaza_market_kiosk", Vector3.ZERO)
		cart.block(Vector3(0, 1, 0), Vector3(2.8, 2, 1.72))
		cart.solid(OAK, Vector3(0, 0.47, 1.26), Vector3(2.72, 0.94, 0.67), "ae7147")
		for j in range(-1, 2):
			cart.part(WALNUT, Vector3(0.87 * j, 1, 1.26), Vector3(0.82, 0.13, 0.63), BRASS)
			for k in 24:
				var fruit := Vector3(j * 0.87 - 0.31 + (k % 6) * 0.12, 1.105 + 0.018 * sin(k), 1.05 + floorf(k / 6.0) * 0.13)
				cart.part(HIDE, fruit, Vector3(0.117, 0.125, 0.117), item[2], "oval")
		for face in [-1, 1]:
			cart.part(METAL, Vector3(0, 2.13, face * 1.12), Vector3(2.78, 0.44, 0.08), PATINA_BLUE)
			cart.lettering(item[1], Vector3(0, 2.13, face * 1.18), 1.92, IVORY, PI if face < 0 else 0.0)
		cart.resident([item[0], "farmer", "steady", item[2], 1.65 + i * 0.044, 0.55 + i * 0.08,
			item[3], "We'll be here next Saturday too."], Vector3(1.85, 0.08, 0.48), Vector3(0, 0, 0.88), PI)
		cart.finish()
