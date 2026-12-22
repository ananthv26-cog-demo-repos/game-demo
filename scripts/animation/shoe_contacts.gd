extends Node3D
## A pair of short projections, not geometry above the pavement. The actor's
## floor plane supplies the grade; only actual surfaces receive the shading.

const FADE_START := 6.0
const RANGE := 10.0
const MAX_LIFT := 0.14
static var _mask: ImageTexture
var _skeleton: Skeleton3D
var _soles: Array[Sole] = []
var _rest_normal := Vector3.ZERO


class Sole extends Decal:
	var ankle: int
	var toe: int
	var heel_offset: Vector3
	var toe_offset: Vector3

	func bind(rig: Skeleton3D, side: String) -> void:
		ankle = rig.find_bone(side + "Foot")
		toe = rig.find_bone(side + "Toe_End")
		# Bind the underside, not the ankle pivot. Both outfits and the
		# resident rigs have their soles at y=0 in the rest pose.
		heel_offset = _sole_point(rig.get_bone_global_rest(ankle))
		toe_offset = _sole_point(rig.get_bone_global_rest(toe))

	func _sole_point(rest: Transform3D) -> Vector3:
		return rest.basis.inverse() * (Vector3.DOWN * rest.origin.y)

	func follow(rig: Skeleton3D, floor_origin: Vector3, normal: Vector3) -> void:
		var heel := rig.to_global(rig.get_bone_global_pose(ankle) * heel_offset) - floor_origin
		var tip := rig.to_global(rig.get_bone_global_pose(toe) * toe_offset) - floor_origin
		var heel_height := heel.dot(normal)
		var toe_height := tip.dot(normal)
		var lift := minf(heel_height, toe_height)
		var forward := (tip - heel).slide(normal)
		visible = lift < MAX_LIFT and forward.length_squared() > 0.0001
		if not visible:
			return
		# Roll the contact toward the planted end of the shoe during a step.
		var bias := clampf((heel_height - toe_height) * 2.0, -0.3, 0.3)
		var center := heel.lerp(tip, 0.36 + bias).slide(normal)
		global_transform = Transform3D(Basis.looking_at(forward, normal), floor_origin + center)
		albedo_mix = 1.0 - smoothstep(0.0, MAX_LIFT, lift)


func follow(body: CharacterBody3D, rig: Skeleton3D, standing := false) -> void:
	var camera := get_viewport().get_camera_3d()
	visible = body.is_on_floor() and camera != null and rig != null \
		and camera.global_position.distance_squared_to(body.global_position) < RANGE * RANGE
	if not visible:
		return
	if _skeleton != rig:
		_bind(rig)
	var normal := body.get_floor_normal()
	# Standing residents only animate the upper body. The decals inherit
	# the actor's transform until the local grade or foot pose changes.
	if standing:
		var local_normal := normal * global_basis
		if _rest_normal.is_equal_approx(local_normal):
			return
		_rest_normal = local_normal
	else:
		_rest_normal = Vector3.ZERO
	for sole in _soles:
		sole.follow(rig, body.global_position, normal)


func _bind(rig: Skeleton3D) -> void:
	_skeleton = rig
	_rest_normal = Vector3.ZERO
	if not _mask:
		_mask = _contact_mask()
	if _soles.is_empty():
		for i in 2:
			var sole := Sole.new()
			sole.texture_albedo = _mask
			sole.size = Vector3(0.60, 0.16, 0.78)
			sole.normal_fade = 0.65
			sole.distance_fade_enabled = true
			sole.distance_fade_begin = FADE_START
			sole.distance_fade_length = RANGE - FADE_START
			add_child(sole)
			_soles.append(sole)
	_soles[0].bind(rig, "mixamorig_Left")
	_soles[1].bind(rig, "mixamorig_Right")


static func _contact_mask() -> ImageTexture:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := (Vector2(x, y) - Vector2(31.5, 31.5)) / 32.0
			var sole := Vector2(p.x, maxf(absf(p.y) - 0.14, 0.0))
			var core := 1.0 - smoothstep(0.06, 0.38, sole.length())
			var soft := 1.0 - smoothstep(0.0, 1.0, p.length())
			image.set_pixel(x, y, Color(0, 0, 0, 0.58 * core + 0.26 * soft))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func plant(left: bool, fallback: Vector3) -> Vector3:
	if visible and not _soles.is_empty():
		var sole := _soles[0 if left else 1]
		if sole.visible:
			return sole.global_position
	return fallback
