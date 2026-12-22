extends Node
## Shows the arrival card while the game loads on worker threads, so the window keeps responding.

const GAME := "res://scenes/free_roam.tscn"
const Warmup := preload("res://scenes/world/material_warmup.gd")
const TEXTURES := "res://assets/textures/"
# Scripts in the game load these when they first run, which would stall a frame each.
const DEFERRED := [
	"res://scripts/core/traffic/street_stream.gd",
	"res://scenes/world/districts/golden_gate_marina/golden_gate_marina.tscn",
	"res://scenes/world/districts/golden_gate_marina/presidio.tscn",
	"res://assets/models/characters/protagonist_casual.glb",
	"res://assets/models/drones/police_searchlight_drone.glb",
]
const FINISHES := ["concrete", "metal", "wood_floor", "wood_table_001", "fabric_leather_02", "interiors"]
## Roughly how many resources are held once everything has loaded; only paces the bar.
const RESOURCES := 970.0

var builder := Thread.new()


func _ready() -> void:
	# An uncapped card would take a core from the loading threads.
	var fps := Engine.max_fps
	Engine.max_fps = 60
	await get_tree().process_frame
	var paths := [GAME] + DEFERRED
	for finish in FINISHES:
		for file in ResourceLoader.list_directory(TEXTURES + finish):
			paths.append(TEXTURES + finish + "/" + file)
	# Hold every resource until the arrival card lifts, or the game would load it again.
	var held := []
	for i in paths.size():
		# Scripts loading on two threads at once can wait on each other, so the scene goes first.
		if i < 2:
			for path in paths.slice(0, 1) if i == 0 else paths.slice(1):
				ResourceLoader.load_threaded_request(path, "", true)
		var progress := []
		while ResourceLoader.load_threaded_get_status(paths[i], progress) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			# The loader reports nothing until a scene is whole, so count what has arrived.
			var arrived := Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT) / RESOURCES
			$Arrival/Chart/Progress.value = 45.0 * clampf(arrived, 0, 1)
			await get_tree().process_frame
		held.append(ResourceLoader.load_threaded_get(paths[i]))
	var view: SubViewport = Warmup.lighting_view(get_viewport().use_taa)
	add_child(view)
	var loaded: Array[Mesh] = []
	for scene in held:
		if scene is PackedScene and scene.resource_path.ends_with(".glb"):
			var model: Node = scene.instantiate()
			for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				loaded.append(part.mesh)
			model.free()
	await Warmup.light(view, loaded)
	var warmup := Warmup.new()
	warmup.name = "MaterialWarmup"
	add_child(warmup)
	while not warmup.done:
		$Arrival/Chart/Progress.value = 47 + 3 * warmup.progress
		await get_tree().process_frame
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	builder.start(held[0].instantiate)
	while builder.is_alive():
		await get_tree().process_frame
	var game: Node = builder.wait_to_finish()
	get_viewport().disable_3d = true
	game.get_node("Arrival").free()
	for part in game.get_children():
		game.remove_child(part)
		part.owner = null
		part.owner = null
		game.parts.append(part)
	# Hold the player at the spawn point until the readiness gate hands over control.
	for part in game.parts:
		if part.name == &"Player":
			part.controls_enabled = false
	game.launched = true
	$Arrival.reparent(game)
	warmup.reparent(game)
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	while not game.parts.is_empty():
		await get_tree().process_frame
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	while get_viewport().disable_3d:
		await get_tree().process_frame
	view.queue_free()
	while game.has_node("Arrival"):
		await get_tree().process_frame
	Engine.max_fps = fps
	queue_free()


func _exit_tree() -> void:
	if not is_queued_for_deletion():
		Warmup.drain(builder)
		if builder.is_started():
			var game: Node = builder.wait_to_finish()
			game.free()
