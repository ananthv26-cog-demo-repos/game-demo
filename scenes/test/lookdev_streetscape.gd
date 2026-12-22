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
const COUPE := preload("res://assets/models/vehicles/apex_ev.glb")
const LANTERN := preload("res://assets/models/props/lantern.glb")
const HYDRANT := preload("res://assets/models/props/hydrant.glb")
const StreetTrees := preload("res://scenes/props/street_tree.gd")
const FIRE_ESCAPE := preload("res://assets/models/props/fire_escape.glb")
const BAYS := preload("res://assets/models/landmarks/painted_bays.glb")
const LOFT := preload("res://assets/models/landmarks/warehouse_loft.glb")
const LOFT_FRONT := preload("res://assets/models/landmarks/loft_storefront.glb")
const SHOP_SCENE := "res://scenes/interiors/loft_shop.tscn"
const CAFE := preload("res://assets/models/landmarks/terrace_cafe.glb")
const SHOPS := preload("res://assets/textures/interiors/shops.jpg")
const ROOMS := preload("res://assets/textures/interiors/rooms.jpg")
const WINDOW_SHADER := preload("res://shaders/lookdev_storefront.gdshader")
const SIDEWALK_SHADER := preload("res://shaders/lookdev_sidewalk.gdshader")
const FACADE_SHADER := preload("res://shaders/lookdev_curtain_wall.gdshader")

const GRADE := 0.115
const SHOP_Z := -2.0
const SHOP_HEIGHT := SHOP_Z * GRADE + 0.15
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
var cyan_light: StandardMaterial3D
var amber_light: StandardMaterial3D
var red_light: StandardMaterial3D
var headlight: StandardMaterial3D
var loft_shop: PackedScene
var _unit_box := BoxMesh.new()
var _cylinders: Dictionary[int, CylinderMesh] = {}
var _sphere_mesh := SphereMesh.new()


func _init() -> void:
	_sphere_mesh.radial_segments = 24
	_sphere_mesh.rings = 12


func _ready() -> void:
	if ResourceLoader.exists(SHOP_SCENE):
		loft_shop = load(SHOP_SCENE)
	_setup_materials()
	_build_road()
	_build_architecture()
	_light_street_signs()
	_build_street_furniture()
	_build_vehicle()
	_build_drone()
	$SFPDPatrolDrone.add_child(preload("res://scenes/audio/patrol_sound.tscn").instantiate())
	var sound := preload("res://scenes/audio/street_sound.tscn").instantiate()
	sound.rain = $CoastalRain
	sound.shelter = $StreetFixtures/TransitShelter
	add_child(sound)


func _setup_materials() -> void:
	concrete = _pbr(false, Color("#687785"), 0.67, 0.0)
	concrete.uv1_triplanar = true
	concrete.uv1_scale = Vector3(0.56, 0.56, 0.56)
	dark_metal = _pbr(true, Color("#2d4354"), 0.46, 0.82)
	silver = _pbr(true, Color("#8194a2"), 0.38, 0.85)
	gold = _pbr(true, Color("#c18050"), 0.46, 0.78)
	glass = _pbr(true, Color("#153445"), 0.19, 0.52)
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
	# Forward+ can instance shared meshes in the street, mirror and shadow passes.
	# Triplanar concrete and custom shaders need the original local coordinates.
	if material is StandardMaterial3D and not material.uv1_triplanar:
		var instance := _part(parent, _unit_box, at, material)
		instance.scale = size
		return instance
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, at, material)


func _cylinder(
	parent: Node3D, at: Vector3, radius: float, height: float, material: Material, sides := 18
) -> MeshInstance3D:
	if not _cylinders.has(sides):
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.0
		mesh.bottom_radius = 1.0
		mesh.height = 1.0
		mesh.radial_segments = sides
		mesh.rings = 0
		_cylinders[sides] = mesh
	var instance := _part(parent, _cylinders[sides], at, material)
	instance.scale = Vector3(radius, height, radius)
	return instance


func _sphere(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var instance := _part(parent, _sphere_mesh, at, material)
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
	var sidewalk := _sidewalk()
	for side in [-1.0, 1.0]:
		var paving := _box(street, Vector3(side * 9.315, 0.06, 0), Vector3(3.63, 0.24, 158), sidewalk)
		if side > 0 and loft_shop:
			var slab := paving.mesh as BoxMesh
			slab.subdivide_width = 11
			slab.subdivide_depth = 631
		paving.name = "WestWalk" if side < 0 else "EastWalk"
		_box(street, Vector3(side * 7.53, 0.105, 0), Vector3(0.18, 0.20, 158), sidewalk)
		for z in range(-72, 72, 12):
			_box(street, Vector3(side * 7.12, 0.026, z), Vector3(0.37, 0.04, 0.68), dark_metal)
			for index in 4:
				_box(street, Vector3(side * 7.12, 0.05, z - 0.22 + index * 0.14),
					Vector3(0.29, 0.016, 0.022), silver)


func _sidewalk() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SIDEWALK_SHADER
	material.set_shader_parameter("base_map", CONCRETE_DIFF)
	material.set_shader_parameter("normal_map", CONCRETE_NORMAL)
	material.set_shader_parameter("rough_map", CONCRETE_ROUGH)
	material.set_shader_parameter("arm_map", CONCRETE_ARM)
	material.set_shader_parameter("shops", SHOPS)
	material.set_shader_parameter("has_shop", loft_shop != null)
	material.set_shader_parameter("threshold", Vector2(SHOP_Z, SHOP_HEIGHT))
	material.set_shader_parameter("grade", GRADE)
	var rain := $CoastalRain as GPUParticles3D
	var update := func(): material.set_shader_parameter("wet", rain.visible)
	rain.visibility_changed.connect(update)
	update.call()
	return material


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


func _masonry(paint: Color, brick := false, enamel := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/lookdev_masonry.gdshader")
	material.set_shader_parameter("paint", paint)
	material.set_shader_parameter("brick", brick)
	material.set_shader_parameter("enamel", enamel)
	material.set_shader_parameter("grade", GRADE)
	material.set_shader_parameter("grain", CONCRETE_DIFF)
	var diffuse := preload("res://assets/textures/factory_brick/diff.jpg") if brick else CONCRETE_DIFF
	var normal := preload("res://assets/textures/factory_brick/nor_gl.jpg") if brick else CONCRETE_NORMAL
	var arm := preload("res://assets/textures/factory_brick/arm.jpg") if brick else CONCRETE_ARM
	material.set_shader_parameter("base_map", diffuse)
	material.set_shader_parameter("normal_map", normal)
	material.set_shader_parameter("arm_map", arm)
	return material


func _frontages(parent: Node3D) -> void:
	var elevations := preload("res://scenes/world/districts/elevations.gd").new()
	var west := [BAYS, CAFE, LOFT, BAYS, BAYS, LOFT, CAFE, LOFT, BAYS]
	var east := [BAYS, LOFT, CAFE, BAYS, LOFT, LOFT, BAYS, CAFE, BAYS]
	var brick := _masonry(Color.WHITE, true)
	var trim := _masonry(Color("#fff2df"))
	var patina := _pbr(true, Color("#78a493"), 0.72, 0.54)
	var warm := _emissive(Color("#ffb674"), 2.4)
	var paints := [Color("#69afae"), Color("#dd916b"), Color("#87aabb"),
		Color("#e4c09a"), Color("#ab6d68"), Color("#b8cead")]
	for side in [-1, 1]:
		var buildings := west if side < 0 else east
		for row in buildings.size():
			var z := 7.0 - row * 9.0
			var index: int = row + (3 if side > 0 else 0)
			var building: PackedScene = buildings[row]
			var at := Vector3(side * 11.12, z * GRADE + 0.15, z)
			var house := _model(parent, building, at, -side * PI / 2)
			if building == BAYS:
				var facade := house.get_child(0) as MeshInstance3D
				facade.mesh = elevations.hill(facade.mesh, row + (1 if side > 0 else 0))
			var paint: Color = paints[index % paints.size()]
			var finishes := {
				"Trim": trim, "Body": _masonry(paint) if building == BAYS else brick,
				"Enamel": _masonry(paint.darkened(0.31), false, true), "Pane": glass, "Patina": patina,
				"Stone": concrete, "Steel": dark_metal, "Roof": concrete,
				"Brass": gold, "Awning": _pbr(false, paint.darkened(0.39), 0.82, 0),
				"Shop": _window(index, true), "Room": _window(index, false), "Light": warm,
			}
			_finish_facade(house, finishes)
			if building == LOFT:
				if side > 0 and z == SHOP_Z and loft_shop:
					house.add_child(loft_shop.instantiate())
				else:
					_finish_facade(_model(house, LOFT_FRONT, Vector3.ZERO), finishes)
				for floor_index in 3:
					var platform := Vector3(0, 4.3 + 3.4 * floor_index, 0.34)
					var escape := _model(house, FIRE_ESCAPE, platform)
					escape.scale.y = 0.85
			if row < 7:
				_shop_lights(house, index)


func _light_street_signs() -> void:
	for sign in get_tree().get_nodes_in_group(&"street_signs"):
		if not is_ancestor_of(sign):
			continue
		# Cast out from the face, separate from the sign's wall wash.
		var tint: Color = sign.get_meta(&"spill_color")
		var spill := _spot(sign, Vector3(0, -0.5, 0.45), Vector3(0, -6.2, 5.8),
			tint, 27.0, 18.0, 63.0, 0.055)
		spill.name = "StreetSpill"
		spill.spot_attenuation = 1.5
		spill.light_specular = 0.55
		_near_shadows(spill)


func _near_shadows(light: SpotLight3D) -> void:
	light.shadow_enabled = true
	light.shadow_blur = 2.0
	light.distance_fade_enabled = true
	light.distance_fade_shadow = 19.0
	light.distance_fade_begin = 55.0
	light.distance_fade_length = 9.0


func _shop_lights(house: Node3D, index: int) -> void:
	# Match the two panes to the room indices in the shop atlas.
	const TINTS := [Color("#ffac58"), Color("#ffb867"), Color("#dceaff"), Color("#fff0d7"),
		Color("#ffcb83"), Color("#aedbff"), Color("#ffb45a"), Color("#ffa45a")]
	for pane in 2:
		var shade: Color = TINTS[(index * 3 + pane) % TINTS.size()]
		var x := -2.05 if pane == 0 else 2.05
		var spill := _spot(house, Vector3(x, 2.24, 0.34), Vector3(x, 0.0, 4.4),
			shade, 6.5, 12.5, 62, 0.09)
		spill.spot_attenuation = 1.2
		spill.light_specular = 0.32
		_near_shadows(spill)
	_omni(house, Vector3(0, 2.9, 1.9), Color("#ffb675"), 1.6, 5.8, 0.17)


func _finish_facade(model: Node3D, finishes: Dictionary) -> void:
	var facade := model.get_child(0) as MeshInstance3D
	for surface in facade.mesh.get_surface_count():
		var slot := facade.mesh.surface_get_material(surface).resource_name
		facade.set_surface_override_material(surface, finishes[slot])


func _mounting_channel(parent: Node3D, label: String, face: Vector3, height: float) -> void:
	var channel := _group(parent, label, face)
	var side := signf(face.x)
	var depth := 11.28 - absf(face.x)
	_box(channel, Vector3(side * 0.05, 0, 0), Vector3(0.1, height, 0.28), dark_metal)
	for end in [-1.0, 1.0]:
		var y: float = end * (height * 0.5 - 0.14)
		_box(channel, Vector3(side * depth * 0.5, y, 0), Vector3(depth, 0.17, 0.22), dark_metal)
		_box(channel, Vector3(side * 0.03, y, 0), Vector3(0.074, 0.24, 0.32), silver)
		for z in [-0.095, 0.095]:
			var bolt := _cylinder(channel, Vector3(-side * 0.018, y, z), 0.03, 0.034, gold, 6)
			bolt.rotation.z = PI * 0.5


func _window(index: int, shop: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WINDOW_SHADER
	material.set_shader_parameter("interior_map", SHOPS if shop else ROOMS)
	material.set_shader_parameter("rough_map", METAL_ROUGH)
	material.set_shader_parameter("metal_map", METAL_MAP)
	material.set_shader_parameter("normal_map", METAL_NORMAL)
	material.set_shader_parameter("variant", float(index * 3))
	material.set_shader_parameter("shop", shop)
	return material


func _build_architecture() -> void:
	var skyline := _group(self, "FinancialDistrict")
	_frontages(_group(self, "RussianHillShops"))
	var mounts := _group(self, "FacadeMounts")
	_mounting_channel(mounts, "Hotel", Vector3(10.6, 6.86, -6.6), 4.02)
	_mounting_channel(mounts, "Transit", Vector3(-10.6, 5.97, -7.4), 1.88)
	_mounting_channel(mounts, "Diner", Vector3(-10, 4.45, -27), 2.52)
	_mounting_channel(mounts, "Pier", Vector3(10.6, 6.8, -48), 2.66)
	for side in [-1, 1]:
		var ground := _box(skyline, Vector3(side * 60, -7.1, -51), Vector3(98, 1, 164), concrete)
		ground.rotation.x = -atan(GRADE)
		ground.layers = 2
	_box(skyline, Vector3(0, -16.1, -175), Vector3(250, 1, 110), concrete).layers = 2
	var towers := [
		[Vector3(-32, 0, -25), Vector3(16, 34, 18), Color("#4c6277"), AMBER],
		[Vector3(32, 0, -31), Vector3(16, 42, 18), Color("#496378"), CYAN],
		[Vector3(-34, 0, -49), Vector3(18, 47, 20), Color("#465976"), CYAN],
		[Vector3(35, 0, -55), Vector3(19, 49, 19), Color("#55566e"), AMBER],
		[Vector3(-22, 0, -77), Vector3(19, 47, 18), Color("#465d7a"), MAGENTA],
		[Vector3(23, 0, -79), Vector3(20, 55, 19), Color("#455c7a"), CYAN],
		[Vector3(-18, 0, -105), Vector3(14, 30, 15), Color("#405370"), AMBER],
		[Vector3(18, 0, -100), Vector3(12, 39, 15), Color("#47668c"), CYAN],
		[Vector3(-38, 0, -97), Vector3(17, 66, 14), Color("#3b506c"), CYAN],
		[Vector3(42, 0, -112), Vector3(19, 51, 17), Color("#425978"), MAGENTA],
	]
	for row in 2:
		for column in range(-5, 6):
			var height := 26.0 + 22.0 * (1.0 + sin(column * 75.0 + row * 15.0))
			var at := Vector3(column * 18.0 + row * 8, 0, -147 - row * 29)
			towers.append([at, Vector3(15, height, 16), Color("#425976"), ICE])
	_build_salesforce(skyline)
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
	at.y = maxf(at.z * GRADE - 2.4, -16.1)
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


func _build_salesforce(parent: Node3D) -> void:
	var tower := _group(parent, "SalesforceTower", Vector3(6.4, -15.8, -124))
	var skin := _curtain(Color("#628399"), ICE, 91.0)
	skin.set_shader_parameter("rounded", true)
	var radius := 7.0
	for tier in 8:
		var drum := CylinderMesh.new()
		drum.height = 8.4
		drum.bottom_radius = radius
		radius -= tier * tier * 0.024
		drum.top_radius = radius
		drum.radial_segments = 40
		var at := Vector3.UP * (4.2 + tier * 8.4)
		_part(tower, drum, at, skin)
		_cylinder(tower, at + Vector3.UP * 4.2, radius + 0.04, 0.12,
			cyan_light if tier >= 6 else silver, 40)
	for band in 8:
		_cylinder(tower, Vector3.UP * (64.2 + band * 0.36), 4.15 - band * 0.05, 0.1, cyan_light, 40)


func _build_spire(parent: Node3D) -> void:
	var spire := _group(parent, "TransamericaSpire", Vector3(-3.0, -15.8, -104))
	var landmark := "res://assets/models/landmarks/transamerica_spire.glb"
	if ResourceLoader.exists(landmark):
		_model(spire, load(landmark), Vector3.ZERO).scale = Vector3.ONE * 0.207
		for level in [2.0, 23.0, 39.0]:
			_omni(spire, Vector3(0, level, 7.0), ICE, 45.0, 13.0, 0.015)
		_sphere(spire, Vector3(0, 53.9, 0), Vector3.ONE * 0.4, headlight)
		return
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


func _model(parent: Node3D, asset: PackedScene, at: Vector3, yaw := 0.0) -> Node3D:
	var model := asset.instantiate() as Node3D
	parent.add_child(model)
	model.position = at
	model.rotation.y = yaw
	return model


func _build_overhead_lines(parent: Node3D) -> void:
	for z in [0.0, -17.0, -35.0, -54.0]:
		var midpoint := Vector3(0, z * GRADE + 6.75, z)
		for side in [-1, 1]:
			var anchor := midpoint + Vector3(11.15 * side, 0.82, 0)
			var clip := midpoint + Vector3(3.2 * side, 0, 0)
			_link(parent, anchor, clip, 0.018, dark_metal)
			_link(parent, clip, midpoint, 0.018, dark_metal)
			_cylinder(parent, clip, 0.064, 0.19, silver)
	for x in [-3.2, 3.2]:
		var start := Vector3(x, 6.75, 0.0)
		_link(parent, start, start + Vector3(0, -54.0 * GRADE, -54.0), 0.024, dark_metal)


func _light_lantern(lamp: Node3D, side: float) -> void:
	_omni(lamp, Vector3(0, 3.34, 0), Color("#ffb468"), 2.2, 6.0, 0.45)
	var beam := _spot(lamp, Vector3(-side * 0.24, 3.14, 0), Vector3(-side * 3.7, 0, 0.3),
		Color("#ffbc73"), 12.0, 12, 59, 0.24)
	_near_shadows(beam)


func _build_street_furniture() -> void:
	var fixtures := _group(self, "StreetFixtures")
	var trees := StreetTrees.new()
	const ROWS := [-2.5, -10.0, -22.8, -38.0, -53.0, -67.0]
	const WEST := [&"TransitSpreading", &"TransitVase", &"DinerCompact", &"Spreading", &"Windswept", &"Vase"]
	const EAST := [&"HotelWindswept", &"Compact", &"Vase", &"Windswept", &"Compact", &"Spreading"]
	_build_overhead_lines(fixtures)
	for side in [-1.0, 1.0]:
		var warm: bool = side < 0
		for row in [2.0, -15.0, -34.0, -57.0, -78.0]:
			var z: float = row + (0.0 if warm else 3.2)
			var foot := Vector3(side * 7.9, z * GRADE + 0.15, z)
			var lamp := _model(fixtures, LANTERN, foot)
			_light_lantern(lamp, side)
		for index in ROWS.size():
			var row: float = ROWS[index]
			var z: float = row + (0.0 if warm else -0.9)
			if not warm and row == -2.5:
				z = SHOP_Z - 2.8
			var tree := trees.create(WEST[index] if warm else EAST[index])
			tree.name = "StreetTree%s%d" % ["West" if warm else "East", index]
			fixtures.add_child(tree)
			tree.position = Vector3(side * 8.74, z * GRADE + 0.14, z)
			# Face the long limbs toward the street, away from the awnings.
			tree.rotation.y = (PI if warm else 0.0) + 0.16 * sin(z)
			tree.scale = Vector3.ONE * (1.11 + 0.18 * sin(row))
			var grate := _cylinder(fixtures, tree.position + Vector3.UP * 0.025,
				0.58 * tree.scale.x, 0.08, dark_metal)
			grate.rotation.x = -atan(GRADE)
		for row in [2.4, -20.5, -46.0]:
			var z: float = row - (9.0 if warm else 0.0)
			_model(fixtures, HYDRANT, Vector3(side * 8.03, z * GRADE + 0.16, z), -side * PI / 2)
	_build_shelter(fixtures)
	_build_curbside_props(fixtures)
	var heritage := "res://assets/models/vehicles/heritage_cable_car.glb"
	if ResourceLoader.exists(heritage):
		var tram := _group(fixtures, "CableCar", Vector3(-2.0, -25.0 * GRADE, -25.0))
		tram.rotation.x = -atan(GRADE)
		_model(tram, load(heritage), Vector3.ZERO, PI)
		_omni(tram, Vector3(0, 1.55, 4.35), Color("#ffca8c"), 3.7, 6.0, 0.65)


func _build_curbside_props(parent: Node3D) -> void:
	var locations := {
		"neighborhood_newsrack": [Vector2(-8.25, -1.1), Vector2(8.25, -25.5)],
		"bay_transit_bench": [Vector2(-8.35, -12.9), Vector2(8.35, -29)],
		"curbside_ev_charger": [Vector2(8.03, -6.1), Vector2(-8.03, -32)],
		"curbside_bike_dock": [Vector2(-8.1, -4.0), Vector2(-8.1, -5.1)],
		"coastal_pocket_planter": [Vector2(10.35, 2.4), Vector2(-10.35, -6.5),
			Vector2(10.35, -15.6), Vector2(-10.35, -24.5), Vector2(10.35, -33.6)],
	}
	for prop in locations:
		var path := "res://assets/models/props/%s.glb" % prop
		if not ResourceLoader.exists(path):
			continue
		var asset := load(path) as PackedScene
		for location: Vector2 in locations[prop]:
			var at := Vector3(location.x, location.y * GRADE + 0.18, location.y)
			var item := _model(parent, asset, at)
			item.basis = Basis(Vector3.RIGHT, -atan(GRADE)) * Basis(Vector3.UP, signf(at.x) * PI / 2)
	var parked := "res://assets/models/vehicles/civilian_electric_hatchback.glb"
	if ResourceLoader.exists(parked):
		var hatchback := _model(parent, load(parked), Vector3(6.13, -14 * GRADE, -14))
		hatchback.rotation.x = -atan(GRADE)


func _build_shelter(parent: Node3D) -> void:
	var z := -19.4
	var shelter := _group(parent, "TransitShelter", Vector3(-9.25, z * GRADE + 0.18, z))
	var transit := "res://assets/models/props/coastal_transit_shelter.glb"
	if ResourceLoader.exists(transit):
		shelter.rotation.x = -atan(GRADE)
		_model(shelter, load(transit), Vector3.ZERO, -PI / 2)
		_omni(shelter, Vector3(0, 2.2, 0), ICE, 1.45, 4.2, 0.24)
		return
	for post in [-2.1, 0.0, 2.1]:
		var base := Vector3(-0.82, post * GRADE - 0.04, post)
		_link(shelter, base, Vector3(-0.82, 2.82, post), 0.074, silver)
		_link(shelter, Vector3(-0.82, 2.1, post), Vector3(0.54, 2.82, post), 0.045, silver)
	_box(shelter, Vector3(-0.89, 1.53, 0), Vector3(0.05, 2.35, 4.25), glass)
	_box(shelter, Vector3(0, 2.8, 0), Vector3(2.1, 0.12, 4.65), dark_metal)
	_box(shelter, Vector3(1.03, 2.76, 0), Vector3(0.065, 0.045, 4.6), cyan_light)
	for slat in 5:
		_box(shelter, Vector3(-0.62 + slat * 0.1, 0.5, 0), Vector3(0.087, 0.06, 2.8), gold)
	for leg in [-1.15, 1.15]:
		_link(shelter, Vector3(-0.4, leg * GRADE - 0.03, leg),
			Vector3(-0.4, 0.5, leg), 0.056, silver)
	_omni(shelter, Vector3(0, 2.5, 0), ICE, 1.45, 4.2, 0.24)


func _build_vehicle() -> void:
	var car := _group(self, "ApexEV", Vector3(1.83, GRADE * 2.55, 2.55))
	# Pitch the whole contact plane before applying the car's local heading.
	car.basis = Basis(Vector3.RIGHT, -atan(GRADE)) * Basis(Vector3.UP, -0.13)
	# Seat the rounded tread 12 mm into the contact plane under load.
	_model(car, COUPE, Vector3.DOWN * 0.012).scale = Vector3(0.91, 1.08, 1.08)
	var occlusion := ShaderMaterial.new()
	occlusion.shader = preload("res://shaders/lookdev_ev_contact.gdshader")
	var footprint := PlaneMesh.new()
	footprint.size = Vector2(3.3, 5.6)
	var contact := _part(car, footprint, Vector3.UP * 0.004, occlusion)
	contact.layers = 2
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [-1.0, 1.0]:
		_spot(car, Vector3(side * 0.62, 0.68, -2.52), Vector3(side * 1.7, -0.95, -19),
			ICE, 18.0, 27.0, 22.0, 0.52)
	_omni(car, Vector3(0, 0.72, 2.31), RED, 0.18, 3.2, 0.08)


func _build_drone() -> void:
	var drone := _group(self, "SFPDPatrolDrone", Vector3(-2.25, 7.25, -15.0))
	drone.rotation = Vector3(0.10, -0.20, -0.12)
	var patrol := "res://assets/models/drones/police_searchlight_drone.glb"
	if ResourceLoader.exists(patrol):
		_model(drone, load(patrol), Vector3.ZERO, PI).scale = Vector3.ONE * 1.45
		return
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
) -> SpotLight3D:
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
	return light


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
