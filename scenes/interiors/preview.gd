extends Node3D

## Isolated walking fixture; never instanced by a district.
const Fitout := preload("res://scenes/interiors/fitout.gd")
const VENUES := ["apartment", "lobby", "bar", "shop", "office"]

@onready var walker: CharacterBody3D = $Walker
@onready var eye: Camera3D = $Walker/Eye


func _ready() -> void:
	var street := Fitout.new(self)
	street.solid("concrete", Vector3(0, -0.1, 6), Vector3(56, 0.2, 12))
	street.finish()
	for i in VENUES.size():
		var id: String = VENUES[i]
		if id == "shop" and "--loft" in OS.get_cmdline_user_args():
			id = "loft_shop"
			walker.position.x = 10
		var venue: Node3D = load("res://scenes/interiors/%s.tscn" % id).instantiate()
		venue.position.x = (i - 2) * 10
		add_child(venue)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		walker.rotate_y(-event.relative.x * 0.002)
		eye.rotation.x = clampf(eye.rotation.x - event.relative.y * 0.002, -1.4, 1.4)
	if event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseButton:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	var motion := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var velocity := walker.basis * Vector3(motion.x, 0, motion.y) * (6 if Input.is_action_pressed("sprint") else 3)
	velocity.y = walker.velocity.y - 9.8 * delta
	walker.velocity = velocity
	walker.move_and_slide()
	if walker.position.y < -3:
		walker.position = Vector3(0, 0.01, 5.5)
		walker.velocity = Vector3.ZERO
