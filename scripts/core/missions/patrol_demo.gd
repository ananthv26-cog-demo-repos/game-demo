extends Node3D

# Standalone first-person test rig; the district director uses the world's player.
const Director := preload("res://scripts/core/traffic/street_director.gd")
@onready var director: Director = $Director
@onready var runner: CharacterBody3D = $Runner
@onready var camera: Camera3D = $Runner/View
@onready var marker: Label = $HUD/Waypoint


func _ready() -> void:
	$Street/ApexEV.free()
	$Street/SFPDPatrolDrone.free()
	$Street/LookdevHUD.hide()
	camera.make_current()
	for reflection in $Street/RussianHillGrade.find_children("*", "SubViewport", false, false):
		reflection.source = camera
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = 0.35
	var shape := CollisionShape3D.new()
	shape.position.y = 0.9
	shape.shape = capsule
	runner.add_child(shape)
	var road := StaticBody3D.new()
	add_child(road)
	road.position = _at(0, -42)
	road.rotation.x = -atan($Street.GRADE)
	_box(road, Vector3(21, 1, 120), Vector3.DOWN * 0.5)
	for side in [-1, 1]:
		_box(road, Vector3(1, 8, 120), Vector3(side * 10.8, 3, 0))
		_box(road, Vector3(22, 8, 1), Vector3(0, 3, side * 60))
	var points := PackedVector3Array()
	for z in [-7, -40, -82]:
		points.append(_at(4.7, z))
	points.append(_at(0, -87))
	for z in [-82, -40, -7, 8]:
		points.append(_at(-4.7, z))
	points.append(_at(0, 13))
	points.append(_at(4.7, 8))
	director.add_route(points, 6, 2)
	director.start_mission(_at(8.8, 3.7) + Vector3.UP * 0.18, _at(-8.8, -78) + Vector3.UP * 0.18)


func _at(x: float, z: float) -> Vector3:
	return Vector3(x, z * $Street.GRADE, z)


func _box(parent: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = at
	parent.add_child(shape)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		camera.rotation.y -= event.relative.x * 0.002
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.002, -1.3, 1.3)
	elif event.is_action_pressed("toggle_hud"):
		$HUD.visible = not $HUD.visible
	elif event.is_action_pressed("pause"):
		get_tree().reload_current_scene()


func _physics_process(delta: float) -> void:
	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var movement := Vector3(stick.x, 0, stick.y).rotated(Vector3.UP, camera.rotation.y)
	var fall := runner.velocity.y - 24.0 * delta
	runner.velocity = movement * (9 if Input.is_action_pressed("sprint") else 4)
	runner.velocity.y = fall
	runner.move_and_slide()


func _process(_delta: float) -> void:
	var mission := director.mission
	var police := director.wanted
	$HUD/Brief/Stack/Objective.text = mission.objective_text()
	var prefix := "WANTED  %d / 3     " % police.level if police.level else ""
	$HUD/Brief/Stack/Police.text = prefix + police.status_text()
	var at := mission.target_position()
	marker.visible = at.is_finite()
	if marker.visible:
		var point := at + Vector3.UP * 1.5
		var behind := camera.is_position_behind(point)
		var size := get_viewport().get_visible_rect().size
		marker.text = ("Turn around   " if behind else "◇   ") + "%d m" % runner.position.distance_to(at)
		marker.reset_size()
		var center := size * Vector2(0.5, 0.92) if behind else camera.unproject_position(point)
		marker.position = (center - marker.size * 0.5).clamp(Vector2.ONE * 32, size - marker.size - Vector2.ONE * 32)
