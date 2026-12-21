extends SkeletonModifier3D

const Resident := preload("res://scripts/npc/resident.gd")
const GARMENTS := ["f6b32c", "8a1526", "113ba4", "ffffff", "765463", "134230", "527570", "bb7e33", "975030"]
const DYES := ["30525d", "d5bc89", "844139", "375289", "6a7160", "a67447", "623245", "649ca0",
	"334458", "b1777a", "c6c3bb", "477556", "735483", "965036", "405068", "bd9d50", "482e3c"]

var person: Resident
var phase: float
var tempo: float
var weight := 0.0
var joints: Array[int] = []
var rests: Array[Quaternion] = []


func fit(actor: Resident, model: int, variant: int) -> void:
	person = actor
	phase = variant * 2.4
	tempo = 1.18 + 0.16 * (variant % 6)
	var rig := actor.find_child("Skeleton3D", true, false) as Skeleton3D
	for joint in ["Spine", "Head", "RightForeArm", "LeftForeArm", "RightArm", "LeftArm"]:
		var id := rig.find_bone("mixamorig_" + joint)
		joints.append(id)
		rests.append(rig.get_bone_global_rest(id).basis.get_rotation_quaternion())
	rig.add_child(self)
	var mesh := rig.get_node("Mesh_0") as MeshInstance3D
	var original := mesh.get_active_material(0) as StandardMaterial3D
	var outfit := ShaderMaterial.new()
	outfit.shader = preload("wardrobe.gdshader")
	outfit.set_shader_parameter("albedo", original.albedo_texture)
	outfit.set_shader_parameter("relief", original.normal_texture)
	outfit.set_shader_parameter("arm", original.roughness_texture)
	outfit.set_shader_parameter("cloth", Color(GARMENTS[model]))
	outfit.set_shader_parameter("dye", Color(DYES[variant % DYES.size()]))
	mesh.material_override = outfit


# Overlay small gestures only at rest; walking and reactions stay with the shared rig.
func _process_modification() -> void:
	if person.has_node("HandTruck") and person.state == Resident.State.ROUTINE:
		for i in 2:
			var side := -1 if i == 0 else 1
			_hold(4 + i, Vector3(-0.82, 0, -1.39 * side))
			_hold(2 + i, Vector3(0, -0.35 * side, -0.21 * side))
		return
	var delta := get_process_delta_time()
	var idle := person.state == Resident.State.ROUTINE and person.get_real_velocity().length() < 0.15
	weight = move_toward(weight, float(idle), delta * 4)
	if weight == 0:
		return
	phase += delta * tempo
	var reach := 0.5 + 0.5 * sin(phase)
	var lean := 0.5 + 0.5 * cos(phase * 0.65)
	var bend := 0.18 if person.role == "shopper" else 0.1
	_adjust(0, Vector3(bend * lean, 0.15 * sin(phase * 0.45), 0.046 * cos(phase)))
	_adjust(1, Vector3(0.17 * lean, 0.3 * sin(phase * 0.77), 0))
	_adjust(2, Vector3(0, 0.2 + 0.9 * reach, 0))
	_adjust(3, Vector3(0, -0.7 * lean, 0))


func _adjust(i: int, angle: Vector3) -> void:
	var rig := get_skeleton()
	var turn := rests[i].inverse() * Quaternion.from_euler(angle * weight) * rests[i]
	rig.set_bone_pose_rotation(joints[i], (rig.get_bone_pose_rotation(joints[i]) * turn).normalized())


func _hold(i: int, angle: Vector3) -> void:
	var rig := get_skeleton()
	var rest := rig.get_bone_rest(joints[i]).basis.get_rotation_quaternion()
	var turn := rests[i].inverse() * Quaternion.from_euler(angle) * rests[i]
	rig.set_bone_pose_rotation(joints[i], (rest * turn).normalized())
