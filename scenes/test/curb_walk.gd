extends Node3D

# Standalone inspection fixture, not a second world provider in free roam.
const GRADE := preload("res://scenes/test/lookdev_streetscape.gd").GRADE
@onready var camera: Camera3D = $Street/LookdevCamera
var player_health := 85
var level := 0
var map_open := false
var waypoint := Vector2.INF
var goal := Vector3(8, 0, -6.5)
var queries := 0


func _ready() -> void:
	$Street/LookdevHUD.hide()
	camera.process_mode = Node.PROCESS_MODE_DISABLED
	camera.add_to_group(&"player")
	camera.position = Vector3(2.5, 1.8, -2.3)
	camera.fov = 56.0
	$Curb.position = Vector3(7.5, goal.z * GRADE + 0.18, goal.z)
	$Curb.basis = Basis(Vector3.RIGHT, -atan(GRADE)) * Basis(Vector3.UP, -PI / 2)
	goal = $Curb/neighborhood_newsrack.global_position
	_process(0)


func _process(delta: float) -> void:
	var motion := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	camera.position.x = clampf(camera.position.x - motion.y * delta * 4, 0, 6.8)
	camera.position.z = clampf(camera.position.z + motion.x * delta * 4, -20, 2)
	camera.position.y = 1.8 + GRADE * camera.position.z
	camera.look_at($Curb.position + Vector3(-0.6, 0.25, 0))


func roads_in(_area: Rect2) -> Array[PackedVector2Array]:
	queries += 1
	# Schematic test polylines, including through roads wider than the minimap.
	var streets: Array[PackedVector2Array] = []
	for i in range(-2, 3):
		streets.append(PackedVector2Array([Vector2(i * 145, -500), Vector2(i * 145, 500)]))
		streets.append(PackedVector2Array([Vector2(-500, i * 85), Vector2(500, i * 85)]))
	return streets


func points_of_interest() -> Array[Dictionary]:
	return [{"name": "Transit shelter", "position": Vector2(-9, -19.4)}]


func is_map_open() -> bool:
	return map_open


func district_name_at(_xz: Vector2) -> String:
	return "Pacific & Hyde"


func status_text() -> String:
	return "Pursuit" if level else ""


func objective_text() -> String:
	return "Reach the newsrack on Hyde" if goal.is_finite() else ""


func target_position() -> Vector3:
	return goal
