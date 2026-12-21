extends "../survey_block.gd"
const Tile := preload("res://scenes/world/street_face_tile.gd")
const Faces := preload("res://scenes/world/street_faces.gd")
const SITES := ["201006.0002921", "201006.0009179", "201006.0008737", "201006.0013158", "201006.0010378"]

var frontages: Array[Faces.Lot] = []


static func character(at: Vector2, area: float, key: int) -> int:
	if at.y > 2830:
		if area > 650 and key % 3 == 0:
			return MILL
		return EDWARDIAN if key % 5 < 3 else STUCCO
	# New construction clusters around the Third Street and Tidal campuses.
	var campus := minf(at.distance_to(Vector2(-425, 1150)), at.distance_to(Vector2(-959, 1835)))
	if area > 420 and campus < 220 and key % 4 != 0:
		return SOLAR if key % 3 else CURTAIN
	if area > 750 and key % 5 == 1:
		return DECO
	if area < 220:
		return EDWARDIAN if key % 2 else STUCCO
	return MILL if key % 3 else CLASSICAL


func build(data: CityData, lots: Array) -> void:
	terrain = data
	for lot in lots:
		var outline: PackedVector2Array = lot.rings[0]
		if lot.id in SITES:
			continue
		# Use the unsimplified bounds center, as Downtown does on the shared boundary.
		var bounds := Rect2(outline[0], Vector2.ZERO)
		for p in outline:
			bounds = bounds.expand(p)
		if bounds.get_area() < 18:
			continue
		var owner = data.district_at(bounds.get_center()).get("id")
		# Marina and the map fringe have no competing survey builder.
		if owner == null or owner == "golden_gate_marina":
			owner = data.district_at(outline[0]).get("id")
		if owner != "soma_mission":
			continue
		var plan := PackedVector2Array()
		var base := INF
		var grade := -INF
		for p in outline:
			if not plan.is_empty() and p.distance_squared_to(plan[-1]) < 0.25:
				continue
			plan.append(p)
			var y := data.height_at(p)
			base = minf(base, y)
			grade = maxf(grade, y)
		if plan.size() > 1 and plan[-1].distance_to(plan[0]) < 0.5:
			plan.resize(plan.size()-1)
		if plan.size() < 3:
			continue
		var key: int = lot.id.hash()
		var area := 0.0
		for i in plan.size():
			area += (plan[i-1] - plan[0]).cross(plan[i] - plan[0]) * 0.5
		var style := character(bounds.get_center(), absf(area), key)
		var stories := 2 + (key >> 3) % 3
		if style in [CURTAIN, SOLAR]:
			stories = 6 + (key >> 5) % 10
		elif style in [CLASSICAL, DECO]:
			stories = 4 + (key >> 5) % 5
		var height := stories * (4.4 if style == MILL else 3.6)
		var start := vertices.size()
		var face := Faces.Lot.new(plan, bounds, grade + height, paint_for(style, key), key)
		if style != STUCCO:
			face.shop_tops.resize(plan.size())
		building(plan, base - 1.5, grade, height, style, key, face.shop_tops)
		if vertices.size() > start:
			frontages.append(face)


func extrude(plan: PackedVector2Array, low: float, high: float, tint: Color) -> void:
	_extrude(plan, low, low, high, tint, CURTAIN if tint.a > 0.8 else MILL, 11)


func paint_lanes(data: CityData, cell: Vector2i, parent: Node3D) -> void:
	var area := Rect2(Vector2(cell * CityData.CELL),Vector2.ONE * CityData.CELL)
	var paint := preload("res://scenes/interiors/fitout.gd").new(parent)
	for line in data.roads_in(area):
		var a := line[0]
		var b := line[-1]
		var length := a.distance_to(b)
		if length < 45 or length > 225 or not area.has_point((a+b)*0.5):
			continue
		if data.district_at(a).get("id") != "soma_mission":
			continue
		for j in range(1,line.size()):
			a = line[j-1]
			b = line[j]
			var axis := a.direction_to(b)
			length = a.distance_to(b)
			for i in range(16,int(length)-14,7):
				_stripe(paint,data,a+axis*i,axis,2.9,0.14,"ffd264")
			if length > 38:
				for end in [a + axis*10, b - axis*10]:
					for i in range(-3,4):
						_stripe(paint,data,end+axis.orthogonal()*i,axis,2.65,0.5,"f8f2de")
	paint.finish()


func _stripe(paint, data: CityData, p: Vector2, axis: Vector2, length: float, width: float, tint: String) -> void:
	var slope := data.height_at(p+axis) - data.height_at(p-axis)
	paint.part("concrete",Vector3(p.x,data.height_at(p)+0.028,p.y),Vector3(width,0.016,length),
		tint,"box",Vector3(-atan(slope*0.5),atan2(axis.x,axis.y),0))
