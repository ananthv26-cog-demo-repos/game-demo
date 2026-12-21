extends Node3D

const BENCH := preload("res://assets/models/props/bay_transit_bench.glb")
const NEWSRACK := preload("res://assets/models/props/neighborhood_newsrack.glb")
const PLANTER := preload("res://assets/models/props/coastal_pocket_planter.glb")

## Origin on sidewalk edge, +Z into street. Align the root with the street grade.
@export_range(0, 0.4, 0.01) var curb_height := 0.18
@export var shared_lane := true


func _ready() -> void:
	$Markings.position.y = -curb_height
	$Markings/Sharrow.visible = shared_lane
	_fixture(BENCH, 0.0, Vector3(1.87, 0.78, 0.63))
	_fixture(NEWSRACK, 1.65, Vector3(0.53, 1.13, 0.35))
	_fixture(PLANTER, -1.97, Vector3(1.30, 0.76, 0.59))


func _fixture(model: PackedScene, x: float, bounds: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = model.resource_path.get_file().get_basename()
	body.position = Vector3(x, 0, -1.02)
	body.rotation.y = PI
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var prop := model.instantiate()
	body.add_child(prop)
	for part: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = 85.0
		part.visibility_range_end_margin = 8.0
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bounds
	collider.shape = box
	collider.position.y = bounds.y * 0.5
	body.add_child(collider)
