extends "res://scripts/core/traffic/street_driver.gd"
## Double-ended single-track local. Distances run south along the palm median.

const MEDIAN := Vector2(38, -39)
const AXIS := Vector2(0.59, 0.81)
const NORTH := -76.0
const PLAZA := 8.0
const SOUTH := 40.0
const DWELL := 6.0
const CRUISE := 4.1

var world: World
var next_stop := PLAZA
var bell := AudioStreamPlayer3D.new()


static func point(meters: float, offset := 0.0) -> Vector2:
	var along := AXIS.normalized()
	return MEDIAN + along * meters + along.orthogonal() * (5.0 + offset)


func _init(city: World) -> void:
	name = "FerryShuttle"
	world = city
	path = Curve2D.new()
	path.add_point(point(NORTH))
	path.add_point(point(SOUTH))
	setup(2, Color.WHITE)
	bell.stream = preload("res://assets/audio/grip_bell.ogg")
	bell.position.y = 2.6
	bell.unit_size = 16
	bell.max_distance = 105
	add_child(bell)
	# Start at the opposite terminus if the player is already at the north stop.
	if city.focus.distance_to(point(NORTH)) < 15:
		distance = path.get_baked_length()
		direction = -1
	place(world)


func _physics_process(delta: float) -> void:
	# The first double strike is followed by quieter calls on the ambient loop.
	if bell.playing and bell.get_playback_position() > 5:
		bell.stop()
	if xz().distance_squared_to(world.focus) > 300 * 300:
		sound.stop()
		return
	if dwell > 0:
		dwell = maxf(0, dwell - delta)
		return
	var remaining := (next_stop - NORTH - distance) * direction
	if remaining > 0.02:
		var stopped := speed == 0
		advance(world, delta, minf(CRUISE, sqrt(2.4 * remaining)))
		if stopped and speed > 0 and not bell.playing and DisplayServer.get_name() != "headless":
			bell.play(1.0)
		return
	dwell = DWELL
	speed = 0
	sound.stop()
	if next_stop == PLAZA:
		next_stop = SOUTH if direction > 0 else NORTH
	else:
		direction *= -1
		get_child(0).rotate_y(PI)
		place(world)
		next_stop = PLAZA
