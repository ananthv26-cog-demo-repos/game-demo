extends Node

const Fitout := preload("res://scenes/interiors/fitout.gd")
const STEEL := "667180"
const DARK := "333b48"
const ZINC := "b5bec2"
const PRINTS := "res://assets/textures/billboards/"
const SCREENS := {
	"chorus": Color("49dfff"),
	"lucidcast": Color("ff6dcb"),
	"orbital": Color("ffb875"),
	"second_self": Color("7dffbc"),
}

# Nearby cross streets, pole XZ, heading of the +Z face, campaigns on each side.
# Keep the mast on the lot, not the centerline, and the long edge across traffic.
const POSTERS := [
	["LombardSteiner", Vector2(-3740, -533), -80.6, "microclimate", "surf"],
	["LombardFranklin", Vector2(-2807, -688), -80.6, "kindred", "sunset"],
	["ColumbusLeavenworth", Vector2(-2144, -1329), -130.1, "coffee", "heartware"],
	["ColumbusMason", Vector2(-1611, -869), -130.7, "radio", "parcel"],
	["MissionMain", Vector2(-37, 292), -44.8, "orbital", "kindred"],
	["MissionThird", Vector2(-714, 970), -44.8, "auditowl", "second_self"],
	["MissionSeventh", Vector2(-1437, 1703), -44.8, "meatspace", "volt"],
	["SixteenthMission", Vector2(-2156, 3263), -85.3, "heartware", "lucidcast"],
	["SixteenthBryant", Vector2(-1322, 3224), -85.3, "parcel", "sol"],
]
const BULLETINS := [
	["HarrisonThird", Vector2(-224, 1302), -44.8, "chorus", "orbital"],
	["HarrisonFifth", Vector2(-575, 1701), -44.8, "meatspace", "auditowl"],
	["FolsomSixth", Vector2(-980, 1791), -44.8, "kindred", "chorus"],
	["SeventhRamp", Vector2(-906, 2229), 45.3, "second_self", "parcel"],
	["TownsendFourth", Vector2(-155, 2101), -44.8, "ball", "orbital"],
	["MissionPlum", Vector2(-2125, 2444), -21.4, "lucidcast", "microclimate"],
	["FourteenthFolsom", Vector2(-1863, 2909), -85.3, "radio", "luna"],
]
var prints: Dictionary[String, ShaderMaterial] = {}


func install(id: String, district: Node3D) -> void:
	var world := get_parent()
	for large in [false, true]:
		for site in BULLETINS if large else POSTERS:
			var point: Vector2 = site[1]
			if world.data.district_at(point).id != id:
				continue
			var sign := Node3D.new()
			sign.name = site[0]
			sign.add_to_group(&"sf_billboard")
			sign.position = Vector3(point.x, world.ground_height(point), point.y)
			sign.rotation_degrees.y = site[2]
			_build(sign, large, site[3], site[4])
			district.add_child(sign)
	if not world.clock.minute_changed.is_connected(_time):
		world.clock.minute_changed.connect(_time)
	_time(world.clock.weekday, world.clock.minute)


func _time(_day: int, minute: int) -> void:
	var night := smoothstep(300, 435, abs(minute - 720))
	for mat in prints.values():
		mat.set_shader_parameter("night", night)
	for sign in get_tree().get_nodes_in_group(&"sf_billboard"):
		sign.get_node("Spill").light_energy = 1.4 * night
		sign.get_node("ReverseSpill").light_energy = 1.4 * night


func _build(sign: Node3D, large: bool, front: String, back: String) -> void:
	var kit := Fitout.new(sign)
	var size := Vector2(14.63, 4.27) if large else Vector2(9.75, 3.05)
	var sill := 8.2 if large else 5.8
	var center := Vector3.UP * (sill + size.y * 0.5)
	if large:
		_monopole(kit, sill)
	else:
		_trestle(kit, sill)
	kit.solid("metal", center, Vector3(size.x + 0.18, size.y + 0.18, 0.48), DARK)
	kit.part("metal", Vector3.UP * (sill - 0.24), Vector3(size.x, 0.3, 0.62), STEEL)
	kit.part("metal", Vector3.UP * (sill + size.y + 0.09), Vector3(size.x + 0.25, 0.07, 0.6), ZINC)
	_service_deck(kit, size, sill)
	for side: int in [-1, 1]:
		var art := front if side == 1 else back
		_face(sign, art, center + Vector3.BACK * side * 0.255, size, side)
		var tag := Vector3(0, sill - 0.44, side * 0.96)
		kit.part("metal", tag, Vector3(1.57, 0.52, 0.06), ZINC)
		_face(sign, "plate" if large else "small_plate", tag + Vector3.BACK * side * 0.04,
			Vector2(1.5, 0.47), side)
		# New cabinets reuse the print catwalk, but don't need floodlights.
		if art in SCREENS:
			kit.part("metal", Vector3(0, sill - 0.14, side * 0.96), Vector3(size.x, 0.08, 0.06), DARK)
			kit.part(Fitout.LIGHT, Vector3(0, sill - 0.14, side * 1.0),
				Vector3(size.x - 0.08, 0.035, 0.025), SCREENS[art].to_html(false))
		_spill(sign, art, sill, side)
		for i in 6:
			kit.part("metal", Vector3(0, sill - 0.13, side * (0.34 + i * 0.108)),
				Vector3(size.x, 0.06, 0.084), STEEL)
		for i in 7:
			var x := size.x * (i - 3) / 6.15
			kit.part("metal", Vector3(x, sill - 0.21, side * 0.58), Vector3(0.07, 0.1, 1.1), ZINC)
			if i % 2 and art not in SCREENS:
				var lamp := Vector3(x, sill - 0.09, side * 1.08)
				var tilt := Vector3(-side * 0.49, 0, 0)
				kit.part("metal", lamp, Vector3(0.63, 0.16, 0.27), DARK, "box", tilt)
				kit.part(Fitout.LIGHT, lamp + Vector3.UP.rotated(Vector3.RIGHT, tilt.x) * 0.083,
					Vector3(0.55, 0.015, 0.21), "ffe6be", "box", tilt)
	kit.finish()
	for child in sign.get_children():
		if child is GeometryInstance3D:
			child.visibility_range_end = 390.0
			child.visibility_range_end_margin = 30.0


func _spill(sign: Node3D, art: String, sill: float, side: int) -> void:
	var spill := OmniLight3D.new()
	spill.name = "Spill" if side > 0 else "ReverseSpill"
	spill.position = Vector3(0, sill - 1.1, side * 1.65)
	spill.light_color = SCREENS.get(art, Color("ffd8aa"))
	spill.omni_range = sill + 3.0
	spill.omni_attenuation = 1.25
	spill.light_volumetric_fog_energy = 0.0
	spill.distance_fade_enabled = true
	spill.distance_fade_begin = 48.0
	spill.distance_fade_length = 36.0
	sign.add_child(spill)


func _service_deck(kit: Fitout, size: Vector2, sill: float) -> void:
	# Return grating and safety rails join the two walks around each end.
	for end: int in [-1, 1]:
		var edge := Vector3(end * size.x * 0.5, sill - 0.13, 0)
		var out := Vector3.RIGHT * end
		for i in 7:
			kit.part("metal", edge + out * (0.05 + i * 0.11), Vector3(0.086, 0.06, 1.89), STEEL)
		for z: float in [-0.94, 0.94]:
			var corner := edge + Vector3.BACK * z
			kit.part("metal", corner + out * 0.2 + Vector3.DOWN * 0.08, Vector3(1.15, 0.1, 0.08), DARK)
			for x in [0.0, 0.72]:
				kit.part("metal", corner + out * x + Vector3.UP * 0.5, Vector3(0.045, 1.1, 0.045), ZINC)
			for y in [0.5, 1.04]:
				kit.part("metal", corner + out * 0.36 + Vector3.UP * y, Vector3(0.72, 0.042, 0.042), ZINC)
		for y in [0.5, 1.04]:
			kit.part("metal", edge + out * 0.72 + Vector3.UP * y, Vector3(0.042, 0.042, 1.9), ZINC)
		# End channel, with horizontal fixing cleats down the exposed cabinet.
		kit.part("metal", edge + out * 0.1 + Vector3.UP * (0.13 + size.y * 0.5),
			Vector3(0.04, size.y, 0.32), STEEL)
		for i in 6:
			kit.part("metal", edge + out * 0.13 + Vector3.UP * (0.13 + size.y * i / 5),
				Vector3(0.045, 0.065, 0.48), ZINC)


func _face(sign: Node3D, art: String, at: Vector3, size: Vector2, side: int) -> void:
	if not prints.has(art):
		var mat := ShaderMaterial.new()
		mat.shader = preload("billboard.gdshader")
		mat.set_shader_parameter("print_map", load(PRINTS + art + ".jpg"))
		mat.set_shader_parameter("screen", art in SCREENS)
		mat.set_shader_parameter("relief", preload("res://assets/textures/concrete/nor_gl.png"))
		mat.set_shader_parameter("rough", preload("res://assets/textures/concrete/rough.jpg"))
		mat.set_shader_parameter("dielectric", preload("res://assets/textures/interiors/dielectric.png"))
		prints[art] = mat
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.material = prints[art]
	var face := MeshInstance3D.new()
	face.mesh = mesh
	face.position = at
	face.rotation.y = PI if side < 0 else 0.0
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign.add_child(face)


func _monopole(kit: Fitout, sill: float) -> void:
	kit.solid("concrete", Vector3.UP * 0.12, Vector3(1.78, 0.96, 1.78), "baaea1")
	kit.part("metal", Vector3.UP * sill / 2, Vector3(0.96, sill, 0.96), STEEL, "round")
	kit.block(Vector3.UP * sill / 2, Vector3(0.9, sill, 0.9))
	for y in [0.67, 1.02, sill - 1.8, sill - 0.46]:
		kit.part("metal", Vector3.UP * y, Vector3(1.31, 0.13, 1.31), DARK, "round")
	for i in 12:
		var bolt := Vector3(0.57, 0.77, 0).rotated(Vector3.UP, i * TAU / 12)
		kit.part("metal", bolt, Vector3(0.084, 0.13, 0.084), ZINC, "round")
	for side: int in [-1, 1]:
		kit.part("metal", Vector3(2.5 * side, sill - 1.1, 0), Vector3(5.27, 0.2, 0.3),
			STEEL, "box", Vector3(0, 0, side * 0.31))
		kit.part("metal", Vector3(side * 0.23, sill * 0.58, 0.57), Vector3(0.045, sill * 0.78, 0.05), ZINC)
	for i in 20:
		kit.part("metal", Vector3(0, 1.62 + i * 0.32, 0.57), Vector3(0.46, 0.035, 0.045), ZINC)


func _trestle(kit: Fitout, sill: float) -> void:
	for side: int in [-1, 1]:
		var foot := Vector3.RIGHT * side * 2.84
		var at := kit.parent.transform * foot
		foot.y = get_parent().ground_height(Vector2(at.x, at.z)) - at.y
		var height := sill - foot.y
		var post := foot + Vector3.UP * height * 0.5
		kit.solid("concrete", foot, Vector3(1.15, 1.36, 1.15), "c4bbab")
		kit.solid("metal", post, Vector3(0.32, height, 0.36), STEEL)
		for z in [-0.2, 0.2]:
			kit.part("metal", post + Vector3(0, 0, z), Vector3(0.48, height, 0.06), DARK)
		var brace := Vector3(0, 3.27, side * 0.12)
		var size := Vector3(7.1, 0.11, 0.08)
		var tilt := Vector3(0, 0, side * 0.66)
		kit.part("metal", brace, size, ZINC, "box", tilt)
		kit.block(brace, size, tilt)
