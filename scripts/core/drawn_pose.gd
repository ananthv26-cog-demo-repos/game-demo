extends RefCounted
## Start a teleported body's smoothing at its new spot.


## Call after the body is placed and shown. In Godot 4.4, a body whose interpolated pose is
## read every frame (camera, minimap) still blends from its old spot after a reset inside a
## physics tick, so read and reset once more before the next frame is drawn.
static func reset(body: Node3D) -> void:
	body.reset_physics_interpolation()
	body.get_tree().process_frame.connect(_settle.bind(body.get_instance_id()), CONNECT_ONE_SHOT)


static func _settle(id: int) -> void:
	var body := instance_from_id(id) as Node3D
	if body and body.is_inside_tree():
		body.get_global_transform_interpolated()
		body.reset_physics_interpolation()
