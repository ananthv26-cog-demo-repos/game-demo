extends Node3D

const DISTRICT := "res://scenes/world/districts/golden_gate_marina/"
# Parse the shared base once, before concurrent section loads extend it.
const Cluster := preload("cluster.gd")
const DOWNHILL := Rect2(-5060, -1350, 2220, 1550)
const SECTIONS := {
	"Span": ["res://assets/models/landmarks/golden_gate.glb", Rect2(-7600, -4096, 800, 2900), 4000],
	"EastCrissy": [DISTRICT + "east_crissy.tscn", Rect2(-5580, -1320, 810, 420), 560],
	"Presidio": [DISTRICT + "presidio.tscn", Rect2(-6840, -1580, 780, 940), 790],
	"Marina": [DISTRICT + "marina.tscn", Rect2(-4830, -1530, 1160, 760), 1050],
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
			if distance > rule[2] + 180:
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
		var approach := [
			Vector3(-7.84, 54.18, 1119.63), Vector3(-5.27, 54.18, 1155.21),
			Vector3(-3.54, 54.18, 1173.92), Vector3(-0.35, 54.18, 1192.78),
			Vector3(3.9, 54.18, 1211.44), Vector3(9.03, 54.18, 1230.13),
			Vector3(15.44, 54.17, 1248.89), Vector3(23.22, 54.15, 1267.88),
			Vector3(33.49, 54.1, 1286.91), Vector3(70.19, 53.43, 1341.82),
			Vector3(109.98, 52.3, 1396.58), Vector3(137.42, 52.3, 1433.06),
		] if side < 0 else [
			Vector3(14.58, 54.18, 1116.6), Vector3(17.3, 54.18, 1153.48),
			Vector3(18.9, 54.18, 1170.99), Vector3(21.85, 54.18, 1188.37),
			Vector3(25.85, 54.18, 1205.93), Vector3(30.66, 54.18, 1223.47),
			Vector3(36.62, 54.17, 1240.94), Vector3(43.66, 54.15, 1258.18),
			Vector3(52.96, 54.1, 1275.38), Vector3(88.94, 53.43, 1329.15),
			Vector3(100.99, 52.85, 1347.05),
			Vector3(128.14, 52.3, 1383.09), Vector3(155.2, 52.3, 1419.07),
		]
		points.append_array(approach)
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
