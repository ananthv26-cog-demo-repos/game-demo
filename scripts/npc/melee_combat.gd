extends Node
## Instance once in free roam. Player and npc bodies face -Z, with origins at their feet.
## NPCs returning true from begin_fight hand off movement until end_fight or on_defeated.

signal player_health_changed(health: int)
signal npc_health_changed(npc: CharacterBody3D, health: int)

const Feedback := preload("res://scripts/npc/melee_feedback.gd")
const DrawnPose := preload("res://scripts/core/drawn_pose.gd")
const Shot := preload("res://scripts/npc/shot_impact.gd")
const Fall := preload("res://scripts/npc/fall_pose.gd")
const MAX_HEALTH := 100
const STEP_RANGE := 2.5
const STEP_SPEED := 7.5
const STANCE_DISTANCE := 0.68
const REACH := 0.90
const HIT_WIDTH := 0.32
const PLAYER_WINDUP := preload("res://scripts/animation/melee_pose.gd").CONTACT
const TURN_SPEED := PI / PLAYER_WINDUP
const PLAYER_RECOVERY := 0.5
const INPUT_BUFFER := 0.1
const COUNTER_WINDUP := 0.48
const OBSTACLES := 1 | 4 | 8 # World, vehicles and other pedestrians.

class Opponent:
	var actor: CharacterBody3D
	var health := MAX_HEALTH
	var retaliating := false
	var ranged := false
	var cooldown := 0.35
	var windup := 0.0
	var quiet_time := 0.0
	var pose: Tween
	var rest: Transform3D

	func animate(npc: CharacterBody3D, winding_up := false, zone := &"", side := 1.0) -> void:
		var visual := npc.get_node_or_null("Visual") as Node3D
		if not visual:
			return
		if pose and pose.is_valid():
			pose.kill()
			visual.transform = rest
		rest = visual.transform
		pose = visual.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_pause_mode(Tween.TWEEN_PAUSE_STOP)
		if health == 0:
			if zone == &"head":
				pose.tween_property(visual, "rotation:x", 0.24, 0.065).as_relative()
			var yaw := _landing_angle(npc)
			var pivot_time := 0.0 if is_zero_approx(yaw) else 0.16
			if pivot_time > 0:
				pose.tween_property(visual, "rotation:y", yaw, pivot_time)
			pose.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			var landing := Transform3D(Basis(Vector3.RIGHT, PI / 2).rotated(Vector3.UP, yaw), Vector3.UP * 0.17)
			if visual.has_method(&"relax"):
				landing = Fall.landing(npc, visual.height, visual.back_depth, yaw)
			pose.tween_property(visual, "transform", landing, 0.44 - pivot_time)
			if visual.has_method(&"relax"):
				pose.tween_callback(Fall.settle.bind(visual, visual._rig))
		elif winding_up:
			pose.tween_property(visual, "rotation:y", -0.48, 0.28).as_relative()
			pose.tween_property(visual, "rotation:y", 0.48, 0.18).as_relative()
			pose.tween_property(visual, "transform", rest, 0.18)
		elif zone == &"leg":
			pose.tween_property(visual, "position:y", -0.15, 0.10).as_relative()
			pose.parallel().tween_property(visual, "rotation:z", -side * 0.13, 0.10).as_relative()
			pose.tween_property(visual, "transform", rest, 0.34)
		elif zone == &"arm":
			pose.tween_property(visual, "rotation:y", side * 0.46, 0.075).as_relative()
			pose.parallel().tween_property(visual, "rotation:z", side * 0.12, 0.075).as_relative()
			pose.tween_property(visual, "transform", rest, 0.29)
		else:
			pose.tween_property(visual, "rotation:x", 0.22, 0.07).as_relative()
			pose.tween_property(visual, "transform", rest, 0.42 if zone == &"torso" else 0.23)

	# Prefer falling backwards, then pivot toward the nearest clear patch of floor.
	func _landing_angle(npc: CharacterBody3D) -> float:
		var space := npc.get_world_3d().direct_space_state
		var footprint := BoxShape3D.new()
		footprint.size = Vector3(0.72, 1.2, 1.8)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = footprint
		query.exclude = [npc.get_rid()]
		query.collision_mask = OBSTACLES | 2
		# Align the clearance box to the ground so the ramp itself isn't an obstacle.
		var floor_hit := Fall._ground(npc, npc.global_position)
		var normal: Vector3 = floor_hit.get("normal", Vector3.UP)
		for step: int in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6]:
			var angle := step * PI / 6
			var back := npc.global_basis.z.rotated(Vector3.UP, angle).slide(normal).normalized()
			var center := npc.global_position + normal * 0.66 + back * 1.06
			query.transform = Transform3D(Basis(normal.cross(back), normal, back), center)
			if space.intersect_shape(query, 1).is_empty():
				return angle
		return 0.0

var player_health := MAX_HEALTH
var _player: CharacterBody3D
var _spawn: Transform3D
var _opponents: Dictionary[int, Opponent] = {}
var _cooldown := 0.0
var _windup := 0.0
var _step_velocity := Vector3.ZERO
var _swing_pending := false
var _strike_yaw := 0.0
var _target: CharacterBody3D
var _respawn_time := 0.0
var _requested := false
var _feedback := Feedback.new()


func _ready() -> void:
	add_to_group(&"melee_combat")
	add_child(_feedback)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"melee_attack") and is_instance_valid(_player):
		# The follow camera distinguishes a tap from an orbit drag on release.
		if event is InputEventMouseButton and _player.get("camera") != null:
			return
		_request_attack()


func _request_attack() -> void:
	if _on_foot() and not (_player.get("sidearm") and _player.sidearm.aiming):
		_requested = true
		get_viewport().set_input_as_handled()


func _on_foot() -> bool:
	return (is_instance_valid(_player) and _player.is_inside_tree() and player_health > 0
		and _player.is_visible_in_tree() and _player.can_process()
		and _player.controls_enabled and not _player.is_swimming() and _player.can_melee())


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		_disengage()
		_player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
		if not _player:
			return
		if _player.get("camera") != null:
			_player.camera.tapped.connect(_request_attack)
		_spawn = _player.global_transform
		_respawn_time = 0.0
		_set_health(MAX_HEALTH)
	if _respawn_time > 0.0:
		_respawn_time -= delta
		if _respawn_time <= 0.0:
			_player.global_transform = _spawn
			DrawnPose.reset(_player)
			_player.velocity = Vector3.ZERO
			_player.set_controls_enabled(true)
			_set_health(MAX_HEALTH)
		return
	if not _on_foot():
		_disengage()
		return

	if _player.get("sidearm") and _player.sidearm.aiming:
		_requested = false
		_windup = 0.0
	_cooldown = maxf(0.0, _cooldown - delta)
	# Resolve after advancing the clock. Keep one slightly early tap, never a chain.
	if _cooldown > INPUT_BUFFER and not is_equal_approx(_cooldown, INPUT_BUFFER):
		_requested = false
	if _requested and is_zero_approx(_cooldown):
		_requested = false
		_cooldown = PLAYER_RECOVERY
		_target = _select_target(STEP_RANGE)
		var step := _attack_step(_target)
		_windup = maxf(PLAYER_WINDUP, step.length() / STEP_SPEED)
		_step_velocity = step / _windup
		_swing_pending = true
		if _target:
			_player.begin_melee_step(_windup)
	if _windup > 0.0:
		# Start the arm swing only when the remaining approach fits the contact animation.
		if _swing_pending and _windup < PLAYER_WINDUP + delta:
			_swing_pending = false
			_player.punch()
			_feedback.swing(_player)
		if is_instance_valid(_target):
			_player.global_rotation.y = rotate_toward(_player.global_rotation.y, _strike_yaw, TURN_SPEED * delta)
		if not _step_velocity.is_zero_approx():
			var collision := _player.move_and_collide(_step_velocity * minf(delta, _windup))
			if collision and collision.get_angle() <= _player.floor_max_angle:
				_player.move_and_collide(collision.get_remainder().slide(collision.get_normal()))
		_windup -= delta
		if _windup <= 0.0:
			# Recheck the intended opponent. A dodge shouldn't hit a bystander.
			if is_instance_valid(_target) and _eligible(_target) and _connects(_player, _target):
				_player.melee_impact(false)
				_hit_npc(_target)
			_target = null

	for id in _opponents.keys():
		var state := _opponents[id]
		var npc := state.actor
		if not is_instance_valid(npc) or not npc.is_inside_tree() or npc.is_queued_for_deletion():
			_opponents.erase(id)
			continue
		state.quiet_time += delta
		if (state.quiet_time >= 10.0 or not npc.is_visible_in_tree() or not npc.can_process()
				or (not state.ranged and npc.global_position.distance_to(_player.global_position) > 9.0)):
			_end_fight(npc, state)
		elif state.retaliating:
			_counterattack(npc, state, delta)
			if player_health == 0:
				_disengage()
				return


func _attack_step(target: CharacterBody3D) -> Vector3:
	# Commit at windup, not at impact: don't follow a dodging target or step off a ledge.
	if not target:
		return Vector3.ZERO
	var offset := target.global_position - _player.global_position
	offset.y = 0
	# Lead ordinary walking at click time, never track a subsequent dodge.
	var approach := maxf(PLAYER_WINDUP, (offset.length() - STANCE_DISTANCE) / STEP_SPEED)
	offset += (target.velocity.slide(Vector3.UP) * approach).limit_length(0.3)
	_strike_yaw = atan2(-offset.x, -offset.z)
	var step := offset.limit_length(maxf(0.0, offset.length() - STANCE_DISTANCE))
	for fraction in [0.5, 1.0]:
		var landing: Vector3 = _player.global_position + step * fraction
		var floor_ray := PhysicsRayQueryParameters3D.create(
			landing + Vector3.UP * 0.4, landing + Vector3.DOWN * 0.4, 1)
		if _player.get_world_3d().direct_space_state.intersect_ray(floor_ray).is_empty():
			return Vector3.ZERO
	return step


func _eligible(npc: Node) -> bool:
	return (npc is CharacterBody3D and npc.is_inside_tree()
		and npc.is_in_group(&"npc") and npc.can_process() and npc.is_visible_in_tree()
		and not npc.is_queued_for_deletion() and not npc.get_meta(&"melee_defeated", false)
		and npc.has_method(&"begin_fight"))


func _select_target(reach: float) -> CharacterBody3D:
	var target: CharacterBody3D
	var nearest := INF
	for npc in get_tree().get_nodes_in_group(&"npc"):
		if not _eligible(npc):
			continue
		var distance := _player.global_position.distance_squared_to(npc.global_position)
		if distance < nearest and _in_reach(_player, npc, reach, false) and _can_approach(npc):
			target = npc
			nearest = distance
	return target


func _can_approach(npc: CharacterBody3D) -> bool:
	# A stool can block the step even if the fist would pass above it.
	var offset := npc.global_position - _player.global_position
	if offset.length_squared() <= REACH * REACH:
		return true
	var motion := offset.limit_length(offset.length() - REACH)
	var hit := KinematicCollision3D.new()
	return not _player.test_move(_player.global_transform, motion, hit) or hit.get_angle() <= _player.floor_max_angle


func _connects(attacker: CharacterBody3D, target: CharacterBody3D) -> bool:
	var offset := target.global_position - attacker.global_position
	return absf(attacker.global_basis.x.dot(offset)) <= HIT_WIDTH and _in_reach(attacker, target, REACH)


func _in_reach(attacker: CharacterBody3D, target: CharacterBody3D, reach: float, require_facing := true) -> bool:
	var offset := target.global_position - attacker.global_position
	if absf(offset.y) > 0.55 or offset.length_squared() > reach * reach:
		return false
	offset.y = 0
	if offset.is_zero_approx() or (require_facing and -attacker.global_basis.z.dot(offset.normalized()) < 0.65):
		return false
	var chest := Vector3.UP * 1.25
	var ray := PhysicsRayQueryParameters3D.create(attacker.global_position + chest,
		target.global_position + chest, OBSTACLES, [attacker.get_rid(), target.get_rid()])
	return attacker.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func hit_by_shot(npc: CharacterBody3D, point: Vector3, direction: Vector3) -> bool:
	if not _on_foot() or not npc.is_in_group(&"npc") or not npc.has_method(&"shot_reaction") \
			or not npc.can_process() or not npc.is_visible_in_tree() or npc.is_queued_for_deletion() \
			or npc.get_meta(&"melee_defeated", false):
		return false
	var offset := point - npc.global_position
	var zone := Shot.region(offset, direction, npc.get_node("Visual").height)
	var side := 1.0 if direction.cross(Vector3.UP).dot(offset) >= 0 else -1.0
	var effect := Shot.new()
	add_child(effect)
	effect.burst(point, direction, zone, side)
	npc.shot_reaction(zone, side)
	_hit_npc(npc, zone, side)
	return true


func _hit_npc(npc: CharacterBody3D, zone := &"", side := 1.0) -> void:
	var ranged := zone != &""
	var id := npc.get_instance_id()
	if not _opponents.has(id):
		var opponent := Opponent.new()
		opponent.actor = npc
		_opponents[id] = opponent
		opponent.retaliating = not ranged and npc.begin_fight(_player)
		_report(npc, &"fight", &"assault")
	var state := _opponents[id]
	state.quiet_time = 0.0
	if ranged:
		state.ranged = true
		state.windup = 0.0
		state.cooldown = 1.2 if zone == &"arm" else 0.35
		if state.retaliating:
			state.retaliating = false
			npc.end_fight()
		npc.notice(&"gunshot", _player.global_position, _player, npc)
	elif state.ranged:
		state.ranged = false
		state.retaliating = npc.begin_fight(_player)
	state.health = maxi(0, state.health - Shot.DAMAGE.get(zone, 25))
	_feedback.impact(npc)
	if state.health == 0:
		_opponents.erase(id)
		npc.set_meta(&"melee_defeated", true)
		npc.velocity = Vector3.ZERO
		npc.on_defeated()
		_report(npc, &"kill", &"killing")
	state.animate(npc, false, zone, side)
	npc_health_changed.emit(npc, state.health)


func _report(npc: CharacterBody3D, incident: StringName, crime: StringName) -> void:
	get_tree().call_group(&"npc", &"notice", incident, npc.global_position, _player, npc)
	get_tree().call_group(&"wanted", &"report_crime", crime, npc.global_position, false)


func _counterattack(npc: CharacterBody3D, state: Opponent, delta: float) -> void:
	var offset := _player.global_position - npc.global_position
	offset.y = 0
	var speed := 0.0
	state.cooldown -= delta
	if state.windup > 0.0:
		# Commit to the original direction so the player can sidestep.
		state.windup -= delta
		if state.windup <= 0.0:
			if _connects(npc, _player):
				_feedback.impact(_player)
				_player.melee_impact(true)
				_set_health(player_health - 20)
				state.quiet_time = 0.0
			state.cooldown = 0.9
		elif state.windup <= PLAYER_WINDUP and state.windup + delta > PLAYER_WINDUP:
			npc.punch()
			_feedback.swing(npc)
	elif not offset.is_zero_approx():
		npc.look_at(npc.global_position + offset)
		# Close to a solid strike unless a low obstacle blocks the last step.
		var ready := offset.length() <= STANCE_DISTANCE or npc.is_on_wall()
		if ready and state.cooldown <= 0.0 and _in_reach(npc, _player, REACH):
			state.windup = COUNTER_WINDUP
			state.animate(npc, true)
		elif offset.length() > STANCE_DISTANCE:
			speed = 2.4
			if npc.has_method(&"injury_speed"):
				speed *= npc.injury_speed()
	var vertical := 0.0 if npc.is_on_floor() else npc.velocity.y + npc.get_gravity().y * delta
	npc.velocity = offset.normalized() * speed + Vector3.UP * vertical
	npc.move_and_slide()


func _set_health(value: int) -> void:
	player_health = maxi(0, value)
	if player_health == 0:
		_respawn_time = 2.0
		_player.set_controls_enabled(false)
	_feedback.health_changed(player_health)
	player_health_changed.emit(player_health)


func _end_fight(npc: CharacterBody3D, state: Opponent) -> void:
	_opponents.erase(npc.get_instance_id())
	if state.retaliating:
		npc.velocity = Vector3.ZERO
		npc.end_fight()


func _disengage() -> void:
	_target = null
	_requested = false
	_windup = 0.0
	_cooldown = 0.0
	for state in _opponents.values():
		if is_instance_valid(state.actor):
			_end_fight(state.actor, state)
	_opponents.clear()
