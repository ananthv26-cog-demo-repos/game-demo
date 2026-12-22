extends RefCounted

const CityData := preload("city_data.gd")
const CurbParking := preload("curb_parking.gd")
const Streets := preload("res://scenes/world/districts/north_beach_russian_hill/streets.gd")
const SEARCH_RADIUS := 48
var lots: Array[PackedVector2Array] = []


func find(city: CityData, player: CharacterBody3D, pin: Vector2) -> Vector3:
	# A streamed building's walls may not exist yet, and even a complete
	# shell can have a clear capsule inside. Check the survey independently.
	for cell in CityData._cells(Rect2(pin, Vector2.ZERO).grow(SEARCH_RADIUS + CityData.CELL)):
		for lot in city.footprints_in_cell(cell):
			var ring: PackedVector2Array = lot.rings[0]
			var bounds := Rect2(ring[0], Vector2.ZERO)
			for p in ring:
				bounds = bounds.expand(p)
			if bounds.grow(SEARCH_RADIUS + 5).has_point(pin):
				lots.append(ring)

	var space := player.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 2.0
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = capsule
	clearance.exclude = [player.get_rid()]
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	for radius in [0, 1, 2, 3, 5, 8, 12, 16, 22, 30, 38, SEARCH_RADIUS]:
		var steps := 1 if radius == 0 else maxi(8, radius * 2)
		for i in steps:
			var at := pin + Vector2.from_angle(i * TAU / steps) * float(radius)
			var y := city.height_at(at)
			if y <= -1.5 or not CityData.FRAME.has_point(at) or _blocked(at):
				continue
			ray.from = Vector3(at.x, y + 3, at.y)
			ray.to = Vector3(at.x, y - 0.5, at.y)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or hit.normal.y < 0.90 or hit.position.y > y + 1.25:
				continue
			if hit.collider.get_parent() is CurbParking:
				continue
			var feet: Vector3 = hit.position + Vector3.UP * 0.08
			clearance.transform.origin = feet + Vector3.UP
			if space.intersect_shape(clearance, 1).is_empty():
				return feet
	return Vector3.INF


func facing(at: Vector2, pin: Vector2) -> Vector2:
	# A pin inside a building can put the player right against its facade.
	# Keep space for the first few steps and the camera behind them.
	var back := pin.direction_to(at)
	var fallback := Vector2.ZERO
	for step in 19:
		for side in [-1, 1]:
			var dir := back.rotated(deg_to_rad(step * side * 10.0))
			if _blocked(at - dir * 2) or _blocked(at - dir * 4):
				continue
			if not _blocked(at + dir * 3):
				return dir
			if fallback.is_zero_approx():
				fallback = dir
	return back if fallback.is_zero_approx() else fallback


func _blocked(at: Vector2) -> bool:
	# Lombard's planted switchbacks are visual geometry, not solid walls.
	var offset := at - Streets.TOP
	if absf(offset.dot(Streets.HYDE)) < 13 and absf(offset.dot(Streets.EAST) - 73) < 65:
		return true
	for ring in lots:
		if CityData.distance_to(at, ring) < 0.6:
			return true
	return false
