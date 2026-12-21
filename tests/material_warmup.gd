extends SceneTree
## The arrival warm-up covers the finishes streamed districts draw first, then removes its swatches.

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
	var drawn := warmup.get_child_count()
	for i in 120:
		if done[0]:
			break
		await process_frame
	_check(done[0], "finishes within two seconds")
	await process_frame
	_check(warmup.get_child_count() == 0, "swatches removed")
	_check(warmup.materials.size() >= Warmup.SHADERS.size(), "materials kept for the session")
	_check(drawn == 1, "one swatch per frame")
	warmup.free()
	print("Material warm-up: %s" % ("failed" if failures else "passed"))
	quit(int(failures > 0))
