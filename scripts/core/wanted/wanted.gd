extends Node

signal level_changed(level: int)
signal busted(fine: int)
signal dispatch_requested(at: Vector3)

const AirPatrols := preload("drone_patrols.gd")
const Drone := preload("res://scripts/core/wanted/patrol_drone.gd")
const HEAT := {&"theft": 1, &"vehicle_theft": 2, &"assault": 1, &"killing": 3, &"gunshot": 1}
const LOCK_TIME := 4.0

@export var air: AirPatrols

var patrols: Array[Drone] = []
var level := 0
var last_seen := Vector3.ZERO
var search := 0.0
var lock := 0.0
var tracked := false
var fine := 0
var notice := 0.0


func _ready() -> void:
	add_to_group(&"wanted")


func suspect() -> Node3D:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player and player.has_meta(&"active_vehicle"):
		var vehicle = player.get_meta(&"active_vehicle")
		if is_instance_valid(vehicle) and vehicle is Node3D and vehicle.is_inside_tree():
			return vehicle
	return player


func _witness(at: Vector3) -> bool:
	if air and air.witnessed(at):
		return true
	for drone in patrols:
		if drone.sees(at):
			return true
	for npc in get_tree().get_nodes_in_group(&"npc"):
		if npc.has_method("can_witness") and npc.can_witness(at):
			return true
	return false


func report_crime(kind: StringName, at: Vector3, witnessed := false) -> void:
	if not HEAT.has(kind) or not (witnessed or _witness(at)):
		return
	last_seen = at
	notice = 0.0
	var next := mini(3, level + HEAT[kind])
	if air:
		air.dispatch(at, next)
	else:
		patrols.sort_custom(func(a: Drone, b: Drone) -> bool:
			return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
		if patrols.is_empty() or patrols[0].global_position.distance_to(at) > 35.0:
			dispatch_requested.emit(at)
	_set_level(next)
	search = 4.0 + 2 * level


func _set_level(value: int) -> void:
	if value != level:
		level = value
		if level == 0:
			tracked = false
			if air:
				air.recall()
		level_changed.emit(level)


func status_text() -> String:
	if level == 0:
		return "Busted" if notice > 0 else ""
	if not tracked:
		return "Searching   %ds" % ceili(search)
	if lock > 0:
		return "Break lock   %.1fs" % (LOCK_TIME - lock)
	return "Pursuit   •   Break line of sight"


func _physics_process(delta: float) -> void:
	notice = maxf(0, notice - delta)
	var target := suspect()
	tracked = false
	var close := false
	var units: Array = air.responders if air else patrols
	for i in mini(level, units.size()):
		var drone: Node3D = units[i]
		if target and drone.sees(target.global_position):
			last_seen = target.global_position
			tracked = true
			if drone.global_position.distance_to(last_seen) < 10:
				close = true
	if air:
		for unit in air.responders:
			unit.target = last_seen
	for i in patrols.size():
		var flank := Vector3.RIGHT * 4 * i
		patrols[i].fly(delta, level if i < level else 0, last_seen, flank)
	if level == 0:
		return
	search = 4.0 + 2 * level if tracked else maxf(0, search - delta)
	lock = lock + delta if close else 0.0
	if lock >= LOCK_TIME:
		fine = level * 75
		notice = 4.0
		get_tree().call_group(&"economy", &"debit", fine)
		lock = 0.0
		_set_level(0)
		busted.emit(fine)
	elif search <= 0:
		_set_level(0)
