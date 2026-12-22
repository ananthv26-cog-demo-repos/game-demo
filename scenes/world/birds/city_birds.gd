extends Node3D

const PIGEON := preload("res://assets/models/characters/rock_pigeon.glb")
const GULL := preload("res://assets/models/characters/western_gull.glb")
const FLUTTER := preload("res://assets/audio/flush.ogg")
const CALL := preload("res://assets/audio/gull.ogg")

# Open feeding spots, not the building centroids or the market stands.
const PLAZAS := [
	Vector2(-6544, -1292.6), Vector2(-6576, -1261), Vector2(-4472, -1193),
	Vector2(-1339, -661), Vector2(-2205, -826),
	Vector2(-1100, 1122), Vector2(-150, 171), Vector2(21, -21), Vector2(58, -54),
	Vector2(-2821, 3870), Vector2(-2801, 3974), Vector2(-2148, 3284)
]
const SHORE := [
	Vector2(-6574, -1627), Vector2(-6558, -1434), Vector2(-6526, -1368),
	Vector2(-5640, -1342), Vector2(-5260, -1120), Vector2(-5200, -1315), Vector2(-4800, -1367),
	Vector2(-4550, -1250), Vector2(-4390, -1284),
	Vector2(-2610, -1560), Vector2(-2210, -1887), Vector2(-1608, -1670), Vector2(-1100, -1520),
	Vector2(108, -281), Vector2(201, -178), Vector2(287, -13), Vector2(470, 274)
]
const OFFSETS := [
	Vector2(-0.9, 0.26), Vector2(-0.53, -0.4), Vector2(0.18, 0.08),
	Vector2(0.91, -0.46), Vector2(1.35, 0.44), Vector2(-0.22, 0.77)
]

class Bird extends MeshInstance3D:
	var home: Vector3
	var phase: float
	var yaw: float
	var elapsed := 0.0
	var radius: float
	var turn: float
	var height: float
	var escape: Vector3
	var airborne := false
	var touchdown := INF
	var climb := 0.0


class Flock extends Node3D:
	var birds: Array[Bird] = []
	var sound := AudioStreamPlayer3D.new()
	var next_call: float
	var refresh_floor := 0.0


var observer: Node3D
var in_vehicle := false
var _active: Dictionary[Vector2, Flock] = {}
var _plumage := ShaderMaterial.new()
var _pigeon_mesh := _mesh(PIGEON)
var _gull_mesh := _mesh(GULL)
var _age := 0.0
@onready var _world: Node3D = get_parent()


func _ready() -> void:
	_plumage.shader = preload("plumage.gdshader")
	_plumage.set_shader_parameter("feathers", preload("res://assets/textures/plumage/feathers.png"))
	_plumage.set_shader_parameter("relief", preload("res://assets/textures/plumage/normal.png"))
	_plumage.set_shader_parameter("arm", preload("res://assets/textures/plumage/arm.png"))


static func _mesh(scene: PackedScene) -> Mesh:
	var model := scene.instantiate()
	var mesh: Mesh = model.get_child(0).mesh
	model.free()
	return mesh


func _physics_process(delta: float) -> void:
	_age += delta
	for spot: Vector2 in PLAZAS:
		var flock := _stream(spot, false, 64.0)
		if flock:
			_feed(flock, delta)
	for spot: Vector2 in SHORE:
		var flock := _stream(spot, true, 215.0)
		if flock:
			_soar(flock, spot)


func _stream(spot: Vector2, gull: bool, distance: float) -> Flock:
	var focus: Vector2 = _world.focus
	var range_m := focus.distance_to(spot)
	if _active.has(spot):
		if range_m < distance + 24.0:
			return _active[spot]
		_active[spot].queue_free()
		_active.erase(spot)
	if range_m > distance:
		return null
	var flock := Flock.new()
	add_child(flock)
	_active[spot] = flock
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(spot)
	flock.next_call = _age + rng.randf_range(2.0, 7.0)
	flock.sound.stream = CALL if gull else FLUTTER
	flock.sound.unit_size = 12.0 if gull else 3.0
	flock.sound.max_distance = 95.0 if gull else 25.0
	flock.sound.volume_db = -10.0 if gull else -5.0
	flock.add_child(flock.sound)
	for i in rng.randi_range(3, 5 if gull else 6):
		var bird := Bird.new()
		bird.mesh = _gull_mesh if gull else _pigeon_mesh
		bird.material_override = _plumage
		bird.extra_cull_margin = 0.8
		bird.scale *= rng.randf_range(0.91, 1.08)
		bird.set_instance_shader_parameter("gull", gull)
		bird.set_instance_shader_parameter("tint", rng.randf_range(0.84 if gull else 0.55, 1.25))
		bird.phase = rng.randf_range(0.0, TAU)
		bird.yaw = rng.randf_range(-PI, PI)
		bird.radius = rng.randf_range(20.0, 34.0) if gull else rng.randf_range(2.7, 3.65)
		bird.height = rng.randf_range(5.5, 12.0) if gull else rng.randf_range(3.6, 5.4)
		var p: Vector2 = spot + OFFSETS[i].rotated(rng.randf_range(-0.15, 0.15))
		bird.home = Vector3(p.x, _world.ground_height(p), p.y)
		flock.birds.append(bird)
		flock.add_child(bird)
	return flock


func _feed(flock: Flock, delta: float) -> void:
	# Sidewalks and plaza decks can stream in after the terrain.
	if _age >= flock.refresh_floor:
		flock.refresh_floor = _age + 0.65
		for bird in flock.birds:
			var p := bird.home
			p.y = _world.ground_height(Vector2(p.x, p.z))
			var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN, 1)
			var floor_hit := get_world_3d().direct_space_state.intersect_ray(ray)
			bird.home.y = maxf(p.y, floor_hit.position.y) if floor_hit else p.y

	var alarm := false
	if is_instance_valid(observer):
		for bird in flock.birds:
			if bird.home.distance_to(observer.global_position) < (8.0 if in_vehicle else 2.75):
				alarm = true
				break
	for bird in flock.birds:
		if alarm and not bird.airborne:
			_launch(bird, flock)
		if bird.airborne:
			_fly(bird, delta, alarm)
		else:
			var rhythm := _age * (3.1 + 0.18 * bird.phase) + bird.phase
			var peck := pow(maxf(0.0, sin(rhythm)), 6.0)
			bird.position = bird.home
			bird.rotation = Vector3(0, bird.yaw + 0.22 * sin(rhythm * 0.3), 0)
			bird.set_instance_shader_parameter("pose", Vector4(0, 0, 0, peck))


func _launch(bird: Bird, flock: Flock) -> void:
	var away := bird.home - observer.global_position
	away.y = 0
	if away.length_squared() < 0.01:
		away = Vector3.FORWARD
	bird.escape = away.normalized().rotated(Vector3.UP, 0.42 * sin(bird.phase))
	bird.turn = 1.0 if bird.phase < PI else -1.0
	# Prefer the open side of the street for the return arc.
	var start := bird.home + Vector3.UP * 1.8
	var end := start + Vector3.UP.cross(bird.escape) * bird.turn * bird.radius * 2.2
	var ray := PhysicsRayQueryParameters3D.create(start, end, 1)
	if get_world_3d().direct_space_state.intersect_ray(ray):
		bird.turn *= -1.0
	bird.elapsed = -bird.phase * 0.025
	bird.airborne = true
	bird.touchdown = INF
	bird.climb = 0.0
	if not flock.sound.playing:
		flock.sound.position = bird.home
		flock.sound.pitch_scale = 0.93 + 0.025 * bird.phase
		flock.sound.play()


func _fly(bird: Bird, delta: float, alarm: bool) -> void:
	bird.elapsed += delta
	var t := maxf(0.0, bird.elapsed)
	var period := 3.0 + 0.15 * bird.phase
	var angle := t * TAU / period
	if alarm:
		bird.touchdown = INF
	elif is_inf(bird.touchdown):
		bird.touchdown = ceilf((t + 1.05) / period) * period
	if t >= bird.touchdown:
		bird.airborne = false
		bird.yaw = bird.rotation.y
		bird.position = bird.home
		bird.set_instance_shader_parameter("pose", Vector4.ZERO)
		return
	var target := minf(1.05, minf(t, bird.touchdown - t))
	bird.climb = move_toward(bird.climb, target, delta)
	var spread := smoothstep(0.0, 0.16, bird.climb)
	var lift := smoothstep(0.0, 1.05, bird.climb)
	var forward := bird.escape.rotated(Vector3.UP, angle * bird.turn)
	var offset := (forward - bird.escape).cross(Vector3.UP) * bird.turn * bird.radius
	bird.position = bird.home + offset + Vector3.UP * lift * (bird.height + 0.26 * sin(angle * 2))
	var yaw := lerp_angle(bird.yaw, atan2(-forward.x, -forward.z), smoothstep(0.0, 0.12, t))
	bird.rotation = Vector3(0.38 * sin(lift * PI), yaw, 0.68 * bird.turn * lift)
	var beat := t * (39.0 + bird.phase) + 1.1
	bird.set_instance_shader_parameter("pose", Vector4(spread, beat, 0.94 - lift * 0.4, 0))


func _soar(flock: Flock, spot: Vector2) -> void:
	for bird in flock.birds:
		var a := _age * 8.3 / bird.radius + bird.phase
		var y := bird.height + 1.9 * sin(2.0 * a + bird.phase)
		bird.position = Vector3(spot.x + cos(a) * bird.radius, y, spot.y + sin(a) * bird.radius)
		bird.rotation = Vector3(0.12 * cos(2.0 * a + bird.phase), PI - a, -0.27 + 0.14 * sin(a))
		var stroke := smoothstep(0.3, 0.95, sin(3.0 * a))
		bird.set_instance_shader_parameter("pose", Vector4(1, _age * 19.0 + bird.phase, stroke * 0.55, 0))
	flock.sound.position = flock.birds.front().position
	if _age >= flock.next_call:
		flock.sound.pitch_scale = 1.0 + 0.12 * sin(_age)
		flock.sound.play()
		flock.next_call = _age + 14.0 + 4.0 * sin(_age)
