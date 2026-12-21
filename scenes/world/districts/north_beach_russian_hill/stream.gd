extends Node3D
## Keep atlas registration independent of the GLB and texture decode queue.

const CONTENT := "res://scenes/world/districts/north_beach_russian_hill/district.gd"


func _ready() -> void:
	ResourceLoader.load_threaded_request(CONTENT, "GDScript")


func _process(_delta: float) -> void:
	if ResourceLoader.load_threaded_get_status(CONTENT) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	set_process(false)
	var script := ResourceLoader.load_threaded_get(CONTENT) as GDScript
	if script and script.can_instantiate():
		var content := script.new() as Node3D
		content.name = "Neighborhood"
		add_child(content)
	else:
		push_error("Unable to load North Beach")


func _exit_tree() -> void:
	# Balance requests even if fast travel unloads this district during decode.
	if is_processing():
		ResourceLoader.load_threaded_get(CONTENT)
