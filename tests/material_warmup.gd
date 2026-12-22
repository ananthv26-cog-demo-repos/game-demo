extends SceneTree
## The arrival warm-up covers the finishes streamed districts draw first, then keeps their materials.

const Warmup := preload("res://scenes/world/material_warmup.gd")
const StreetFaces := preload("res://scenes/world/street_faces.gd")
const SomaBlocks := preload("res://scenes/world/districts/soma_mission/blocks.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)


func _run() -> void:
	var shaders := []
	for entry in Warmup.SHADERS:
		shaders.append(entry[0])
	for streamed: ShaderMaterial in [StreetFaces.material(), SomaBlocks.material()]:
		_check(streamed.shader in shaders, "covers " + streamed.shader.resource_path)
	_check(load("res://scenes/world/districts/north_beach_russian_hill/avenue.gdshader") in shaders, "covers Hyde roads")
	var warmup := Warmup.new()
	var done := [false]
	warmup.finished.connect(func() -> void: done[0] = true)
	root.add_child(warmup)
	for i in 300:
		if done[0]:
			break
		await process_frame
	_check(done[0], "finishes within five seconds")
	_check(warmup.get_child_count() == 0, "adds nothing to the scene before the city renders")
	_check(warmup.tinted.size() > 0, "covers tinted batches")
	var parts := []
	await warmup.draw(func(part: float) -> void: parts.append(part))
	_check(parts.size() == parts.filter(func(part: float) -> bool: return part <= 1).size() and parts.back() == 1.0,
			"draws every finish")
	_check(warmup.get_child_count() == 0, "removes its swatches")
	_check(warmup.materials.size() >= Warmup.SHADERS.size(), "materials kept for the session")
	warmup.free()
	print("Material warm-up: %s" % ("failed" if failures else "passed"))
	quit(int(failures > 0))
