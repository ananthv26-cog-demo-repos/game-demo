extends "res://scenes/interiors/fitout.gd"

const ACCENTS := {"bar": "ff5784", "shop": "91fbd4", "lobby": "54dae2", "office": "75baff", "apartment": "ff9a58"}

var accent: String
var luna: bool


func furnish(kind: String, venue: String, loft: bool) -> void:
	luna = venue == "Luna"
	accent = "b36bff" if luna else ACCENTS[kind]
	var service := kind in ["bar", "shop"]
	_architecture(kind, service, loft)
	if kind in ["bar", "apartment", "lobby"]:
		var center := Vector3(0, 0.012, -3.6)
		part("art/kilim", center, Vector3(4.36, 2.18, 1), "ffffff", "quad", Vector3(-PI / 2, 0.03, 0))
	if service or kind == "lobby":
		_counter(kind, venue)
	if kind == "bar":
		_stool(-2.46, -5.08, "bd6333", -0.62)
		_stool(-0.89, -5.33, "184e51", 0.09)
		_stool(0.8, -5.17, "226760", -0.43)
		_stool(2.4, -5.26, "a54234", 0.24)
		_bar_details()
		_lounge(-1, -2.1)
		_lounge(1, -2.1)
	elif kind == "shop":
		for side in [-1, 1]:
			_display(side * (3.14 if loft else 3.55))
	elif kind == "office":
		for x in [-2.45, 2.45]:
			for z in [-3.5, -6.65]:
				_desk(x, z)
	elif kind == "apartment":
		_bed()
		_lounge(-1, -3.5)
		_desk(3.15, -3)
		_plant(Vector3(-3.4, 0, -7.4))
	else:
		for side in [-1, 1]:
			_lounge(side, -3)
			_plant(Vector3(3.85 * side, 0, -6.3))
	finish()


func passage(venue: String) -> void:
	accent = ACCENTS.shop
	_counter("shop", venue, 1.92)
	_display(-0.95, -1.32)
	part("art/contours", Vector3(0, 2.64, -8.69), Vector3(6.45, 1.52, 1), "ffffff", "quad")
	for i in 21:
		part(OAK, Vector3((i-10) * 0.41, 3.52, -4.46), Vector3(0.12, 0.16, 8.85))
	for x in [-2.2, 0, 2.2]:
		_pendant(x, -6.2)
		_light(Vector3(x, 2.3, -6.2), "ffbd89", 2.1, 4)
	_plant(Vector3(3.51, 0, -1.02))
	_plant(Vector3(-3.51, 0, -1.02))
	_light(Vector3(0, 2.7, -1.8), accent, 2.5, 5)
	finish()


func _architecture(kind: String, service: bool, loft: bool) -> void:
	var gallery_y := 2.58 if service else 2.05
	var height := 1.52 if service else 2.42
	part(METAL, Vector3(0, gallery_y, -8.73), Vector3(6.58, height + 0.12, 0.12), BRASS)
	var print_key := gallery(kind, luna)
	part(print_key, Vector3(0, gallery_y, -8.65), Vector3(6.45, height, 1), "ffffff", "quad")
	for side in [-1, 1]:
		var x: float = side * (4.21 if loft else 4.75)
		part(WALNUT, Vector3(x, 0.6, -4.5), Vector3(0.12, 1.2, 8.6), "71685b")
		part(LIGHT, Vector3(x, 1.2, -4.5), Vector3(0.14, 0.024, 8.6), accent)
		part(METAL, Vector3(x, 0.09, -4.5), Vector3(0.16, 0.18, 8.6), BRASS)
		for i in (5 if loft else 9):
			part(OAK, Vector3(side * (3.44 + i * 0.16), 1.8, -8.65), Vector3(0.085, 3.6, 0.3))
		for i in (5 if loft else 7):
			part(OAK, Vector3(side * (2.8 + i * 0.29), 3.49, -4.5), Vector3(0.17, 0.22, 8.6))
		for z in [-2, -4.4, -6.8]:
			if kind == "bar" and side == 1 and z == -4.4:
				continue
			_pendant(side * 2.9, z)
		_plant(Vector3(side * (3.74 if loft else 3.96), 0, -7.75))
		_plant(Vector3(side * (3.58 if loft else 2.76), 0, -0.98))
		part(LIGHT, Vector3(side * 2.59, 3.55, -4.5), Vector3(0.05, 0.04, 8.5), IVORY)
	for j in 6:
		part(METAL, Vector3(0, 3.52, -1 - 1.4 * j), Vector3(5, 0.15, 0.08), INK)
	_light(Vector3(-2.84, 2.29, -4.4), "ffad63", 1.6, 3.45, true)
	_light(Vector3(-2.2, 2.4, -7.2), accent, 1.85, 3.6)
	_light(Vector3(2.25, 2.7, -6.8), "ffba80", 1.3, 3.7)
	_light(Vector3(3.5, 2.2, -2.2), "58caff", 1.25, 3.2)
	for x in [-1.65, 1.45]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(x, 3.28, -5.4)
		spot.rotation.x = -1.28
		spot.spot_range = 4.8
		spot.spot_angle = 28
		spot.light_color = Color("ffd59e")
		spot.light_energy = 4.5
		spot.shadow_enabled = true
		parent.add_child(spot)
		part(METAL, spot.position + Vector3.UP * 0.11, Vector3(0.18, 0.27, 0.18), INK, "round")


func _light(pos: Vector3, tint: String, energy: float, radius: float, shadows := false) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = Color(tint)
	light.light_energy = energy
	light.omni_range = radius
	light.shadow_enabled = shadows
	light.light_volumetric_fog_energy = 0.15
	parent.add_child(light)


func _pendant(x: float, z: float) -> void:
	part(METAL, Vector3(x, 3.16, z), Vector3(0.026, 0.88, 0.026), INK, "round")
	part(METAL, Vector3(x, 2.79, z), Vector3(0.18, 0.22, 0.18), BRASS, "round")
	part(LIGHT, Vector3(x, 2.58, z), Vector3(0.43, 0.4, 0.43), IVORY, "oval")
	for i in 3:
		part(METAL, Vector3(x, 2.55 + i * 0.065, z), Vector3(0.45, 0.017, 0.45), BRASS, "round")


func _plant(p: Vector3) -> void:
	part(STONE, p + Vector3.UP * 0.32, Vector3(0.76, 0.64, 0.76), "f1e9dc", "pot")
	part(METAL, p + Vector3.UP * 0.61, Vector3(0.78, 0.065, 0.78), BRASS, "round")
	part(WALNUT, p + Vector3.UP * 0.65, Vector3(0.69, 0.04, 0.69), INK, "round")
	block(p + Vector3.UP * 0.46, Vector3(0.6, 0.92, 0.6))
	for i in 26:
		var angle := Vector3(0.18 + i * 0.043, i * 2.4 + p.x, 0)
		var stem := Basis.from_euler(angle).y
		var base := p + Vector3.UP * 0.62
		var length := 1.16 - i * 0.029
		part(HIDE, base + stem * length * 0.5, Vector3(0.018, length, 0.018), "639032", "box", angle)
		part(HIDE, base + stem * length, Vector3(0.17, 0.71 + 0.18 * sin(i), 0.04), ["4baa63", "107849", "9ac840"][i % 3], "oval", angle)


func _marker(label: String, pos: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = label
	marker.position = pos
	parent.add_child(marker)
	return marker


func _counter(kind: String, venue: String, register_x := 0.0) -> void:
	var staff := _marker("Staff", Vector3(0, 0, -7.3))
	staff.rotation.y = PI
	if kind != "lobby":
		var counter := _marker("Counter", Vector3(register_x, 0, -5))
		counter.add_to_group("shop_counter")
		counter.set_meta("shop_type", "bar" if kind == "bar" else "gear")
		counter.set_meta("shop_name", venue)
		_marker("Patron1", Vector3(-1.6, 0, -4.9))
		_marker("Patron2", Vector3(1.6, 0, -4.9))
		_marker("Patron3", Vector3(-2, 0, -2.6))
		_stock(kind == "bar")
	solid(WALNUT, Vector3(0, 0.5, -6.2), Vector3(5.5, 1, 0.8))
	solid(STONE, Vector3(0, 1.05, -6.2), Vector3(5.8, 0.1, 1.05))
	for i in 54:
		part(OAK, Vector3(i * 0.1 - 2.65, 0.53, -5.78), Vector3(0.056, 0.88, 0.055))
	for y in [0.08, 0.94]:
		part(LIGHT, Vector3(0, y, -5.735), Vector3(5.5, 0.03, 0.04), accent)
	part(METAL, Vector3(0, 0.18, -5.72), Vector3(5.58, 0.075, 0.12), BRASS)
	_screen(Vector3(1.92, 1.1, -6.2))
	for x in [-2, 0, 2]:
		part(METAL, Vector3(x, 1.115, -6.05), Vector3(0.31, 0.03, 0.31), INK, "round")
		part(LIGHT, Vector3(x, 1.2, -6.05), Vector3(0.083, 0.16, 0.083), IVORY, "round")


func _stock(bar: bool) -> void:
	solid(WALNUT, Vector3(0, 0.39, -8.42), Vector3(6.4, 0.78, 0.65))
	for y in [0.8, 1.27, 1.74]:
		part(OAK, Vector3(0, y, -8.42), Vector3(6.5, 0.06, 0.68))
		part(LIGHT, Vector3(0, y, -8.068), Vector3(6.5, 0.024, 0.03), accent)
		if y > 1.7:
			continue
		for i in (32 if bar else 12):
			var x := -2.96 + i * (0.19 if bar else 0.53)
			var color: String = ["bb4e2b", "128881", "ffb24e", "544175"][int(i / 3.0) % 4]
			if bar:
				var variant := (i * i + int(y * 10) + i * 3) % 11
				if variant not in [3, 6]:
					_bottle(Vector3(x + 0.024 * sin(i), y + 0.03, -8.32 + 0.09 * cos(i)), variant)
			else:
				part(HIDE, Vector3(x, y + 0.2, -8.3), Vector3(0.45, 0.33, 0.4), color)
				part(METAL, Vector3(x, y + 0.16, -8.09), Vector3(0.18, 0.07, 0.02), BRASS)


func _display(x: float, z := -3.55) -> void:
	solid(METAL, Vector3(x, 0.35, z), Vector3(1.52, 0.7, 1.65), INK)
	part(OAK, Vector3(x, 0.74, z), Vector3(1.6, 0.1, 1.7))
	for i in 3:
		var p := Vector3(x + 0.48 * (i - 1), 1.12, z + 0.21)
		var color: String = ["e57934", "428789", "c9b680"][i]
		part(HIDE, p, Vector3(0.49, 0.75, 0.42), color, "oval")
		part(HIDE, p + Vector3(0, -0.09, 0.14), Vector3(0.4, 0.38, 0.22), INK, "oval")
		for dx in [-0.1, 0.1]:
			part(METAL, p + Vector3(dx, -0.05, 0.225), Vector3(0.045, 0.26, 0.044), BRASS)
		part(LIGHT, p + Vector3(0, -0.08, 0.25), Vector3(0.071, 0.03, 0.02), accent)
	block(Vector3(x, 1.05, z + 0.15), Vector3(1.45, 0.7, 0.72))


func _bottle(p: Vector3, variant: int) -> void:
	var h := 0.12 + 0.014 * variant
	var w := 0.14 - 0.007 * variant
	var neck := 0.06 + (variant % 4) * 0.019
	var color: String = ["59240f", "104431", "e59337", "187498", "7b2d36"][variant % 5]
	var profile := "box" if variant < 4 else "round"
	part(HIDE, p + Vector3.UP * h * 0.5, Vector3(w, h, w), color, profile)
	part(HIDE, p + Vector3.UP * h, Vector3(w, w * 0.8, w), color, "oval")
	part(HIDE, p + Vector3.UP * (h + neck * 0.5), Vector3(0.04, neck, 0.04), color, "round")
	part(METAL, p + Vector3.UP * (h + neck), Vector3(0.05, 0.034, 0.05), BRASS, "round")
	var paper := IVORY if variant % 2 else INK
	part(HIDE, p + Vector3.UP * h * 0.52, Vector3(w + 0.005, h * 0.52, w + 0.005), paper, profile)
	part(METAL, p + Vector3.UP * h * 0.63, Vector3(w + 0.01, 0.012, w + 0.01), BRASS, profile)


func _bar_details() -> void:
	var deck := preload("res://scenes/interiors/jukebox.gd").new()
	deck.name = "Jukebox"
	deck.luna = luna
	deck.position = Vector3(4.38, 0, -4.84)
	deck.rotation.y = -PI / 2
	parent.add_child(deck)
	for side in [-1, 1]:
		for z in ([-4.55, -6.74] if side == -1 else [-6.74]):
			var art := "art/luna_xan" if luna else "art/vinyl"
			if side == -1 and z == -6.74:
				art = "art/luna_menu" if luna else "art/menu"
			part(METAL, Vector3(side * 4.75, 2.22, z), Vector3(0.095, 1.75, 1.3), BRASS)
			part(art, Vector3(side * 4.69, 2.22, z), Vector3(1.19, 1.62, 1), "ffffff", "quad", Vector3(0, -side * PI / 2, 0))
	for i in 4:
		_bottle(Vector3(-1.65 + i * 0.176, 1.1, -6.42 + 0.13 * sin(i * 2)), [2, 8, 5, 9][i])
	for p in [Vector3(-0.7, 1.1, -5.86), Vector3(1.27, 1.1, -6.03), Vector3(2.75, 0.533, -2.2)]:
		part(HIDE, p, Vector3(0.2, 0.018, 0.2), "a53724", "round")
		part(METAL, p + Vector3.UP * 0.093, Vector3(0.105, 0.17, 0.105), BRASS, "pot")
		part(HIDE, p + Vector3.UP * 0.18, Vector3(0.09, 0.01, 0.09), "74370f", "round")
		part(HIDE, p + Vector3(0.04, 0.19, 0), Vector3(0.02, 0.09, 0.09), "ced329", "oval")
	for i in 5:
		part(HIDE, Vector3(0.71, 1.115 + i * 0.013, -6.07), Vector3(0.23, 0.013, 0.33), IVORY, "box", Vector3(0, 0.14 * i, 0))
	for i in 3:
		var p := Vector3(-2.46 + 0.17 * i, 1.1, -6.43)
		part(METAL, p + Vector3.UP * 0.3, Vector3(0.06, 0.6, 0.06), BRASS, "round")
		part(METAL, p + Vector3(0, 0.45, -0.09), Vector3(0.05, 0.05, 0.22), BRASS)
		part(WALNUT, p + Vector3.UP * 0.62, Vector3(0.09, 0.24, 0.09), IVORY, "pot")


func _stool(x: float, z: float, leather: String, yaw: float) -> void:
	for y in [0.04, 0.26]:
		part(METAL, Vector3(x, y, z), Vector3(0.39, 0.04, 0.39), BRASS, "round")
	part(METAL, Vector3(x, 0.38, z), Vector3(0.095, 0.76, 0.095), INK, "round")
	part(HIDE, Vector3(x, 0.75, z), Vector3(0.51, 0.15, 0.51), leather, "round")
	part(METAL, Vector3(x, 0.69, z), Vector3(0.525, 0.022, 0.525), BRASS, "round")
	var back := Vector3(x, 1.02, z) + Vector3.BACK.rotated(Vector3.UP, yaw) * 0.22
	for dx in [-0.17, 0.17]:
		var rail: Vector3 = back + Vector3.RIGHT.rotated(Vector3.UP, yaw) * dx
		part(METAL, rail - Vector3.UP * 0.11, Vector3(0.025, 0.44, 0.025), BRASS, "round")
	part(HIDE, back, Vector3(0.51, 0.23, 0.086), leather, "box", Vector3(0, yaw, 0))
	block(Vector3(x, 0.4, z), Vector3(0.43, 0.8, 0.43))


func _lounge(side: int, z: float) -> void:
	var x := side * 4.07
	solid(WALNUT, Vector3(x, 0.18, z), Vector3(1.06, 0.36, 2.82))
	solid(HIDE, Vector3(side * 4.5, 0.7, z), Vector3(0.25, 0.82, 2.8), "17645b")
	for i in [-1, 0, 1]:
		part(HIDE, Vector3(x, 0.45, z + i * 0.9), Vector3(1.08, 0.21, 0.88), "238076")
		part(HIDE, Vector3(side * 4.26, 0.81, z + i * 0.9), Vector3(0.48, 0.75, 1.16), "38a09a", "oval")
	for dz in [-1.29, 1.29]:
		part(HIDE, Vector3(x, 0.55, z + dz), Vector3(1.04, 0.4, 0.2), "17645b")
	part(METAL, Vector3(side * 2.86, 0.24, z), Vector3(0.47, 0.48, 0.47), BRASS, "pot")
	part(OAK, Vector3(side * 2.86, 0.49, z), Vector3(0.83, 0.085, 0.83), IVORY, "round")
	block(Vector3(side * 2.86, 0.25, z), Vector3(0.7, 0.5, 0.7))


func _screen(p: Vector3) -> void:
	part(METAL, p + Vector3.UP * 0.21, Vector3(0.09, 0.42, 0.11), BRASS)
	part(METAL, p + Vector3.UP * 0.42, Vector3(0.76, 0.46, 0.045), INK)
	part(LIGHT, p + Vector3(0, 0.42, 0.025), Vector3(0.69, 0.39, 0.01), "143452")
	for i in 6:
		part(LIGHT, p + Vector3(-0.17, 0.29 + i * 0.051, 0.034), Vector3(0.18 + sin(i) * 0.1, 0.009, 0.01), accent)


func _desk(x: float, z: float) -> void:
	solid(OAK, Vector3(x, 0.77, z), Vector3(2.4, 0.09, 1))
	for dx in [-1.08, 1.08]:
		solid(METAL, Vector3(x + dx, 0.37, z), Vector3(0.11, 0.74, 0.8), INK)
	_screen(Vector3(x, 0.815, z - 0.21))
	part(METAL, Vector3(x, 0.84, z + 0.24), Vector3(0.47, 0.04, 0.18), INK)
	part(METAL, Vector3(x, 0.25, z + 0.98), Vector3(0.11, 0.5, 0.11), BRASS, "round")
	part(HIDE, Vector3(x, 0.52, z + 0.98), Vector3(0.6, 0.12, 0.54), "207283")
	solid(HIDE, Vector3(x, 0.78, z + 1.22), Vector3(0.6, 0.63, 0.13), "175468")


func _bed() -> void:
	solid(WALNUT, Vector3(0, 0.19, -7.2), Vector3(2.6, 0.38, 2.65))
	solid(HIDE, Vector3(0, 0.5, -7.2), Vector3(2.5, 0.26, 2.53), IVORY)
	part(HIDE, Vector3(0, 0.65, -6.82), Vector3(2.57, 0.14, 1.76), "df724c")
	part(HIDE, Vector3(0, 0.735, -6.35), Vector3(2.58, 0.04, 0.53), "235a67")
	for side in [-1, 1]:
		part(HIDE, Vector3(side * 0.6, 0.73, -8), Vector3(1.2, 0.27, 0.7), IVORY, "oval")
		solid(OAK, Vector3(side * 1.85, 0.3, -8), Vector3(0.83, 0.6, 0.81))
		part(LIGHT, Vector3(side * 1.85, 0.82, -8), Vector3(0.42, 0.44, 0.42), IVORY, "oval")
