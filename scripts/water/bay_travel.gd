extends Node3D

const Launch := preload("res://scripts/water/launch.gd")
const Landing := preload("res://scripts/water/landing.gd")
const DrawnPose := preload("res://scripts/core/drawn_pose.gd")

var active: Launch
var rider: CharacterBody3D
var previous_camera: Camera3D
var saved_layer: int
var saved_mask: int
var toggle_pending := false
var hud := true
@onready var panel := $Navigation/Panel
@onready var hint := $Navigation/Panel/Hint
@onready var docks: Array[Landing] = [$FerryBuilding, $RinconPark]
@onready var boats: Array[Launch] = [$Sundog, $Pelican]


func _ready() -> void:
	for boat in boats:
		var marker := Label3D.new()
		marker.name = "Locator"
		marker.text = "%s   /   LAUNCH" % boat.name.to_upper()
		marker.position.y = 2.5
		marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		marker.fixed_size = true
		marker.font_size = 38
		marker.pixel_size = 0.001
		marker.modulate = Color("#82eeff")
		marker.visibility_range_end = 160
		boat.add_child(marker)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_hud"):
		hud = not hud
	if event.is_action_pressed("enter_exit_vehicle") and (active or _nearby()):
		toggle_pending = true
		get_viewport().set_input_as_handled()


func _nearby() -> Launch:
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not player or player.has_meta("active_vehicle") or not player.is_visible_in_tree():
		return null
	if not player.get("controls_enabled"):
		return null
	var closest: Launch
	var distance := 4.7
	for boat in boats:
		var gap := boat.global_position.distance_to(player.global_position)
		if gap < distance and absf(player.global_position.y - boat.global_position.y) < 2:
			closest = boat
			distance = gap
	return closest


func _physics_process(delta: float) -> void:
	var toggle := toggle_pending
	toggle_pending = false
	panel.visible = false
	if active and not is_instance_valid(rider):
		active.speed = 0
		active = null
	for boat in boats:
		boat.get_node("Locator").visible = hud and not active
	if not active:
		var boat := _nearby()
		if not boat:
			return
		if not toggle:
			panel.visible = hud
			hint.text = "F   Board %s   /   Electric launch" % boat.name
			return
		_board(boat)
		toggle = false
	active.pilot(delta)
	rider.global_position = active.global_position + Vector3.UP * 0.8
	var exit := _landing()
	if toggle and exit.is_finite():
		_leave(exit)
		return
	panel.visible = hud
	var action := "Space   Brake"
	if exit.is_finite():
		action = "F   Dock" if exit.y > active.global_position.y else "F   Swim"
	elif absf(active.speed) < 1:
		action = "Return alongside a dock"
	hint.text = "%s    /    %02d kn    /    %s    /    %s\nW S   Throttle     A D   Steer     Shift   Boost     %s" % [
		active.name, absf(active.speed) * 1.944, _bearing(docks[0]), _bearing(docks[1]), action]


func _process(_delta: float) -> void:
	if not is_instance_valid(active):
		return
	var pose := active.get_global_transform_interpolated()
	var rear := Input.is_action_pressed("camera_look_back")
	$Chase.look_at_from_position(pose * Vector3(0, 4.2, -10 if rear else 10),
		pose * Vector3(0, 0.4, 3 if rear else -3))


func _bearing(target: Landing) -> String:
	var bearing := active.to_local(target.global_position)
	var direction := "ahead" if bearing.z < 0 else "behind"
	if absf(bearing.x) > absf(bearing.z) * 0.3:
		direction = "left" if bearing.x < 0 else "right"
	return "%s   %d m %s" % [target.name.to_snake_case().capitalize(), bearing.length(), direction]


func _board(boat: Launch) -> void:
	active = boat
	rider = get_tree().get_first_node_in_group("player")
	previous_camera = get_viewport().get_camera_3d()
	saved_layer = rider.collision_layer
	saved_mask = rider.collision_mask
	rider.set_meta("active_vehicle", boat)
	rider.set_controls_enabled(false)
	rider.hide()
	rider.velocity = Vector3.ZERO
	rider.collision_layer = 0
	rider.collision_mask = 0
	_process(0.0)
	$Chase.make_current()


func _landing() -> Vector3:
	if absf(active.speed) > 1.0:
		return Vector3.INF
	for dock in docks:
		var local := dock.to_local(active.global_position)
		if absf(local.x) <= 5.5 and absf(local.z) < Landing.HALF_LENGTH:
			var z := clampf(local.z, -Landing.WALK_LIMIT, Landing.WALK_LIMIT)
			var feet := dock.to_global(Vector3(1.3, 0.08, z))
			if _clear(feet):
				return feet
	if rider.has_method("is_swimming"):
		for side in [1, -1]:
			var feet := active.to_global(Vector3(side * 2.2, -1.0, 0))
			var query := PhysicsPointQueryParameters3D.new()
			query.position = feet
			query.collide_with_areas = true
			query.collide_with_bodies = false
			for hit in get_world_3d().direct_space_state.intersect_point(query):
				if hit.collider.is_in_group("swimmable") and _clear(feet):
					return feet
	return Vector3.INF


func _clear(feet: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = CapsuleShape3D.new()
	query.shape.radius = 0.46
	query.shape.height = 2
	query.transform.origin = feet + Vector3.UP
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _leave(feet: Vector3) -> void:
	if feet.y < active.global_position.y and is_instance_valid(previous_camera) \
			and previous_camera.has_method("follow_from_launch"):
		previous_camera.follow_from_launch($Chase, active.global_rotation.y)
	active.speed = 0
	active.helm = 0
	active = null
	rider.global_position = feet
	rider.collision_layer = saved_layer
	rider.collision_mask = saved_mask
	rider.remove_meta("active_vehicle")
	rider.show()
	DrawnPose.reset(rider)
	rider.set_controls_enabled(true)
	if is_instance_valid(previous_camera):
		previous_camera.make_current()
	rider = null
