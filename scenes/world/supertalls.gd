extends Node3D
## City-scale silhouettes stay resident beyond the district streaming radius.
## The shafts sit inside survey footprints; local blocks supply the street frontage.

const Clock := preload("res://scenes/world/city_clock.gd")
const STEEL := Color("435069")
const SILVER := Color("e5e2d6")
const COPPER := Color("d89360")
const ICE := Color("4eeaff")
const EMBER := Color("ffab52")
const ROSE := Color("ff5383")
const CHAMFER: Array[Vector2] = [
	Vector2(1, 0.7), Vector2(0.7, 1), Vector2(-0.7, 1), Vector2(-1, 0.7),
	Vector2(-1, -0.7), Vector2(-0.7, -1), Vector2(0.7, -1), Vector2(1, -0.7)
]
enum Finish { GLASS, ALLOY, STRIP, BEACON }

var _skin := ShaderMaterial.new()
var _surface := SurfaceTool.new()
var _shell := PackedVector3Array()


func _ready() -> void:
	_skin.shader = preload("supertalls.gdshader")
	_skin.set_shader_parameter("alloy", preload("res://assets/textures/metal/diff.jpg"))
	_skin.set_shader_parameter("relief", preload("res://assets/textures/metal/nor_gl.png"))
	_skin.set_shader_parameter("roughness_map", preload("res://assets/textures/metal/rough.jpg"))
	_skin.set_shader_parameter("metal_map", preload("res://assets/textures/metal/metal.jpg"))
	var clock := get_node("../Clock") as Clock
	clock.minute_changed.connect(_time)
	_time(clock.weekday, clock.minute)
	_build("Narrows", Vector2(-1094, 1165), -0.78, _narrows)
	_build("Nautilus", Vector2(-719, 329), 0.15, _nautilus)
	_build("Tideglass", Vector2(-93.6, 977.3), -0.78, _tideglass)


func _time(_day: int, minute: int) -> void:
	_skin.set_shader_parameter("night", smoothstep(285, 465, absf(minute - 720)))


func _build(label: String, site: Vector2, yaw: float, design: Callable) -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	design.call()
	_surface.generate_tangents()
	_surface.index()
	var tower := StaticBody3D.new()
	tower.name = label
	tower.position = Vector3(site.x, get_parent().ground_height(site), site.y)
	tower.rotation.y = yaw
	tower.collision_mask = 0
	var mesh := MeshInstance3D.new()
	mesh.mesh = _surface.commit()
	mesh.material_override = _skin
	tower.add_child(mesh)
	var collision := CollisionShape3D.new()
	var hull := ConcavePolygonShape3D.new()
	hull.set_faces(_shell)
	_shell.clear()
	collision.shape = hull
	tower.add_child(collision)
	add_child(tower)


## Bifurcated piers flare above the podium. The sky lobbies span the wind slots.
func _narrows() -> void:
	for side in [-1, 1]:
		var top := 626 if side == 1 else 564
		var pier: Array[PackedVector3Array] = []
		for level in [
			Vector4(-24, 13, 12, 25), Vector4(67, 13, 12, 25),
			Vector4(168, 36, 22, 33), Vector4(375, 47, 22, 30),
			Vector4(494, 40, 19, 26), Vector4(top - 32, 35, 17, 21),
			Vector4(top, 35, 12, 16)
		]:
			pier.append(_ring(Vector3(side * level.y, level.x, 0), level.z, level.w))
		_loft(pier, Color("507c98"), Finish.GLASS)
		for corner in [0, 2, 4, 6]:
			_rib(pier, corner, 1.9, SILVER)
			_rib(pier, corner, 0.72, ICE, 1.72)
		for face in [-1, 1]:
			# Deep vertical service recesses on the windward and leeward faces.
			_rib(pier, 1 if face == 1 else 5, 2.5, STEEL)
		_deck(Vector3(side * 35, top - 6, 0), 15, 19, 8, ICE)
		_spire(Vector3(side * 35, top + 3, 0), 53 if side == 1 else 29)
	for y in [186, 378, 501]:
		var span := 76 if y == 378 else 64
		_deck(Vector3(0, y, 0), span, 32, 21 if y == 378 else 13, ICE)
		for side in [-1, 1]:
			for face in [-1, 1]:
				_loft([_ring(Vector3(32 * side, y - 42, 22 * face), 2, 2),
					_ring(Vector3(7 * side, y, 22 * face), 2, 2)], SILVER, Finish.ALLOY)


## Rounded triangular plan. The exoskeleton follows the rotating floor plates.
func _nautilus() -> void:
	var shell: Array[PackedVector3Array] = []
	for i in 33:
		var t := i / 32.0
		var y := -24.0 + 544.0 * t
		var radius := 18.0 + 15.0 * smoothstep(70, 205, y) - 19.0 * smoothstep(335, 525, y)
		var plate := PackedVector3Array()
		for j in 24:
			var a := TAU * j / 24.0
			var r := radius * (1.0 + 0.13 * cos(3.0 * a))
			plate.append(Vector3(cos(a + t * 2.7) * r, y, sin(a + t * 2.7) * r))
		shell.append(plate)
	_loft(shell, Color("4d9699"), Finish.GLASS)
	for i in range(0, 24, 4):
		_rib(shell, i, 1.3 if i % 8 == 0 else 0.65, SILVER)
		if i % 8 == 0:
			_rib(shell, i, 0.54, EMBER, 1.15)
	for y in [236, 411, 468]:
		var r := 47 if y == 236 else (42 if y == 411 else 32)
		_deck(Vector3(0, y, 0), r, r, 9, EMBER, 36)
	_spire(Vector3.UP * 520, 33)


## A fan of offset copper fins sheltering stepped lanterns facing the bay.
func _tideglass() -> void:
	for i in 5:
		var top: float = [255, 376, 460, 423, 322][i]
		var x := (i - 2) * 8.0
		var z := sin(i * 1.6) * 4.0
		var blade: Array[PackedVector3Array] = [
			_ring(Vector3(x, -24, z), 4.0, 16),
			_ring(Vector3(x, 64, z), 4.0, 16),
			_ring(Vector3(x * 2.1, 192, z), 8.3, 24),
			_ring(Vector3(x * 2.1, top - 38, z), 8.3, 24),
			_ring(Vector3(x * 2.1, top, z + 7), 8.3, 15)
		]
		_loft(blade, Color("756283") if i % 2 else Color("50617c"), Finish.GLASS)
		for corner in [1, 5]:
			_rib(blade, corner, 1.25, COPPER)
			_rib(blade, corner, 0.57, ROSE, 1.18)
		_deck(Vector3(x * 2.1, top, z + 7), 8.6, 16, 6, ROSE)
		if i == 2 or i == 3:
			_spire(Vector3(x * 2.1, top + 6, z + 7), 46 - i * 8)


func _deck(at: Vector3, w: float, d: float, h: float, light: Color, sides := 0) -> void:
	var lower := _ring(at, w, d, sides)
	var upper := _ring(at + Vector3.UP * h, w, d, sides)
	_loft([_ring(at - Vector3.UP * 6, w * 0.72, d * 0.72, sides), lower], STEEL, Finish.ALLOY, true)
	_loft([lower, upper], Color("809ba8"), Finish.GLASS)
	_loft([upper, _ring(at + Vector3.UP * (h + 1.6), w, d, sides)], SILVER, Finish.ALLOY, true)
	_loft([_ring(at + Vector3.UP * 0.1, w + 0.25, d + 0.25, sides),
		_ring(at + Vector3.UP * 1.3, w + 0.25, d + 0.25, sides)], light, Finish.STRIP)


func _spire(at: Vector3, height: float) -> void:
	var tip := at + Vector3.UP * height
	_loft([_ring(at, 5, 5), _ring(at + Vector3.UP * 11, 3, 3), _ring(tip, 0.8, 0.8)], STEEL, Finish.ALLOY)
	_loft([_ring(tip, 1, 1), _ring(tip + Vector3.UP * 2, 1, 1)], Color("ff3625"), Finish.BEACON)


func _rib(plates: Array[PackedVector3Array], index: int, width: float, tint: Color, offset := 0.0) -> void:
	var path: Array[PackedVector3Array] = []
	for plate in plates:
		var opposite := plate[(index + plate.size() / 2) % plate.size()]
		var p := plate[index] + opposite.direction_to(plate[index]) * offset
		path.append(_ring(p, width, width, 4))
	_loft(path, tint, Finish.STRIP if offset else Finish.ALLOY)


func _ring(at: Vector3, w: float, d: float, sides := 0) -> PackedVector3Array:
	var plate := PackedVector3Array()
	for i in (sides if sides else CHAMFER.size()):
		var p := Vector2.from_angle(i * TAU / sides) if sides else CHAMFER[i]
		plate.append(at + Vector3(p.x * w, 0, p.y * d))
	return plate


## Unwrap in metres. Use the same bay count up a twisted face so floors stay
## continuous. Only structural envelopes participate in Jolt, never trim.
func _loft(plates: Array[PackedVector3Array], tint: Color, finish: Finish, solid := false) -> void:
	var structural := finish == Finish.GLASS or solid
	_surface.set_color(tint.srgb_to_linear())
	_surface.set_uv2(Vector2(finish, roundf(plates[0][0].x)))
	var u := 0.0
	for i in plates[0].size():
		var width := plates[0][i - 1].distance_to(plates[0][i])
		for j in range(1, plates.size()):
			var a := plates[j - 1][i - 1]
			var b := plates[j - 1][i]
			var c := plates[j][i]
			var d := plates[j][i - 1]
			_surface.set_normal((d - a).cross(b - a).normalized())
			for v in [a, b, c, a, c, d]:
				_surface.set_uv(Vector2(u + width if v == b or v == c else u, v.y))
				_surface.add_vertex(v)
				if structural:
					_shell.append(v)
		u += width
	if finish == Finish.GLASS:
		_surface.set_uv2(Vector2(Finish.ALLOY, 0))
	for end in [0, -1]:
		var cap := plates[end]
		_surface.set_normal(Vector3.UP if end else Vector3.DOWN)
		for i in range(2, cap.size()):
			for k in ([0, i - 1, i] if end else [0, i, i - 1]):
				_surface.set_uv(Vector2(cap[k].x, cap[k].z))
				_surface.add_vertex(cap[k])
				if structural:
					_shell.append(cap[k])
