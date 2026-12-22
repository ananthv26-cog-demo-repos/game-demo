extends SceneTree

const START := preload("res://scenes/test/mission_print.tscn")
const PRESS := preload("res://scenes/test/mission_print.gd").PRESS
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func frames(n: int) -> void:
	for i in n:
		await process_frame


func tap(action := &"interact") -> void:
	var input := InputEventAction.new()
	input.action = action
	input.pressed = true
	Input.parse_input_event(input)
	await frames(2)
	input.pressed = false
	Input.parse_input_event(input)
	await frames(2)


func run() -> void:
	var block := START.instantiate()
	root.add_child(block)
	var timeout := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < timeout:
		if block.has_node("Player"):
			break
		await process_frame
	if not block.has_node("Player"):
		push_error("16th Street did not load")
		quit(1)
		return
	await frames(50)
	var press := block.get_node(PRESS)
	var player := block.get_node("Player")
	var car := block.get_node("EV")
	var world := block.get_node("SFWorld")
	check(press.meter.visible and player.is_on_floor(),"On foot at the counter")
	await tap(&"toggle_minimap")
	check(paused and world.is_map_open(),"Map pauses the block")
	await tap(&"toggle_minimap")
	await tap(&"inventory")
	await tap(&"toggle_minimap")
	check(paused and not world.is_map_open(),"Wardrobe owns pause after a map visit")
	await tap(&"inventory")
	check(not paused,"Closing wardrobe resumes play")
	await tap()
	await tap()
	check(press.plate == 0 and press.missed > 0,"Missing leaves the screen in place")
	check(press.guide.stream == preload("res://assets/audio/mission/lidia_start.ogg"),"Early miss doesn't interrupt the lesson")
	for i in 3:
		for tick in 180:
			if press.meter.active and absf(press.meter.pointer-press.MARKS[i]) < 0.02:
				break
			await process_frame
		await tap()
		await tap()
		await frames(36)
		check(press.plate == i+1,"One pull for screen %d" % i)
	check(press.edition.visible and press.proof.uv1_offset == Vector3(0.5,0.5,0),"Final print on the wall")
	check(press.guide.stream == preload("res://assets/audio/mission/lidia_hung.ogg"),"Lidia celebrates the first edition")
	await tap()
	check(press.guide.stream == preload("res://assets/audio/mission/lidia_hung.ogg"),"Quick restart doesn't cut off Lidia")
	Input.action_press("move_back")
	# Leave time for passing pedestrians to clear the sidewalk.
	for i in 180:
		if player.position.distance_to(car.position) < 2.0:
			break
		await process_frame
	Input.action_release("move_back")
	await frames(24)
	check(not press.meter.visible and press.plate == -1,"Walking away cancels a reprint")
	check(not press.guide.playing and press.speaking == 0,"No instructions after leaving")
	check(press.proof.uv1_offset == Vector3(0.5,0.5,0),"Previous edition stays up")
	print("Position at door: ",car.to_local(player.position))
	await tap(&"enter_exit_vehicle")
	check(car.driver == player,"Enter the EV from the sidewalk")
	await tap()
	check(press.plate == -1,"No printing while driving")
	var parked: Vector3 = car.position
	Input.action_press("vehicle_accelerate")
	await frames(100)
	Input.action_release("vehicle_accelerate")
	check(car.position.distance_to(parked)>4,"Drive past the co-op")
	print("EV distance: ",car.position.distance_to(parked))
	var distant := Node3D.new()
	block.add_child(distant)
	distant.position = parked + Vector3(600,0,0)
	world.target = distant
	await frames(5)
	check(not block.has_node(PRESS),"Street streamed out")
	world.target = null
	await frames(5)
	var revisited := block.get_node_or_null(PRESS)
	check(revisited != null and revisited.edition.visible,"Poster survives streaming back in")
	car.queue_free()
	await process_frame
	player.global_position = revisited.to_global(Vector3(0,0.2,2.7))
	await frames(20)
	await tap()
	check(revisited.guide.stream == preload("res://assets/audio/mission/lidia_again.ogg"),"Lidia offers a reprint")
	for tick in 420:
		if revisited.speaking == 0 and revisited.meter.pointer < 0.1:
			break
		await process_frame
	await tap()
	check(revisited.guide.stream == preload("res://assets/audio/mission/lidia_miss.ogg"),"Lidia coaches a late miss")
	block.queue_free()
	await frames(10)
	# Let the real-time mixer release the vehicle loops after the fixed-step run.
	OS.delay_msec(120)
	await process_frame
	print("Mission print: ", "FAIL" if failed else "PASS")
	quit(int(failed))
