extends StaticBody3D

# Approximate the asphalt shader's water field in road-local metres, omitting
# sub-tread roughness and grain rather than reading textures back from the GPU.
func water_depth(point: Vector3) -> float:
	var local := to_local(point)
	var p := Vector2(local.x, local.z)
	var patches := 0.52 * _noise(p * Vector2(0.64, 0.4)) + 0.27 * _noise(p * Vector2(1.7, 1.3))
	patches += 0.14 * _noise(p * 5.6) + 0.035
	var lane := minf(absf(absf(p.x) - 2.0), absf(absf(p.x) - 5.3))
	var tire := 1.0 - smoothstep(0.08, 0.28, absf(lane - 0.81 + (patches - 0.5) * 0.17))
	var gutter := smoothstep(6.65, 7.16, absf(p.x) + (patches - 0.5) * 0.36)
	return 0.12 + 0.88 * smoothstep(0.38, 0.61, patches + gutter * 0.33 - tire * 0.085)


func _noise(p: Vector2) -> float:
	var cell := p.floor()
	var f := p - cell
	f = f * f * (Vector2.ONE * 3 - f * 2)
	return lerpf(lerpf(_hash(cell), _hash(cell + Vector2.RIGHT), f.x),
		lerpf(_hash(cell + Vector2.DOWN), _hash(cell + Vector2.ONE), f.x), f.y)


func _hash(cell: Vector2) -> float:
	var p := Vector3(cell.x, cell.y, cell.x) * Vector3(0.1031, 0.1030, 0.0973)
	p -= p.floor()
	p += Vector3.ONE * p.dot(Vector3(p.y, p.z, p.x) + Vector3.ONE * 33.33)
	var value := (p.x + p.y) * p.z
	return value - floorf(value)
