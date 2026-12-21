extends Node3D
## Residents use a single capsule, so classify the ray at the body axis,
## not the surface of the capsule facing the camera.

const DAMAGE := {&"head": 100, &"torso": 40, &"arm": 20, &"leg": 25}
const SIZE := {&"head": 1.25, &"torso": 1.0, &"arm": 0.65, &"leg": 0.78}
const SPATTER := preload("res://assets/textures/effects/spatter.png")


static func region(offset: Vector3, direction: Vector3, height: float) -> StringName:
	var flat := Vector3(direction.x, 0, direction.z)
	var depth := clampf(-offset.dot(flat) / maxf(flat.length_squared(), 0.01), 0, 0.35)
	var center := offset + direction * depth
	var y := center.y / height
	var lateral := Vector2(center.x, center.z).length() / height
	if y < 0.49:
		return &"leg"
	if y >= 0.85 and lateral <= 0.084:
		return &"head"
	return &"arm" if lateral > 0.097 else &"torso"


func burst(point: Vector3, direction: Vector3, region_name: StringName, side: float) -> void:
	global_position = point
	var strength: float = SIZE[region_name]
	var across := direction.cross(Vector3.UP).normalized() * side
	var spray := CPUParticles3D.new()
	spray.emitting = false
	spray.one_shot = true
	spray.explosiveness = 0.97
	spray.lifetime = 0.38
	spray.lifetime_randomness = 0.38
	spray.amount = int(82 * strength)
	spray.direction = (across * 0.85 + direction * 0.1 + Vector3.UP * 0.55).normalized()
	spray.spread = 66
	spray.initial_velocity_min = 0.85
	spray.initial_velocity_max = 3.8 * strength
	spray.gravity = Vector3.DOWN * 9.81
	spray.scale_amount_min = 0.18
	spray.scale_amount_max = strength
	spray.angle_min = -180
	spray.angle_max = 180
	spray.color_ramp = Gradient.new()
	spray.color_ramp.colors = PackedColorArray([Color("9f1706"), Color("4c0602ee"), Color("37030100")])
	spray.color_ramp.offsets = PackedFloat32Array([0, 0.55, 1])
	var material := StandardMaterial3D.new()
	var bead := GradientTexture2D.new()
	bead.fill = GradientTexture2D.FILL_RADIAL
	bead.fill_from = Vector2(0.5, 0.5)
	bead.fill_to = Vector2(0.5, 0)
	bead.gradient = Gradient.new()
	bead.gradient.colors = PackedColorArray([Color.WHITE, Color("cdafa8"), Color("600f0500")])
	bead.gradient.offsets = PackedFloat32Array([0, 0.68, 1])
	material.albedo_texture = bead
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	var drop := QuadMesh.new()
	drop.size = Vector2(0.018, 0.042)
	drop.material = material
	spray.mesh = drop
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spray)
	spray.finished.connect(spray.queue_free)
	spray.emitting = true

	# Project onto the first wall or floor behind the hit, including on hills.
	var ray := PhysicsRayQueryParameters3D.create(point, point + direction * 0.95 + Vector3.DOWN * 2.6, 1)
	var surface := get_world_3d().direct_space_state.intersect_ray(ray)
	if surface.is_empty():
		spray.finished.connect(queue_free)
		return
	var stain := Decal.new()
	stain.texture_albedo = SPATTER
	stain.modulate = Color("700310")
	stain.size = Vector3(0.78 * strength, 0.08, 1.05 * strength)
	stain.normal_fade = 0.6
	stain.visible = false
	add_child(stain)
	stain.global_position = surface.position
	stain.global_basis = Basis(Quaternion(Vector3.UP, surface.normal))
	stain.rotate_object_local(Vector3.UP, randf_range(-PI, PI))
	var fade := create_tween()
	fade.tween_interval(0.24)
	fade.tween_callback(stain.show)
	fade.tween_interval(8.0)
	fade.tween_property(stain, "modulate:a", 0.0, 3.0)
	fade.tween_callback(queue_free)
