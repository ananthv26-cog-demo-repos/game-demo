extends Node3D
## One physics clock drives both sets of lamps, curb departures and lane admission.

const POLK := Vector2(-2379.98, -147.56)
const COLUMBUS := Vector2(-1051.89, -368.83)
enum { RED, AMBER, GREEN }
enum { BROADWAY_GO, BROADWAY_WARN, CLEAR, SIDE_GO, SIDE_WARN, ALL_RED }
# Parallel crossings: 4 s to step off, then 16 s to finish (16.72 m at
# 1.12 m/s), including amber and all-red. Never release into a late walker.
const WALK_TIME := 4.0
const DISCHARGE_TIME := 4.0
const SECONDS := [16, 3, 1, 16, 3, 1]

var junction: Vector2
var phase := ALL_RED
var remaining := 1.0
var walk_enabled := false
var deferred := [false, false]
var leading_turn := false
var turn_time := 0.0
var extended := false
var crossing_now: Array[Node] = []
var hardware := preload("res://scenes/props/signal_hardware.gd").new()


func install(world: Node) -> void:
	add_child(hardware)
	# Clockwise from the eastbound driver's far-right corner. Aim each
	# mast back along the incoming lane, not the bend on the departure.
	if junction == POLK:
		hardware.install(world, junction,
			[Vector2(7.2, 6.45), Vector2(-5.82, 8.12), Vector2(-8.2, -5.63), Vector2(5.74, -8.09)],
			[Vector2(0.986, -0.164), Vector2(0.164, 0.986), Vector2(-0.994, -0.112), Vector2(-0.164, -0.986)])
	else:
		hardware.install(world, junction,
			[Vector2(14.8, 4.15), Vector2(-2.2, 7.6), Vector2(-14.8, -4.15), Vector2(2.2, -7.6)],
			[Vector2(0.987, -0.158), Vector2(0.758, 0.653), Vector2(-0.986, 0.165), Vector2(-0.758, -0.653)])


func advance(delta: float, occupied: bool, cars: Array) -> void:
	for i in range(crossing_now.size() - 1, -1, -1):
		var person := crossing_now[i]
		if not is_instance_valid(person) or not person.is_crossing():
			crossing_now.remove_at(i)
	# If a second consecutive queue needs a turn, give its leader the
	# junction first, then start a full parallel WALK instead of skipping it.
	if leading_turn:
		if occupied:
			turn_time += delta
			return
		leading_turn = false
		walk_enabled = true
	remaining -= delta
	if turn_time > 0 and not turns_blocked():
		# Count the turn towards normal green once WALK and the crossing
		# are clear. Don't cut off a driver waiting for the last walker.
		if remaining > turn_time or (not occupied and not _approaching(cars)):
			remaining = maxf(0, remaining - turn_time)
		turn_time = 0
	if remaining <= 0:
		if not extended and phase in [BROADWAY_GO, SIDE_GO] and _needs_extension(cars):
			remaining += DISCHARGE_TIME
			extended = true
			return
		if phase in [CLEAR, ALL_RED] and (occupied or not crossing_now.is_empty()):
			remaining = 0
			return
		turn_time = 0
		phase = (phase + 1) % SECONDS.size()
		remaining += SECONDS[phase]
		if phase in [BROADWAY_GO, SIDE_GO]:
			extended = false
			var road := int(phase == SIDE_GO)
			walk_enabled = not _turn_waiting(cars)
			leading_turn = not walk_enabled and deferred[road]
			deferred[road] = not walk_enabled and not leading_turn
	hardware.display(0, aspect(true))
	hardware.display(1, aspect(false))
	for road in 2:
		var parallel := walk_enabled and road == int(phase >= SIDE_GO)
		var blink := parallel and fmod(remaining, 1.0) < 0.45
		hardware.display(road + 2, 4 if walk(road == 0) else -1 if blink else 3)


func _approaching(cars: Array) -> bool:
	for car in cars:
		if car.junction == junction and aspect(car.on_broadway) == GREEN \
				and car.yield_at - car.distance < 12:
			return true
	return false


func _needs_extension(cars: Array) -> bool:
	# A car held by one of Columbus's short blocks for more than six
	# seconds cannot afford to miss this green and wait another 24 s.
	if junction != COLUMBUS:
		return false
	for car in cars:
		if car.junction == junction and aspect(car.on_broadway) == GREEN \
				and car.waited > 6 and car.yield_at - car.distance >= -0.01:
			return true
	return false


func _turn_waiting(cars: Array) -> bool:
	for car in cars:
		if car.junction == junction and car.turning and aspect(car.on_broadway) == GREEN \
				and car.yield_at - car.distance < 12:
			return true
	return false


func walk(broadway: bool) -> bool:
	return walk_enabled and aspect(broadway) == GREEN and remaining > SECONDS[phase] - WALK_TIME


func turns_blocked() -> bool:
	return walk(true) or walk(false) or not crossing_now.is_empty()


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
