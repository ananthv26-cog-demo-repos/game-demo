extends RefCounted

const Fitout := preload("res://scenes/interiors/fitout.gd")
const Blocks := preload("blocks.gd")
const BAYS := preload("res://assets/models/landmarks/painted_bays.glb")
const CAFE := preload("res://assets/models/landmarks/terrace_cafe.glb")
var finishes := {}
var shells := {}
const WINDOWS := ["Room", "Shop", "Pane"]
const SHARED_FINISH := {"Trim": "Stone", "Patina": "Steel", "Roof": "Steel"}
var kits: Array[Mesh] = [] # Bays, cafe.
var kit_xforms: Array[Transform3D] = []
## "style/finish" -> one surface merging the batched homes' painted facades.
var facades := {}
var _facade_meshes := {}
var _window_meshes := {}
var _house_batch: Fitout = null
var _facade_batch_parent: Node3D = null
var _facade_batch_groups := {}
var elevations := preload("../elevations.gd").new()


## A builder for one worker at a time. It shares no mutable state with this one.
func fork() -> RefCounted:
	var other: RefCounted = get_script().new()
	for scene: PackedScene in [BAYS, CAFE]:
		var model := scene.instantiate()
		var kit: Mesh = model.get_child(0).mesh
		other.kit_xforms.append(model.get_child(0).transform)
		model.free()
		elevations.surfaces(kit)
		other.kits.append(kit)
	other.elevations.adopt(elevations)
	return other


func adopt(other: RefCounted) -> void:
	shells.merge(other.shells)
	facades.merge(other.facades)
	elevations.adopt(other.elevations)


## Builds the mesh `house` looks up for a home. Call on a fork.
func bake_home(index: int) -> void:
	_residential_shell(kits[1] if index % 4 == 0 else elevations.hill(kits[0], index))


## Merges what `house` would batch for these homes ([position, yaw, index]). Call on a fork.
func bake_facades(homes: Array) -> void:
	var parts := {}
	for home: Array in homes:
		var index: int = home[2]
		var style := posmod(index, Blocks.PAINTS.size())
		var cafe := index % 4 == 0
		var shell := _residential_shell(kits[1] if cafe else elevations.hill(kits[0], index))
		var basis := Basis(Vector3.UP, home[1]) * Basis.from_scale(Vector3(1, 0.9 + 0.035 * style, 1))
		var xform := Transform3D(basis, home[0]) * kit_xforms[1 if cafe else 0]
		for surface: Array in elevations.surfaces(shell):
			var slot: String = surface[0].resource_name
			if slot in WINDOWS:
				continue
			var key := "%d/%s" % [style, SHARED_FINISH.get(slot, slot)]
			if not parts.has(key):
				parts[key] = []
			parts[key].append([surface[1], xform])
	for key: String in parts:
		facades[key] = _merge(parts[key])


static func _merge(parts: Array) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var first: Array = parts[0][0]
	for c in Mesh.ARRAY_MAX:
		if first[c] != null:
			out[c] = first[c].slice(0, 0)
	for part: Array in parts:
		var arrays: Array = part[0]
		var xform: Transform3D = part[1]
		var base: int = out[Mesh.ARRAY_VERTEX].size()
		for c in Mesh.ARRAY_MAX:
			if out[c] == null:
				continue
			match c:
				Mesh.ARRAY_VERTEX:
					out[c].append_array(xform * (arrays[c] as PackedVector3Array))
				Mesh.ARRAY_NORMAL:
					var normals := Transform3D(xform.basis.inverse().transposed(), Vector3.ZERO)
					for n: Vector3 in normals * (arrays[c] as PackedVector3Array):
						out[c].append(n.normalized())
				Mesh.ARRAY_TANGENT:
					var t: PackedFloat32Array = arrays[c]
					for i in range(0, t.size(), 4):
						var d := (xform.basis * Vector3(t[i], t[i + 1], t[i + 2])).normalized()
						out[c].append_array([d.x, d.y, d.z, t[i + 3]])
				Mesh.ARRAY_INDEX:
					for i: int in arrays[c]:
						out[c].append(base + i)
				_:
					out[c].append_array(arrays[c])
	return out


func begin_house_batch(parent: Node3D) -> void:
	_house_batch = Fitout.new(parent)
	_facade_batch_parent = parent
	_facade_batch_groups.clear()


func end_house_batch() -> void:
	if not is_instance_valid(_facade_batch_parent):
		_house_batch = null
		_facade_batch_parent = null
		_facade_batch_groups.clear()
		return
	if _house_batch:
		_house_batch.finish()
		_house_batch = null
	if _facade_batch_parent and not facades.is_empty():
		for key: String in facades:
			if not _facade_meshes.has(key):
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, facades[key])
				mesh.surface_set_material(0, finishes[int(key.get_slice("/", 0))][key.get_slice("/", 1)])
				_facade_meshes[key] = mesh
			var baked := MeshInstance3D.new()
			baked.mesh = _facade_meshes[key]
			_facade_batch_parent.add_child(baked)
		_facade_batch_parent = null
	if _facade_batch_parent:
		for mat: Material in _facade_batch_groups:
			var st: SurfaceTool = _facade_batch_groups[mat]
			var mi := MeshInstance3D.new()
			var mesh := st.commit()
			mesh.surface_set_material(0, mat)
			mi.mesh = mesh
			_facade_batch_parent.add_child(mi)
		_facade_batch_groups.clear()
		_facade_batch_parent = null


func _window(index: int, shop: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/lookdev_storefront.gdshader")
	mat.set_shader_parameter("interior_map", preload("res://assets/textures/interiors/shops.jpg")
		if shop else preload("res://assets/textures/interiors/rooms.jpg"))
	mat.set_shader_parameter("rough_map", preload("res://assets/textures/metal/rough.jpg"))
	mat.set_shader_parameter("normal_map", preload("res://assets/textures/metal/nor_gl.png"))
	mat.set_shader_parameter("metal_map", preload("res://assets/textures/metal/metal.jpg"))
	mat.set_shader_parameter("variant", float(index))
	mat.set_shader_parameter("shop", shop)
	return mat


func _materials(parent: Node3D, index: int) -> Dictionary:
	var kit := Fitout.new(parent)
	var metal := kit._finish_material("metal")
	var trim := kit._finish_material("concrete")
	var warm := kit._finish_material("diffuser/ffd797")
	var awning := kit._finish_material("fabric_leather_02")
	kit.finish()
	var paint := trim.duplicate() as StandardMaterial3D
	paint.albedo_color = Color(Blocks.PAINTS[index])
	var enamel := paint.duplicate() as StandardMaterial3D
	enamel.albedo_color = paint.albedo_color.darkened(0.46)
	enamel.roughness_texture = preload("res://assets/textures/metal/finishes.png")
	enamel.metallic_specular = 0.32
	awning.albedo_color = enamel.albedo_color
	awning.roughness_texture = trim.roughness_texture
	awning.metallic_specular = 0.2
	var brass := metal.duplicate() as StandardMaterial3D
	brass.albedo_color = Color("edb570")
	metal.albedo_color = Color("526976")
	return {
		"Body": paint, "Stone": trim, "Trim": trim, "Brass": brass, "Steel": metal,
		"Enamel": enamel, "Patina": metal, "Roof": metal, "Awning": awning,
		"Room": _window(index, false), "Light": warm, "Shop": _window(index, true),
		"Pane": _window(index + 1, false)
	}


func house(parent: Node3D, pos: Vector3, yaw: float, index: int, home := false) -> Node3D:
	var style := posmod(index, Blocks.PAINTS.size())
	if not finishes.has(style):
		finishes[style] = _materials(parent, style)
	var model := (CAFE if index % 4 == 0 else BAYS).instantiate() as Node3D
	model.position = pos
	model.rotation.y = yaw
	var facade := model.get_child(0) as MeshInstance3D
	if index % 4 != 0:
		facade.mesh = elevations.hill(facade.mesh, index)
	if home:
		facade.mesh = _residential_shell(facade.mesh)
		model.scale.y = 0.9 + 0.035 * style
	for i in facade.mesh.get_surface_count():
		var slot := facade.mesh.surface_get_material(i).resource_name
		facade.set_surface_override_material(i, finishes[style][slot])
	if _house_batch:
		var xform := model.transform
		var facade_xform := xform * facade.transform
		var window_key := "%d/%d" % [facade.mesh.get_instance_id(), style]
		var local_windows: ArrayMesh = _window_meshes.get(window_key)
		var baked := home and not facades.is_empty()
		for s in facade.mesh.get_surface_count():
			var mat := facade.get_active_material(s)
			if mat is ShaderMaterial:
				if _window_meshes.has(window_key):
					continue
				if local_windows == null:
					local_windows = ArrayMesh.new()
				local_windows.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, elevations.surfaces(facade.mesh)[s][1])
				local_windows.surface_set_material(local_windows.get_surface_count() - 1, mat)
				continue
			if baked:
				continue
			if not _facade_batch_groups.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				_facade_batch_groups[mat] = st
			_facade_batch_groups[mat].append_from(facade.mesh, s, facade_xform)
		facade.visible = false
		_window_meshes[window_key] = local_windows
		if local_windows != null:
			var win_inst := MeshInstance3D.new()
			win_inst.transform = facade.transform
			win_inst.mesh = local_windows
			model.add_child(win_inst)
		var cellar := Fitout.new(model)
		if home:
			_stoop(cellar, style)
		cellar.part("concrete", Vector3(0, -2.25, -6), Vector3(8.97, 3.1, 11.98), "97847a")
		cellar.block(Vector3(0, 5, -6), Vector3(8.99, 15 if index % 4 == 0 else 19, 12))
		for batch_key: String in cellar.batches:
			if not _house_batch.batches.has(batch_key):
				_house_batch.batches[batch_key] = []
			var dst: Array = _house_batch.batches[batch_key]
			for item in cellar.batches[batch_key]:
				dst.append([xform * item[0], item[1]])
		if cellar.solids.get_child_count():
			model.add_child(cellar.solids)
		else:
			cellar.solids.free()
	else:
		var cellar := Fitout.new(model)
		if home:
			_stoop(cellar, style)
		cellar.part("concrete", Vector3(0, -2.25, -6), Vector3(8.97, 3.1, 11.98), "97847a")
		cellar.block(Vector3(0, 5, -6), Vector3(8.99, 15 if index % 4 == 0 else 19, 12))
		cellar.finish()
	parent.add_child(model)
	return model


func upper(parent: Node3D, pos: Vector3, index: int) -> void:
	if not finishes.has(index):
		finishes[index] = _materials(parent, index)
	var facade := MeshInstance3D.new()
	elevations.above_shop(facade, finishes[index], index)
	facade.position = pos
	parent.add_child(facade)


func tower(parent: Node3D, base: Vector3) -> void:
	var tower_root := Node3D.new()
	tower_root.name = "CoitTower"
	tower_root.position = base
	parent.add_child(tower_root)
	var kit := Fitout.new(tower_root)
	# Fluted concrete shaft, stepped observation gallery and open lantern.
	for band in [[1, 10, 19], [6, 1, 19.6], [7, 1, 15], [30, 46, 11.9],
			[52, 1.2, 13], [53, 0.8, 13.8], [59.3, 1.2, 14], [60.5, 1.3, 13.55],
			[61.5, 0.6, 14.25], [63, 2.4, 10.5]]:
		kit.part("concrete", Vector3.UP * band[0], Vector3(band[2], band[1], band[2]), "fff1d7", "round")
	kit.part("diffuser", Vector3.UP * 60, Vector3(13.85, 0.12, 13.85), "62fcff", "round")
	for i in 12:
		var angle := TAU * i / 12
		var axis := Vector3(sin(angle), 0, cos(angle))
		kit.part("concrete", axis * 5.66 + Vector3.UP * 29, Vector3(1.54, 46, 1.5), "fff4e2", "round")
		kit.part("concrete", axis * 6.05 + Vector3.UP * 56, Vector3(1.24, 6, 1.25), "ffefd6", "box", Vector3.UP * angle)
		kit.part("diffuser", axis * 5.45 + Vector3.UP * 55.8, Vector3(0.11, 4.75, 0.14), "ffb459")
		kit.part("metal", axis * 6.24 + Vector3.UP * 54, Vector3(3.4, 0.1, 0.15), "af8857", "box", Vector3.UP * angle)
		for level in [15, 26, 37, 48]:
			if i % 3 == 0:
				kit.part("metal", axis * 6.42 + Vector3.UP * level, Vector3(0.64, 1.8, 0.12), "213640", "box", Vector3.UP * angle)
	kit.finish()
	var shell := StaticBody3D.new()
	for band in [[1, 11, 9.5], [35, 58, 6.3]]:
		var collider := CollisionShape3D.new()
		collider.shape = CylinderShape3D.new()
		collider.shape.radius = band[2]
		collider.shape.height = band[1]
		collider.position.y = band[0]
		shell.add_child(collider)
	tower_root.add_child(shell)


func signpost(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var post := Node3D.new()
	post.position = pos
	post.rotation.y = yaw
	parent.add_child(post)
	var kit := Fitout.new(post)
	kit.part("metal", Vector3.UP * 1.95, Vector3(0.09, 3.9, 0.09), "697b7b", "round")
	for i in 2:
		var face := Vector3.UP * i * PI / 2
		var center := Vector3.UP * (3.6 - i * 0.43)
		kit.part("concrete", center, Vector3(1.88, 0.38, 0.07), "ffffff", "box", face)
		for side in [0, 1]:
			var text := Label3D.new()
			text.text = "LOMBARD   ST" if i == 0 else "HYDE   ST"
			text.font_size = 72
			text.pixel_size = 0.0032
			text.outline_size = 0
			text.modulate = Color("101721")
			text.rotation = face + Vector3.UP * PI * side
			text.position = center + text.basis.z * 0.039
			post.add_child(text)
	kit.finish()


# Retain the upper bays, cornices and roofs, but not the ground-floor retail kit.
func _residential_shell(source: Mesh) -> ArrayMesh:
	if shells.has(source):
		return shells[source]
	var shell := ArrayMesh.new()
	var kit := []
	for surface: Array in elevations.surfaces(source):
		var mat: Material = surface[0]
		var arrays: Array = surface[1].duplicate()
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			var a := positions[indices[i]]
			var b := positions[indices[i + 1]]
			var c := positions[indices[i + 2]]
			if maxf(a.y, maxf(b.y, c.y)) > 3.92 or maxf(a.z, maxf(b.z, c.z)) < -0.6:
				keep.append_array(indices.slice(i, i + 3))
		if not keep.is_empty():
			arrays[Mesh.ARRAY_INDEX] = keep
			arrays = _compact(arrays)
			shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			shell.surface_set_material(shell.get_surface_count() - 1, mat)
			kit.append([mat, arrays])
	elevations._kits[shell] = kit # Read back by `house`, never from the GPU.
	shells[source] = shell
	return shell


## Drops the vertices no triangle uses, as the GPU copy does.
static func _compact(arrays: Array) -> Array:
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var remap := {}
	var order := PackedInt32Array()
	var out_index := PackedInt32Array()
	out_index.resize(index.size())
	for i in index.size():
		var v := index[i]
		if not remap.has(v):
			remap[v] = order.size()
			order.append(v)
		out_index[i] = remap[v]
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var out := arrays.duplicate()
	for c in Mesh.ARRAY_MAX:
		if c == Mesh.ARRAY_INDEX or arrays[c] == null:
			continue
		var src = arrays[c]
		var stride: int = src.size() / count
		var dst = src.slice(0, 0)
		for v in order:
			for k in stride:
				dst.append(src[v * stride + k])
		out[c] = dst
	out[Mesh.ARRAY_INDEX] = out_index
	return out


func _stoop(kit: Fitout, style: int) -> void:
	var paint: String = Blocks.PAINTS[style]
	var side := 1 if style % 2 else -1
	var entrance := Vector3(side * 2.83, 0, 0.44)
	var garage := Vector3(-side * 1.12, 0, 0.4)
	var door: String = ["743537", "32576c", "2a5345", "894025"][style / 2]
	kit.part("concrete", Vector3(0, 1.1, 0.13), Vector3(8.99, 5.7, 0.48), paint)
	kit.part("concrete", Vector3(0, 3.78, 0.41), Vector3(8.99, 0.22, 0.36), "fff1d8")
	kit.block(Vector3(0, 1, 0.2), Vector3(8.98, 5.6, 0.4))
	kit.part("concrete", entrance + Vector3.UP * 1.52, Vector3(1.73, 3.16, 0.3), "fff2d6")
	kit.part("wood_table_001", entrance + Vector3(0, 1.49, 0.19), Vector3(1.42, 2.92, 0.11), door)
	kit.part("metal", entrance + Vector3(0.49, 1.26, 0.32), Vector3(0.09, 0.29, 0.15), "ffd792")
	kit.part("diffuser", entrance + Vector3(0, 2.73, 0.25), Vector3(1.22, 0.32, 0.04), "ffe5b9")
	for i in 5:
		kit.solid("concrete", entrance + Vector3(0, -0.1 - i * 0.19, 0.31 + i * 0.27), Vector3(1.92, 0.22, 0.31), "cab8a0")
	for edge in [-1, 1]:
		kit.part("metal", entrance + Vector3(edge * 0.93, 0.52, 0.8), Vector3(0.06, 0.06, 1.64), "383744", "box", Vector3(0.61, 0, 0))
		for j in 7:
			kit.part("metal", entrance + Vector3(edge * 0.93, 0.42 - j * 0.135, 0.21 + j * 0.19), Vector3(0.03, 1.08, 0.03), "393744")
	if style in [0, 3, 5, 6]:
		kit.part("concrete", garage + Vector3.UP * 0.9, Vector3(4.9, 4.14, 0.22), "fff1d8")
		for j in 14:
			kit.part("wood_floor", garage + Vector3(0, 2.71 - j * 0.286, 0.15), Vector3(4.48, 0.274, 0.12), "ad815d")
		for pane in 5:
			kit.part("metal", garage + Vector3((pane - 2) * 0.88, 2.44, 0.225), Vector3(0.71, 0.21, 0.06), "587482")
	else:
		for column in 3:
			var p := garage + Vector3((column - 1) * 1.55, 1.94, 0.1)
			kit.part("concrete", p, Vector3(1.42, 2.04, 0.22), "fff5de")
			kit.part("metal", p + Vector3.BACK * 0.13, Vector3(1.16, 1.82, 0.07), "648098")
			kit.part("concrete", p + Vector3.BACK * 0.2, Vector3(1.24, 0.065, 0.055))
			kit.part("concrete", p + Vector3(0, -1.03, 0.24), Vector3(1.54, 0.16, 0.52))


# The two rows face each other. Rotate into the exposed end's frame so +Z faces Leavenworth.
func _end(house: Node3D, side: int) -> Node3D:
	var wall := Node3D.new()
	wall.name = "Leavenworth"
	wall.position = Vector3(side * 4.5, 0, -6)
	wall.rotation.y = side * PI / 2
	house.add_child(wall)
	return wall


# Above each shorter terrace roof the adjoining third floor gets borrowed light.
func clerestory(house: Node3D, side: int) -> void:
	var wall := _end(house, side)
	var kit := Fitout.new(wall)
	for x in [-3.8, -1.5, 1.5, 3.8]:
		var p := Vector3(x, 13.15, 0)
		kit.part("concrete", p, Vector3(1.74, 1.15, 0.26), "efdcb5")
		kit.part("metal", p + Vector3.BACK * 0.14, Vector3(1.53, 0.92, 0.07), "395168")
		for bar in [-1, 1]:
			kit.part("concrete", p + Vector3(bar * 0.26, 0, 0.19), Vector3(0.052, 1, 0.05))
	kit.part("concrete", Vector3(0, 14.13, 0), Vector3(12, 0.16, 0.42), "ead8b6")
	kit.finish()


func corner(house: Node3D, side: int, border: Mesh) -> void:
	var wall := _end(house, side)
	var kit := Fitout.new(wall)
	var floors := 3 if side < 0 else 2
	var cornice := 4.1 + floors * 3.4
	var ivory := "f2d5ad" if side < 0 else "fff1d5"
	var iron := "35434a" if side < 0 else "37565a"
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pane := QuadMesh.new()
	var pots: Array[Transform3D] = []
	for i in floors + 1:
		var y := 4.02 + i * 3.4
		kit.part("concrete", Vector3(0, y, 0), Vector3(12, 0.16, 0.41), ivory)
		kit.part("metal", Vector3(0, y - 0.13, 0), Vector3(12, 0.065, 0.27), iron)
	for edge in [-1, 1]:
		kit.part("concrete", Vector3(5.77 * edge, cornice / 2, 0), Vector3(0.36, cornice, 0.24), ivory)
	for i in 24:
		kit.part("concrete", Vector3(i * 0.49 - 5.64, cornice - 0.36, 0.12), Vector3(0.18, 0.30, 0.22), ivory)
	var bays := 4 if side < 0 else 3
	for column in bays:
		var x := (column - (bays - 1) * 0.5) * (2.77 if side < 0 else 3.48)
		for floor_index in floors + 1:
			var p := Vector3(x, 1.93 if not floor_index else 2.3 + floor_index * 3.4, 0)
			var width := 1.32 if side < 0 else 2.28
			var height := 1.45 if not floor_index else 2.1
			var size := Vector3(width, height, 1)
			kit.part("metal", p, Vector3(width + 0.23, height + 0.22, 0.15), iron)
			glass.append_from(pane, 0, Transform3D(Basis.from_scale(size), p + Vector3.BACK * 0.09))
			for edge in [-1, 1]:
				kit.part("concrete", p + Vector3(edge * (width * 0.5 + 0.08), 0, 0.1), Vector3(0.14, height + 0.18, 0.24), ivory)
				kit.part("concrete", p + Vector3(0, edge * (height * 0.5 + 0.09), 0.11), Vector3(width + 0.53, 0.17, 0.42), ivory)
			kit.part("concrete", p + Vector3(0, 0.22, 0.14), Vector3(width, 0.056, 0.08), ivory)
			kit.part("concrete", p + Vector3.BACK * 0.14, Vector3(0.054, height, 0.072), ivory)
			if side > 0 and floor_index > 0:
				_balustrade(kit, p - Vector3.UP * 1.15, iron)
			if (column + floor_index * 2) % 3 == 1:
				var trough := p + Vector3(0, -height / 2, 0.39)
				kit.part("wood_table_001", trough, Vector3(1.43, 0.28, 0.31), "df9569")
				kit.part("metal", trough + Vector3.UP * 0.09, Vector3(1.46, 0.045, 0.33), iron)
				for i in 4:
					var herb := Basis(Vector3.UP, i * 2.4).scaled(Vector3.ONE * 0.52)
					pots.append(Transform3D(herb, trough + Vector3((i - 1.5) * 0.35, 0.11, 0)))
	var rooms := MeshInstance3D.new()
	rooms.name = "Rooms"
	rooms.mesh = glass.commit()
	rooms.material_override = _window(2 + side, false)
	wall.add_child(rooms)
	var herbs := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = border
	mm.instance_count = pots.size()
	for i in pots.size():
		mm.set_instance_transform(i, pots[i])
	herbs.multimesh = mm
	wall.add_child(herbs)
	_services(kit, side, cornice, iron)
	kit.finish()


func _balustrade(kit: Fitout, sill: Vector3, iron: String) -> void:
	kit.part("concrete", sill, Vector3(2.93, 0.15, 1.54), "ead0b0")
	for edge in [-1, 1]:
		kit.part("metal", sill + Vector3(1.37 * edge, 0.93, 0.38), Vector3(0.08, 0.08, 0.73), iron)
		kit.part("metal", sill + Vector3(1.22 * edge, -0.29, 0.31), Vector3(0.08, 0.08, 0.83), iron, "box", Vector3(-0.68, 0, 0))
	for i in 17:
		kit.part("metal", sill + Vector3((i - 8) * 0.17, 0.48, 0.72), Vector3(0.037, 0.92, 0.037), iron)
	kit.part("metal", sill + Vector3(0, 0.93, 0.72), Vector3(2.82, 0.085, 0.09), iron)


func _services(kit: Fitout, side: int, height: float, iron: String) -> void:
	var drain := Vector3(-side * 5.24, 0, 0.26)
	kit.part("metal", drain + Vector3.UP * (height - 3) / 2, Vector3(0.13, height + 3, 0.13), "82978b", "round")
	for i in 7:
		kit.part("metal", drain + Vector3.UP * (i * height / 7), Vector3(0.17, 0.055, 0.17), "bd995b", "round")
	kit.part("concrete", Vector3(0, -1.45, 0), Vector3(12, 3.6, 0.18), "978479")
	kit.part("concrete", Vector3(0, 0.39, 0), Vector3(12, 0.16, 0.34), "d7c2a5")
	for i in 3:
		var meter := Vector3((1.74 if side > 0 else 0.0) + (i - 1) * 0.32, 0.85, 0.18)
		kit.part("metal", meter, Vector3(0.29, 0.39, 0.22), "83918b")
		kit.part("metal", meter + Vector3.BACK * 0.13, Vector3(0.2, 0.1, 0.2), iron, "round", Vector3.RIGHT * PI / 2)
		kit.part("metal", meter + Vector3.DOWN * 1.72, Vector3(0.05, 3.18, 0.05), "a0a097", "round")
