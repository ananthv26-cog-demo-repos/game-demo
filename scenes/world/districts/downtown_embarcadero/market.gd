extends "kit.gd"

const Stand := preload("stand.gd")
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
		var cart := Stand.new(stand)
		var local_ground: Vector3 = stand.global_position
		var world := parent.get_tree().get_first_node_in_group("sf_world")
		stand.global_position.y = world.ground_height(Vector2(local_ground.x, local_ground.z))
		var item: Array = PRODUCE[i]
		stand.name = item[1].to_pascal_case()
		cart.build(i, item)
