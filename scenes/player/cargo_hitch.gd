extends RefCounted

const Drone := preload("res://scripts/core/traffic/cargo_drone.gd")
var ride: Drone
var hint := ""
var latched := false
var approaching := false


func release() -> void:
	ride = null
	latched = false
	approaching = false
	hint = ""


func step(body: CharacterBody3D, delta: float, available: bool) -> bool:
	hint = ""
	approaching = false
	var grab := Input.is_action_just_pressed(&"cargo_grab")
	if is_instance_valid(ride):
		if grab or Input.is_action_just_pressed(&"jump"):
			body.velocity = ride.velocity.limit_length(6)
			body.velocity.y = -1.0
			release()
			return true
	elif available:
		latched = false
		for drone: Drone in body.get_tree().get_nodes_in_group(&"cargo_drone"):
			var gap := drone.global_position - body.global_position
			if gap.y > 0 and gap.y < 4.5 and gap.length_squared() < 64:
				approaching = true
			if gap.y > 0.25 and gap.y < 3.6 and gap.length() < 5.5 and not body.test_move(body.global_transform, gap):
				hint = "[ G ]    Catch cargo drone"
				if grab:
					ride = drone
				break
			if body.global_position.distance_to(drone.pickup) < 7:
				var eta := fposmod(2 * drone.LEG - drone.time, drone.LEG * drone.stops.size())
				hint = "Cargo pickup    /    %d s" % ceili(eta)
	if not is_instance_valid(ride):
		return false

	var target := ride.global_position - body.global_position
	var pull := target if latched else target.limit_length(13 * delta)
	if body.move_and_collide(pull):
		release()
		body.velocity = Vector3.ZERO
		return false
	if not latched and target.is_equal_approx(pull):
		latched = true
		body.rig.latch()
		ride.draw_attention()
	body.rotation.y = rotate_toward(body.rotation.y, ride.global_rotation.y, delta * 9)
	body.velocity = ride.velocity
	body.rig.hang(delta, ride.velocity.length())
	body.camera.track(delta, 7.5, false, false)
	hint = "[ SPACE ]    Drop onto roof" if ride.over_roof() else "[ SPACE ]    Let go"
	return true
