extends Node3D
## Direct start on the streamed block, not a second copy of the storefront.
const PRESETS := preload("res://scripts/core/environment_presets.gd")
const PRESS := "SFWorld/Districts/soma_mission/Sixteenth/PrintShop"


func _ready() -> void:
	var night := "--night" in OS.get_cmdline_user_args()
	PRESETS.apply($Environment, &"sf_midnight_neon" if night else &"sf_golden_optimism", $Sun)
	$Environment.environment.volumetric_fog_density = 0.005 if night else 0.001
	$SFWorld/Clock.set_time(4,1330 if night else 980)
	$SFWorld/DistrictMap.visibility_changed.connect(_map_changed)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	var press := get_node_or_null(PRESS) as Node3D
	if not press:
		return
	set_process(false)
	var player := preload("res://scenes/player/player.tscn").instantiate()
	player.transform = press.global_transform.translated_local(Vector3(0,0.2,2.7))
	add_child(player)
	var car := preload("res://scenes/vehicles/hover_car.tscn").instantiate()
	car.name = "EV"
	car.owned = true
	car.transform = press.global_transform.translated_local(Vector3(0,0,7.6)).rotated_local(Vector3.UP,-PI/2)
	car.position.y = $SFWorld.ground_height(Vector2(car.position.x,car.position.z))+0.03
	add_child(car)


func _map_changed() -> void:
	var opened: bool = $SFWorld.is_map_open()
	$SFWorld/DistrictMap.process_mode = PROCESS_MODE_ALWAYS if opened else PROCESS_MODE_INHERIT
	get_tree().paused = opened


func _exit_tree() -> void:
	if $SFWorld.is_map_open():
		get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
