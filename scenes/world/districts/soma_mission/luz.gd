extends Node3D
## Teo's rebuilt twin-fan guide. All waypoints are local to Sixteenth.
const Fitout := preload("res://scenes/interiors/fitout.gd")
const DOCK := Vector3(15.24,1.25,-0.29)
const HATCH := Vector3(15.24,1.75,0.71)
const CORNER := Vector3(15.24,2.71,3.43)
const MURAL := Vector3(-11,2.64,3.43)
const DARK := "172534"
const PAINT := "ff7726"
const TEAL := "65ffdc"

var _rotors: Array[Node3D] = []
var _motor := AudioStreamPlayer3D.new()
var _beam := SpotLight3D.new()
var _flight: Tween
var _last := DOCK


func _ready() -> void:
	name = "Luz"
	position = DOCK
	var shell := Fitout.new(self)
	shell.part(Fitout.STONE,Vector3.ZERO,Vector3(0.38,0.29,0.34),PAINT,"oval")
	shell.part(Fitout.METAL,Vector3(0,0.025,0.078),Vector3(0.39,0.21,0.22),DARK,"oval")
	shell.part(Fitout.METAL,Vector3(-0.09,0.17,0),Vector3(0.012,0.19,0.012),DARK,"round",Vector3(0,0,0.44))
	shell.part(Fitout.LIGHT,Vector3(-0.131,0.254,0),Vector3.ONE*0.033,TEAL,"oval")
	for side in [-1,1]:
		shell.part(Fitout.LIGHT,Vector3(side*0.063,0.028,0.18),Vector3(0.033,0.075,0.022),TEAL,"oval")
		shell.part(Fitout.METAL,Vector3(side*0.09,-0.123,0),Vector3(0.026,0.11,0.027),"cead71")
		shell.part(Fitout.METAL,Vector3(side*0.09,-0.175,0),Vector3(0.041,0.03,0.24),DARK)
		_fan(shell,side)
	shell.finish()
	# Fitout normally projects textures in world space; keep paint on the moving airframe.
	var finishes := {}
	for mesh: MultiMeshInstance3D in find_children("*","MultiMeshInstance3D",true,false):
		var mat := mesh.material_override as StandardMaterial3D
		if not finishes.has(mat):
			var local := mat.duplicate() as StandardMaterial3D
			local.uv1_world_triplanar = false
			local.normal_scale = 0.1
			finishes[mat] = local
		mesh.material_override = finishes[mat]
	_motor.stream = preload("res://assets/audio/rotor.wav")
	_motor.max_distance = 19
	_motor.unit_size = 3
	add_child(_motor)
	_beam.light_color = Color(TEAL)
	_beam.light_energy = 8
	_beam.spot_angle = 32
	_beam.spot_range = 5
	_beam.rotation.x = -PI/2
	_beam.hide()
	add_child(_beam)
	set_physics_process(false)


func _fan(shell: Fitout, side: int) -> void:
	var hub := Vector3(side*0.302,0.02,0)
	shell.part(Fitout.METAL,hub*0.5,Vector3(0.302,0.035,0.051),DARK)
	shell.part(Fitout.METAL,hub,Vector3(0.058,0.088,0.058),PAINT,"round")
	for i in 20:
		var angle := i*TAU/20
		var rim := hub + Vector3(0.126,0,0).rotated(Vector3.UP,angle)
		shell.part(Fitout.STONE if i%5 else Fitout.LIGHT,rim,Vector3(0.016,0.056,0.041),
			PAINT if i%5 else TEAL,"box",Vector3(0,angle,0))
	var rotor := Node3D.new()
	rotor.position = hub + Vector3.UP*0.024
	add_child(rotor)
	_rotors.append(rotor)
	var blades := Fitout.new(rotor)
	for i in 3:
		var angle := i*PI/3
		blades.part(Fitout.METAL,Vector3.ZERO,Vector3(0.224,0.01,0.023),"9ea8a9","box",Vector3(0,angle,0))
	blades.finish()


func launch() -> void:
	if is_physics_processing():
		return
	set_physics_process(true)
	_beam.show()
	if DisplayServer.get_name() != "headless":
		_motor.play()
	_flight = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_flight.set_trans(Tween.TRANS_SINE)
	_leg(HATCH,1.0,0.0)
	_leg(CORNER,1.1,-PI/2)
	_leg(MURAL,8.5,-PI/2)
	_leg(MURAL + Vector3(0,0.21,-1.9),1.0,-PI)
	_flight.tween_interval(5.0)
	_leg(MURAL,1.0,-1.5*PI)
	_leg(CORNER,5.0,-1.5*PI)
	_leg(HATCH,1.2,-PI)
	_leg(DOCK,1.0,0.0)
	_flight.tween_callback(_land)


func _leg(end: Vector3, seconds: float, yaw: float) -> void:
	_flight.tween_property(self,"position",end,seconds)
	_flight.parallel().tween_property(self,"rotation:y",yaw,seconds)


func _physics_process(delta: float) -> void:
	var motion := (position-_last)/delta
	_last = position
	var power := clampf(motion.length()/7,0,1)
	rotation.x = -0.14*power
	_motor.pitch_scale = 1.56+0.68*power
	for i in _rotors.size():
		_rotors[i].rotate_y((1-2*i)*(38+power*25)*delta)


func _land() -> void:
	set_physics_process(false)
	_motor.stop()
	_beam.hide()
	rotation = Vector3.ZERO
	_last = DOCK
