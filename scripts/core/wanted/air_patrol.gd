extends Node
## Ambient police traffic only. The patrol drones own detection and pursuit.

const Cruiser := preload("air_cruiser.gd")
# World metres, including altitude above the city datum. The low legs run down
# open street corridors; climb out before banking across rooftops or masts.
const CIRCUITS := {
	"CrissyField": [
		Vector3(-6458, 19, -1341), Vector3(-6505, 14, -1310), Vector3(-6552, 12, -1302),
		Vector3(-6594, 19, -1318), Vector3(-6625, 28, -1387), Vector3(-6556, 31, -1456),
		Vector3(-6451, 28, -1441), Vector3(-6426, 24, -1387),
	],
	"Marina": [
		Vector3(-4635, 21, -1157), Vector3(-4490, 15, -1181), Vector3(-4343, 20, -1206),
		Vector3(-4263, 29, -1279), Vector3(-4322, 32, -1364), Vector3(-4554, 30, -1326),
		Vector3(-4702, 26, -1248),
	],
	"Lombard": [
		Vector3(-2208, 92, -903), Vector3(-2200, 94, -854), Vector3(-2194, 94, -820),
		Vector3(-2188, 98, -783), Vector3(-2174, 110, -726), Vector3(-2103, 112, -680),
		Vector3(-1998, 99, -725), Vector3(-1994, 80, -870), Vector3(-2100, 87, -977),
		Vector3(-2197, 89, -957),
	],
	"WashingtonSquare": [
		Vector3(-1459, 51, -624), Vector3(-1338, 46, -645), Vector3(-1219, 51, -666),
		Vector3(-1194, 57, -753), Vector3(-1306, 55, -812), Vector3(-1465, 49, -771),
		Vector3(-1503, 50, -688),
	],
	"FerryPlaza": [
		Vector3(-5, 34, -150), Vector3(43, 18, -68), Vector3(113, 28, 13),
		Vector3(210, 36, 22), Vector3(260, 39, -69), Vector3(190, 40, -211),
		Vector3(68, 37, -288), Vector3(-4, 34, -235),
	],
	"Sixteenth": [
		Vector3(-2270, 32, 3292), Vector3(-2150, 26, 3282), Vector3(-2040, 30, 3273),
		Vector3(-1985, 35, 3193), Vector3(-2078, 36, 3129), Vector3(-2257, 37, 3144),
		Vector3(-2326, 34, 3214),
	],
}

var _bounds: Dictionary[String, Rect2] = {}
var _active: Dictionary[String, Cruiser] = {}


func _ready() -> void:
	for id: String in CIRCUITS:
		var first: Vector3 = CIRCUITS[id][0]
		var bounds := Rect2(Vector2(first.x, first.z), Vector2.ZERO)
		for p: Vector3 in CIRCUITS[id]:
			bounds = bounds.expand(Vector2(p.x, p.z))
		_bounds[id] = bounds


func _process(_delta: float) -> void:
	var focus: Vector2 = get_parent().focus
	for id in _bounds:
		if _active.has(id):
			if not _bounds[id].grow(500).has_point(focus):
				_active[id].queue_free()
				_active.erase(id)
		elif _bounds[id].grow(400).has_point(focus):
			var unit := Cruiser.new()
			unit.name = id
			unit.route = circuit(CIRCUITS[id])
			unit.speed = 13.0 + absi(id.hash()) % 5
			add_child(unit)
			_active[id] = unit


static func circuit(points: Array) -> Curve3D:
	var path := Curve3D.new()
	path.bake_interval = 0.75
	for i in points.size() + 1:
		var p: Vector3 = points[i % points.size()]
		var prev: Vector3 = points[i - 1]
		var next: Vector3 = points[(i + 1) % points.size()]
		var tangent := prev.direction_to(next) / 3.0
		path.add_point(p, -tangent * p.distance_to(prev), tangent * p.distance_to(next))
	return path
