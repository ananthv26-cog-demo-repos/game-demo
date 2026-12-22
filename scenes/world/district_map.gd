extends Control

const CityData := preload("res://scenes/world/city_data.gd")
const CHART := preload("res://assets/city/chart.png")
const INK := Color("#070d1d")
const TEXT := Color("#eff8ff")
const CYAN := Color("#5bfff3")
const MUTED := Color("#9eb9d1")
const AMBER := Color("#ffb662")
const PANEL := 470.0
const ACTIVITIES := "res://scenes/world/activities/"
const OVERVIEW := Vector2(-3584, 790)
const DAYS := ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]

var center := OVERVIEW
var zoom := 1.0
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _dragging := false
var _pressed := Vector2.ZERO
var _hover := -1
var _last_focus := Vector2.INF
var _traveling := false
var _travel_error := ""
var activities: Array[Resource] = []
@onready var world := get_node("../..")
@onready var layer := get_parent() as CanvasLayer


func _ready() -> void:
	# The atlas must work before the destination district streams in.
	var files := ResourceLoader.list_directory(ACTIVITIES)
	files.sort()
	for file in files:
		if file.ends_with(".tres"):
			activities.append(load(ACTIVITIES + file))
	world.get_node("Clock").minute_changed.connect(func(_day, _minute): queue_redraw())


func _exit_tree() -> void:
	if layer.visible:
		Input.mouse_mode = _mouse_mode


func _process(_delta: float) -> void:
	if layer.visible and _last_focus != world.focus:
		_last_focus = world.focus
		queue_redraw()


func toggle() -> void:
	layer.visible = not layer.visible
	if layer.visible:
		_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		center = OVERVIEW
		zoom = 1.0
	else:
		Input.mouse_mode = _mouse_mode
	_dragging = false
	_travel_error = ""
	queue_redraw()


func _scale() -> float:
	return minf((size.x - PANEL - 104) / 9216.0, (size.y - 128) / 8240.0) * zoom


func _project(xz: Vector2) -> Vector2:
	return (size + Vector2(PANEL, 0)) * 0.5 + (xz - center) * _scale()


func _unproject(pixel: Vector2) -> Vector2:
	return center + (pixel - (size + Vector2(PANEL, 0)) * 0.5) / _scale()


func _row(i: int) -> Rect2:
	return Rect2(38, 210 + i * 100, PANEL - 76, 90)


func _activity_row(i: int) -> Rect2:
	return Rect2(38, 653 + i * 68, PANEL - 76, 62)


func _travel_button() -> Rect2:
	return Rect2((size.x + PANEL) * 0.5 - 184, 9, 368, 52)


func _teleport() -> void:
	_traveling = true
	queue_redraw()
	_travel_error = await world.teleport_to_pin()
	_traveling = false
	if _travel_error.is_empty():
		toggle()
	else:
		queue_redraw()


func _input(event: InputEvent) -> void:
	if _traveling:
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"toggle_minimap") or (layer.visible and event.is_action_pressed(&"pause")):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not layer.visible:
		return
	if event is InputEventMouseMotion:
		_hover = -1
		for i in world.data.districts.size():
			if _row(i).has_point(event.position):
				_hover = i
		for i in activities.size():
			if _activity_row(i).has_point(event.position):
				_hover = world.data.districts.size() + i
		if _dragging:
			center -= event.relative / _scale()
			center = center.clamp(CityData.FRAME.position, CityData.FRAME.end)
	elif event is InputEventMouseButton:
		_click(event)
	else:
		return
	queue_redraw()
	get_viewport().set_input_as_handled()


func _click(event: InputEventMouseButton) -> void:
	var p := event.position
	if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_pressed = p
	if event.button_index == MOUSE_BUTTON_LEFT and world.waypoint.is_finite() and _travel_button().has_point(p):
		if not event.pressed and not _dragging and _travel_button().has_point(_pressed):
			_teleport()
		_dragging = false
		return
	if not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if _dragging and p.x > PANEL and _pressed.distance_to(p) < 5.0:
				var xz := _unproject(p)
				if CityData.FRAME.has_point(xz):
					_travel_error = ""
					world.waypoint = xz
					var nearest := 16.0
					for poi in world.points_of_interest():
						var distance := _project(poi.position).distance_to(p)
						if distance < nearest:
							world.waypoint = poi.position
							nearest = distance
					if zoom >= 9:
						for activity in activities:
							var pos: Vector2 = activity.get_meta("position")
							var distance := _project(pos).distance_to(p)
							if distance < nearest:
								world.waypoint = pos
								nearest = distance
			_dragging = false
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		world.waypoint = Vector2.INF
	elif event.button_index == MOUSE_BUTTON_LEFT:
		_travel_error = ""
		if p.x > PANEL and (p.y < 70 or p.y > size.y - 70):
			return
		for i in activities.size():
			if _activity_row(i).has_point(p):
				world.waypoint = activities[i].get_meta("position")
				center = world.waypoint
				zoom = 18
				return
		for i in world.data.districts.size():
			if _row(i).has_point(p):
				center = world.data.districts[i].position
				zoom = 3.5
				return
		_dragging = p.x > PANEL
	elif p.x > PANEL and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var anchor := _unproject(p)
		zoom = clampf(zoom * (1.3 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.3), 1, 24)
		center = OVERVIEW if zoom == 1 else center + anchor - _unproject(p)


func _text(at: Vector2, value: String, height: int, color: Color = TEXT) -> void:
	draw_string(get_theme_default_font(), at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, color)


func _tag(at: Vector2, value: String, accent: Color) -> void:
	var width := get_theme_default_font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 28
	var box := Rect2(at - Vector2(width, 38) / 2, Vector2(width, 38))
	draw_rect(box.grow(3), Color(accent, 0.17))
	draw_rect(box, Color(INK, 0.94))
	draw_line(box.position, box.position + Vector2(0, 38), accent, 3)
	_text(box.position + Vector2(14, 26), value, 19, accent)


func _marker(at: Vector2, color: Color, radius: float) -> void:
	draw_circle(at, radius * 2.1, Color(color, 0.16))
	draw_circle(at, radius, INK)
	draw_circle(at, radius, color, false, 2.0, true)
	draw_circle(at, radius * 0.45, color, true, -1, true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var origin := _project(CityData.FRAME.position)
	for x in range(int(fposmod(origin.x, 60)), int(size.x), 60):
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(CYAN, 0.055))
	for y in range(int(fposmod(origin.y, 60)), int(size.y), 60):
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(CYAN, 0.055))
	draw_texture_rect(CHART, Rect2(origin, CityData.FRAME.size * _scale()), false)
	_draw_routes()
	for d in world.data.districts:
		if zoom < 2.6:
			_tag(_project(d.label), d.name.to_upper(), d.color)
	for poi in world.points_of_interest():
		var point := _project(poi.position)
		_marker(point, TEXT, 7)
		if zoom >= 2.6 or poi.name in ["Golden Gate Bridge", "Ferry Building", "Farmers Market"]:
			var offset := Vector2(0, -38)
			if poi.name == "Farmers Market":
				offset = Vector2(0, 46)
			elif poi.name == "Golden Gate Bridge":
				offset = Vector2(130, 0)
			_tag(point + offset, poi.name, TEXT)
	for activity in activities:
		var pos: Vector2 = activity.get_meta("position")
		var point := _project(pos)
		if zoom >= 9:
			_marker(point, AMBER, 7)
		if world.waypoint == pos:
			_tag(point + Vector2(0, 52), activity.get_meta("title"), AMBER)
	if world.waypoint != Vector2.INF:
		_marker(_project(world.waypoint), AMBER, 16)
	_marker(_project(world.focus), CYAN, 12)
	_draw_frame()
	_draw_sidebar()


func _draw_routes() -> void:
	var a := _project(Vector2(-7250, -1456))
	var b := _project(Vector2(-7493, -3896))
	draw_line(a, b, Color("#ff5a2866"), 9, true)
	draw_line(a, b, Color("#ff6937"), 2.5, true)
	for route in world.data.transit:
		var pixels := PackedVector2Array()
		for point in route:
			pixels.append(_project(point))
		draw_polyline(pixels, Color(AMBER, 0.26), 8, true)
		draw_polyline(pixels, AMBER, 2.5, true)


func _draw_frame() -> void:
	draw_rect(Rect2(PANEL, 0, size.x - PANEL, 70), INK)
	draw_rect(Rect2(PANEL, size.y - 70, size.x - PANEL, 70), INK)
	var feet := size.y - 28
	var meters := 1000 if zoom < 2.6 else (250 if zoom < 9 else 50)
	var bar := Vector2(PANEL + 40, 38)
	draw_line(bar, bar + Vector2(meters * _scale(), 0), TEXT, 3)
	_text(bar + Vector2(meters * _scale() + 14, 7), "%d m" % meters, 18)
	_text(Vector2(size.x - 294, 45), "F   /   MARKET & WHARVES", 18, AMBER)
	var button := _travel_button()
	if world.waypoint.is_finite():
		var label := "TELEPORT TO PIN"
		if world.waypoint == world.BRIDGE:
			label = "TELEPORT TO BRIDGE OVERLOOK"
		if _traveling:
			label = "LOADING DESTINATION…"
		elif not _travel_error.is_empty():
			label = _travel_error
		var hover := button.has_point(get_local_mouse_position())
		draw_rect(button, TEXT if hover else CYAN)
		draw_string(get_theme_default_font(), button.position + Vector2(0, 33),
				label, HORIZONTAL_ALIGNMENT_CENTER, button.size.x, 19, INK)
	else:
		_text(button.position + Vector2(12, 33), "Click the map to pin or teleport", 19, CYAN)
	var north := Vector2(size.x - 77, 126)
	draw_circle(north, 39, Color(INK, 0.95))
	draw_arc(north, 39, 0, TAU, 64, CYAN, 1.5, true)
	draw_colored_polygon(PackedVector2Array([north + Vector2(0,-32), north + Vector2(-10,-5), north + Vector2(10,-5)]), CYAN)
	_text(north + Vector2(-7, 22), "N", 19)
	_text(Vector2(PANEL + 40, feet), "SCROLL   Zoom      /      DRAG   Pan      /      CLICK   Pin      /      RMB   Clear pin", 18, MUTED)
	_text(Vector2(size.x - 217, feet), "M   /   ESC      Close", 18, CYAN)


func _draw_sidebar() -> void:
	draw_rect(Rect2(0, 0, PANEL, size.y), INK)
	draw_line(Vector2(PANEL, 0), Vector2(PANEL, size.y), Color(CYAN, 0.3))
	_text(Vector2(44, 69), "S F    /    2 0 8 4", 21, CYAN)
	_text(Vector2(40, 136), "San Francisco", 53)
	_text(Vector2(44, 178), "D I S T R I C T    A T L A S", 19, MUTED)
	var active: String = world.district_name_at(world.focus)
	var region: String = world.data.district_at(world.focus).get("name", "")
	for i in world.data.districts.size():
		var d: Dictionary = world.data.districts[i]
		var box := _row(i)
		draw_rect(box, Color(d.color, 0.18 if i == _hover else 0.07))
		draw_line(box.position, box.position + Vector2(0, box.size.y), d.color, 4)
		_text(box.position + Vector2(18, 41), "0%d" % (i + 1), 21, d.color)
		_text(box.position + Vector2(65, 41), d.name, 22)
		_text(box.position + Vector2(65, 75), d.landmark, 18, d.color)
		if region == d.name:
			_marker(box.position + Vector2(32, 69), d.color, 6)
	if not activities.is_empty():
		_text(Vector2(44, 640), "ACTIVITIES    /    CLICK TO PIN", 19, AMBER)
	for i in activities.size():
		var activity := activities[i]
		var box := _activity_row(i)
		var pinned: bool = world.waypoint == activity.get_meta("position")
		var hovered: bool = _hover == world.data.districts.size() + i
		draw_rect(box, Color(AMBER, 0.2 if pinned or hovered else 0.08))
		draw_line(box.position, box.position + Vector2(0, box.size.y), AMBER, 4)
		_marker(box.position + Vector2(28, 31), AMBER, 12 if pinned else 6)
		_text(box.position + Vector2(53, 26), activity.get_meta("title"), 22)
		_text(box.position + Vector2(53, 51), activity.get_meta("detail"), 18, AMBER)
	var y := size.y - 198
	var clock: Node = world.clock
	_text(Vector2(44, y), "%s   %02d:%02d" % [DAYS[clock.weekday], clock.minute / 60, clock.minute % 60], 22, CYAN)
	_text(Vector2(44, y + 40), active, 24)
	if world.waypoint != Vector2.INF:
		_text(Vector2(44, y + 82), "Pin   /   %d m away" % world.focus.distance_to(world.waypoint), 20, AMBER)
	elif clock.market_open():
		_text(Vector2(44, y + 82), "Farmers Market   /   open until 12:00", 19, AMBER)
	_text(Vector2(44, size.y - 39), "DataSF    /    USGS 3DEP", 16, MUTED)
	if world.data.osm:
		_text(Vector2(44, size.y - 70), "© OpenStreetMap contributors   /   ODbL", 16, MUTED)
