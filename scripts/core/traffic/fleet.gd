extends "res://scenes/test/lookdev_streetscape.gd"

# Build the same PBR prototypes used in street photo mode once, without the street.
func _ready() -> void:
	hide()
	_setup_materials()
	_build_vehicle()
	_build_drone()


func fit(body: CharacterBody3D, aerial: bool, paint := Color.WHITE) -> void:
	var model := ($SFPDPatrolDrone if aerial else $ApexEV).duplicate() as Node3D
	body.add_child(model)
	model.transform = Transform3D.IDENTITY
	if not aerial:
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for surface in part.mesh.get_surface_count():
				var finish := part.get_active_material(surface) as StandardMaterial3D
				if finish and finish.resource_name == "California Copper":
					var bodywork := finish.duplicate() as StandardMaterial3D
					bodywork.albedo_color = paint
					part.set_surface_override_material(surface, bodywork)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.5, 0.8, 1.7) if aerial else Vector3(2.4, 1.28, 5)
	collider.shape = box
	collider.position.y = 0.0 if aerial else 0.83
	body.add_child(collider)
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.collision_layer = 16 if aerial else 8
	body.collision_mask = 1 if aerial else 1 | 2 | 4 | 8
	if not aerial:
		body.add_child(preload("res://scripts/audio/pass_by.gd").new(1))
		return
	var sound := AudioStreamPlayer3D.new()
	sound.name = "Motor"
	sound.stream = preload("res://assets/audio/rotor.wav")
	sound.max_distance = 48.0
	sound.unit_size = 6.0
	body.add_child(sound)
	if DisplayServer.get_name() != "headless":
		sound.play()


func crate(parent: Node3D, at: Vector3, strip: Material) -> Node3D:
	var case := _group(parent, "Relay", Vector3.ZERO)
	case.global_position = at
	case.reset_physics_interpolation()
	_cylinder(case, Vector3.UP * 0.36, 0.32, 0.72, dark_metal)
	for height in [0.07, 0.63, 0.73]:
		_cylinder(case, Vector3.UP * height, 0.34, 0.042, strip)
	_cylinder(case, Vector3.UP * 0.78, 0.29, 0.08, silver)
	_cylinder(case, Vector3.UP * 0.82, 0.19, 0.02, strip)
	return case
