extends StaticBody3D

const Model := preload("res://scripts/water/launch_model.gd")
const HALF_LENGTH := 12.0
const WALK_LIMIT := HALF_LENGTH - 1.0
@export var gangway_length := 64.0
@export var light_gangway := true


func _ready() -> void:
	add_to_group("boat_dock")
	var steel := Model.finish(Color("#768da3"))
	var stripe := Model.finish(Color("#ffad38"), true)
	var light := Model.finish(Color("#47e8fe"), true)
	_block(Vector3(0, -0.65, 0), Vector3(4, 1.3, HALF_LENGTH * 2), steel, true)
	var center := -2.0 - gangway_length / 2.0
	var slope := -atan(1.2 / gangway_length)
	_block(Vector3(center, 0.43, 0), Vector3(gangway_length + 0.02, 0.34, 3.4), steel, true).rotation.z = slope
	for side in [-1, 1]:
		if light_gangway:
			_block(Vector3(center, 0.61, side * 1.55), Vector3(gangway_length, 0.03, 0.05), light).rotation.z = slope
		_block(Vector3(1.72, 0.005, side * 6), Vector3(0.09, 0.02, 11.8), stripe)
		var at := Vector3(-1.66, 0.72, side * 11.64)
		_block(at, Vector3(0.26, 3.2, 0.26), steel, true)
		_block(at + Vector3.UP * 1.48, Vector3(0.29, 0.39, 0.29), light)


func _block(at: Vector3, size: Vector3, material: Material, solid := false) -> Node3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	mesh.material_override = material
	mesh.position = at
	if not solid:
		add_child(mesh)
		return mesh
	var body := CollisionShape3D.new()
	body.shape = BoxShape3D.new()
	body.shape.size = size
	body.position = at
	add_child(body)
	mesh.position = Vector3.ZERO
	body.add_child(mesh)
	return body
