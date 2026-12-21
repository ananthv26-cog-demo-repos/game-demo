extends Node3D

const Wanted := preload("res://scripts/core/wanted/wanted.gd")
const PAYOUT := 350
const RANGE := 2.8

enum Stage { READY, RUNNING, FAILED, DELIVERED }

var stage := Stage.READY
var wanted: Wanted
var pickup: Vector3
var drop: Vector3
var remaining := 0.0
var package: Node3D
var reason := ""


func setup(police: Wanted, start: Vector3, finish: Vector3) -> void:
	wanted = police
	pickup = start
	drop = finish
	wanted.busted.connect(_on_busted)
	add_to_group(&"mission")


func target_position() -> Vector3:
	if stage == Stage.DELIVERED:
		return Vector3.INF
	return drop if stage == Stage.RUNNING else pickup


func _nearby() -> bool:
	var player := wanted.suspect()
	return player != null and player.global_position.distance_to(target_position()) <= RANGE


func objective_text() -> String:
	match stage:
		Stage.DELIVERED:
			return "Fog Line complete    +$%d" % PAYOUT
		Stage.RUNNING:
			var task := "Lose the drones" if wanted.level else "Deliver the drive"
			if _nearby() and not wanted.level:
				task = "[E]  Hand over the drive"
			return "%s    %ds" % [task, ceili(remaining)]
		Stage.FAILED:
			return reason + "    •    [E] Retry at pickup"
	return "[E]  Steal the drive    •    Alarmed" if _nearby() else "Fog Line    •    Find the drive"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and interact():
		get_viewport().set_input_as_handled()


func interact() -> bool:
	if stage == Stage.DELIVERED or not _nearby() or wanted.level > 0:
		return false
	if stage == Stage.RUNNING:
		stage = Stage.DELIVERED
		get_tree().call_group(&"economy", &"credit", PAYOUT)
	else:
		stage = Stage.RUNNING
		remaining = 45.0
		package.hide()
		wanted.report_crime(&"theft", pickup, true)
	return true


func _physics_process(delta: float) -> void:
	if stage == Stage.RUNNING:
		remaining -= delta
		if remaining <= 0:
			_fail("Signal expired")


func _on_busted(_fine: int) -> void:
	if stage == Stage.RUNNING:
		_fail("Drive confiscated")


func _fail(message: String) -> void:
	stage = Stage.FAILED
	reason = message
	package.show()
