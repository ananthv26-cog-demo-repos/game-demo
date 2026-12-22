extends Node3D

const DISTRICT := "res://scenes/world/districts/golden_gate_marina/"
# Parse the shared base once, before concurrent section loads extend it.
const Cluster := preload("cluster.gd")
const DOWNHILL := Rect2(-5060, -1350, 2220, 1550)
const SECTIONS := {
	"Span": [DISTRICT + "span.tscn", Rect2(-7600, -4096, 800, 2900), 4000],
	"EastCrissy": [DISTRICT + "east_crissy.tscn", Rect2(-5580, -1320, 810, 420), 560],
	"Presidio": [DISTRICT + "presidio.tscn", Rect2(-6840, -1580, 780, 940), 790],
	"Marina": [DISTRICT + "marina.tscn", Rect2(-4830, -1530, 1160, 760), 1050],
	"Palace": [DISTRICT + "palace.tscn", Rect2(-4830, -1058, 255, 292), 720],
	"CowHollow": [DISTRICT + "cow_hollow.tscn", DOWNHILL, 320],
	"PacificHeights": [DISTRICT + "pacific_heights.tscn", Rect2(-4415, 108, 151, 130), 440],
}
var pending := {}
@onready var world := get_tree().get_first_node_in_group(&"sf_world")


func _process(_delta: float) -> void:
	if not world:
		return
	for section in SECTIONS:
		var rule: Array = SECTIONS[section]
		var rect: Rect2 = rule[1]
		var distance: float = world.focus.distance_to(world.focus.clamp(rect.position, rect.end))
		if has_node(section):
			if distance > rule[2] + 180 and not world.is_map_open():
				get_node(section).queue_free()
			continue
		var path: String = rule[0]
		if pending.has(section):
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			pending.erase(section)
			var packed := ResourceLoader.load_threaded_get(path) as PackedScene
			if packed and distance <= rule[2]:
				var node := packed.instantiate() as Node3D
				node.name = section
				if section == "Span":
					node.position = Vector3(-7372, 0, -2776)
					node.rotation.y = 0.075
					_bridge_walks(node)
				add_child(node)
				if section == "Span":
					node.add_child(preload("bridge_traffic.gd").new())
		elif distance <= rule[2] and ResourceLoader.load_threaded_request(path) == OK:
			pending[section] = true


func _bridge_walks(span: Node3D) -> void:
	# Sidewalk centers in Span space. The approach bends away from the straight deck.
	for side: int in [-1, 1]:
		var walk := Path3D.new()
		walk.add_to_group(&"elevated_walk")
		walk.curve = Curve3D.new()
		# Straight segments need few samples for the player's nearest-path query.
		walk.curve.bake_interval = 3.0
		var points := PackedVector3Array()
		var x := side * 11.31
		for sample: Vector2 in [Vector2(-1300, 54.18), Vector2(-1100, 54.18),
				Vector2(-900, 59.51), Vector2(-700, 64.02), Vector2(-500, 67.65),
				Vector2(-300, 70.33), Vector2(-100, 71.91), Vector2(100, 71.91),
				Vector2(300, 70.33), Vector2(500, 67.65), Vector2(700, 64.02),
				Vector2(900, 59.51), Vector2(1100, 54.18)]:
			points.append(Vector3(x, sample.y, sample.x))
		# Match every deck cross-section up to the pavement. Skipping a bend
		# puts the path up to 0.8 m closer to the inner railing.
		var approach := preload("bridge_traffic.gd").APPROACH
		for i in approach.size() - 1:
			var center: Vector3 = approach[i]
			if center.z > 1430:
				break
			var previous: Vector3 = approach[i - 1] if i else Vector3(0, 54, 1100)
			var outward := Vector3.UP.cross(approach[i + 1] - previous).normalized()
			points.append(center + outward * x + Vector3.UP * 0.18)
		# Keep the outer rail on the same side of each route.
		if side < 0:
			points.reverse()
		for point in points:
			walk.curve.add_point(point)
		span.add_child(walk)


func _exit_tree() -> void:
	for section in pending:
		ResourceLoader.load_threaded_get(SECTIONS[section][0])
	pending.clear()
