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
				add_child(node)
		elif distance <= rule[2] and ResourceLoader.load_threaded_request(path) == OK:
			pending[section] = true


func _exit_tree() -> void:
	for section in pending:
		ResourceLoader.load_threaded_get(SECTIONS[section][0])
	pending.clear()
