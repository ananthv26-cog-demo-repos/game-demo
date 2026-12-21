extends Node3D

const MODEL := preload("res://assets/models/characters/local.glb")
const FABRIC := preload("res://scripts/npc/local.gdshader")

var _rig: Skeleton3D
var _phase := 0.0
var _strike := 0.0


func dress(color: Color, height: float, complexion: float) -> void:
	var model := MODEL.instantiate() as Node3D
	add_child(model)
	model.rotation.y = PI
	model.scale = Vector3(1.8 - height * 0.48, height / 1.83, 0.97)
	_rig = model.get_node("Armature/Skeleton3D")
	var mesh: MeshInstance3D = _rig.get_node("Mesh_0")
	var source := mesh.get_active_material(0) as StandardMaterial3D
	var coat := ShaderMaterial.new()
	coat.shader = FABRIC
	coat.set_shader_parameter("jacket", color)
	coat.set_shader_parameter("complexion", complexion)
	coat.set_shader_parameter("base", source.albedo_texture)
	coat.set_shader_parameter("normal_map", source.normal_texture)
	coat.set_shader_parameter("orm", source.roughness_texture)
	mesh.material_override = coat
	_phase = height * 19.0


func _ready() -> void:
	animate(0, 0, false, false)


func punch() -> void:
	_strike = 0.36


func animate(delta: float, speed: float, talking: bool, guarding: bool) -> void:
	_phase += delta * (1.8 + speed * 3.5)
	_strike = maxf(0, _strike - delta)
	var step := sin(_phase) * minf(speed * 0.24, 0.62)
	var reach := sin(_strike * PI / 0.36)
	_turn("Spine", Vector3(0.05 * speed + 0.018 * sin(_phase), 0.32 * reach, 0))
	_turn("Head", Vector3(0.1 * sin(_phase * 2) if talking else 0, 0.16 * cos(_phase), 0))
	for sign_x in [-1.0, 1.0]:
		var side := "Right" if sign_x < 0 else "Left"
		var swing: float = step * sign_x
		var jab := reach if sign_x < 0 else 0.0
		var bend := 1.1 if guarding else 0.25 + (0.7 if talking else 0.0)
		_turn(side + "Arm", Vector3(swing - jab * 1.45, 0, -1.24 * sign_x))
		_turn(side + "ForeArm", Vector3(0, -sign_x * bend * (1.0 - jab), 0))
		_turn(side + "UpLeg", Vector3(-swing, 0, 0))
		_turn(side + "Leg", Vector3(maxf(0, -swing), 0, 0))


func _turn(joint: String, angles: Vector3) -> void:
	var id := _rig.find_bone("mixamorig_" + joint)
	var rest := _rig.get_bone_rest(id).basis.get_rotation_quaternion()
	var bind := _rig.get_bone_global_rest(id).basis.get_rotation_quaternion()
	var turn := Quaternion.from_euler(angles)
	_rig.set_bone_pose_rotation(id, (rest * bind.inverse() * turn * bind).normalized())
