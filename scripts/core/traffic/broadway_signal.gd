extends Node3D
## One physics clock drives both sets of lamps, curb departures and lane admission.

const POLK := Vector2(-2379.98, -147.56)
const COLUMBUS := Vector2(-1051.89, -368.83)
enum { RED, AMBER, GREEN }
enum { WALK, FINISH, BROADWAY_GO, BROADWAY_WARN, CLEAR, SIDE_GO, SIDE_WARN, ALL_RED }
# The longest crossing is 17 m; even the 1.12 m/s walkers get time to finish.
const SECONDS := [7, 16, 16, 3, 2, 16, 3, 2]

var junction: Vector2
var phase := WALK
var remaining := float(SECONDS[WALK])
var hardware := preload("res://scenes/props/signal_hardware.gd").new()


func install(world: Node) -> void:
	add_child(hardware)
	# Clockwise from the eastbound driver's far-right corner. Aim each
	# mast back along the incoming lane, not the bend on the departure.
	if junction == POLK:
		hardware.install(world, junction,
			[Vector2(7.5, 7.62), Vector2(-5.82, 8.12), Vector2(-8.2, -5.63), Vector2(5.74, -8.09)],
			[Vector2(0.986, -0.164), Vector2(0.164, 0.986), Vector2(-0.994, -0.112), Vector2(-0.164, -0.986)])
	else:
		hardware.install(world, junction,
			[Vector2(14.8, 4.15), Vector2(-2.2, 7.6), Vector2(-14.8, -4.15), Vector2(2.2, -7.6)],
			[Vector2(0.987, -0.158), Vector2(0.758, 0.653), Vector2(-0.986, 0.165), Vector2(-0.758, -0.653)])


func advance(delta: float, occupied: bool) -> void:
	remaining -= delta
	if remaining <= 0:
		if occupied and phase in [CLEAR, ALL_RED]:
			remaining = 0
			return
		phase = (phase + 1) % SECONDS.size()
		remaining += SECONDS[phase]
	hardware.display(0, aspect(true))
	hardware.display(1, aspect(false))
	var blink := phase == FINISH and fmod(remaining, 1.0) < 0.45
	hardware.display(2, 4 if phase == WALK else -1 if blink else 3)


func aspect(broadway: bool) -> int:
	if phase == (BROADWAY_GO if broadway else SIDE_GO):
		return GREEN
	if phase == (BROADWAY_WARN if broadway else SIDE_WARN):
		return AMBER
	return RED


func crossing(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := junction.direction_to((a + b) * 0.5)
	if junction == COLUMBUS:
		# The perpendicular survey endpoints land inside the other street at
		# the acute corners. Skew the crossing between actual sidewalk landings.
		var side := out.orthogonal() * (1 if absf(out.x) > 0.9 else -1)
		a = junction + out * 5.1 + side * 7.0
		b = junction + out * 15.1 - side * 6.4
	return PackedVector2Array([a + out * 9, a, b, b + out * 9])
