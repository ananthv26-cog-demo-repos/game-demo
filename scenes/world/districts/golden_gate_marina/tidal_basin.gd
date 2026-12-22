extends RefCounted

# The survey floors the wetland at -1.4 m, above the game's -2 m sea.
# Cut two lobes and a tidal throat in the source grid so Jolt, swimmers
# and the streamed terrain all see the same bank, even after a reload.
static func restore(heights: PackedByteArray, frame: Rect2, step: int, side: int) -> void:
	# The survey rasterizes Torpedo Wharf as a solid -1.35 m spit.
	# Restore the bay floor below the piles, leaving the landfall intact.
	for z in range(-1620, -1524, step):
		for x in range(-6688, -6576, step):
			var cell := Vector2i((Vector2(x, z) - frame.position) / step)
			var offset := 2 * (cell.x + side * cell.y)
			if heights.decode_s16(offset) == -135:
				heights.encode_s16(offset, -700)
	for z in range(-1280, -1032, step):
		for x in range(-5552, -4980, step):
			var north := -1086.41 - (x + 5017.16) * 0.163 - z
			if north < 16 or (x > -5104 and north > 79):
				continue
			var cell := Vector2i((Vector2(x, z) - frame.position) / step)
			var offset := 2 * (cell.x + side * cell.y)
			var y := heights.decode_s16(offset) * 0.01
			if y < -3:
				continue
			var p := Vector2(x + 5250, z + 1120)
			var margin := minf(north - 16, minf(x + 5552, -4980 - x))
			var shore := minf((p / Vector2(2.9, 1)).length() - 49,
					((p + Vector2(125, -15)) / Vector2(2.1, 1)).length() - 43)
			var throat := absf(p.x - 16 - 10 * sin(p.y * 0.057)) - 14
			shore = minf(shore, maxf(throat, p.y + 10))
			shore += 3.8 * sin(x * 0.091 + z * 0.06) + 2.4 * sin(z * 0.2 - x * 0.13)
			var pool := -3.7 + 2.65 * smoothstep(-18, 7, shore)
			y = lerpf(minf(y, pool), y, smoothstep(4, 20, shore))
			# Lee side of the dune cordon and a narrow backwater near the trailhead.
			if x > -5200:
				var swale := absf(north - 42 - 5 * sin(x * 0.09))
				var edge := maxf(swale - 5, absf(x + 5041) - 34)
				y = minf(y, -2.75 + 4.1 * smoothstep(-4, 10, edge))
				var ridge := absf(north - 62 - 4 * cos(x * 0.06))
				var rise := (1.0 - smoothstep(0, 16, ridge)) * smoothstep(-5110, -5080, x)
				y += rise * (1.65 + 0.7 * sin(x * 0.17))
			if x >= -5156 and x <= -5092:
				var apron := maxf(absf(z + 1120) - 2, absf(x + 5124) - 23)
				y = lerpf(0.18, y, smoothstep(0, 8, apron))
			var original := heights.decode_s16(offset)
			heights.encode_s16(offset, roundi(lerpf(original, 100 * y, smoothstep(0, 12, margin))))
