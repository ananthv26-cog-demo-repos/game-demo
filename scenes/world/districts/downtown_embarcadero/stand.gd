extends "kit.gd"

const Browsing := preload("browsing.gd")
const CLOTH := ["225649", "8a2c1b", "cd932f", "582937", "586838", "235b79"]
const SHOPPERS := ["Jae", "Nico", "Kai", "Sam", "Juneau", "Ida"]
const BROWSERS := [8, 0, 4, 2, 1, 3]
const CRATE := "b7dbeb"
var rng := RandomNumberGenerator.new()


func build(i: int, item: Array) -> void:
	rng.seed = 9900 + i
	var kiosk := prop("ferry_plaza_market_kiosk", Vector3.ZERO)
	var shell: MeshInstance3D = kiosk.find_children("*", "MeshInstance3D")[0]
	var source := shell.get_active_material(0) as StandardMaterial3D
	var canvas := ShaderMaterial.new()
	canvas.shader = preload("canvas.gdshader")
	canvas.set_shader_parameter("base", source.albedo_texture)
	canvas.set_shader_parameter("relief", source.normal_texture)
	canvas.set_shader_parameter("surface", source.roughness_texture)
	canvas.set_shader_parameter("stripe", Color(CLOTH[i]))
	shell.material_override = canvas
	block(Vector3(0, 1, 0), Vector3(2.8, 2, 1.72))
	block(Vector3(0, 0.47, 1.23), Vector3(2.66, 0.94, 0.68))
	var shade := Decal.new()
	shade.texture_albedo = preload("res://assets/textures/downtown/shade.png")
	shade.size = Vector3(5.3, 0.48, 4.5)
	shade.position.z = 0.34
	shade.normal_fade = 0.7
	parent.add_child(shade)
	_banner(i)
	_garland(i)
	var stock := new(parent.get_node("../Counter"))
	stock.rng = rng
	stock._display(i, Color(item[2]))
	stock._flowers(Vector3(-1.56, 0, 0.94), i)
	stock.finish()
	finish()
	parent = parent.get_parent()
	for batch: MultiMeshInstance3D in parent.find_children("*", "MultiMeshInstance3D", true, false):
		batch.visibility_range_end = 68


func staff(i: int, item: Array) -> void:
	var farmer := resident(i + 3, item[0], "farmer", item[3], "We'll be here next Saturday too.",
		Vector3(1.83, 0.08, 0.48), Vector3(0, 0, 0.88), PI)
	Browsing.new().fit(farmer, i + 3, i * 7)
	var browse := -0.89 if i % 2 else 0.91
	var shopper := resident(BROWSERS[i], SHOPPERS[i], "shopper", "Have you tried the " + item[1].to_lower() + "?",
		"I'll grab one for the ride home.", Vector3(browse, 0.1, rng.randf_range(2.0, 2.17)),
		Vector3(-browse * rng.randf_range(0.77, 1.64), 0, 0.04), 0.0)
	Browsing.new().fit(shopper, BROWSERS[i], i * 7 + 5)


func _garland(i: int) -> void:
	var post := Vector3(1.26 if i >= 3 else -1.26, 3.83, 0.68)
	beam(post, Vector3(post.x, 0, post.z), 0.05, "716454")
	if i < 3:
		return
	var last := post
	for j in range(1, 15):
		var t := j / 14.0
		var p := post + Vector3(0, -0.63 * sin(PI * t), t * 4.64)
		beam(last, p, 0.015)
		if j % 2:
			part(METAL, p - Vector3.UP * 0.049, Vector3(0.043, 0.098, 0.043), INK, "round")
			part(LIGHT, p - Vector3.UP * 0.125, Vector3(0.086, 0.104, 0.086), "ffcd80", "oval")
		last = p


func _banner(i: int) -> void:
	for side in [-1, 1]:
		var z: float = side * 0.95
		for x in [-1.12, 1.12]:
			beam(Vector3(x, 2.43, z), Vector3(x, 2.0, z), 0.022, "92886a")
			beam(Vector3(x, 2.42, z), Vector3(x, 2.46, z * 0.72), 0.023)
		_print(i, Vector3(0, 2.17, z), PI if side < 0 else 0.0, false)


func _print(i: int, pos: Vector3, yaw: float, price: bool) -> void:
	var board := MeshInstance3D.new()
	board.name = "Price" if price else "Banner"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.32, 0.24) if price else Vector2(2.38, 0.595)
	var mat := _finish_material(HIDE)
	mat.uv1_triplanar = false
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3(0.328 if price else 0.998, 0.123, 1.0)
	mat.uv1_offset = Vector3(0.001, i * 0.125 + 0.001, 0)
	if price:
		mat.uv1_offset = Vector3((i % 3) * 0.332 + 0.002, 0.751 + (i / 3) * 0.125, 0)
	mat.albedo_texture = preload("res://assets/textures/downtown/farm_stands.jpg")
	mat.normal_scale = 0.17
	mat.roughness = 0.95
	quad.material = mat
	board.mesh = quad
	board.position = pos
	board.rotation.y = yaw
	board.visibility_range_end = 65
	parent.add_child(board)


func _display(i: int, fruit: Color) -> void:
	var counter := 0.71 + 0.04 * (i % 3)
	for x in [-1.18, 0, 1.18]:
		for z in [1.01, 1.49]:
			part(OAK, Vector3(x, counter * 0.5, z), Vector3(0.078, counter, 0.078), CRATE)
	part(OAK, Vector3(0, counter, 1.25), Vector3(2.7, 0.058, 0.69), CRATE)
	for j in range(-1, 2):
		var x := j * 0.875
		var y := counter + 0.047
		_crate(Vector3(x, y, 1.25), CRATE)
		if j != i % 3 - 1:
			for k in 2 + ((i + j + 1) % 2):
				_crate(Vector3(x + rng.randf_range(-0.04, 0.04), 0.01 + k * 0.209, 1.22),
					"879fab" if (j + k) % 2 else "9eaab3")
		for k in 46:
			var level := k >= 28
			var col := k - 28 if level else k
			var width := 6 if level else 7
			var pos := Vector3(x + (col % width - 0.5 * (width - 1)) * 0.111,
				y + (0.233 if level else 0.15), 1.25 + (floorf(col / width) - (1.0 if level else 1.5)) * 0.116)
			pos += Vector3(rng.randf(), rng.randf(), rng.randf()) * 0.025 - Vector3.ONE * 0.0125
			var tint := fruit.lerp(Color("f7ae4c"), rng.randf_range(0.0, 0.36)).darkened(rng.randf() * 0.32)
			var size := rng.randf_range(0.092, 0.117)
			var stretch: float = [1.19, 1.0, 0.83, 1.06, 0.94, 1.31][i]
			part(HIDE, pos, Vector3(size, size * stretch, size), tint.to_html(false), "oval",
				Vector3(rng.randf_range(-0.45, 0.45), 0, rng.randf_range(-0.5, 0.5)))
			if level and k % 3 == 0:
				part(WALNUT, pos + Vector3.UP * 0.06, Vector3(0.009, 0.041, 0.01), "654a29")
				part(HIDE, pos + Vector3(0.029, 0.071, 0), Vector3(0.079, 0.015, 0.041),
					"77933e", "oval", Vector3(0, rng.randf(), 0.31))
	var card_x := 0.88 * (i % 3 - 1)
	part(OAK, Vector3(card_x, counter + 0.26, 1.58), Vector3(0.025, 0.52, 0.024), CRATE)
	_print(i, Vector3(card_x, counter + 0.42, 1.595), 0, true)


func _crate(center: Vector3, wood: String) -> void:
	part(OAK, center, Vector3(0.84, 0.038, 0.61), wood)
	for side in [-1, 1]:
		for end in [-1, 1]:
			part(OAK, center + Vector3(0.375 * side, 0.1, 0.255 * end), Vector3(0.052, 0.2, 0.054), wood)
		for k in 3:
			var h := 0.034 + 0.066 * k
			part(OAK, center + Vector3(0.412 * side, h, 0), Vector3(0.02, 0.05, 0.6), wood)
			part(OAK, center + Vector3(0, h, 0.295 * side), Vector3(0.83, 0.05, 0.024), wood)


func _flowers(at: Vector3, i: int) -> void:
	part(METAL, at + Vector3.UP * 0.24, Vector3(0.48, 0.48, 0.48), "abb8ad", "pot")
	block(at + Vector3.UP * 0.26, Vector3(0.47, 0.52, 0.47))
	for n in 22:
		var tip := at + Vector3(rng.randf_range(-0.31, 0.31), rng.randf_range(0.71, 1.08), rng.randf_range(-0.28, 0.28))
		beam(at + Vector3.UP * 0.23, tip, 0.014, "69964a", WALNUT)
		part(HIDE, tip - Vector3.UP * 0.19, Vector3(0.085, 0.27, 0.035), "618640", "oval",
			Vector3(rng.randf(), rng.randf(), rng.randf()))
		for k in 6:
			var a := k * TAU / 6
			var color: String = ["ffc023", "fff4ce", "fb7457"][(n / 6 + i) % 3]
			part(HIDE, tip + Vector3(cos(a), sin(a), 0.0) * 0.045, Vector3(0.085, 0.05, 0.04),
				color, "oval", Vector3(0.0, 0.0, a))
		part(HIDE, tip, Vector3.ONE * 0.066, "633917", "oval")
