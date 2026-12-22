extends Node3D
## Local entry point for inspecting the district without changing the game's spawn.

const Presets := preload("res://scripts/core/environment_presets.gd")
const Streets := preload("streets.gd")
const Blocks := preload("blocks.gd")
const PLAYER := preload("res://scenes/player/player.tscn")
const CAR := preload("res://scenes/vehicles/hover_car.tscn")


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
	var court := "--court" in args
	if court:
		start = Streets.TOP + Streets.EAST * 143 - Streets.HYDE * 34.5
	$SFWorld.focus = start
	# Wait for the layer-1 collision before releasing the player.
	while not $SFWorld/Districts.has_node("north_beach_russian_hill/Neighborhood"):
		await get_tree().process_frame
	await get_tree().physics_frame
	if not square and not court:
		var car := CAR.instantiate() as RigidBody3D
		var grade := roads.at(start + Streets.EAST * 2) - roads.at(start - Streets.EAST * 2)
		car.transform = Transform3D(Basis.looking_at(grade), roads.at(start, 0.06))
		car.set("owned", true)
		add_child(car)
	var player := PLAYER.instantiate() as CharacterBody3D
	player.position = roads.at(start - Streets.HYDE * 1.83, 0.2)
	player.rotation.y = 0.164 - (PI if square else PI / 2)
	if court:
		player.position = roads.at(start, 0.2)
		player.rotation.y = PI / 2 - Streets.EAST.angle()
	add_child(player)
	add_child(preload("res://scripts/npc/melee_combat.gd").new())
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var map := $SFWorld/DistrictMap as CanvasLayer
	# Only the open atlas may process while paused, never over a shop or wardrobe.
	map.visibility_changed.connect(func():
		map.process_mode = Node.PROCESS_MODE_ALWAYS if map.visible else Node.PROCESS_MODE_INHERIT
		get_tree().paused = map.visible
	)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	if $SFWorld.is_map_open():
		get_tree().paused = false
