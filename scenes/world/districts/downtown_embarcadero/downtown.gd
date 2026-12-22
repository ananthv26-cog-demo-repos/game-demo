extends Node3D

const City := preload("res://scenes/world/city_data.gd")
const World := preload("res://scenes/world/sf_world.gd")
const Blocks := preload("blocks.gd")
const Ferry := preload("ferry.gd")
const Market := preload("market.gd")
const Plaza := preload("plaza.gd")
const Skyline := preload("skyline.gd")
const Boulevard := preload("boulevard.gd")
const Kit := preload("kit.gd")
const PYRAMID := Vector2(-706.093, -72.454)
const MARKET_SIGHT := 600.0
const SALESFORCE := Vector2(-186.181, 521.701)
const COMMUTERS := ["May", "Bo", "Inez", "Cass", "Ari", "Lin", "Len", "Dev",
	"Faye", "Raj", "Anaïs", "Sid", "Em", "Vi", "Ash", "Jules"]

var world: World
var blocks: Blocks
var ferry: Ferry
var market: Market
var locals: Node3D


func _ready() -> void:
	world = get_tree().get_first_node_in_group("sf_world")
	if not world:
		set_process(false)
		return
	_ensure_conversations()
	blocks = Blocks.new(world.data)
	world.clock.minute_changed.connect(blocks.time_changed)
	blocks.time_changed(world.clock.weekday, world.clock.minute)
	ferry = Ferry.new(_anchor("FerryBuilding", City.CLOCK_TOWER, -0.933, 0.46))
	ferry.build(world.clock)
	Plaza.new(_anchor("FerryPlaza", City.MARKET, -0.933)).build(world, ferry.parent)
	market = Market.new(_anchor("MarketHours", City.MARKET, -0.933))
	market.install(world, ferry.parent)
	# Tents draw to 310 m. This close, show the district once its open market is complete.
	visible = market.settled() or world.focus.distance_to(City.MARKET) > MARKET_SIGHT
	# Spread the longer construction passes across the district prefetch window.
	await get_tree().process_frame
	Skyline.new(_anchor("Transamerica", PYRAMID, 0.154)).pyramid()
	Skyline.new(_anchor("Salesforce", SALESFORCE, -0.785)).salesforce(blocks.facade)
	Skyline.new(_anchor("BayBridge", Vector2(490, 708), 0.59, 0.0)).bridge()
	Skyline.new(_anchor("MarketOffices", Vector2(-104, 126), -2.355, 0.212)).arcade()
	await get_tree().process_frame
	Boulevard.new(_anchor("Embarcadero", Vector2.ZERO, 0.0, 0.0)).build(world)


func _ensure_conversations() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().root.find_children("*", "Node3D", true, false):
		if node is Kit.Crowd:
			# A neighboring district may own the current prompt handler.
			node.tree_exited.connect(_ensure_conversations, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
			return
	var conversations := Kit.Crowd.new()
	conversations.name = "Conversations"
	conversations.street_enabled = false
	world.add_child(conversations)


func _anchor(label: String, p: Vector2, yaw: float, y := INF) -> Node3D:
	var anchor := Node3D.new()
	anchor.name = label
	anchor.position = Vector3(p.x, world.ground_height(p) if is_inf(y) else y, p.y)
	anchor.rotation.y = yaw
	add_child(anchor)
	return anchor


func _exit_tree() -> void:
	if blocks:
		blocks.finish()


func _process(_delta: float) -> void:
	blocks.stream(self, world.focus)
	market.stream(world.focus)
	if not visible and market.settled():
		show()
	var distance := world.focus.distance_to(City.MARKET)
	if not locals and distance < 235:
		locals = _anchor("Plaza", Vector2.ZERO, 0.0, 0.0)
		var kit := Kit.new(locals)
		for i in COMMUTERS.size():
			var p := Vector2(9 + 5 * i, -14 - 5 * i) + Vector2.ONE * (-7 if i % 2 == 0 else 4)
			if i >= 8:
				p = Vector2(-1, 1).normalized() * (20 + 18 * (i - 8)) + Vector2(9.3, 9.3) * (-1 if i % 2 == 0 else 1)
			kit.resident(i, COMMUTERS[i], "commuter",
				"The ferries leave from the other side of the hall.", "See you on the boat.",
				Vector3(p.x, world.ground_height(p) + 0.1, p.y), Vector3(9, 0, -9))
		kit.finish()
	elif locals and distance > 290:
		locals.queue_free()
		locals = null
