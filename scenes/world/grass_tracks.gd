extends RefCounted

const Dynamics := preload("res://scenes/vehicles/ev_dynamics.gd")
const SIZE := 192
const SCALE := 8.0
const WIDTH := SIZE / SCALE
const CENTER := Vector2.ONE * WIDTH * 0.5
const LIFE := 1.6
const STEP := 1.0 / 30.0

# A moving window, snapped to whole texels. Store direction, ground height
# and release time so even a despawned walker leaves a fading impression.
var _map := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBAF)
var _texture: ImageTexture
var _origin := -CENTER
var _time := 0.0
var _elapsed := 0.0
var _last := {}
var _dirty := false


func advance(tree: SceneTree, focus: Vector2, delta: float) -> void:
	_time += delta
	_elapsed += delta
	if _elapsed >= STEP:
		_elapsed = fmod(_elapsed, STEP)
		_follow(focus)
		for pair in tree.get_nodes_in_group(&"resident_shoes"):
			if not pair.is_visible_in_tree():
				continue
			for sole: Decal in pair.get_children():
				if sole.visible and sole.albedo_mix > 0.55:
					var forward := -sole.global_basis.z
					_stamp(sole.global_position, Vector2(forward.x, forward.z).normalized(), 0.4)
		var current := {}
		for car in tree.get_nodes_in_group(&"vehicle"):
			if not car is Dynamics or not _near(car, focus) or car.freeze:
				continue
			for i in 4:
				if car.loads[i] > 0.0:
					var point: Vector3 = car.to_global(Dynamics.REST[i] + Vector3.UP * car.travel[i])
					_tire(current, car.get_instance_id() * 4 + i, point, car.global_basis)
		for wheel: Node3D in tree.get_nodes_in_group(&"traffic_wheels"):
			if _near(wheel, focus):
				var radius: float = wheel.get_meta(&"tire_radius")
				_tire(current, -wheel.get_instance_id(), wheel.global_position - Vector3.UP * radius,
					wheel.get_parent_node_3d().global_basis)
		_last = current
		if _dirty:
			if _texture:
				_texture.update(_map)
			else:
				_texture = ImageTexture.create_from_image(_map)
				RenderingServer.global_shader_parameter_set(&"grass_tracks", _texture)
			_dirty = false
	if _texture:
		RenderingServer.global_shader_parameter_set(&"grass_region",
			Vector4(_origin.x, _origin.y, 1.0 / WIDTH, _time))


func _near(node: Node3D, focus: Vector2) -> bool:
	var p := node.global_position
	return Vector2(p.x, p.z).distance_squared_to(focus) < 100.0 and node.is_visible_in_tree()


func _follow(focus: Vector2) -> void:
	var offset := focus - _origin - CENTER
	if offset.length_squared() < 4.0:
		return
	var shift := Vector2i((offset * SCALE).round())
	_origin += Vector2(shift) / SCALE
	var next := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBAF)
	var overlap := Rect2i(shift, Vector2i(SIZE, SIZE)).intersection(Rect2i(0, 0, SIZE, SIZE))
	if overlap.has_area():
		next.blit_rect(_map, overlap, overlap.position - shift)
	_map = next
	_dirty = _texture != null


func _tire(current: Dictionary, id: int, point: Vector3, basis: Basis) -> void:
	var previous: Vector3 = _last.get(id, point)
	current[id] = point
	var travel := point - previous
	var distance := travel.length()
	# Bridge successive samples of the same wheel, never a respawn or teleport.
	var count := maxi(1, ceili(distance / 0.2)) if distance < 3.0 else 1
	var axis := -basis.z if distance < 0.01 or distance >= 3.0 else travel
	var heading := Vector2(axis.x, axis.z).normalized()
	for i in count:
		_stamp(point.lerp(previous, float(i) / count), heading, 0.52)


func _stamp(point: Vector3, heading: Vector2, radius: float) -> void:
	var center := (Vector2(point.x, point.z) - _origin) * SCALE - Vector2.ONE * 0.5
	var r := radius * SCALE
	var side := heading.orthogonal()
	for y in range(maxi(0, ceili(center.y - r)), mini(SIZE, floori(center.y + r) + 1)):
		for x in range(maxi(0, ceili(center.x - r)), mini(SIZE, floori(center.x + r) + 1)):
			var d := (Vector2(x, y) - center) / r
			var weight := 1.0 - d.length_squared() - 0.85 * pow(d.dot(side), 2)
			var release := _time + LIFE * weight
			if weight > 0.0 and release > _map.get_pixel(x, y).a:
				_map.set_pixel(x, y, Color(heading.x, heading.y, point.y, release))
				_dirty = true


func remaining(point: Vector3) -> float:
	var cell := Vector2i(((Vector2(point.x, point.z) - _origin) * SCALE).floor())
	if not Rect2i(0, 0, SIZE, SIZE).has_point(cell):
		return 0.0
	var mark := _map.get_pixelv(cell)
	return maxf(0., mark.a - _time) if absf(mark.b - point.y) < 0.32 else 0.0


func clear() -> void:
	RenderingServer.global_shader_parameter_set(&"grass_region", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"grass_tracks", null)
