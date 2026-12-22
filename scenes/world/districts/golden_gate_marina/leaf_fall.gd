extends MultiMeshInstance3D
## Leaves shed by the two street trees land, tumble in gusts and lift at footfall.

const COUNT := 54
var rng := RandomNumberGenerator.new()
var drift := PackedVector3Array()
var velocity := PackedVector3Array()
var age := 0.


func set_material_from(foliage: StandardMaterial3D) -> void:
	var leaf := foliage.duplicate() as StandardMaterial3D
	# One atlas row per falling leaf.
	leaf.uv1_scale = Vector3(1.0, 0.25, 1.0)
	leaf.albedo_color = Color(2.6, 1.2, .61)
	leaf.vertex_color_use_as_albedo = true
	var plane := PlaneMesh.new()
	plane.size = Vector2(.159, .071)
	plane.material = leaf
	# The leaves move every rendered frame, not on the physics tick.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	multimesh = MultiMesh.new()
	multimesh.mesh = plane
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.instance_count = COUNT
	visibility_range_end = 31
	rng.seed = 1846
	for i in COUNT:
		multimesh.set_instance_color(i, Color("98bb75").lerp(Color("ea8945"), rng.randf()))
		drift.append(Vector3(rng.randf_range(-15, 8), .01, rng.randf_range(1.8, 5.8)))
		velocity.append(Vector3.ZERO)
	advance(0, Vector2.INF)


func advance(delta: float, observer: Vector2) -> void:
	age += delta
	for i in COUNT:
		var p := drift[i]
		var v := velocity[i]
		var away := Vector2(p.x, p.z) - observer
		var gust := smoothstep(.61, .98, sin(age * 1.7 + p.x * .38 + p.z * .6))
		if p.y < .025 and away.length_squared() < .45 * .45:
			v = Vector3(away.x * 3., 1.25, away.y * 3.)
		v.x = move_toward(v.x, -2.6 if p.y > .04 else -1.7 * gust, 3. * delta)
		v.y -= delta * 5.
		if p.y <= .011 and gust > .5:
			v.y = gust * (.4 + .36 * sin(i + age * 4.))
		p += v * delta
		if p.y < .01:
			p.y = .01
			v = Vector3(v.x * exp(-2.4 * delta), 0, 0)
		if p.x < -18. or p.z < 1.38 or p.z > 5.94:
			p = Vector3(7.1, rng.randf_range(3.1, 4.5), rng.randf_range(1.55, 3.2))
			v = Vector3(-1, 0, rng.randf_range(.3, 1.7))
		drift[i] = p
		velocity[i] = v
		var lift := smoothstep(.01, .18, p.y)
		var angles := Vector3(lift * sin(i + age * 9), i + p.x * 3, lift * cos(i + age * 8))
		multimesh.set_instance_transform(i, Transform3D(Basis.from_euler(angles), p))
