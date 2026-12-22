extends Node3D

const Site := preload("site.gd")
const COLORS := [Color("35ffe4"), Color("ff267c"), Color("ffb01f")]
const NOTES := ["DO", "MI", "SOL"]
const KEY_X := [-10.0, -1.0, 9.5]
var bird := preload("res://assets/models/props/sunbird.glb").instantiate() as Node3D
var keys: Array[Flower] = []
var lit: Array = []
var elapsed := 0.0
var _call := 0.0
var _target := 0
var _size := 1.0
var _light := OmniLight3D.new()
var _trace: StandardMaterial3D
@onready var site: Site = get_parent()


class Flower extends Node3D:
	signal played(index: int)
	var index: int
	var hint := Label3D.new()
	var sound := AudioStreamPlayer3D.new()
	var glass: StandardMaterial3D
	var spill := OmniLight3D.new()

	func _ready() -> void:
		add_to_group("street_activity")
		var frame := preload("res://assets/models/props/florece.glb").instantiate()
		add_child(frame)
		var fit := Site.Fitout.new(self)
		var housing := fit._finish_material(Site.STEEL)
		housing.metallic = 0.48
		housing.albedo_color = Color(2.1,2.1,2.1)
		frame.get_node("Housing").material_override = housing
		glass = fit._finish_material(Site.LIGHT + "/" + COLORS[index].to_html(false))
		frame.get_node("Glass").material_override = glass
		fit.block(Vector3(0,0,0.09),Vector3(0.8,0.8,0.18))
		fit.finish()
		spill.position.z = 0.72
		spill.omni_range = 2.4
		spill.light_color = COLORS[index]
		spill.distance_fade_enabled = true
		spill.distance_fade_begin = 36
		add_child(spill)
		hint.position = Vector3(0,0.61,0.24)
		hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		hint.pixel_size = 0.0024
		hint.outline_size = 10
		hint.hide()
		add_child(hint)
		sound.stream = preload("res://assets/audio/florece.wav")
		sound.pitch_scale = [1.0,1.25992,1.49831][index]
		sound.unit_size = 3
		sound.max_distance = 20
		add_child(sound)

	func can_interact(player: Node3D) -> bool:
		var p := to_local(player.global_position)
		return get_parent().site._on_foot(player) and p.z > 0 and p.length() < 2.55

	func prompt(active: bool) -> void:
		hint.visible = active

	func interact(player: Node3D) -> void:
		if can_interact(player):
			played.emit(index)
			if AudioServer.get_driver_name() != "Dummy":
				sound.play()


func _ready() -> void:
	name = "Florece"
	position = Vector3(17.03,0,-14.5)
	rotation.y = PI/2
	lit = site.city.get_meta("florece", [])
	site.poster("sol_tag",Vector3(-13.13,1.96,0),2.59,3.92,0.08,Vector3.ZERO,self)
	_trace = site.poster("florece",Vector3(0,3.96,0),23.6,7.85,0.18,Vector3.ZERO,self)
	_trace.emission_texture = preload("res://assets/textures/soma_mission/florece_trace.png")
	for i in KEY_X.size():
		var key := Flower.new()
		key.position = Vector3(KEY_X[i],1.2,0.01)
		key.index = i
		key.played.connect(_play)
		keys.append(key)
		add_child(key)
	_refresh()
	var projection := ShaderMaterial.new()
	projection.shader = preload("sunbird.gdshader")
	for mesh: MeshInstance3D in bird.find_children("*","MeshInstance3D"):
		mesh.material_override = projection
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = 160
	# The bird is flown every rendered frame, not on the physics tick.
	bird.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_light.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	add_child(bird)
	_light.omni_range = 6.0
	_light.light_color = COLORS[0]
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 52
	add_child(_light)
	_process(0)


func _play(i: int) -> void:
	if i not in lit:
		lit.append(i)
		site.city.set_meta("florece",lit)
	_target = i
	_call = 3.4
	_light.light_color = COLORS[i]
	_refresh()


func _refresh() -> void:
	for key in keys:
		var i := key.index
		var goal := "Call the bird" if lit.size() == 3 else "Flowers  %d / 3" % lit.size()
		key.hint.text = "E  ·  Play %s     /     %s" % [NOTES[i],goal]
		key.glass.emission_energy_multiplier = 5.0 if i in lit else 1.3
		key.spill.light_energy = 3.5 if i in lit else 0.7


func _process(delta: float) -> void:
	elapsed += delta
	_call = maxf(0,_call-delta)
	# Drop back down to answer each note, then soar above the roof after the chord.
	var encore := lit.size() == 3
	var response := smoothstep(0,1.25,_call)
	var travel := elapsed * 0.52
	var flight := Vector3(8.6*sin(travel),4.2+sin(2*travel),1.82)
	if encore:
		flight += Vector3(0,5.9+2*sin(travel),2.2)
	var perch := Vector3(KEY_X[_target],2.48,1.18)
	var goal := flight.lerp(perch,response) + Vector3.UP*0.12*sin(elapsed*5)
	var ease := 1.0-exp(-delta*2.9)
	bird.position = bird.position.lerp(goal,ease) if delta else goal
	_size = lerpf(_size,lerpf(2.6 if encore else 1.1,0.58,response),ease)
	bird.scale = Vector3.ONE*_size
	bird.rotation.y = -PI/2 + 1.46*tanh((goal.x-bird.position.x)*2.4)
	bird.rotation.z = sin(3*elapsed)*0.14
	var flap := 0.51+0.75*sin(elapsed*19.0)
	bird.get_node("NearWing").rotation.x = flap
	bird.get_node("FarWing").rotation.x = -flap
	_light.position = bird.position
	_light.light_energy = 5+2*sin(6*elapsed)
	_trace.emission_energy_multiplier = 1.6 + 0.6*sin(4*elapsed) + lit.size() + response*2
