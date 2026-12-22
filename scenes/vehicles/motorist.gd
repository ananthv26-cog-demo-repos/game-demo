extends "res://scripts/npc/local_pose.gd"

const Resident := preload("res://scripts/npc/resident.gd")
const DRIVERS := [
	["Alex", preload("res://assets/models/characters/resident_dez.glb")],
	["Cam", preload("res://assets/models/characters/resident_lee.glb")],
	["Nico", preload("res://assets/models/characters/resident_ren.glb")],
]

var asleep: bool
var profile: Array


func _init(napping: bool, index: int) -> void:
	name = "Motorist"
	asleep = napping
	profile = DRIVERS[posmod(index, DRIVERS.size())]
	dress(profile[1])


func _ready() -> void:
	super()
	_rig.reset_bone_poses()
	for sign_x in [-1.0, 1.0]:
		var side := "Right" if sign_x < 0 else "Left"
		_turn(side + "UpLeg", Vector3(-1.48, 0, sign_x * 0.08))
		_turn(side + "Leg", Vector3(0.65, 0, 0))
		_turn(side + "Arm", Vector3(-0.55, 0, -1.24 * sign_x))
		_turn(side + "ForeArm", Vector3(-0.72, -0.22 * sign_x, 0))
	if asleep:
		_turn("Spine", Vector3(-0.18, 0, 0.13))
		_turn("Head", Vector3(0.42, 0, 0.26))
	var hips := _rig.get_bone_global_pose(_rig.find_bone("mixamorig_Hips")).origin
	position = Vector3(0, 0.46, -0.46) - to_local(_rig.to_global(hips))


func update_contacts(_standing := false) -> void:
	# Seated drivers have no floor contact; their parent is a vehicle.
	contacts.hide()


func displace(player: CharacterBody3D, car: Node3D, feet: Vector3) -> void:
	var owner := Resident.new()
	owner.configure([profile[0], "driver", "wary", profile[1],
		"I need to call my insurance.", "I'm still waiting for a ride."])
	owner.position = car.get_parent().to_local(feet)
	car.get_parent().add_child(owner, true)
	owner.reset_physics_interpolation()
	owner.lost_car(player, car.global_position, asleep)
	owner.get_tree().create_timer(45.0).timeout.connect(owner.queue_free)
	hide()
	queue_free()
