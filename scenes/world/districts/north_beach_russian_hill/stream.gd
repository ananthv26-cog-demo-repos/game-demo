extends Node3D
## Keep atlas registration independent of the GLB and texture decode queue.

const CONTENT := "res://scenes/world/districts/north_beach_russian_hill/district.gd"

var _content: Node3D


func _ready() -> void:
	ResourceLoader.load_threaded_request(CONTENT, "GDScript")


func _process(_delta: float) -> void:
	# Each step costs tens of milliseconds, so take one per frame.
	if _content:
		if _content.trees:
			set_process(false)
			add_child(_content)
		else:
			_content.trees = _content.StreetTrees.new()
		return
	if ResourceLoader.load_threaded_get_status(CONTENT) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var script := ResourceLoader.load_threaded_get(CONTENT) as GDScript
	if script and script.can_instantiate():
		_content = script.new() as Node3D
		_content.name = "Neighborhood"
	else:
		set_process(false)
		push_error("Unable to load North Beach")


func _exit_tree() -> void:
	# Balance requests even if fast travel unloads this district during decode.
	if _content:
		if is_processing():
			_content.free()
	elif is_processing():
		ResourceLoader.load_threaded_get(CONTENT)
