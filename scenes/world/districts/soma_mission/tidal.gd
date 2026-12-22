extends "site.gd"

const CROSSING := 4.55
const PERIOD := 24.0
var _drone: Node3D
var _rotors: AudioStreamPlayer3D
var _warning: OmniLight3D
var _elapsed := 0.0
var _struck := false
var _warned := false


func _ready() -> void:
	position.y += 0.39
	venue("office",-6)
	venue("lobby",6)
	sidewalk(-18,18,1.9)
	for side in [-1,1]:
		var height := 39 if side > 0 else 28
		building(9*side,0,18,17,4,height,Color(0.17,0.48,0.54,1))
		trim.solid(STONE,Vector3(14.5*side,1,-4.5),Vector3(7,6,9),"596575")
		trim.solid(STONE,Vector3(9*side,1,-13),Vector3(18,6,8),"677684")
		for x in [1,5,11,16,18]:
			trim.part(STEEL,Vector3(x*side,height/2,0.2),Vector3(0.26,height,0.55),INK)
		for y in range(4,height,7):
			trim.part(STEEL,Vector3(9*side,y,0.36),Vector3(18,0.36,1.2),INK)
			trim.part(LIGHT,Vector3(9*side,y,1),Vector3(18,0.054,0.04),"6ef8e6")
		prop("coastal_pocket_planter",Vector3(13.5*side,-0.19,0.94),1.1)
		prop("coastal_wayfinder_lamp",ground(16*side,1.8),2.1)
		lamp(Vector3(8*side,4,3),"47d7ee",10,5)
	trim.solid(STONE,Vector3(0,1,-4.5),Vector3(2,6,9),"668488")
	building(-7,-17,22,19,3.68,48,Color(0.22,0.52,0.68,1))
	trim.solid(STONE,Vector3(-5.5,1.4,-26.5),Vector3(19,4.8,19),"677684")
	_shop_windows()
	prop("curbside_bike_dock",ground(-21,-8),1.4,PI/2)
	prop("coastal_transit_shelter",ground(-22,-16),1.85,-PI/2)
	add_child(preload("shortwave.gd").new())
	poster("office",Vector3(0,7.2,0.84),12,4,1.25)
	person(["Tia","engineer","bold",3,"The night shift flies low. Watch for red flashes.","Stick to the plaza."],Vector3(-8,0,1),Vector3(18,0,0))
	person(["Ray","commuter","wary",0,"They built those fins to catch the fog.","Nice night, huh?"],ground(-20,-2))
	# The lane bends across the curb line beyond x=150.
	for x in [-24,35,100,147]:
		var base := ground(x,7.9)
		trim.solid(STEEL,base+Vector3.UP*1.65,Vector3(0.092,3.3,0.092),INK)
		poster("danger",base+Vector3(0,2.78,-0.06),2.74,0.91,0.76,Vector3(0,PI,0))
		poster("danger",base+Vector3(0,2.78,0.06),2.74,0.91,0.76)
	_warning = lamp(Vector3.ZERO,"ff2210",12,12)
	_drone = preload("res://assets/models/drones/police_searchlight_drone.glb").instantiate()
	_drone.scale *= 1.23
	add_child(_drone)
	_rotors = speaker(_drone,preload("res://assets/audio/low_flyby.wav"),Vector3.ZERO,68)
	_rotors.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	trim.finish()
	city.clock.minute_changed.connect(_schedule)
	_schedule(city.clock.weekday, city.clock.minute)


func _shop_windows() -> void:
	# Set the repair shop into the first three metres of the office podium.
	var sutro := preload("res://assets/models/props/sutro_radio.glb").instantiate()
	sutro.position = Vector3(-18,-0.15,-26.5)
	sutro.rotation.y = -PI/2
	add_child(sutro)
	trim.block(Vector3(-16.55,1.65,-26.5),Vector3(3.1,4,19))
	for z in [-34.1,-30.25,-26.32,-22.43,-18.78]:
		lamp(Vector3(-16.7,2.39,z),"ffb677",3.9,2.7)

	# Align the optician's glazed display with the surveyed, skewed shopfront.
	var luz := preload("res://assets/models/props/luz_optica.glb").instantiate()
	luz.position = Vector3(-18.095,0.517,-112.415)
	luz.rotation.y = -PI/2 + 0.0548
	add_child(luz)
	trim.block(luz.transform * Vector3(0,1,0.28),Vector3(5.9,3.1,0.66),luz.rotation)
	for x in [-1.9,1.9]:
		lamp(luz.transform * Vector3(x,1.24,0.48),"ffe6b4",2.7,0.94)


func _schedule(_day: int, _minute: int) -> void:
	var active: bool = city.clock.risk_at(Vector2(global_position.x,global_position.z)) >= 0.6
	if active != is_physics_processing() or not active:
		_elapsed = 0
		_struck = false
		_warned = false
	_drone.visible = active
	_warning.visible = active
	_rotors.stream_paused = not active
	set_physics_process(active)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= PERIOD:
		_elapsed -= PERIOD
		_struck = false
		_warned = false
	var outbound := _elapsed < PERIOD*0.5
	var x := -33.0+201.0*(1.0-cos(TAU*_elapsed/PERIOD))*0.5
	var ground_pos := ground(x,CROSSING)
	var clearance := 1.26+11.0*smoothstep(0.75,1,absf(cos(TAU*_elapsed/PERIOD)))
	_drone.position = ground_pos + Vector3.UP*(clearance if outbound else 14)
	_drone.rotation.y = -PI/2 if outbound else PI/2
	_warning.position = ground_pos + Vector3(6,1.35,0)
	_warning.light_energy = (9+5*sin(14*_elapsed)) if outbound else 0
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not player or not outbound or not player.is_visible_in_tree() or player.get("controls_enabled") == false:
		return
	var offset := to_local(player.global_position)-ground_pos
	if not _warned and offset.length()<14 and clearance<5:
		_warned = true
		get_tree().call_group("npc","notice",&"near_miss",_drone.global_position,null)
	if not _struck and clearance<2.25 and absf(offset.x)<1.5 and absf(offset.z)<1.6 and absf(offset.y)<1.4:
		_struck = true
		player.velocity += global_basis * Vector3(5,3,6 if offset.z>=0 else -6)
