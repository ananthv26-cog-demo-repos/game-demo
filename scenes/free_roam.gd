extends Node3D

const EV := preload("res://scenes/vehicles/hover_car.tscn")
const SPAWN_SECTION := "res://scenes/world/districts/golden_gate_marina/presidio.tscn"
# X, Z and heading in radians. Keep both door landings clear of street furniture.
const PARKING := {
	"WestBeach": Vector3(-6555, -1301, -PI / 2),
	"PresidioDrive": Vector3(-6505.2, -1285, 0),
	"Marina": Vector3(-4480, -1177, -1.40),
	"UnionStreet": Vector3(-1337, -643, 1.74),
	"Market": Vector3(-64, 73, -2.35),
	"Mission": Vector3(-2153, 3279, 1.65),
}

var player: CharacterBody3D
var world: Node3D
var atlas: CanvasLayer
var cars: Array[RigidBody3D] = []
var launched := false
var retrying := false
## Children the launch screen detached, to enter the tree one per frame.
var parts: Array[Node] = []


func _ready() -> void:
	get_viewport().disable_3d = true
	PhysicsServer3D.set_active(false)
	for i in parts.size():
		var part := parts[i]
		add_child(part)
		part.owner = self
		_report(50 + 10.0 * i / parts.size())
		await preload("res://scenes/world/material_warmup.gd").settle(get_tree())
	parts.clear()
	player = $Player
	world = $SFWorld
	atlas = $SFWorld/DistrictMap
	player.set_controls_enabled(false)
	$SFWorld/DistrictMap/Atlas.set_process_input(false)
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
		if launched:
			await get_tree().process_frame
	if not has_node("MaterialWarmup"):
		var own := preload("res://scenes/world/material_warmup.gd").new()
		own.name = "MaterialWarmup"
		add_child(own)
	var warmup := $MaterialWarmup
	# Keep the section cached before the first draw. The coast streamer still owns its instance.
	var section := load(SPAWN_SECTION) as PackedScene
	while not warmup.done:
		_report(70 + 20 * warmup.progress)
		await get_tree().process_frame
	_report(90)
	await warmup.settle(get_tree())
	# The last few are still compiling.
	await get_tree().create_timer(1.0).timeout
	get_viewport().disable_3d = false
	# The first frames draw the plaza and its base pipelines behind the card.
	for i in 8:
		await get_tree().process_frame
	await warmup.draw(func(part: float) -> void: _report(90 + 10 * part))
	PhysicsServer3D.set_active(true)
	# A cold draw can take over 30 seconds. Offer a retry, never spawn on the base terrain.
	var retry_tick := Engine.get_physics_frames() + 30 * Engine.physics_ticks_per_second
	while true:
		await get_tree().physics_frame
		if _plaza_loaded():
			break
		if not section or Engine.get_physics_frames() >= retry_tick:
			$Arrival/Chart/Title.text = "WAITING FOR CRISSY FIELD\nPress Enter to retry"
			if Input.is_action_just_pressed("ui_accept"):
				retrying = true
				get_tree().reload_current_scene.call_deferred()
				return
	if drivers:
		drivers.set_physics_process(true)
	$SFWorld/DistrictMap/Atlas.set_process_input(true)
	player.set_controls_enabled(true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	$Arrival.hide()
	$Arrival.queue_free()
	print("Free Roam ready: physics=%d process=%d elapsed_ms=%d spawn=%s Presidio floor, Bar, Shop, Office" % [
		Engine.get_physics_frames(), Engine.get_process_frames(), Time.get_ticks_msec(), player.global_position])


func _report(percent: float) -> void:
	$Arrival/Chart/Progress.value = percent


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
	if not atlas:
		return
	if event.is_action_pressed("pause") and not atlas.visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif (event is InputEventMouseButton and event.pressed
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not atlas.visible):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if not retrying:
		preload("res://scenes/world/material_warmup.gd").drain()
	if atlas and atlas.visible:
		get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
