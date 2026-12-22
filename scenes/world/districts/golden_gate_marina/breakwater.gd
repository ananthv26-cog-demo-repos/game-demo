extends Node3D
## Bar-local metres: +Z faces West Beach, -X is east.

const Fitout := preload("res://scenes/interiors/fitout.gd")
const Rye := preload("dune_rye.gd")
const Nursery := preload("res://scenes/props/street_tree.gd")
const LeafFall := preload("leaf_fall.gd")
const COPPER := "dc915c"
const LAMP := "ffb964"

var music := AudioStreamPlayer3D.new()
var surf := AudioStreamPlayer3D.new()
var spill := SpotLight3D.new()
var rye := Rye.new()
var leaves := LeafFall.new()
@onready var leaf: Node3D = $"../Right"
@onready var world := get_tree().get_first_node_in_group("sf_world")


func _ready() -> void:
	var kit := Fitout.new(self)
	kit.solids.collision_mask = 0
	var nursery := Nursery.new()
	for side in [-1, 1]:
		_grove(kit, nursery, side)
		_bill(kit, side)
		_trough(kit, side)
		_string(kit, Vector3(side * 4.8, 3.9, .65), Vector3(side * 11.2, 3.9, .65), .65)
	_string(kit, Vector3(-4.8, 4.48, .65), Vector3(4.8, 4.48, .65), .53)
	kit.finish()
	for part: Node in get_children():
		if part is MultiMeshInstance3D:
			part.visibility_range_end = 85
	add_child(leaves)
	var pool := SpotLight3D.new()
	_light(pool, Vector3(-3.17, 4.85, 2.2), -45, 10, 53)
	pool.rotation_degrees.y = 139
	pool.light_color = Color("ffedcd")
	pool.light_energy = 11
	pool.shadow_enabled = true
	_light(spill, Vector3(0, 2.74, .4), -54, 7.5, 54)
	spill.shadow_enabled = true
	spill.shadow_bias = .055
	_sound(music, preload("res://assets/audio/rooftop.ogg"), Vector3(0, 2.1, -1.2), 4, 24)
	_sound(surf, preload("res://assets/audio/bay.ogg"), Vector3(13, 1.5, 44), 30, 95)
	surf.volume_db = -10
	_process(0)


func _sound(source: AudioStreamPlayer3D, track: AudioStream, at: Vector3, radius: float, reach: float) -> void:
	source.stream = track
	source.position = at
	source.unit_size = radius
	source.max_distance = reach
	source.max_db = -5
	source.panning_strength = .6
	add_child(source)


func _process(delta: float) -> void:
	var offset: Vector2 = world.focus - Vector2(global_position.x, global_position.z)
	var camera := get_viewport().get_camera_3d()
	if camera and DisplayServer.get_name() != "headless":
		for source: AudioStreamPlayer3D in [music, surf]:
			var close := camera.global_position.distance_to(source.global_position) < source.max_distance + 5
			if source.playing != close:
				source.playing = close
	if offset.length_squared() > 100 * 100:
		return
	rye.material.set_shader_parameter("observer", world.focus)
	if offset.length_squared() < 34 * 34:
		leaves.advance(delta, -offset)
	# Follow the actual leaf travel, including reversals halfway through a slide.
	var open := smoothstep(.6, 1.82, leaf.position.x)
	var inside := offset.y > 0 and absf(offset.x) < 5 and offset.y < 9
	var clarity := 1.0 if inside else open
	music.volume_db = lerpf(-12, -5, clarity)
	music.attenuation_filter_cutoff_hz = lerpf(480, 12000, clarity)
	music.attenuation_filter_db = lerpf(-24, 0, clarity)
	spill.light_energy = lerpf(3.6, 10, open)


func _light(light: SpotLight3D, at: Vector3, tilt: float, reach: float, angle: float) -> void:
	light.position = at
	light.rotation_degrees = Vector3(tilt, 180, 0)
	light.light_color = Color("ffbe80")
	light.light_volumetric_fog_energy = .18
	light.spot_range = reach
	light.spot_angle = angle
	light.spot_attenuation = 1.1
	light.distance_fade_enabled = true
	light.distance_fade_begin = 38
	add_child(light)


func _bill(kit: Fitout, side: int) -> void:
	var p := Vector3(side * 2.87, 1.98, .16)
	kit.part(Fitout.METAL, p, Vector3(1.25, 1.6, .16), Fitout.INK)
	kit.part(Fitout.METAL, p + Vector3.BACK * .09, Vector3(1.19, 1.54, .04), COPPER)
	var art := "art/vinyl" if side < 0 else "art/menu"
	kit.part(art, p + Vector3.BACK * .112, Vector3(1.1, 1.46, 1), "ffffff", "quad")
	for x in [-.5, .5]:
		kit.part(Fitout.METAL, p + Vector3(x, .99, .21), Vector3(.035, .045, .69), COPPER)
	kit.part(Fitout.METAL, p + Vector3(0, .99, .59), Vector3(1.35, .085, .16), Fitout.INK)
	kit.part(Fitout.LIGHT, p + Vector3(0, .94, .59), Vector3(1.27, .018, .11), LAMP)
	var wash := SpotLight3D.new()
	_light(wash, p + Vector3(0, .88, .59), -107, 4.6, 54)
	wash.light_energy = 2.4


func _trough(kit: Fitout, side: int) -> void:
	var p := Vector3(side * 3.36, 0, .72)
	kit.solid(Fitout.METAL, p + Vector3.UP * .27, Vector3(2.9, .54, .89), Fitout.INK)
	for row in 4:
		kit.part(Fitout.OAK, p + Vector3(0, .13 + row * .11, 0), Vector3(2.96, .102, .93), "eca066")
	for x in [-1.31, -.72, .72, 1.31]:
		kit.part(Fitout.METAL, p + Vector3(x, .285, .47), Vector3(.036, .47, .026), COPPER)
	kit.part(Fitout.METAL, p + Vector3.UP * .55, Vector3(3, .06, .96), COPPER)
	kit.part(Fitout.STONE, p + Vector3.UP * .58, Vector3(2.88, .04, .84), "352324")
	kit.part(Fitout.LIGHT, p + Vector3(0, .07, .45), Vector3(2.8, .018, .025), LAMP)


func _string(kit: Fitout, a: Vector3, b: Vector3, drop: float) -> void:
	var last := a
	var count := roundi(a.distance_to(b) / .4)
	for end in [a, b]:
		kit.part(Fitout.METAL, end - Vector3.BACK * .33, Vector3(.045, .045, .8), Fitout.INK)
	for i in range(1, count + 1):
		var t := float(i) / count
		var p := a.lerp(b, t) - Vector3.UP * (4 * drop * t * (1 - t))
		var d := p - last
		kit.part(Fitout.METAL, last.lerp(p, .5), Vector3(.014, d.length(), .014),
				Fitout.INK, "round", Vector3(0, 0, atan2(-d.x, d.y)))
		last = p
		if i % 2:
			kit.part(Fitout.METAL, p - Vector3.UP * .05, Vector3(.054, .12, .054), COPPER, "round")
			kit.part(Fitout.LIGHT, p - Vector3.UP * .14, Vector3(.093, .127, .093), LAMP, "oval")


func _grove(kit: Fitout, nursery: Nursery, side: int) -> void:
	var p := Vector3(7.12 * side, 0, -.62)
	var tree := nursery.create(&"Vase" if side > 0 else &"Windswept")
	tree.position = p
	tree.rotation.y = PI if side > 0 else 0.
	tree.scale *= .93
	tree.visibility_range_end = 145
	add_child(tree)
	kit.block(p + Vector3.UP * 1.46, Vector3(.48, 2.92, .48))
	kit.part(Fitout.METAL, p, Vector3(1.65, .12, 1.65), Fitout.INK, "round")
	kit.part(Fitout.STONE, p, Vector3(1.5, .14, 1.5), "3c2a22", "round")
	if not leaves.multimesh:
		leaves.set_material_from(tree.mesh.surface_get_material(Nursery.LEAF_SURFACE))


func plant(park: Node3D) -> void:
	for side in [-1, 1]:
		var tree := to_global(Vector3(side * 8.5, 0, -10.7))
		park.place("Cypress", tree, side * 1.7, .91, 190)
		park.solid(tree + Vector3.UP * 2, Vector3(.6, 4, .6))
		for i in 11:
			var pos := to_global(Vector3(side * 7.12, .05, -.62) + Vector3(.52, 0, 0).rotated(Vector3.UP, i * TAU / 11))
			park.place("Scrub", pos, i * 1.3, .47 + .14 * sin(i), 74)
	rye.plant(self, park)
