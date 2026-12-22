extends Node3D

const EV := preload("res://scenes/vehicles/hover_car.tscn")
const SPAWN_SECTION := "res://scenes/world/districts/golden_gate_marina/presidio.tscn"
# X, Z and heading in radians. Keep both door landings clear of street furniture.
const PARKING := {
	"WestBeach": Vector3(-6555, -1301, -PI / 2),
	"PresidioDrive": Vector3(-6505.2, -1285, 0),
	"Marina": Vector3(-4463.78, -1176.34, -1.405),
	"UnionStreet": Vector3(-1337.82, -647.90, 1.73634),
	"Market": Vector3(-64, 73, -2.35),
	"Mission": Vector3(-2153.51, 3272.79, 1.65289),
}

@onready var player := $Player
@onready var world := $SFWorld
@onready var atlas := $SFWorld/DistrictMap
var cars: Array[RigidBody3D] = []


func _ready() -> void:
	player.set_controls_enabled(false)
	$SFWorld/DistrictMap/Atlas.set_process_input(false)
	player.reset_physics_interpolation()
	$EmbarcaderoLaunches.reset_physics_interpolation()
	$Environment.set_meta(&"tuning_sun", $Sun)
	# Environment tuning replaces the resource driven by SFWorld's clock.
	get_node("/root/TuningLab").apply_tuning.call_deferred({"camera": {"motion_blur": 0.05}})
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
		if id == "WestBeach":
			car.add_child(preload("res://scenes/vehicles/motorist.gd").new(true, 0))
		car.reset_physics_interpolation()
		cars.append(car)
	# Keep the section cached before the first draw. The coast streamer still owns its instance.
	var section := load(SPAWN_SECTION) as PackedScene
	# A cold draw can take over 30 seconds. Offer a retry, never spawn on the base terrain.
	var retry_tick := Engine.get_physics_frames() + 30 * Engine.physics_ticks_per_second
	while true:
		await get_tree().physics_frame
		if _plaza_loaded():
			break
		if not section or Engine.get_physics_frames() >= retry_tick:
			$Arrival/Chart/Title.text = "WAITING FOR CRISSY FIELD\nPress Enter to retry"
			if Input.is_action_just_pressed("ui_accept"):
				get_tree().reload_current_scene.call_deferred()
				return
	$SFWorld/DistrictMap/Atlas.set_process_input(true)
	if drivers:
		drivers.set_physics_process(true)
	player.set_controls_enabled(true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	$Arrival.hide()
	$Arrival.queue_free()
	print("Free Roam ready: physics=%d process=%d elapsed_ms=%d spawn=%s Presidio floor, Bar, Shop, Office" % [
		Engine.get_physics_frames(), Engine.get_process_frames(), Time.get_ticks_msec(), player.global_position])


func _plaza_loaded() -> bool:
	var plaza := world.get_node_or_null("Districts/golden_gate_marina/Presidio")
	if not plaza or not plaza.is_node_ready():
		return false
	for id in ["Bar", "Shop", "Office"]:
		var portal := plaza.get_node_or_null(id)
		if not portal or not portal.is_in_group(&"enterable_interior") or not portal.has_signal("room_loaded"):
			return false
	var floor_hit := KinematicCollision3D.new()
	return player.test_move(player.global_transform, Vector3.DOWN * 0.25, floor_hit) \
		and floor_hit.get_collider() == plaza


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
