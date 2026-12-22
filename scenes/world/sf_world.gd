extends Node3D

signal district_loaded(id: String, district: Node3D)
signal district_unloading(id: String, district: Node3D)

const CityData := preload("res://scenes/world/city_data.gd")
const CityClock := preload("res://scenes/world/city_clock.gd")
const Presets := preload("res://scripts/core/environment_presets.gd")
const Sidewalks := preload("res://scenes/props/sidewalks.gd")
const LOAD_RADIUS := 640.0
const RELEASE_RADIUS := 900.0

@export var target: Node3D
@export var focus := Vector2.ZERO
var data := CityData.new()
var waypoint := Vector2.INF
var _active: Dictionary[String, Node3D] = {}
var _loading: Dictionary[String, String] = {}
@onready var clock: CityClock = $Clock
@onready var _lighting := get_node_or_null("../Environment") as WorldEnvironment
@onready var _sun := get_node_or_null("../Sun") as DirectionalLight3D
var _twilight: Environment
var _light_weights := Vector3.INF
var _grass := preload("grass_steps.gd").new()
var _tracks := preload("grass_tracks.gd").new()


func _ready() -> void:
	if _lighting and _sun and _lighting.environment == preload("res://scenes/world/sf_cyberpunk_environment.tres"):
		if not _lighting.has_meta(&"tuning_sun"):
			_lighting.set_meta(&"tuning_sun", _sun)
		var exposure := _lighting.environment.tonemap_exposure
		Presets.apply(_lighting, &"sf_midnight_neon", _sun)
		_twilight = _lighting.environment
		_twilight.tonemap_exposure = exposure
		clock.minute_changed.connect(_update_lighting)
		_update_lighting(clock.weekday, clock.minute)
	var sidewalks := Sidewalks.new()
	sidewalks.name = "Sidewalks"
	add_child(sidewalks)
	_process(0.0)
	var pedestrians := preload("res://scripts/npc/foot_traffic.gd").new()
	pedestrians.name = "FootTraffic"
	add_child(pedestrians)
	var helicopter := preload("res://scripts/core/traffic/helicopter.gd").new()
	helicopter.name = "Helicopter"
	add_child(helicopter)
	if not data.osm:
		add_child(load("res://scripts/core/traffic/street_stream.gd").new(self))
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus":
		# Keep the resolve with the city across camera swaps, independent of lighting presets.
		var motion := WorldEnvironment.new()
		motion.name = "MotionHistory"
		motion.compositor = Compositor.new()
		motion.compositor.compositor_effects = [preload("motion_history.gd").new()]
		add_child(motion)
	# Free roam supplies its own crowd. Standalone worlds also need one across district changes.
	var crowd := preload("res://scripts/npc/crowd.gd")
	for node in get_tree().root.find_children("*", "Node3D", true, false):
		if node.get_script() == crowd:
			return
	var service := crowd.new()
	service.street_enabled = false
	add_child(service)


func _update_lighting(_day: int, _minute: int) -> void:
	# An explicit preset from the scene or tuning lab takes ownership.
	if not is_instance_valid(_lighting) or not is_instance_valid(_sun) or _lighting.environment != _twilight:
		clock.minute_changed.disconnect(_update_lighting)
		_twilight = null
		return
	var weights := Vector3(clock.night_fraction(), clock.daylight_fraction(), clock.sunset_fraction())
	if weights != _light_weights:
		_light_weights = weights
		Presets.twilight(_twilight, _sun, weights.x, weights.y, weights.z)


func _exit_tree() -> void:
	_grass.clear()
	_tracks.clear()


func _process(delta: float) -> void:
	var player := target if is_instance_valid(target) else get_tree().get_first_node_in_group(&"player") as Node3D
	_grass.advance(player, delta)
	var vehicle: Node3D
	if is_instance_valid(player):
		vehicle = player.get_meta(&"active_vehicle") as Node3D if player.has_meta(&"active_vehicle") else null
		var pos := vehicle.global_position if is_instance_valid(vehicle) else player.global_position
		focus = Vector2(pos.x, pos.z)
	_tracks.advance(get_tree(), focus, delta)
	$Birds.observer = vehicle if is_instance_valid(vehicle) else player
	$Birds.in_vehicle = is_instance_valid(vehicle)
	$Terrain.stream(data, focus)
	for district in data.districts:
		_stream_district(district.id, CityData.distance_to(focus, district.boundary))


func _stream_district(id: String, distance: float) -> void:
	if _active.has(id):
		if distance > RELEASE_RADIUS:
			district_unloading.emit(id, _active[id])
			_active[id].queue_free()
			_active.erase(id)
		return
	if not _loading.has(id):
		if distance > LOAD_RADIUS:
			return
		var path := "res://scenes/world/districts/%s/%s.tscn" % [id, id]
		if ResourceLoader.load_threaded_request(path, "PackedScene") != OK:
			push_error("Unable to stream " + id)
			return
		_loading[id] = path
	var status := ResourceLoader.load_threaded_get_status(_loading[id])
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var packed := ResourceLoader.load_threaded_get(_loading[id]) as PackedScene
	_loading.erase(id)
	if packed != null and distance <= RELEASE_RADIUS:
		var district := packed.instantiate() as Node3D
		_active[id] = district
		$Districts.add_child(district)
		district_loaded.emit(id, district)


func ground_height(xz: Vector2) -> float:
	return data.height_at(xz)


func roads_in(area: Rect2) -> Array[PackedVector2Array]:
	return data.roads_in(area)


func points_of_interest() -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	for d in data.districts:
		points.append({"name": d.landmark, "position": d.position})
	points.append({"name": "Transamerica Pyramid", "position": Vector2(-706.093, -72.454)})
	points.append({"name": "Salesforce Tower", "position": Vector2(-186.181, 521.701)})
	points.append({"name": "Pacific Heights · Bay Walk", "position": CityData.BAY_WALK})
	if clock.market_open():
		points.append({"name": "Farmers Market", "position": CityData.MARKET})
	return points


func district_name_at(xz: Vector2) -> String:
	if xz.distance_squared_to(CityData.BAY_WALK) < 140.0 * 140.0:
		return "Pacific Heights"
	return data.district_at(xz).get("name", "San Francisco Bay")


func is_map_open() -> bool:
	return $DistrictMap.visible
