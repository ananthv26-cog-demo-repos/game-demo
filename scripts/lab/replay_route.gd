extends RefCounted

const MAX_FRAMES := 3600

var frames: Array[Dictionary] = []
var error := ""


func compile(plan: Dictionary) -> bool:
	frames.clear()
	error = ""
	for key in plan:
		if key not in ["scene", "seed", "exposure", "fov", "preset", "stride", "path", "probes"]:
			return _reject("Unknown route field: %s" % key)
	var scene: Variant = plan.get("scene")
	if not scene is String or not scene.begins_with("res://") or not scene.ends_with(".tscn"):
		return _reject("Expected a res:// scene path.")
	if not _integer(plan.get("seed"), 0, 2147483647):
		return _reject("Expected a non-negative 32-bit seed.")
	if not _number(plan.get("exposure")) or not _number(plan.get("fov")):
		return _reject("Expected exposure and fov.")
	if not _integer(plan.get("stride", 1), 1, MAX_FRAMES):
		return _reject("Invalid capture stride.")
	var path: Variant = plan.get("path", [])
	var probes: Variant = plan.get("probes", [])
	if not path is Array or not probes is Array or (path.is_empty() and probes.is_empty()):
		return _reject("Provide path and/or probes arrays with at least one entry.")
	var previous := Transform3D.IDENTITY
	for index in path.size():
		var key: Variant = path[index]
		if not _valid_view(key, "target", "frames"):
			return _reject("Invalid path view %d." % index)
		var position := _vec(key.position)
		var direction := _vec(key.target) - position
		if not _valid_direction(direction):
			return _reject("Invalid look direction at view %d." % index)
		var pose := Transform3D(Basis.looking_at(direction), position)
		var steps: Variant = key.get("frames", 1)
		if not _integer(steps, 1, MAX_FRAMES) or (index == 0 and steps != 1):
			return _reject("Use positive segment frames; the first view starts immediately.")
		if (frames.size() + steps) * 2 > MAX_FRAMES:
			return _reject("Path too long.")
		for step in range(1, int(steps) + 1):
			var view := pose if step == steps else previous.interpolate_with(pose, float(step) / steps)
			var capture: bool = step == steps or frames.size() % int(plan.get("stride", 1)) == 0
			frames.append({"name": key.name, "pose": view, "pass": "out", "capture": capture})
		previous = pose
	for index in range(frames.size() - 1, -1, -1):
		var frame := frames[index].duplicate()
		frame.pass = "back"
		frame.pose.basis = frame.pose.basis.rotated(Vector3.UP, PI)
		frames.append(frame)
	if frames.size() + probes.size() * 4 > MAX_FRAMES:
		return _reject("Too many probes.")
	for probe in probes:
		if not _valid_view(probe, "direction", "gap_m"):
			return _reject("Invalid threshold probe.")
		var direction := _vec(probe.direction)
		var gap: Variant = probe.get("gap_m", 0.00001)
		if not _valid_direction(direction) or not _number(gap) or gap <= 0:
			return _reject("Invalid probe direction or gap.")
		var center := _vec(probe.position)
		for sign in [1, -1]:
			var facing: Vector3 = direction.normalized() * sign
			var offset: Vector3 = facing * (gap * 0.5)
			if not offset.is_finite() or center - offset == center or center + offset == center:
				return _reject("Probe below coordinate precision; increase gap_m.")
			for side in [-1, 1]:
				frames.append({
					"name": probe.name, "pass": "enter" if sign == 1 else "exit",
					"pose": Transform3D(Basis.looking_at(facing), center + offset * side),
					"capture": true, "side": side,
				})
	return true


func _reject(message: String) -> bool:
	error = message
	return false


static func _valid_view(value: Variant, aim: String, option: String) -> bool:
	if not value is Dictionary or not value.get("name") is String or value.name.strip_edges().is_empty():
		return false
	for key in value:
		if key not in ["name", "position", aim, option]:
			return false
	return _vector(value.get("position")) and _vector(value.get(aim))


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value) and value >= low and value <= high and value == int(value)


static func _vector(value: Variant) -> bool:
	return value is Array and value.size() == 3 and value.all(_number) and _vec(value).is_finite()


static func _vec(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])


static func _valid_direction(direction: Vector3) -> bool:
	return direction.is_finite() and direction.normalized().cross(Vector3.UP).length() > 0.0001
