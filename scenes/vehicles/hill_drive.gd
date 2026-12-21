extends Node3D

const PLAYER := "res://scenes/player/player.tscn"
@onready var street := $Street/RussianHillGrade


func _ready() -> void:
	$Street/ApexEV.free()
	$Street/LookdevHUD.hide()
	var road := preload("res://scenes/vehicles/wet_grade.gd").new()
	street.add_child(road)
	_box(road, Vector3(0, -0.2, 0), Vector3(15, 0.4, 158))
	for side in [-1, 1]:
		_box(road, Vector3(side * 7.64, 0.6, 0), Vector3(0.4, 1.2, 158))
		_box(road, Vector3(0, 1, side * 78), Vector3(15, 2, 0.6))
	if $Street.has_node("StreetFixtures/CableCar"):
		_box(road, street.to_local($Street/StreetFixtures/CableCar.global_position) + Vector3.UP,
			Vector3(2.5, 2, 8))
	# Persist the launch preset before the player replaces the lookdev camera.
	var lab := get_node("/root/TuningLab")
	lab.apply_tuning({"environment": {"preset": $Street/LookdevCamera.active_environment}})
	lab.tuning_changed.connect(_weather)
	var player: CharacterBody3D = load(PLAYER).instantiate() if ResourceLoader.exists(PLAYER) else _walker()
	player.position = Vector3(3.4, 1.17, 8)
	add_child(player)


func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = size
	collider.position = at
	body.add_child(collider)


func _weather(state: Dictionary) -> void:
	$Street/CoastalRain.visible = state.environment.preset == "sf_dusk_rain"
	$Street/CoastalRain.emitting = $Street/CoastalRain.visible


func _process(_delta: float) -> void:
	# Keep the wet road's planar reflection aligned across possession changes.
	for child in street.get_children():
		if child is SubViewport and "source" in child:
			child.source = get_viewport().get_camera_3d()


func _walker() -> CharacterBody3D:
	var walker := WalkIn.new()
	walker.add_to_group("player")
	walker.collision_layer = 2
	walker.collision_mask = 5
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.34
	shape.shape.height = 1.8
	shape.position.y = 0.9
	walker.add_child(shape)
	var eye := Camera3D.new()
	eye.position.y = 1.62
	walker.rotation.y = -1.05
	eye.rotation.x = -0.48
	eye.current = true
	walker.add_child(eye)
	return walker


# First-person stand-in so the hill can also run without the player module.
class WalkIn extends CharacterBody3D:
	var controls_enabled: bool:
		get:
			return is_physics_processing()

	func set_controls_enabled(enabled: bool) -> void:
		set_physics_process(enabled)

	func _physics_process(delta: float) -> void:
		var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		velocity = global_basis * Vector3(move.x * 4, velocity.y - 9.81 * delta, move.y * 4)
		move_and_slide()
