extends CharacterBody3D

const Pose := preload("res://scripts/npc/local_pose.gd")
const Dog := preload("res://scripts/npc/dog.gd")
const Voice := preload("res://scripts/npc/voice.gd")
const CityDialogue := preload("res://scripts/npc/city_dialogue.gd")
const HEARING := {&"theft": 4.0, &"vehicle_theft": 14.0, &"near_miss": 6.0,
	&"gunshot": 30.0,
	&"fight": 10.0, &"assault": 10.0, &"kill": 16.0, &"killing": 16.0}

enum State { ROUTINE, TALK, LISTEN, WARN, FLEE, RECOVER, FIGHT, DOWN, SOCIAL }

var role: String
var temperament: String
var home: Vector3
var destination: Vector3
var state := State.ROUTINE
var memory := {}
var conversation: Callable
var voice: Voice
var panel: PanelContainer
var subtitle: Label
var _visual := Pose.new()
var _caption := Label3D.new()
var _lines: Array
var _facing: float
var _heading: float
var _focus := false
var _returning := false
var _pause := 0.0
var _walk_speed := 0.0
var _passing := preload("res://scripts/npc/passing.gd").new()
var _until := 0.0
var _source: Vector3
var _listener: Node3D
var _speaking := false
var _social_rest := 0.0
var exchanged := false
var _away := false
var _close_time := 0.0
var _asked_for_room := false
var _shove := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _limp := 0.0
var _injured_side := 1.0
var _stagger := 0.0


func configure(profile: Array) -> void:
	name = profile[0]
	role = profile[1]
	temperament = profile[2]
	_rng.seed = name.hash()
	var recordings: Dictionary
	if profile[4] is Dictionary:
		recordings = profile[4]
		_lines = recordings.keys()
	else:
		_lines = profile.slice(4)
		recordings = CityDialogue.resident(profile[0], _lines[0])
	if not recordings.is_empty():
		voice = Voice.new(recordings)
		add_child(voice)
	_visual.name = "Visual"
	_visual.dress(profile[3])
	add_child(_visual)


func _ready() -> void:
	add_to_group(&"npc")
	home = global_position
	destination = home
	_facing = global_rotation.y
	_heading = _facing
	_pause = _rng.randf_range(0.5, 2.5)
	collision_layer = 8
	collision_mask = 15
	floor_snap_length = 0.3
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = _visual.height
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	add_child(shape)
	_caption.position.y = capsule.height + 0.3
	_caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_caption.font_size = 40
	_caption.outline_size = 10
	_caption.pixel_size = 0.0025
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.width = 650
	_caption.visibility_range_end = 14.0
	_caption.hide()
	add_child(_caption)
	if voice:
		_setup_subtitles()
	if is_in_group(&"dog_walker"):
		_visual.holding_leash = true
		add_child(Dog.new(_visual, hash(home)))


func _process(_delta: float) -> void:
	# Keep a reply above the speaker when a different prompt takes the panel.
	if state == State.TALK and panel:
		_caption.visible = not panel.visible and voice.stream != null
	if not _caption.visible:
		return
	var lens := get_viewport().get_camera_3d()
	if not lens:
		return
	var anchor := global_position + Vector3.UP * (_visual.height + 0.3)
	var depth := -lens.to_local(anchor).z
	var frame := get_viewport().get_visible_rect()
	if depth <= lens.near:
		_caption.transparency = 1.0
		return
	var center := lens.unproject_position(anchor)
	var bounds := _caption.get_aabb().size
	var corner := anchor + (lens.global_basis.x * bounds.x + lens.global_basis.y * bounds.y) * 0.5
	var margin := (lens.unproject_position(corner) - center).abs() + Vector2.ONE * 10
	var visible_reply := speaking() and frame.intersects(Rect2(center - margin, margin * 2))
	if (not visible_reply and not frame.has_point(center)) or margin.x * 2 > frame.size.x or margin.y * 2 > frame.size.y:
		_caption.transparency = 1.0
		return
	_caption.transparency = 0.0
	center = center.clamp(margin, frame.size - margin)
	if visible_reply:
		center = _clear_heads(lens, center, margin, depth)
	_caption.global_position = lens.project_position(center, depth)


func _clear_heads(lens: Camera3D, center: Vector2, margin: Vector2, depth: float) -> Vector2:
	var blocked: Array[Rect2] = []
	var above := center
	var frame := get_viewport().get_visible_rect()
	var half_width := lens.global_basis.x * 0.32
	for person in get_tree().get_nodes_in_group(&"npc"):
		if person == self:
			continue
		var pose := person.get_node_or_null("Visual") as Pose
		if not pose or not pose.is_visible_in_tree():
			continue
		var bottom := pose.global_position
		var top := bottom + Vector3.UP * (pose.height + 0.1)
		var start := -lens.to_local(bottom).z
		var end := -lens.to_local(top).z
		if maxf(start, end) <= lens.near or minf(start, end) >= depth:
			continue
		# Clip the upright segment, not the whole walker, when the camera is tilted.
		if start != end:
			var span := top - bottom
			top = bottom + span * inverse_lerp(start, end, clampf(end, lens.near, depth))
			bottom += span * inverse_lerp(start, end, clampf(start, lens.near, depth))
		var area := Rect2(lens.unproject_position(top - half_width), Vector2.ZERO)
		area = area.expand(lens.unproject_position(top + half_width))
		area = area.expand(lens.unproject_position(bottom - half_width))
		area = area.expand(lens.unproject_position(bottom + half_width))
		if not frame.intersects(area):
			continue
		# Expand each silhouette by the caption half-size so we can test just its center.
		area = area.grow_individual(margin.x, margin.y, margin.x, margin.y)
		blocked.append(area)
		if area.has_point(center):
			above.y = minf(above.y, area.position.y - 1)
	if above.y >= margin.y and not blocked.any(func(area): return area.has_point(above)):
		return above
	# At the top edge, take the closest free space beside a passerby.
	var best := Vector2(center.x, margin.y)
	var nearest := INF
	var limit := frame.size.x - margin.x
	for area in blocked:
		for x: float in [area.position.x - 1, area.end.x]:
			if x < margin.x or x > limit or absf(x - center.x) >= nearest:
				continue
			var side := Vector2(x, center.y)
			if not blocked.any(func(other): return other.has_point(side)):
				nearest = absf(x - center.x)
				best = side
	return best


func _setup_subtitles() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	panel = PanelContainer.new()
	layer.add_child(panel)
	panel.theme = preload("res://themes/sf_cyberpunk_theme.tres")
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle = Label.new()
	panel.add_child(subtitle)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size",32)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_top -= 175
	panel.offset_bottom -= 175
	panel.hide()


func _clear(at: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 1.55, at + Vector3.UP * 1.25, 1 | 4)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func can_witness(at: Vector3) -> bool:
	if state == State.DOWN or not is_visible_in_tree():
		return false
	var offset := at - global_position
	if offset.length_squared() > 22 * 22:
		return false
	offset.y = 0
	return -global_basis.z.dot(offset.normalized()) > 0.32 and _clear(at)


func can_talk(player: Node3D) -> bool:
	return state in [State.ROUTINE, State.TALK, State.RECOVER, State.SOCIAL] and is_visible_in_tree() \
		and global_position.distance_to(player.global_position) <= 2.6 and _clear(player.global_position)


func prompt(active: bool) -> void:
	_focus = active
	var available := state == State.ROUTINE or (state == State.SOCIAL and not _speaking)
	if panel and (available or state == State.TALK):
		if available:
			subtitle.text = "E  ·  Talk to " + str(name)
			_caption.hide()
		panel.visible = active
		return
	if available:
		_caption.text = "E  ·  Talk to " + str(name)
		_caption.visible = active


func interact(player: Node3D) -> String:
	if not can_talk(player):
		return ""
	_source = player.global_position
	_listener = player
	_away = false
	var id := player.get_instance_id()
	var line: String = _lines[1 if memory.has(id) else 0]
	if memory.get(id, "") == "violent":
		line = "I saw what you did. Keep your distance."
	elif memory.get(id, "") == "theft":
		line = "I saw you take that. Put it back."
	elif state == State.RECOVER:
		line = "What happened back there? Is everyone okay?"
	else:
		if conversation.is_valid():
			line = conversation.call(name, line)
		memory[id] = "met"
	_say(State.TALK, line, 3.6)
	return line


func speaking() -> bool:
	return state == State.TALK or (state == State.SOCIAL and _speaking)


func social_anchor() -> Node3D:
	if role in ["friend", "regular"] and get_parent().is_in_group(&"interior_room"):
		return get_parent()
	return null


func available_for_chat(player: Node3D) -> bool:
	return state == State.ROUTINE and _social_rest <= 0 and is_visible_in_tree() \
		and memory.get(player.get_instance_id(), "") not in ["theft", "violent"]


func track_visit(player: Node3D) -> void:
	var distance := global_position.distance_to(player.global_position)
	if distance > 10.0:
		exchanged = false
	if distance > 6.0 and memory.get(player.get_instance_id()) == "met":
		_away = true
	if distance > 1.5:
		_asked_for_room = false
	if not _focus:
		_close_time = 0.0


func acknowledge(player: Node3D, elapsed: float) -> bool:
	if not available_for_chat(player):
		_close_time = 0.0
		return false
	if global_position.distance_to(player.global_position) < 0.85 and not _asked_for_room:
		_close_time += elapsed
		if _close_time > (0.6 if temperament in ["wary", "restless"] else 1.1):
			_asked_for_room = true
			_away = false
			_social_rest = 12.0
			address(player, "Give me a little room, please.", 2.4)
			return true
	else:
		_close_time = 0.0
		if _away and can_witness(player.global_position):
			_away = false
			_social_rest = 10.0
			address(player, "Oh, hey again!", 1.6)
			return true
	return false


func address(person: Node3D, line: String, duration: float, hold := 0.0) -> float:
	_listener = person
	_source = person.global_position
	_speaking = not line.is_empty()
	_say(State.SOCIAL, line, duration)
	prompt(_focus)
	var length := _until
	_until += hold
	return length


func end_chat() -> void:
	if state != State.SOCIAL:
		return
	if voice:
		voice.silence()
	state = State.ROUTINE
	_listener = null
	_heading = _facing
	prompt(_focus)


func notice(kind: StringName, at: Vector3, actor: Node3D, victim: Node3D = null) -> void:
	if state in [State.FIGHT, State.DOWN] or not is_visible_in_tree() or not HEARING.has(kind):
		return
	var seen := victim == self or can_witness(at)
	if not seen:
		var distance := global_position.distance_to(at)
		var radius: float = HEARING[kind]
		if distance > radius or (not _clear(at) and distance > radius * 0.35):
			return
		if state not in [State.WARN, State.FLEE]:
			_source = at
			_say(State.LISTEN, "What was that?", _rng.randf_range(1.1, 2.1))
		return

	_source = at
	var theft := kind in [&"theft", &"vehicle_theft"]
	if actor and kind != &"near_miss" and (victim == self or can_witness(actor.global_position)):
		var id := actor.get_instance_id()
		if memory.get(id, "") != "violent":
			memory[id] = "theft" if theft else "violent"
	if victim == self or kind in [&"gunshot", &"kill", &"killing", &"near_miss"] or temperament == "wary":
		_flee()
	elif state != State.FLEE:
		if temperament == "restless" and _rng.randf() < 0.55:
			_flee()
			return
		var line := "Put that back!" if theft else "Hey! Break it up!"
		if kind == &"vehicle_theft":
			line = "Hey! That's not your car!"
		if role == "bartender":
			line = "Out of my bar. Now!"
		elif victim and ((name == &"Jo" and victim.name == &"Mina") or (name == &"Mina" and victim.name == &"Jo")):
			line = "Leave %s alone!" % victim.name
		_say(State.WARN, line, _rng.randf_range(2.0, 4.0))


func cheer_rider(at: Vector3) -> bool:
	if state != State.ROUTINE or not is_visible_in_tree() or global_position.y >= at.y \
			or global_position.distance_to(at) > 18 or not _clear(at):
		return false
	_source = at
	_say(State.LISTEN, "Hold on tight!" if temperament == "wary" else "Look at you fly!", 2.4)
	if AudioServer.get_driver_name() != "Dummy":
		var whistle := AudioStreamPlayer3D.new()
		whistle.position.y = 1.55
		whistle.stream = preload("res://assets/audio/street_cheer.ogg")
		whistle.unit_size = 9
		whistle.max_distance = 30
		whistle.pitch_scale = _rng.randf_range(0.88, 1.08)
		whistle.finished.connect(whistle.queue_free)
		add_child(whistle)
		whistle.play()
	return true


func _flee() -> void:
	_say(State.FLEE, "Watch out!", _rng.randf_range(1.3, 2.4))


func lost_car(actor: Node3D, car: Vector3, asleep: bool) -> void:
	memory[actor.get_instance_id()] = "theft"
	_source = car
	_say(State.FLEE, "What?! My car!" if asleep else "Hey! Get out of my car!", 2.4)


func shot_reaction(zone: StringName, side: float) -> void:
	if zone == &"leg":
		_limp = 5.0
		_injured_side = side
	elif zone == &"torso":
		_stagger = 0.48
	elif zone == &"arm":
		_visual.cancel_punch()


func injury_speed() -> float:
	if _stagger > 0:
		return 0.0
	if _limp > 0:
		return lerpf(1.0, 0.38 + 0.16 * sin(_limp * 8.0), smoothstep(0, 0.5, _limp))
	return 1.0


func vehicle_impact(side: Vector3, push: Vector3, driver: CharacterBody3D) -> void:
	var hard := push.length() >= 3.8
	var incident := &"assault" if hard else &"near_miss"
	get_tree().call_group(&"npc", &"notice", incident, global_position, driver, self)
	if hard and is_instance_valid(driver):
		get_tree().call_group(&"wanted", &"report_crime", incident, global_position, false)
	_source = global_position - side
	_shove = push + side * minf(push.length(), 4.0)
	if state != State.FLEE:
		_flee()


func begin_fight(player: Node3D) -> bool:
	if state == State.DOWN:
		return false
	memory[player.get_instance_id()] = "violent"
	_source = player.global_position
	if temperament != "bold" and not (temperament == "restless" and _rng.randf() < 0.4):
		_flee()
		return false
	_say(State.FIGHT, "Back off!", 0.0)
	velocity = Vector3.ZERO
	return true


func punch() -> void:
	if state == State.FIGHT:
		_visual.punch()


func end_fight() -> void:
	if state == State.FIGHT:
		_recover()


func on_defeated() -> void:
	state = State.DOWN
	memory[&"defeated"] = true
	if voice:
		voice.stop()
		panel.hide()
	_visual.contacts.hide()
	_visual.relax()
	_caption.hide()
	collision_layer = 0
	collision_mask = 0
	remove_from_group(&"npc")
	set_physics_process(false)


func _recover() -> void:
	_say(State.RECOVER, "", _rng.randf_range(3.0, 6.0))
	_returning = true
	_pause = 0.0


func _say(mode: State, line: String, seconds: float) -> void:
	state = mode
	_until = seconds
	if voice:
		_until = maxf(seconds, voice.say(line, mode == State.TALK))
	_caption.text = "%s: %s" % [name, line]
	if panel:
		panel.visible = mode == State.TALK
		if panel.visible:
			subtitle.text = _caption.text
	_caption.visible = not line.is_empty() and not (panel and panel.visible)


func _physics_process(delta: float) -> void:
	_social_rest = maxf(0.0, _social_rest - delta)
	if state == State.TALK:
		_social_rest = 6.0
	if state in [State.TALK, State.SOCIAL] and is_instance_valid(_listener):
		var pos := _listener.global_position
		if pos.distance_squared_to(global_position) < 16 and absf(pos.y - global_position.y) < 1.8:
			_source = pos
		elif state == State.SOCIAL:
			end_chat()
	_stagger = maxf(0, _stagger - delta)
	if _limp > 0:
		_limp = maxf(0, _limp - delta)
		var weight := (0.5 - 0.5 * sin(_limp * 8.0)) * smoothstep(0, 0.5, _limp)
		_visual.limp(_injured_side * weight * minf(1, velocity.length()))
	if state == State.FIGHT:
		_visual.animate(delta, velocity.length(), false, true)
		return
	_until -= delta
	if _until <= 0:
		if state in [State.FLEE, State.LISTEN, State.WARN]:
			_recover()
		elif state in [State.TALK, State.RECOVER]:
			state = State.ROUTINE
			_listener = null
			prompt(_focus)
		elif state == State.SOCIAL:
			end_chat()
	var motion := Vector3.ZERO
	if state == State.ROUTINE:
		motion = _routine(delta)
	elif state == State.FLEE:
		var away := global_position - _source
		away.y = 0
		if away.is_zero_approx():
			away = global_basis.z
		motion = away.normalized() * 3.8
	else:
		_face(_source - global_position)
	motion *= injury_speed()
	if not motion.is_zero_approx():
		_face(motion)
		var ahead := global_position + motion.normalized() * 0.48 + Vector3.UP * 0.4
		var floor_ray := PhysicsRayQueryParameters3D.create(ahead, ahead + Vector3.DOWN, 1)
		if get_world_3d().direct_space_state.intersect_ray(floor_ray).is_empty():
			motion = Vector3.ZERO
	var yaw := global_rotation.y
	global_rotation.y = rotate_toward(yaw, _heading, delta * 6.0)
	_visual.turn_angle += absf(angle_difference(yaw, global_rotation.y))
	if state == State.ROUTINE and not motion.is_zero_approx():
		# Plant and pivot before walking back along the route.
		var facing := -global_basis.z.dot(motion.normalized())
		var desired := motion.length() * smoothstep(0.65, 1.0, facing)
		_walk_speed = move_toward(_walk_speed, desired, delta * _passing.WALK_ACCELERATION)
		motion = motion.normalized() * _walk_speed
	else:
		_walk_speed = 0.0
	motion += _shove
	_shove = _shove.move_toward(Vector3.ZERO, 24.0 * delta)
	velocity.x = motion.x
	velocity.z = motion.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.81 * delta
	move_and_slide()
	# Resting contact with a stopped bumper must not restart the turn-around pause.
	if state == State.ROUTINE and is_on_wall() and motion.dot(get_wall_normal()) < 0.0:
		_blocked()
	var travel := get_real_velocity()
	var up := get_floor_normal() if is_on_floor() else Vector3.UP
	var normal := _visual.floor_normal
	if not normal.is_equal_approx(up):
		up = normal.lerp(up, minf(delta * 14.0, 1.0)).normalized()
	_visual.floor_normal = up
	_visual.passing_glance = _passing.glance if state == State.ROUTINE else 0.0
	_animate(delta, Vector2(travel.x, travel.z).length())


func _blocked() -> void:
	_returning = not _returning
	_face((home if _returning else destination) - global_position)
	_pause = 0.8


func _animate(delta: float, speed: float) -> void:
	_visual.animate(delta, speed, speaking(), state == State.WARN)


func _routine(delta: float) -> Vector3:
	_pause -= delta
	if _pause > 0:
		return Vector3.ZERO
	var offset := (home if _returning else destination) - global_position
	offset.y = 0
	if offset.length() < 0.16:
		_returning = not _returning
		_pause = _rng.randf_range(1.6, 4.0)
		_heading = _facing
		if temperament == "restless":
			_pause *= 0.4
			_heading += _rng.randf_range(-1.1, 1.1)
		return Vector3.ZERO
	return _approach(offset, 1.65 if temperament == "restless" else 1.05)


func _approach(offset: Vector3, pace: float, allow_passing := true) -> Vector3:
	var braking_speed := sqrt(2.0 * 4.0 * maxf(0.0, offset.length() - 0.14))
	var speed := minf(pace, braking_speed)
	if not allow_passing:
		return offset.normalized() * speed
	return _passing.steer(self, offset, speed) * speed


func _face(offset: Vector3) -> void:
	offset.y = 0
	if offset.length_squared() > 0.0001:
		_heading = atan2(-offset.x, -offset.z)
