extends Control

const DARK := Color("#071324e6")
const WHITE := Color("#f2faff")
const RED := Color("#ff766d")
const Minimap := preload("res://scenes/ui/minimap.gd")

@onready var map: Minimap = $Minimap

var enabled := true
var health := -1
var mph := -1
var driving_hint := ""
var district := ""
var level := 0
var status := ""
var objective := ""
var cargo_hint := ""
var car_marker := Vector3.INF
var holstered_ammo := -1


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hud"):
		enabled = not enabled


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var world := get_tree().get_first_node_in_group(&"sf_world")
	visible = enabled and player != null and not (world and world.is_map_open())
	if not visible:
		return
	var vehicle := player.get_meta(&"active_vehicle") as Node3D if player.has_meta(&"active_vehicle") else null
	var riding := is_instance_valid(vehicle) and vehicle.is_inside_tree()
	cargo_hint = player.cargo.hint if "cargo" in player and not riding else ""
	holstered_ammo = -1
	if not riding and "sidearm" in player and not player.sidearm.aiming and player.sidearm.is_available():
		holstered_ammo = player.sidearm.ammo
	mph = roundi(vehicle.linear_velocity.length() * 2.236936) if riding and vehicle is RigidBody3D else -1
	driving_hint = vehicle.driving_hint() if riding and vehicle.has_method("driving_hint") else ""
	map.track(world, vehicle if riding else player, riding, delta)
	var cars := world.get_node_or_null("StreetCars") if world and not riding else null
	car_marker = cars.marker if cars else Vector3.INF
	map.car = Vector2(car_marker.x, car_marker.z)
	district = world.district_name_at(map.origin) if world else ""
	var combat := get_tree().get_first_node_in_group(&"melee_combat")
	health = clampi(combat.player_health, 0, 100) if combat else -1
	var wanted := get_tree().get_first_node_in_group(&"wanted")
	level = wanted.level if wanted else 0
	status = wanted.status_text() if wanted else ""
	var mission := get_tree().get_first_node_in_group(&"mission")
	objective = mission.objective_text() if mission else ""
	var target: Vector3 = mission.target_position() if mission else Vector3.INF
	map.goal = Vector2(target.x, target.z) if target.is_finite() else Vector2.INF
	queue_redraw()


func _text(at: Vector2, value: String, height: int, tint: Color, width: float, style := "LocationTitle") -> void:
	var font := get_theme_font("font", style)
	draw_string_outline(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, width, height, 5, DARK)
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, width, height, tint)


func _distance(point: Vector2) -> String:
	return _format_distance(map.origin.distance_to(point))


func _format_distance(distance: float) -> String:
	return "%.1f km" % (distance / 1000.0) if distance >= 1000.0 else "%d m" % roundi(distance)


func _guidance_panel() -> Rect2:
	return Rect2(328, size.y - 209, 322, 80)


func _guidance() -> void:
	var panel := _guidance_panel()
	var at := panel.position
	var route := map.route
	var title := map.activity
	var cue := "Return to street"
	var arrow := Vector2.ZERO
	if route and route.destination.is_finite():
		if route.arrived:
			cue = "Arrived"
		elif route.remaining < INF:
			title += "   /   " + ("Rerouted" if route.rerouted > 0 else _format_distance(route.remaining))
			var driving := route.driving
			arrow = route.course.rotated(-map.heading if driving else -map.view_angle)
			cue = "Continue"
			if route.final_leg:
				cue = "Stop & exit  ·  F" if driving else "Walk to pin"
			elif route.curb == Minimap.StreetRoute.Curb.BRAKE:
				cue = "Stop at curb"
			elif route.curb == Minimap.StreetRoute.Curb.OCCUPIED:
				cue = "Curb occupied"
			elif route.curb == Minimap.StreetRoute.Curb.ALIGN:
				cue = "Align with curb"
			elif route.curb == Minimap.StreetRoute.Curb.EASE_LEFT:
				cue = "Ease left"
			elif route.curb == Minimap.StreetRoute.Curb.PULL_OVER:
				cue = "Pull over right"
			elif arrow.y > 0.65:
				cue = "Turn around"
			elif route.keep_right:
				cue = "Keep right"
			elif absf(arrow.x) > 0.75:
				cue = "Right now" if arrow.x > 0 else "Left now"
			elif route.turn != 0:
				var right := route.turn > 0
				cue = "Right" if right else "Left"
				cue += " now" if route.turn_distance <= (7 if driving else 4) else " in " + _format_distance(route.turn_distance)
				if route.turn_distance < (95 if driving else 32):
					arrow = Vector2.RIGHT if right else Vector2.LEFT
			elif driving:
				cue = "Stop in " + _format_distance(route.remaining)
	var accent := Minimap.ICE if route and route.arrived else Minimap.PIN
	draw_rect(panel, DARK)
	draw_rect(Rect2(at, Vector2(4, 80)), accent)
	var offset := 18 if arrow.is_zero_approx() else 70
	_text(at + Vector2(offset, 29), title, 18, accent, 312 - offset)
	_text(at + Vector2(offset, 61), cue, 26, WHITE, 312 - offset)
	if not arrow.is_zero_approx():
		var center := at + Vector2(37, 40)
		var tip := center + arrow * 16
		draw_line(center - arrow * 17, tip, accent, 5, true)
		var wing := arrow.orthogonal() * 13
		draw_polyline([center - wing, tip, center + wing], accent, 5, true)


func _locator_position(target: Vector2, edge: Rect2) -> Vector2:
	var point := target.clamp(edge.position, edge.end)
	# Leave room for the distance label and arrow above the map.
	var reserved := map.get_rect().grow(70.0)
	if not map.activity.is_empty() and _guidance_panel().grow(70.0).has_point(point):
		point.y = _guidance_panel().position.y - 70.0
	if reserved.has_point(point):
		point.y = reserved.position.y
	return point


func _draw_locator() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not car_marker.is_finite() or map.origin.distance_to(map.car) < 2.5:
		return
	var target := car_marker + Vector3.UP * 2.2
	var local := camera.to_local(target)
	var edge := Rect2(Vector2(90, 125), size - Vector2(180, 275))
	var point := camera.unproject_position(target) if local.z < -0.1 else Vector2.INF
	var arrow := Vector2.DOWN
	if not point.is_finite():
		var side := 1 if local.x >= 0 else -1
		point = Vector2(edge.end.x if side > 0 else edge.position.x, size.y * 0.48)
		arrow = Vector2.RIGHT * side
	else:
		var clamped := _locator_position(point, edge)
		if clamped != point:
			arrow = clamped.direction_to(point)
		point = clamped
	draw_rect(Rect2(point - Vector2(53, 19), Vector2(106, 38)), DARK)
	Minimap.draw_car(self, point - Vector2(33, 0))
	_text(point + Vector2(-13, 7), _distance(map.car), 20, WHITE, 66)
	var tip := point + arrow * (32 + 34 * absf(arrow.x))
	var wing := arrow.orthogonal() * 7
	draw_colored_polygon([tip, tip - arrow * 10 + wing, tip - arrow * 10 - wing], Minimap.CAR)


func _draw() -> void:
	_draw_locator()
	if not cargo_hint.is_empty():
		var font := get_theme_font("font", "LocationTitle")
		var width := font.get_string_size(cargo_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var origin := Vector2((size.x - width) * 0.5, size.y * 0.77)
		draw_rect(Rect2(origin - Vector2(20, 34), Vector2(width + 40, 50)), DARK)
		draw_rect(Rect2(origin - Vector2(20, 34), Vector2(4, 50)), Minimap.ICE)
		_text(origin, cargo_hint, 24, Minimap.ICE, width + 2)
	var at := Vector2(59, size.y - 56)
	_text(at, district, 24, WHITE, 520)
	if health >= 0:
		var color := Minimap.ICE if health > 25 else RED
		var cross := at + Vector2(7, 21)
		draw_circle(cross, 11, DARK)
		draw_line(cross - Vector2(0, 6), cross + Vector2(0, 6), color, 4)
		draw_line(cross - Vector2(6, 0), cross + Vector2(6, 0), color, 4)
		var bar := Rect2(at + Vector2(25, 17), Vector2(198, 8))
		draw_rect(bar.grow(3), DARK)
		bar.size.x *= health / 100.0
		draw_rect(bar, color)
	if mph >= 0:
		if not driving_hint.is_empty():
			var font := get_theme_font("font", "LocationTitle")
			var width := font.get_string_size(driving_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
			var origin := size - Vector2(width + 56, 145)
			draw_rect(Rect2(origin - Vector2(16, 32), Vector2(width + 32, 46)), DARK)
			_text(origin, driving_hint, 26, Minimap.ICE, width + 2)
		_text(size - Vector2(263, 55), "%03d" % mph, 78, WHITE, 160)
		_text(size - Vector2(98, 56), "MPH", 18, Minimap.ICE, 80, "LocationCaption")
	elif holstered_ammo >= 0:
		var panel := Rect2(size - Vector2(428, 133), Vector2(390, 89))
		draw_rect(panel, DARK)
		draw_rect(Rect2(panel.position, Vector2(4, panel.size.y)), Minimap.ICE)
		_text(panel.position + Vector2(22, 35), "ARC-12", 26, Minimap.ICE, 150)
		var rounds := "01 ROUND" if holstered_ammo == 1 else "%02d ROUNDS" % holstered_ammo
		_text(panel.position + Vector2(223, 33), rounds, 17, WHITE, 150, "LocationCaption")
		_text(panel.position + Vector2(22, 69), "Hold right-click to draw & aim", 21, WHITE, 355)
	if not map.activity.is_empty():
		_guidance()
	elif map.waypoint.is_finite():
		_text(at + Vector2(275, -119), "PIN", 16, Minimap.PIN, 120, "LocationCaption")
		_text(at + Vector2(275, -91), _distance(map.waypoint), 24, WHITE, 160)
	if level > 0 or not status.is_empty():
		var pos := Vector2(size.x - 433, 48)
		for i in 3:
			draw_rect(Rect2(pos + Vector2(i * 26, 0), Vector2(22, 16)), RED if i < level else DARK)
		_text(pos + Vector2(88, 16), status, 22, WHITE, 335)
	if not objective.is_empty():
		var font := get_theme_font("font", "Label")
		var extent := font.get_multiline_string_size(objective, HORIZONTAL_ALIGNMENT_LEFT, 410, 22)
		draw_rect(Rect2(42, 39, 451, extent.y + 61), DARK)
		draw_rect(Rect2(42, 39, 4, extent.y + 61), Minimap.MISSION)
		_text(Vector2(63, 70), "OBJECTIVE", 16, Minimap.MISSION, 220, "LocationCaption")
		if map.goal.is_finite():
			_text(Vector2(364, 70), _distance(map.goal), 18, WHITE, 120)
		draw_multiline_string(font, Vector2(63, 101), objective, HORIZONTAL_ALIGNMENT_LEFT, 410, 22, -1, WHITE)
