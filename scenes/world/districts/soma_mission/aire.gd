extends Node3D
## Each stop uses one local clock for the overhead car, countdown and boarding window.
const Site := preload("site.gd")
const DrawnPose := preload("res://scripts/core/drawn_pose.gd")
const STOPS := {"Sixteenth": Vector2(19,-11), "Dolores": Vector2(4,0)}
const ARRIVE := 6.0
const LEAVE := 19.0
const PERIOD := 30.0
var phase := 0.0
var shuttle := preload("res://assets/models/vehicles/bay_hover_car.glb").instantiate() as Node3D
var prompt_label := Label3D.new()
var panel := Node3D.new()
var countdown := Label3D.new()
var beam := SpotLight3D.new()
var motor := AudioStreamPlayer3D.new()
var rue: Site.Resident
@onready var site: Site = get_parent()
@onready var outbound := site.name == &"Sixteenth"
@onready var destination := "Dolores Park" if outbound else "16th + Mission"


func _ready() -> void:
	name = "Aire"
	var bench: Vector2 = STOPS[site.name]
	position = site.ground(bench.x,bench.y) + Vector3.UP*0.65
	add_to_group("street_activity")
	if outbound != site.city.get_meta("rue_at_park",false):
		if outbound:
			rue = site.person(["Rue","unhoused","restless",1,preload("dialogue.gd").RUE],
				site.ground(20.45,-21),Vector3(0,0,9))
		else:
			rue = site.person(["Rue","unhoused","restless",1,"Got a spot at the shelter by the park.",
				"I can get there before check-in now."],site.ground(1.8,-3.5),Vector3(-2,0,-4))
	# Both move every rendered frame, not on the physics tick.
	shuttle.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	panel.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	add_child(shuttle)
	shuttle.add_child(beam)
	beam.rotation.x = -PI/2
	beam.position.y = -0.45
	beam.light_color = Color("46fff3")
	beam.spot_angle = 29
	beam.spot_range = 10
	beam.light_energy = 22
	motor.stream = preload("res://assets/audio/vehicle/rotor.wav")
	motor.unit_size = 7
	motor.max_distance = 55
	shuttle.add_child(motor)
	if AudioServer.get_driver_name() != "Dummy":
		motor.play()
	add_child(panel)
	var screen := MeshInstance3D.new()
	screen.mesh = QuadMesh.new()
	screen.mesh.size = Vector2(3.4,1.7)
	var film := site.trim._finish_material(Site.STONE)
	film.albedo_texture = preload("res://assets/textures/soma_mission/aire_park.png") if outbound \
		else preload("res://assets/textures/soma_mission/aire_mission.png")
	film.uv1_triplanar = false
	film.uv1_scale = Vector3.ONE
	film.emission_enabled = true
	film.emission_texture = film.albedo_texture
	film.emission_energy_multiplier = 1.45
	film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	film.albedo_color.a = 0.85
	screen.material_override = film
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.add_child(screen)
	countdown.position = Vector3(0.52,-0.53,0.02)
	countdown.modulate = Color("ffcd51")
	countdown.font_size = 54
	countdown.pixel_size = 0.00355
	panel.add_child(countdown)
	prompt_label.position = Vector3.UP*1.36
	prompt_label.text = "E  ·  Travel to " + destination
	prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt_label.pixel_size = 0.0026
	prompt_label.outline_size = 10
	prompt_label.hide()
	add_child(prompt_label)
	# A broken halo of projector slats sits above the existing bench.
	for i in 32:
		var angle := TAU*i/32
		var p := position + Vector3(sin(angle),1.65,cos(angle))
		site.trim.part(Site.LIGHT,p,Vector3(0.16,0.052,0.07),"ff9524" if i%8 == 0 else "40fff2","box",Vector3(0,angle,0))
	site.lamp(position+Vector3.UP*1.3,"48ffee",3.3,2.6)
	_process(0)


func _process(delta: float) -> void:
	phase = fmod(phase+delta,PERIOD)
	var incoming := 1.0-smoothstep(0,ARRIVE,phase)
	var outgoing := smoothstep(LEAVE,PERIOD-4,phase)
	var travel := incoming+outgoing
	var side := 1 if outbound else -1
	shuttle.position = Vector3(4.1*side,4.5+0.1*sin(phase*2)+26*travel,side*54*(incoming-outgoing))
	shuttle.rotation.y = 0 if outbound else PI
	shuttle.visible = outgoing < 1.0
	motor.pitch_scale = 0.78+travel*0.4
	panel.position.y = 2.94+0.09*sin(phase*2)
	var camera := get_viewport().get_camera_3d()
	if camera:
		var direction := to_local(camera.global_position)
		panel.rotation.y = atan2(direction.x,direction.z)
	var wait := ceili(ARRIVE-phase if phase < ARRIVE else PERIOD-phase+ARRIVE)
	countdown.text = "BOARD   %02ds" % ceili(LEAVE-phase) if boarding() else "IN   %02ds" % wait
	if not boarding():
		prompt_label.hide()


func boarding() -> bool:
	return phase >= ARRIVE and phase < LEAVE


func prompt(active: bool) -> void:
	prompt_label.visible = active


func can_interact(player: Node3D) -> bool:
	return boarding() and site._on_foot(player) and global_position.distance_to(player.global_position) < 2.35 \
		and (not outbound or site.to_local(player.global_position).x > 17)


func interact(player: Node3D) -> void:
	if not can_interact(player):
		return
	var other := "Dolores" if outbound else "Sixteenth"
	var spec: Array = site.district.SITES[other]
	var exit: Vector2 = STOPS[other] + Vector2(-1.25 if outbound else 1.25,0)
	var xz: Vector2 = spec[0] + exit.rotated(-spec[1])
	if outbound and is_instance_valid(rue) and rue.state in [Site.Resident.State.ROUTINE,Site.Resident.State.TALK] \
			and global_position.distance_to(rue.global_position) < 3.5:
		site.city.set_meta("rue_at_park",true)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(xz.x,site.city.ground_height(xz)+0.23,xz.y)
	DrawnPose.reset(player)
	prompt(false)
	var curtain := CanvasLayer.new()
	player.add_child(curtain)
	var shade := ColorRect.new()
	shade.color = Color("071932")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	curtain.add_child(shade)
	var caption := Label.new()
	caption.text = "A16    /    " + destination
	caption.add_theme_font_size_override("font_size",44)
	caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	shade.add_child(caption)
	var fade := curtain.create_tween()
	fade.tween_property(shade,"modulate:a",0.0,0.55).set_delay(0.35)
	fade.tween_callback(curtain.queue_free)
