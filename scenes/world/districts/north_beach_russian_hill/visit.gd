extends Node3D
## Local entry point for inspecting the district without changing the game's spawn.

const World := preload("res://scenes/world/sf_world.gd")
const Presets := preload("res://scripts/core/environment_presets.gd")
const Streets := preload("streets.gd")
const Blocks := preload("blocks.gd")
const PLAYER := "res://scenes/player/player.tscn"
const CAR := "res://scenes/vehicles/hover_car.tscn"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var night := "--night" in args
	Presets.apply($Environment, &"sf_midnight_neon" if night else &"sf_golden_optimism", $Sun)
	var env: Environment = $Environment.environment
	env.volumetric_fog_density = 0.006 if night else 0.001
	env.fog_enabled = true
	env.fog_density = 0.0026 if night else 0.00084
	env.fog_sky_affect = 0.32
	env.fog_light_color = Color("242948" if night else "f2c7b4")
	if night:
		# Keep the downtown HDRI in reflections, not behind the crest.
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("101632")
	if "--inspect" in args:
		return
	var roads := Streets.new($SFWorld.data)
	var square := "--square" in args
	var start := Blocks.SQUARE - Streets.HYDE * 2 if square else Streets.TOP - Streets.EAST * 15
	$SFWorld.focus = start
	# Wait for the layer-1 collision before releasing the player.
	while not $SFWorld/Districts.has_node("north_beach_russian_hill/Neighborhood"):
		await get_tree().process_frame
	await get_tree().physics_frame
	if ResourceLoader.exists(CAR) and not square:
		var car := load(CAR).instantiate() as RigidBody3D
		var grade := roads.at(start + Streets.EAST * 2) - roads.at(start - Streets.EAST * 2)
		car.transform = Transform3D(Basis.looking_at(grade), roads.at(start, 0.06))
		car.set("owned", true)
		add_child(car)
	var player: CharacterBody3D
	if ResourceLoader.exists(PLAYER):
		player = load(PLAYER).instantiate()
	else:
		player = Walker.new()
		player.add_to_group(&"player")
		player.collision_layer = 2
		player.collision_mask = 13
		var collider := CollisionShape3D.new()
		collider.shape = CapsuleShape3D.new()
		collider.shape.radius = 0.34
		collider.shape.height = 1.8
		collider.position.y = 0.9
		player.add_child(collider)
		var camera := Camera3D.new()
		camera.position.y = 1.62
		camera.current = true
		player.add_child(camera)
	player.position = roads.at(start - Streets.HYDE * 1.83, 0.2)
	player.rotation.y = 0.164 - (PI if square else PI / 2)
	add_child(player)


class Walker extends CharacterBody3D:
	@onready var world := get_tree().get_first_node_in_group(&"sf_world") as World

	func set_controls_enabled(enabled: bool) -> void:
		set_physics_process(enabled)
		set_process_unhandled_input(enabled)

	func _ready() -> void:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	func _unhandled_input(event: InputEvent) -> void:
		if world.is_map_open():
			return
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			rotate_y(-event.relative.x * 0.002)
			get_child(1).rotation.x = clampf(get_child(1).rotation.x - event.relative.y * 0.002, -1.4, 1.4)
		if event.is_action_pressed("pause"):
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if event is InputEventMouseButton:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	func _physics_process(delta: float) -> void:
		var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if world.is_map_open():
			move = Vector2.ZERO
		var speed := 3.0
		if Input.is_action_pressed("sprint"):
			speed = 6.0 * float(get_meta(&"sprint_multiplier", 1.0))
		velocity = basis * Vector3(move.x * speed, velocity.y - 9.81 * delta, move.y * speed)
		move_and_slide()
