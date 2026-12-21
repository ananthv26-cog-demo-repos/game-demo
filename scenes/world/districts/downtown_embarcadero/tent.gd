extends "stand.gd"

# Each row of the print atlas contains six different sellers of one product.
const GOODS := ["nectarines", "sourdough", "local honey", "cut flowers", "citrus", "farmstead cheese",
	"artichokes", "drip coffee", "carrots", "bay oysters", "marmalade", "red onions", "crusty rolls",
	"orchard fruit", "pickles", "baby greens", "juice", "Hass avocados", "kettle soup"]
const COLORS := ["e36729", "d09a58", "c68126", "ffe278", "fcbc18", "f6da96", "80913f", "572e18",
	"ff7f22", "978a78", "c84120", "922654", "d89c50", "ce4232", "92a536", "4f812c", "f99a25",
	"3c4a23", "d66b42"]
const SAILS := ["f8f1dd", "f1ede6", "fffcf1", "e3ddc8", "dbdfe6", "eee2c6", "962f2e",
	"325f85", "276b62", "d49637", "62704d", "21455c"]
# Reserve the bike helmet and puffer for the orchard carts.
const CREW := [5, 4, 3, 8, 1, 0, 7]
const NAMES := ["Allie", "Bailey", "Kay", "Chloë", "Reyes", "Jesse", "Al", "Miko", "Teo", "Alex",
	"José", "Jun", "Avi", "Jay", "Lou", "Cam", "Tess", "Jin", "Vic", "Jayden", "Ira", "CJ", "Dana",
	"Kris", "Tao", "Sunny", "Mel", "Lex", "Kit", "Sky", "Rory", "Angie", "Asha", "Jude", "Gray",
	"Remy", "Val", "Ash", "Morgan", "Mo", "Lee", "Ivy", "Adi", "Jean", "Ro", "Paz", "Sid", "Jo"]


func _label(index: int) -> int:
	# Coprime stride interleaves the atlas without repeating a banner.
	return (index * 31 + 7) % (GOODS.size() * 6)


func set_up(index: int, roof: ArrayMesh, zone: String) -> void:
	rng.seed = 5738 + index
	var label := _label(index)
	var kind := label / 6
	var color: String = SAILS[rng.randi_range(0, SAILS.size() - 1)]
	var street := zone in ["Steuart", "Corner"]
	var crossing := street or zone == "Crossing"
	if crossing:
		color = SAILS[6 + index % 6] if index % 3 != 1 else SAILS[0]
	_shelter(color, roof, crossing)
	if street:
		_bunting(index)
	var shade := Decal.new()
	shade.texture_albedo = preload("res://assets/textures/downtown/shade.png")
	shade.size = Vector3(5.2, 0.36, 5.3)
	shade.distance_fade_enabled = true
	shade.distance_fade_begin = 38
	parent.add_child(shade)
	_sign(label, Vector3(0, 2.28, 1.57), false)
	var stock := new(parent.get_node("../Counter"))
	stock.rng = rng
	stock._sign(label, Vector3(0.8 if index % 2 else -0.8, 1.14, 1.47), true)
	stock._counter(index, kind)
	stock.finish()
	finish()
	for batch: MultiMeshInstance3D in parent.get_parent().find_children("*", "MultiMeshInstance3D", true, false):
		batch.visibility_range_end = 310 if batch.multimesh.mesh is BoxMesh else 32
		batch.visibility_range_end_margin = 4


func _shelter(color: String, roof: ArrayMesh, crossing: bool) -> void:
	var canvas := MeshInstance3D.new()
	canvas.mesh = roof
	var fabric := _finish_material(HIDE)
	fabric.albedo_color = Color(color)
	fabric.albedo_texture = preload("res://assets/textures/concrete/diff.jpg")
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	fabric.normal_scale = 0.24
	canvas.material_override = fabric
	canvas.position.y = 2.51
	canvas.scale.y = rng.randf_range(0.85, 1.21)
	canvas.visibility_range_end = 310
	parent.add_child(canvas)
	part(METAL, Vector3(0, 2.6, 1.7), Vector3(1.35, 0.065, 0.31), INK)
	part(LIGHT, Vector3(0, 2.56, 1.8), Vector3(1.29, 0.018, 0.055), "ffe7c5")
	lamp(Vector3(0, 1.98, 1.81), 3.65, "ffe8d7", 55 if crossing else 30)
	if crossing:
		part(LIGHT, Vector3(0, 2.39, -1.43), Vector3(1.05, 0.035, 0.055), "ffe7c5")
		lamp(Vector3(0, 2.12, -1.22), 3.4, "ffe8d7", 25)
	for side in [-1, 1]:
		for end in [-1, 1]:
			var foot := Vector3(1.44 * side, 0, 1.43 * end)
			part(METAL, foot + Vector3.UP * 1.25, Vector3(0.047, 2.54, 0.047), "dddcd9")
			part(HIDE, foot + Vector3.UP * 0.14, Vector3(0.19, 0.29, 0.19), INK)
			block(foot + Vector3.UP, Vector3(0.14, 2, 0.14))
			beam(foot + Vector3.UP * 1.97, Vector3(0.89 * side, 2.5, 1.43 * end), 0.033, "bbbbbb")
		part(METAL, Vector3(0, 2.42, 1.43 * side), Vector3(2.92, 0.044, 0.045), IVORY)
	if rng.randf() > 0.52:
		part(HIDE, Vector3(0, 1.45, -1.44), Vector3(2.88, 2.12, 0.016), color)
		block(Vector3(0, 1.2, -1.44), Vector3(2.9, 2.4, 0.055))
	else:
		for j in 3:
			_crate(Vector3(0.72, j * 0.208, -0.93), CRATE)
		block(Vector3(0.72, 0.31, -0.93), Vector3(0.85, 0.62, 0.62))


func _bunting(index: int) -> void:
	for side in [-1, 1]:
		beam(Vector3(side * 1.44, 2.42, 1.43), Vector3(side * 1.44, 4.26, 1.43), 0.037)
	var last := Vector3(-1.44, 4.26, 1.43)
	for j in 6:
		var t := (j + 1) / 6.0
		var point := Vector3(2.88 * t - 1.44, 4.26 - sin(t * PI) * 0.29, 1.43)
		beam(last, point, 0.019)
		var fabric: String = ["e44b33", "ffb528", "008889", "fdf1d1"][(index + j) % 4]
		var center := last.lerp(point, 0.5)
		part(HIDE, center - Vector3.UP * 0.22, Vector3(0.33, 0.44, 0.018), fabric,
			"box", Vector3(0.12 * sin(j), 0, atan2(point.y - last.y, point.x - last.x)))
		last = point


# Taut seams at the corners, sag between them and a folded hanging valance.
static func canopy() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		for j in 16:
			var a := j / 16.0
			var b := (j + 1) / 16.0
			var left := turn * Vector3((a - 0.5) * 3.08, -0.051 * sin(a * PI), 1.54)
			var right := turn * Vector3((b - 0.5) * 3.08, -0.051 * sin(b * PI), 1.54)
			var bottom_l := left + turn * Vector3(0, -0.28, 0.022 * sin(j * 1.9))
			var bottom_r := right + turn * Vector3(0, -0.28, 0.022 * sin((j + 1) * 1.9))
			for v in [left, Vector3.UP * 0.84, right, left, right, bottom_l, bottom_l, right, bottom_r]:
				st.set_uv(Vector2(v.x + v.z, v.y))
				st.add_vertex(v)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _sign(label: int, pos: Vector3, card: bool) -> void:
	var sign := MeshInstance3D.new()
	sign.name = "Price" if card else "Banner"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.33, 0.25) if card else Vector2(2.65, 0.745)
	var mat := _finish_material(HIDE)
	mat.uv1_triplanar = false
	mat.uv1_world_triplanar = false
	mat.albedo_texture = preload("res://assets/textures/downtown/vendor_row.jpg")
	var rect := Rect2(514, 2, 124, 92) if card else Rect2(2, 2, 508, 140)
	rect.position += Vector2(label % 6 * 640, label / 6 * 192)
	var pixels := mat.albedo_texture.get_size()
	mat.uv1_scale = Vector3(rect.size.x / pixels.x, rect.size.y / pixels.y, 1)
	mat.uv1_offset = Vector3(rect.position.x / pixels.x, rect.position.y / pixels.y, 0)
	mat.normal_scale = 0.12
	mat.metallic_specular = 0.04
	quad.material = mat
	sign.mesh = quad
	sign.position = pos
	sign.visibility_range_end = 26 if card else 105
	parent.add_child(sign)
	if card:
		part(OAK, pos - Vector3(0, 0.17, 0.021), Vector3(0.023, 0.4, 0.024), CRATE)


func _counter(index: int, kind: int) -> void:
	part(OAK, Vector3(0, 0.75, 1.05), Vector3(2.73, 0.085, 0.78), CRATE)
	block(Vector3(0, 0.4, 1.05), Vector3(2.73, 0.8, 0.78))
	var cloth: String = CLOTH[index % CLOTH.size()]
	if index % 3:
		part(HIDE, Vector3(0, 0.415, 1.05), Vector3(2.74, 0.763, 0.79), cloth)
	else:
		for side in [-1, 1]:
			for z in [0.75, 1.34]:
				part(OAK, Vector3(side * 1.28, 0.375, z), Vector3(0.069, 0.75, 0.069), CRATE)
			for k in 3:
				_crate(Vector3(side * 0.76, k * 0.208, 1.02), CRATE)
	for j in range(-1, 2):
		var at := Vector3(0.87 * j, 0.797, 1.06)
		if kind == 3:
			_flowers(at, index + j)
		elif kind in [7, 18]:
			_service(at, kind, j)
		elif kind in [2, 10, 14, 16]:
			_jars(at, kind)
		else:
			_crate(at, CRATE)
			_harvest(at, kind)


func _harvest(at: Vector3, kind: int) -> void:
	var cols := 6
	var rows := 4
	var size := Vector3(0.123, 0.129, 0.115)
	match kind:
		1, 5:
			cols = 3
			rows = 2
			size = Vector3(0.23, 0.153, 0.207)
		6, 15:
			cols = 4
			rows = 3
			size = Vector3(0.19, 0.245, 0.177)
		8:
			cols = 9
			rows = 2
			size = Vector3(0.078, 0.081, 0.256)
		9:
			size = Vector3(0.091, 0.071, 0.14)
			part(STONE, at + Vector3.UP * 0.09, Vector3(0.8, 0.15, 0.54), "ecfaff")
		17:
			size.y = 0.166
	for row in rows:
		for col in cols:
			var p := at + Vector3(((col + 0.5) / cols - 0.5) * 0.76,
				0.1 + size.y * 0.5, ((row + 0.5) / rows - 0.5) * 0.5)
			p += Vector3(rng.randfn(0, 0.016), rng.randfn(0, 0.018), rng.randfn(0, 0.012))
			var tint := Color(COLORS[kind]).lightened(rng.randf_range(-0.18, 0.12))
			var rot := Vector3(rng.randf_range(-0.27, 0.27), rng.randf_range(-0.23, 0.23), 0.17)
			part(HIDE, p, size * rng.randf_range(0.89, 1.15), tint.to_html(false),
				"round" if kind == 5 else "oval", rot)
			if kind == 1:
				for slash in [-1, 0, 1]:
					part(OAK, p + Vector3(0.048 * slash, 0.07, 0), Vector3(0.018, 0.012, 0.09),
						IVORY, "oval", Vector3(0, 0.45, 0))
			if kind in [6, 15]:
				for leaf in 4:
					var axis := Vector3.FORWARD.rotated(Vector3.UP, leaf * PI / 2)
					part(HIDE, p + axis * 0.084, Vector3(0.12, 0.215, 0.04), "83ac4b",
						"oval", Vector3(-0.44, leaf * PI / 2, 0.16))


func _jars(at: Vector3, kind: int) -> void:
	var h := 0.25 if kind == 16 else 0.16
	for row in 3:
		for col in 6:
			var p := at + Vector3((col - 2.5) * 0.13, h / 2 + 0.047 * row, (1 - row) * 0.16)
			if row:
				part(OAK, p - Vector3.UP * (h / 2 + 0.024 * row), Vector3(0.13, 0.047 * row, 0.16), CRATE)
			part(HIDE, p, Vector3(0.1, h, 0.1), COLORS[kind], "round")
			part(HIDE, p, Vector3(0.103, 0.059, 0.103), IVORY, "round")
			part(METAL, p + Vector3.UP * h / 2, Vector3(0.101, 0.025, 0.101), BRASS, "round")


func _service(at: Vector3, kind: int, j: int) -> void:
	var h := 0.54 if kind == 7 else 0.32
	var width := 0.3 if kind == 7 else 0.49
	if j <= 0:
		part(METAL, at + Vector3.UP * h / 2, Vector3(width, h, width), "e7ded3", "round")
		part(METAL, at + Vector3.UP * h, Vector3(width, 0.04, width), INK, "round")
		part(METAL, at + Vector3.UP * (h + 0.05), Vector3(0.074, 0.088, 0.074), INK, "round")
		for side in [-1, 1]:
			part(METAL, at + Vector3(side * width / 2, h * 0.7, 0), Vector3(0.14, 0.045, 0.08), INK)
	else:
		for stack in 4:
			for k in range(6 + stack):
				var height := 0.062 + 0.023 * k
				part(HIDE, at + Vector3((stack - 1.5) * 0.153, height, 0), Vector3(0.127, 0.12, 0.127), IVORY, "pot")


func populate(index: int) -> void:
	rng.seed = 82 + index
	var goods: String = GOODS[_label(index) / 6]
	var seller: int = CREW[index % CREW.size()]
	var intro := "Here for the %s? We only set up on Saturdays." % goods
	var x := rng.randf_range(0.4, 0.96) * (-1 if index % 3 else 1)
	var farmer := resident(seller, NAMES[index % NAMES.size()], "farmer", intro, "We'll be here next Saturday too.",
		Vector3(x, 0.14, 0.06), Vector3(-1.7 * x, 0, rng.randf_range(-0.19, 0.18)), PI + 0.25 * x)
	Browsing.new().fit(farmer, seller, index * 3)
	if index % 5 != 3:
		var browser: int = CREW[(index + 3) % CREW.size()]
		var shopper := resident(browser, NAMES[(index + 23) % NAMES.size()], "shopper", "Have you tried the %s?" % goods,
			"I'll grab one for the ride home.", Vector3(-x, 0.14, rng.randf_range(1.93, 2.28)),
			Vector3(1.58 * x, 0, 0.06), rng.randf_range(-0.55, 0.55))
		Browsing.new().fit(shopper, browser, index * 3 + 1)
	if index % 4 == 1:
		var walker: int = CREW[(index + 5) % CREW.size()]
		var visitor := resident(walker, NAMES[(index + 13) % NAMES.size()], "shopper", "I always take the long way around.",
			"I'll grab one for the ride home.", Vector3(-1.2, 0.16, 2.87),
			Vector3(rng.randf_range(4.3, 7.3), 0, 0), PI / 2)
		Browsing.new().fit(visitor, walker, index * 3 + 2)
	finish()
