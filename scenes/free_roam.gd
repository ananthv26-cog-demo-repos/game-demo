extends Node3D

const EV := preload("res://scenes/vehicles/hover_car.tscn")
# X, Z and heading in radians. Keep both door landings clear of street furniture.
const PARKING := {
	"WestBeach": Vector3(-6555, -1301, -PI / 2),
	"PresidioDrive": Vector3(-6505.2, -1285, 0),
	"Marina": Vector3(-4480, -1177, -1.40),
	"UnionStreet": Vector3(-1337, -643, 1.74),
	"Market": Vector3(-64, 73, -2.35),
	"Mission": Vector3(-2153, 3279, 1.65),
}

@onready var player := $Player
@onready var world := $SFWorld
@onready var atlas := $SFWorld/DistrictMap
var cars: Array[RigidBody3D] = []


func _ready() -> void:
	player.set_controls_enabled(false)
	$Environment.set_meta(&"tuning_sun", $Sun)
	get_node("/root/TuningLab").apply_tuning.call_deferred({
		"camera": {"motion_blur": 0.05},
		"environment": {"preset": "sf_golden_optimism", "fog_density": 0.0012}
	})
	$Melee.npc_health_changed.connect(player.camera.frame_opponent)
	atlas.visibility_changed.connect(_map_changed)
	$StreetDirector.add_route(PackedVector3Array([
		Vector3(-6562, 1, -1300), Vector3(-6530, 1, -1300),
		Vector3(-6528, 1, -1324), Vector3(-6570, 1, -1324),
	]), 0, 2)
	var drivers := world.get_node_or_null("StreetTraffic")
	if drivers:
		# Start traffic after the district's static collision is in place.
		drivers.set_physics_process(false)
		preload("res://scenes/world/crissy_drive.gd").install(world)
	for id in PARKING:
		var spot: Vector3 = PARKING[id]
		var car := EV.instantiate() as RigidBody3D
		car.name = id
		car.position = Vector3(spot.x, world.ground_height(Vector2(spot.x, spot.y)) + 0.03, spot.y)
		car.rotation.y = spot.z
		add_child(car)
		cars.append(car)
	var warmup := preload("res://scenes/world/material_warmup.gd").new()
	warmup.name = "MaterialWarmup"
	warmup.position = player.position
	add_child(warmup)
	await warmup.finished
	# The terrain streams first. Don't drop the player through the plaza before its slab arrives.
	var deadline := Time.get_ticks_msec() + 90000
	while not _plaza_loaded():
		if Time.get_ticks_msec() > deadline:
			push_error("Presidio plaza did not load. Starting on the base terrain.")
			break
		await get_tree().process_frame
	if drivers:
		drivers.set_physics_process(true)
	player.set_controls_enabled(true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	$Arrival.queue_free()


func _plaza_loaded() -> bool:
	for door in get_tree().get_nodes_in_group(&"enterable_interior"):
		if door.global_position.distance_to(player.global_position) < 10.0:
			return true
	return false


func _physics_process(_delta: float) -> void:
	# Park abandoned cars before their terrain tile streams out from under them.
	for car in cars:
		if not car.freeze and car.global_position.distance_squared_to(player.global_position) > 300 * 300:
			car.freeze = true


func _map_changed() -> void:
	atlas.process_mode = PROCESS_MODE_ALWAYS if atlas.visible else PROCESS_MODE_INHERIT
	get_tree().paused = atlas.visible


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not atlas.visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif (event is InputEventMouseButton and event.pressed
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not atlas.visible):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if atlas.visible:
		get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
