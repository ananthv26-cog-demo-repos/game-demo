extends Node3D

## Origin on sidewalk edge, +Z into street. Align the root with the street grade.
@export_range(0, 0.4, 0.01) var curb_height := 0.18
@export var shared_lane := true


func _ready() -> void:
	$Markings.position.y = -curb_height
	$Markings/Sharrow.visible = shared_lane
	_fixture("bay_transit_bench", 0.0, Vector3(1.87, 0.78, 0.63))
	_fixture("neighborhood_newsrack", 1.65, Vector3(0.53, 1.13, 0.35))
	_fixture("coastal_pocket_planter", -1.97, Vector3(1.30, 0.76, 0.59))


func _fixture(model: String, x: float, bounds: Vector3) -> void:
	var path := "res://assets/models/props/%s.glb" % model
	# A district can ship before the prop pack. Never leave an invisible obstacle.
	if not ResourceLoader.exists(path):
		return
	var body := StaticBody3D.new()
	body.name = model
	body.position = Vector3(x, 0, -0.63)
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var prop := (load(path) as PackedScene).instantiate()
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
