extends Node3D

const ASPHALT_DIFF := preload("res://assets/textures/asphalt/diff.jpg")
const ASPHALT_NORMAL := preload("res://assets/textures/asphalt/nor_gl.png")
const ASPHALT_ROUGH := preload("res://assets/textures/asphalt/rough.jpg")
const ASPHALT_ARM := preload("res://assets/textures/asphalt/arm.jpg")
const CONCRETE_DIFF := preload("res://assets/textures/concrete/diff.jpg")
const CONCRETE_NORMAL := preload("res://assets/textures/concrete/nor_gl.png")
const CONCRETE_ROUGH := preload("res://assets/textures/concrete/rough.jpg")
const CONCRETE_ARM := preload("res://assets/textures/concrete/arm.jpg")
const METAL_DIFF := preload("res://assets/textures/metal/diff.jpg")
const METAL_NORMAL := preload("res://assets/textures/metal/nor_gl.png")
const METAL_ROUGH := preload("res://assets/textures/metal/rough.jpg")
const METAL_MAP := preload("res://assets/textures/metal/metal.jpg")
const ROAD_SHADER := preload("res://shaders/lookdev_wet_asphalt.gdshader")
const FACADE_SHADER := preload("res://shaders/lookdev_curtain_wall.gdshader")

const GRADE := 0.115
const CYAN := Color("#00cbe8")
const MAGENTA := Color("#ed3b9c")
const AMBER := Color("#ff923e")
const RED := Color("#ff2351")
const ICE := Color("#b3e7ff")

var concrete: StandardMaterial3D
var dark_metal: StandardMaterial3D
var silver: StandardMaterial3D
var gold: StandardMaterial3D
var glass: StandardMaterial3D
var rubber: StandardMaterial3D
var cyan_light: StandardMaterial3D
var amber_light: StandardMaterial3D
var red_light: StandardMaterial3D
var headlight: StandardMaterial3D


func _ready() -> void:
	_setup_materials()
	_build_road()
	_build_architecture()
	_build_street_furniture()
	_build_vehicle()
	_build_drone()


func _setup_materials() -> void:
	concrete = _pbr(false, Color("#687785"), 0.67, 0.0)
	concrete.uv1_triplanar = true
	concrete.uv1_scale = Vector3(0.56, 0.56, 0.56)
	dark_metal = _pbr(true, Color("#2d4354"), 0.46, 0.82)
	silver = _pbr(true, Color("#8194a2"), 0.38, 0.85)
	gold = _pbr(true, Color("#c18050"), 0.46, 0.78)
	glass = _pbr(true, Color("#153445"), 0.19, 0.52)
	rubber = _pbr(false, Color("#252931"), 0.93, 0.0)
	rubber.metallic_specular = 0.26
	cyan_light = _emissive(CYAN, 3.2)
	amber_light = _emissive(AMBER, 3.0)
	red_light = _emissive(RED, 5.8)
	headlight = _emissive(ICE, 5.9)


func _pbr(metal_maps: bool, tint: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.albedo_texture = METAL_DIFF if metal_maps else CONCRETE_DIFF
	material.normal_enabled = true
	material.normal_texture = METAL_NORMAL if metal_maps else CONCRETE_NORMAL
	material.normal_scale = 0.26 if metal_maps else 0.65
	material.roughness = roughness
	material.roughness_texture = METAL_ROUGH if metal_maps else CONCRETE_ROUGH
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.metallic = metallic
	material.metallic_texture = METAL_MAP if metal_maps else CONCRETE_ARM
	material.metallic_texture_channel = (
		BaseMaterial3D.TEXTURE_CHANNEL_RED if metal_maps else BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	)
	return material


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var material := _pbr(true, color.darkened(0.4), 0.58, 0.32)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _group(parent: Node3D, label: String, at := Vector3.ZERO) -> Node3D:
	var group := Node3D.new()
	group.name = label
	parent.add_child(group)
	group.position = at
	return group


func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	parent.add_child(instance)
	instance.position = at
	return instance


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, at, material)


func _cylinder(
	parent: Node3D, at: Vector3, radius: float, height: float, material: Material, sides := 18
) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 0
	return _part(parent, mesh, at, material)


func _sphere(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 24
	mesh.rings = 12
	var instance := _part(parent, mesh, at, material)
	instance.scale = size
	return instance


func _build_road() -> void:
	var street := _group(self, "RussianHillGrade", Vector3(0, -51.0 * GRADE, -51))
	street.rotation.x = -atan(GRADE)
	$CoastalRain.transform = street.transform
	var asphalt := ShaderMaterial.new()
	asphalt.shader = ROAD_SHADER
	asphalt.set_shader_parameter("base_map", ASPHALT_DIFF)
	asphalt.set_shader_parameter("normal_map", ASPHALT_NORMAL)
	asphalt.set_shader_parameter("rough_map", ASPHALT_ROUGH)
	asphalt.set_shader_parameter("arm_map", ASPHALT_ARM)
	var reflection := preload("res://scenes/test/road_reflection.gd").new()
	street.add_child(reflection)
	reflection.bind(asphalt, $LookdevCamera, $CoastalRain)
	var plane := PlaneMesh.new()
	plane.size = Vector2(15, 158)
	var surface := _part(street, plane, Vector3.ZERO, asphalt)
	surface.name = "Asphalt"
	surface.layers = 2
	for side in [-1.0, 1.0]:
		_box(street, Vector3(side * 9.3, 0.06, 0), Vector3(3.6, 0.24, 158), concrete)
		_box(street, Vector3(side * 7.53, 0.105, 0), Vector3(0.18, 0.20, 158), silver)
		for z in range(-72, 72, 12):
			_box(street, Vector3(side * 7.12, 0.026, z), Vector3(0.37, 0.04, 0.68), dark_metal)
			for index in 4:
				_box(street, Vector3(side * 7.12, 0.05, z - 0.22 + index * 0.14),
					Vector3(0.29, 0.016, 0.022), silver)


func _curtain(tint: Color, light_tint: Color, phase: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FACADE_SHADER
	material.set_shader_parameter("base_map", METAL_DIFF)
	material.set_shader_parameter("normal_map", METAL_NORMAL)
	material.set_shader_parameter("rough_map", METAL_ROUGH)
	material.set_shader_parameter("metal_map", METAL_MAP)
	material.set_shader_parameter("facade_tint", tint)
	material.set_shader_parameter("room_tint", light_tint)
	material.set_shader_parameter("phase", phase)
	return material


func _build_architecture() -> void:
	var skyline := _group(self, "FinancialDistrict")
	_box(skyline, Vector3(0, -13.6, -91), Vector3(152, 1.0, 105), concrete)
	var towers := [
		[Vector3(-19, 0, 0), Vector3(14, 28, 15), Color("#527287"), CYAN],
		[Vector3(20, 0, -7), Vector3(15, 33, 16), Color("#56566e"), MAGENTA],
		[Vector3(-19, 0, -24), Vector3(16, 37, 16), Color("#4c6277"), AMBER],
		[Vector3(21, 0, -31), Vector3(16, 26, 18), Color("#496378"), CYAN],
		[Vector3(-21, 0, -49), Vector3(18, 49, 20), Color("#465976"), CYAN],
		[Vector3(22, 0, -55), Vector3(19, 43, 19), Color("#55566e"), AMBER],
		[Vector3(-25, 0, -74), Vector3(19, 40, 18), Color("#465d7a"), MAGENTA],
		[Vector3(26, 0, -80), Vector3(20, 55, 19), Color("#455c7a"), CYAN],
		[Vector3(-10, 0, -115), Vector3(12, 28, 13), Color("#405370"), AMBER],
		[Vector3(13, 0, -123), Vector3(9, 46, 9), Color("#47668c"), CYAN],
		[Vector3(-34, 0, -95), Vector3(13, 54, 12), Color("#3b506c"), CYAN],
		[Vector3(40, 0, -110), Vector3(19, 44, 17), Color("#425978"), MAGENTA],
	]
	for index in towers.size():
		var data: Array = towers[index]
		_tower(skyline, data[0], data[1], data[2], data[3], index)
	_build_spire(skyline)
	_sign(Vector3(-8.65, 5.97, -7.4), PI * 0.38, 5.0, -10.6,
		preload("res://assets/textures/signs/route_12.png"), CYAN)
	var hotel := _sign(Vector3(8.92, 6.86, -6.6), -PI * 0.18, 1.28, 10.6,
		preload("res://assets/textures/signs/hotel.png"), Color("#ff4225"))
	_hotel_letters(hotel)
	_sign(Vector3(-8.45, 4.45, -27.0), PI * 0.36, 5.1, -10.0,
		preload("res://assets/textures/signs/fog_line.png"), AMBER)
	_sign(Vector3(8.6, 6.8, -48), -PI * 0.35, 5.8, 10.6,
		preload("res://assets/textures/signs/pier_41.png"), CYAN)
	_sign(Vector3(-4.0, 1.15, -73), 0.0, 4.8, -12.0,
		preload("res://assets/textures/signs/fidi.png"), Color("#40cfc0"))
	_build_street_blades()


func _tower(parent: Node3D, at: Vector3, size: Vector3, tint: Color, accent: Color, index: int) -> void:
	at.y = at.z * GRADE - 2.4
	var tower := _group(parent, "Tower%02d" % index, at)
	var glow := _emissive(accent, 1.55)
	_box(tower, Vector3(0, 2.5, 0), Vector3(size.x * 1.05, 5, size.z * 1.04), concrete)
	var shaft := Vector3(size.x, size.y * 0.68, size.z)
	_box(tower, Vector3(0, 5.0 + shaft.y * 0.5, 0), shaft, _curtain(tint, accent.lightened(0.34), index * 17.0))
	var crown := Vector3(size.x * 0.72, size.y * 0.32, size.z * 0.72)
	var crown_base := 5.0 + shaft.y
	_box(tower, Vector3(0.32, crown_base + crown.y * 0.5, 0), crown,
		_curtain(tint.lightened(0.12), ICE, index * 23.0 + 47.0))
	_box(tower, Vector3(0.32, crown_base + crown.y, 0),
		Vector3(crown.x + 0.48, 0.42, crown.z + 0.48), silver)
	for side in [-1.0, 1.0]:
		for depth in [-1.0, 1.0]:
			_box(tower, Vector3(size.x * 0.5 * side, 5 + shaft.y * 0.5, size.z * 0.5 * depth),
				Vector3(0.38, shaft.y + 0.36, 0.38), silver)
			if index < 8:
				_box(tower, Vector3((size.x * 0.5 + 0.22) * side, 5 + shaft.y * 0.5, size.z * 0.5 * depth),
					Vector3(0.10, shaft.y * 0.97, 0.10), glow)
		for floor_y in [5.2, crown_base - 0.3, 5.0 + shaft.y * 0.6]:
			_box(tower, Vector3(side * size.x * 0.504, floor_y, 0),
				Vector3(0.25, 0.35, size.z * 1.02), dark_metal)
		_box(tower, Vector3(side * size.x * 0.54, 2.35, size.z * 0.19),
			Vector3(0.34, 3.3, size.z * 0.32), glass)
	if index % 2 == 0:
		var antenna_at := Vector3(1.6, crown_base + crown.y + 1.6, -0.4)
		_cylinder(tower, antenna_at, 0.13, 3.2, silver, 10)
		_sphere(tower, antenna_at + Vector3(0, 1.63, 0), Vector3.ONE * 0.3, red_light)


func _build_spire(parent: Node3D) -> void:
	var spire := _group(parent, "TransamericaSpire", Vector3(-1, -11, -101))
	_box(spire, Vector3(0, 1.2, 0), Vector3(14, 2.4, 11), dark_metal)
	var pyramid := CylinderMesh.new()
	pyramid.top_radius = 0.20
	pyramid.bottom_radius = 8.3
	pyramid.height = 40.0
	pyramid.radial_segments = 4
	pyramid.rings = 0
	var cladding := _curtain(Color("#62768a"), ICE, 59.5)
	var structure := _part(spire, pyramid, Vector3(0, 22.4, 0), cladding)
	structure.rotation.y = PI / 4.0
	for side in [-1.0, 1.0]:
		for depth in [-1.0, 1.0]:
			_link(spire, Vector3(side * 5.88, 2.4, depth * 5.88),
				Vector3(side * 0.14, 42.4, depth * 0.14), 0.11, cyan_light)
	_box(spire, Vector3(0, 35, 0), Vector3(5.4, 0.48, 4.25), dark_metal)
	_box(spire, Vector3(0, 35.39, 0), Vector3(5.35, 0.1, 4.27), amber_light)
	_cylinder(spire, Vector3(0, 45.3, 0), 0.14, 6.7, silver, 10)
	_sphere(spire, Vector3(0, 48.7, 0), Vector3.ONE * 0.8, headlight)


func _sign(at: Vector3, angle: float, width: float, wall_x: float, art: Texture2D, color: Color) -> Node3D:
	var sign := _group(self, art.resource_path.get_file().get_basename().to_pascal_case(), at)
	sign.add_to_group(&"street_signs")
	sign.set_meta(&"spill_color", color)
	sign.rotation.y = angle
	var face := QuadMesh.new()
	face.size = art.get_size() * (width / art.get_width())
	var height := face.size.y
	_box(sign, Vector3.ZERO, Vector3(width + 0.13, height + 0.13, 0.32), dark_metal)
	_box(sign, Vector3(0, 0, 0.16), Vector3(width + 0.045, height + 0.045, 0.01), silver)
	_sign_mount(sign, face.size, wall_x)
	var screen := _pbr(true, Color("#324559"), 0.76, 0.08)
	screen.normal_scale = 0.06
	screen.metallic_specular = 0.16
	screen.emission_enabled = true
	screen.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	screen.emission = Color.WHITE
	screen.emission_texture = art
	screen.emission_energy_multiplier = 1.18
	screen.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_part(sign, face, Vector3(0, 0, 0.17), screen)
	_omni(sign, Vector3(0, -0.2, 1.25), color, 1.4, 7.0, 0.26)
	var wash := sign.basis.inverse() * Vector3(0, 0, 0.95)
	_omni(sign, wash, color, 3.2, 5.0, 0.08)
	return sign


func _sign_mount(sign: Node3D, size: Vector2, wall_x: float) -> void:
	var anchor := sign.basis.inverse() * Vector3(wall_x - sign.position.x, 0, 0)
	var socket := Vector3(0, 0, -0.18)
	if size.y > size.x:
		socket = Vector3(signf(wall_x) * (size.x * 0.5 + 0.08), 0, 0)
	var arm := (anchor - socket).normalized()
	for side in [-1.0, 1.0]:
		var offset: Vector3 = Vector3.UP * side * size.y * 0.32
		var start := socket + offset
		var end := anchor + offset
		_link(sign, start, end, 0.065, dark_metal)
		_link(sign, start - arm * 0.055, start + arm * 0.1, 0.097, silver)
		_link(sign, end - arm * 0.1, end, 0.095, silver)
		_link(sign, start.lerp(end, 0.34), end - offset * 0.45, 0.034, dark_metal)
	# Service loop suspended from the lower brace.
	var lower := Vector3.DOWN * size.y * 0.32
	var last := socket + lower
	for i in range(1, 9):
		var t := i / 8.0
		var point := socket.lerp(anchor, t) + lower + Vector3.DOWN * sin(PI * t) * 0.29
		_link(sign, last, point, 0.016, dark_metal)
		last = point
	var underside := Vector3.DOWN * (size.y * 0.5 + 0.067)
	_box(sign, underside, Vector3(size.x * 0.75, 0.03, 0.23), silver)
	for x in [-0.33, 0.33]:
		for z in [-0.078, 0.078]:
			_cylinder(sign, underside + Vector3(x * size.x, -0.02, z), 0.019, 0.02, gold, 6)


func _hotel_letters(sign: Node3D) -> void:
	var returns := _emissive(Color("#ff2811"), 0.66)
	var face := _emissive(Color("#ffcc93"), 2.4)
	var tube := _emissive(Color("#ff401f"), 5.5)
	for i in 5:
		var glyph := TextMesh.new()
		glyph.font = preload("res://assets/fonts/roboto/Roboto-Black.ttf")
		glyph.text = "HOTEL"[i]
		glyph.font_size = 128
		glyph.depth = 0.105
		var bounds := glyph.get_aabb()
		var scale_xy := Vector3((0.57 if i < 2 else 0.51) / bounds.size.x, 0.62 / bounds.size.y, 1)
		var center := Vector3(0, 1.385 - 0.7625 * i, 0.226)
		_part(sign, glyph, center - bounds.get_center() * scale_xy, returns).scale = scale_xy
		var inset := scale_xy * Vector3(0.92, 0.93, 0.12)
		center.z = 0.282
		_part(sign, glyph, center - bounds.get_center() * inset, face).scale = inset
	for side in [-1.0, 1.0]:
		var base := Vector3(side * 0.57, 0, 0.232)
		_link(sign, base + Vector3.DOWN * 2.46, base + Vector3.UP * 2.46, 0.014, tube)
		for y in [-2.4, -0.8, 0.8, 2.4]:
			var clip: Vector3 = base + Vector3.UP * y
			_link(sign, clip + Vector3.FORWARD * 0.07, clip, 0.022, silver)
		_omni(sign, Vector3(0.46, side * 1.4, 0.48), Color("#ff3417"), 2.8, 4.7, 0.12)


func _build_street_blades() -> void:
	var post := _group(self, "HydeAndPacific", Vector3(7.9, 3.24, 5.2))
	_cylinder(post, Vector3.ZERO, 0.12, 0.17, dark_metal)
	_street_blade(post, Vector3(0.62, 0, 0), 0, 1.03,
		preload("res://assets/textures/signs/hyde.png"))
	_street_blade(post, Vector3(0.62, 0.16, 0), 0, 0.39,
		preload("res://assets/textures/signs/1500.png"))
	_cylinder(post, Vector3(0, -0.31, 0), 0.12, 0.17, dark_metal)
	_street_blade(post, Vector3(0, -0.31, 0.67), PI / 2, 1.13,
		preload("res://assets/textures/signs/pacific.png"))


func _street_blade(post: Node3D, center: Vector3, yaw: float, width: float, art: Texture2D) -> void:
	var blade := _group(post, art.resource_path.get_file().get_basename(), center)
	blade.rotation.y = yaw
	var plate := QuadMesh.new()
	plate.size = art.get_size() * (width / art.get_width())
	_box(blade, Vector3.ZERO, Vector3(width, plate.size.y, 0.025), silver)
	var enamel := _pbr(true, Color.WHITE, 0.86, 0.05)
	enamel.albedo_texture = art
	enamel.normal_scale = 0.08
	enamel.emission_enabled = true
	enamel.emission_texture = art
	enamel.emission_energy_multiplier = 0.32
	enamel.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_part(blade, plate, Vector3(0, 0, 0.014), enamel)
	_part(blade, plate, Vector3(0, 0, -0.014), enamel).rotation.y = PI


func _label_3d(parent: Node3D, text: String, at: Vector3, color: Color, pixel_size: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 68
	label.pixel_size = pixel_size
	label.modulate = color
	label.outline_size = 0
	label.no_depth_test = false
	parent.add_child(label)
	label.position = at


func _link(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material) -> void:
	var axis := (b - a).normalized()
	var rod := _cylinder(parent, (a + b) * 0.5, radius, a.distance_to(b), material, 10)
	if absf(axis.dot(Vector3.UP)) < 0.999:
		rod.quaternion = Quaternion(Vector3.UP, axis)


func _build_street_furniture() -> void:
	var fixtures := _group(self, "StreetFixtures")
	for row in [2.0, -15.0, -34.0, -57.0, -78.0]:
		for side in [-1.0, 1.0]:
			var z: float = row + (3.2 if side == 1.0 else 0.0)
			var lamp := _group(fixtures, "Streetlamp", Vector3(side * 7.9, z * GRADE + 0.27, z))
			var warm: bool = side == -1.0
			var bulb := amber_light if warm else cyan_light
			var color := Color("#ffc287") if warm else Color("#68dfff")
			_cylinder(lamp, Vector3(0, 0.27, 0), 0.24, 0.54, dark_metal)
			_cylinder(lamp, Vector3(0, 2.2, 0), 0.094, 3.9, silver)
			_link(lamp, Vector3(0, 4.0, 0), Vector3(-side * 1.22, 4.55, 0), 0.085, silver)
			_box(lamp, Vector3(-side * 1.23, 4.54, 0), Vector3(0.66, 0.18, 0.39), dark_metal)
			_box(lamp, Vector3(-side * 1.23, 4.425, 0), Vector3(0.52, 0.082, 0.31), bulb)
			_box(lamp, Vector3(0, 1.15, 0), Vector3(0.21, 0.07, 0.21), bulb)
			_spot(lamp, Vector3(-side * 1.23, 4.36, 0), Vector3(-side * 2.4, 0, 0.3),
				color, 2.35, 10, 52, 0.62)
			for delta in [-2.8, 3.7]:
				var bollard_at := Vector3(-side * 0.08, 0.48 + delta * GRADE, delta)
				_cylinder(lamp, bollard_at, 0.095, 0.96, dark_metal, 12)
				_cylinder(lamp, bollard_at + Vector3(0, 0.40, 0), 0.101, 0.09, bulb, 12)
	_box(fixtures, Vector3(-9.0, -0.2, -19.4), Vector3(2.5, 0.2, 5.0), dark_metal)
	_box(fixtures, Vector3(-9.65, 1.23, -19.4), Vector3(0.15, 2.55, 4.5), glass)
	_box(fixtures, Vector3(-9.1, 2.55, -19.4), Vector3(2.2, 0.15, 4.8), silver)
	_box(fixtures, Vector3(-7.98, 2.52, -19.4), Vector3(0.09, 0.09, 4.8), cyan_light)


func _build_vehicle() -> void:
	var at := Vector3(1.83, GRADE * 2.55 + 0.05, 2.55)
	var car := _group(self, "ApexEV", at)
	car.rotation = Vector3(-atan(GRADE), -0.13, 0)
	_loft(car, [
		Vector4(-2.56, 0.67, 0.44, 0.68), Vector4(-2.26, 1.02, 0.31, 0.78),
		Vector4(-1.56, 1.14, 0.32, 0.92), Vector4(-0.63, 1.08, 0.31, 0.88),
		Vector4(0.55, 1.07, 0.30, 0.86), Vector4(1.47, 1.19, 0.32, 0.97),
		Vector4(2.19, 1.16, 0.35, 0.94), Vector4(2.40, 0.94, 0.44, 0.81),
	], dark_metal)
	_loft(car, [
		Vector4(-1.65, 0.66, 0.80, 0.91), Vector4(-0.75, 0.81, 0.85, 1.36),
		Vector4(-0.34, 0.82, 0.89, 1.47), Vector4(0.47, 0.81, 0.89, 1.46),
		Vector4(0.89, 0.76, 0.88, 1.31), Vector4(1.69, 0.66, 0.87, 0.99),
	], glass)
	_loft(car, [
		Vector4(-0.72, 0.42, 1.30, 1.36), Vector4(-0.32, 0.56, 1.41, 1.49),
		Vector4(0.46, 0.56, 1.41, 1.48), Vector4(0.80, 0.46, 1.26, 1.36),
	], silver)
	for side in [-1.0, 1.0]:
		for z in [-1.50, 1.49]:
			var wheel_at := Vector3(side * 1.035, 0.431, z)
			_cylinder(car, wheel_at, 0.458, 0.35, rubber, 28).rotation.z = PI / 2
			_cylinder(car, wheel_at + Vector3(side * 0.185, 0, 0), 0.342, 0.05, silver, 20).rotation.z = PI / 2
			_cylinder(car, wheel_at + Vector3(side * 0.217, 0, 0), 0.239, 0.06, dark_metal, 16).rotation.z = PI / 2
			_cylinder(car, wheel_at + Vector3(side * 0.25, 0, 0), 0.095, 0.03, gold, 12).rotation.z = PI / 2
			for spoke in 8:
				var angle := TAU * spoke / 8.0
				_link(car, wheel_at + Vector3(side * 0.249, cos(angle) * 0.106, sin(angle) * 0.106),
					wheel_at + Vector3(side * 0.206, cos(angle) * 0.31, sin(angle) * 0.31), 0.022, silver)
		_box(car, Vector3(side * 1.03, 0.46, 0.0), Vector3(0.18, 0.14, 1.8), gold)
		_box(car, Vector3(side * 1.12, 0.42, 0.0), Vector3(0.07, 0.036, 1.14), cyan_light)
		_box(car, Vector3(side * 0.65, 0.65, -2.49), Vector3(0.63, 0.075, 0.11), headlight)
		_spot(car, Vector3(side * 0.62, 0.60, -2.63), Vector3(side * 1.7, -0.95, -19),
			ICE, 4.8, 27.0, 22.0, 1.45)
		_box(car, Vector3(side * 0.66, 0.442, 2.32), Vector3(0.48, 0.13, 0.15), silver)
	_box(car, Vector3(0, 0.725, 2.403), Vector3(1.72, 0.075, 0.078), red_light)
	_box(car, Vector3(0, 0.535, 2.42), Vector3(0.56, 0.15, 0.053), glass)
	_label_3d(car, "APEX  //  09", Vector3(0, 0.537, 2.452), ICE, 0.00115)
	_omni(car, Vector3(0, 0.48, 2.65), RED, 2.6, 5.4, 0.72)
	_omni(car, Vector3(0, 0.14, 0), CYAN, 1.35, 3.5, 0.31)


func _loft(parent: Node3D, sections: Array[Vector4], material: Material) -> void:
	var rings: Array[PackedVector3Array] = []
	for section in sections:
		var z := section.x
		var width := section.y
		var lo := section.z
		var hi := section.w
		var bevel := (hi - lo) * 0.23
		rings.append(PackedVector3Array([
			Vector3(-width * 0.72, hi, z), Vector3(width * 0.72, hi, z),
			Vector3(width * 0.96, hi - bevel, z), Vector3(width, lo + bevel, z),
			Vector3(width * 0.79, lo, z), Vector3(-width * 0.79, lo, z),
			Vector3(-width, lo + bevel, z), Vector3(-width * 0.96, hi - bevel, z),
		]))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(rings.size() - 1):
		for edge in 8:
			var next := (edge + 1) % 8
			var a := rings[index][edge]
			var b := rings[index][next]
			var c := rings[index + 1][next]
			var d := rings[index + 1][edge]
			var u := edge / 8.0
			var v := (edge + 1) / 8.0
			_vertex(surface, a, Vector2(u, a.z * 0.4))
			_vertex(surface, b, Vector2(v, b.z * 0.4))
			_vertex(surface, c, Vector2(v, c.z * 0.4))
			_vertex(surface, a, Vector2(u, a.z * 0.4))
			_vertex(surface, c, Vector2(v, c.z * 0.4))
			_vertex(surface, d, Vector2(u, d.z * 0.4))
	for end in [0, rings.size() - 1]:
		var ring := rings[end]
		for edge in range(1, 7):
			var first: int = edge + 1 if end == 0 else edge
			var second: int = edge if end == 0 else edge + 1
			for point in [ring[0], ring[first], ring[second]]:
				_vertex(surface, point, Vector2(point.x, point.y))
	surface.generate_normals()
	surface.generate_tangents()
	_part(parent, surface.commit(), Vector3.ZERO, material)


func _vertex(surface: SurfaceTool, point: Vector3, uv: Vector2) -> void:
	surface.set_uv(uv)
	surface.add_vertex(point)


func _build_drone() -> void:
	var drone := _group(self, "SFPDPatrolDrone", Vector3(-2.25, 7.25, -15.0))
	drone.rotation = Vector3(0.10, -0.20, -0.12)
	_sphere(drone, Vector3.ZERO, Vector3(1.96, 0.59, 1.50), silver)
	_sphere(drone, Vector3(0, 0.04, 0.41), Vector3(1.67, 0.35, 1.00), glass)
	for side in [-1.0, 1.0]:
		_link(drone, Vector3(side * 0.56, 0, -0.11), Vector3(side * 1.37, 0.07, -0.29), 0.095, silver)
		_cylinder(drone, Vector3(side * 1.42, 0.06, -0.29), 0.38, 0.19, dark_metal, 24)
		_cylinder(drone, Vector3(side * 1.42, -0.055, -0.29), 0.32, 0.076,
			cyan_light if side == 1.0 else red_light, 24)
		_box(drone, Vector3(side * 0.53, 0.0, 0.63), Vector3(0.34, 0.076, 0.12),
			cyan_light if side == 1.0 else red_light)
	_sphere(drone, Vector3(0, -0.34, 0.37), Vector3(0.41, 0.38, 0.43), dark_metal)
	_sphere(drone, Vector3(0, -0.48, 0.44), Vector3(0.30, 0.15, 0.30), headlight)
	_label_3d(drone, "SFPD", Vector3(0, 0.06, 0.924), ICE, 0.00262)
	_spot(drone, Vector3(0, -0.5, 0.45), Vector3(1.2, -9.5, 3.0),
		Color("#8fcaff"), 3.1, 20.0, 14.5, 1.35)


func _spot(
	parent: Node3D, at: Vector3, target: Vector3, tint: Color, energy: float,
	reach: float, angle: float, fog: float
) -> void:
	var light := SpotLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.light_volumetric_fog_energy = fog
	light.spot_range = reach
	light.spot_angle = angle
	light.spot_angle_attenuation = 1.3
	parent.add_child(light)
	light.position = at
	light.look_at(parent.to_global(target))


func _omni(
	parent: Node3D, at: Vector3, tint: Color, energy: float, reach: float, fog: float
) -> void:
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.light_volumetric_fog_energy = fog
	light.omni_range = reach
	parent.add_child(light)
	light.position = at
