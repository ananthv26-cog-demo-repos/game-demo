extends Node3D
## Playable Broadway entry point. Keep the shared city spawn unchanged.

func _ready() -> void:
	var night := "--night" in OS.get_cmdline_user_args()
	$SFWorld.clock.set_time(4, 21 * 60 if night else 18 * 60)
	EnvironmentPresets.apply($Environment, &"sf_midnight_neon" if night else &"sf_golden_optimism", $Sun)
	var env: Environment = $Environment.environment
	env.volumetric_fog_density = 0.004 if night else 0.001
	env.fog_enabled = true
	env.fog_density = 0.00065 if night else 0.00028
	env.fog_light_color = Color("182238" if night else "adc9df")
	env.fog_sky_affect = 0.34
	if not night:
		$Sun.rotation = Vector3(-0.57, -0.59, 0)
		$Sun.light_energy = 2.9
		env.sky.sky_material.sky_horizon_color = Color("c3dfed")
		env.sky.sky_material.ground_horizon_color = Color("7b94ac")
	$Player.camera.pitch = -3.0
	$SFWorld/DistrictMap.visibility_changed.connect(_map_changed)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _map_changed() -> void:
	var opened: bool = $SFWorld.is_map_open()
	$SFWorld/DistrictMap.process_mode = PROCESS_MODE_ALWAYS if opened else PROCESS_MODE_INHERIT
	get_tree().paused = opened


func _exit_tree() -> void:
	if $SFWorld.is_map_open():
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and not $SFWorld.is_map_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
