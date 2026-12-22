extends "res://scripts/npc/resident.gd"

var closed := false
var exit_axis := Vector3.ZERO
var trolley: Node3D
var leaving := false


func close_market() -> void:
	closed = true
	remove_from_group("npc")
	prompt(false)


func can_talk(player: Node3D) -> bool:
	return not closed and super.can_talk(player)


func collect(cart: Node3D, route: Vector3) -> void:
	trolley = cart
	exit_axis = route


func leave(route: Vector3) -> void:
	exit_axis = route
	leaving = true


func _routine(delta: float) -> Vector3:
	if not closed:
		return super._routine(delta)
	if trolley and trolley.get_parent() != self:
		var handle := trolley.global_position - exit_axis * 0.96
		var offset := handle - global_position
		offset.y = 0
		if offset.length() > 0.08:
			return offset.normalized() * 1.35
		_face(exit_axis)
		if -global_basis.z.dot(exit_axis) > 0.99:
			trolley.reparent(self)
			trolley.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.96))
		return Vector3.ZERO
	return exit_axis * 1.05 if leaving else Vector3.ZERO
