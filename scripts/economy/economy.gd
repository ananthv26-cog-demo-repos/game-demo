extends CanvasLayer

const Cue := preload("res://scripts/audio/spatial_cue.gd")
const Inventory := preload("res://scripts/economy/inventory.gd")
const Menu := preload("res://scripts/economy/shop_menu.gd")
const RANGE := 2.0

var bag := Inventory.new()
var save_path := "user://sf_inventory.cfg"
var _player: Node3D
var _counter: Node3D
var _shop := ""
var _mouse_mode: Input.MouseMode
var _menu := Menu.new()
var _notice := ""
var _notice_left := 0.0
var _loaded := false
var _last_counter: Node3D
var _chime_delay := 0.0


func _ready() -> void:
	add_to_group(&"economy")
	process_mode = PROCESS_MODE_ALWAYS
	layer = 40
	add_child(_menu)
	_menu.request.connect(_handle)
	_menu.close_requested.connect(_close)


func credit(amount: int) -> void:
	if amount > 0:
		_load_once()
		bag.cash += amount
		_commit("+$%d   /   Balance $%d" % [amount, bag.cash])


func debit(amount: int) -> void:
	if amount > 0:
		_load_once()
		var paid := mini(bag.cash, amount)
		bag.cash -= paid
		_commit("-$%d   /   Balance $%d" % [paid, bag.cash])


func _load_once() -> void:
	if not _loaded:
		bag.restore(save_path)
		_loaded = true


func _commit(message: String) -> void:
	if bag.save(save_path) != OK:
		message += "   /   Save failed"
	_notice = message
	_notice_left = 3.0
	if _menu.visible:
		_menu.refresh(message)


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if _menu.visible and (player != _player or not _available() or not _valid_counter()):
		_close()
	if player == null:
		_menu.hint.hide()
		return
	if _player != player:
		_player = player
		_load_once()
		if not bag.use_item(bag.outfit, player):
			bag.use_item("casual", player)
	_menu.hint.visible = not get_tree().paused and _available()
	if get_tree().paused:
		return
	if bag.boost_left > 0:
		bag.boost_left = maxf(0, bag.boost_left - delta)
		if bag.boost_left == 0:
			bag.apply_perks(player)
	_notice_left -= delta
	if _menu.hint.visible:
		var near := _nearest()
		_chime_delay -= delta
		if near and near != _last_counter and _chime_delay <= 0:
			_register(near, preload("res://assets/audio/foley/arrival.wav"), -14)
			_chime_delay = 6.0
		_last_counter = near
		var prompt := "[ I ]   Wardrobe"
		if near != null:
			prompt = "[ E ]   %s      %s" % [near.get_meta("shop_name", "Shop"), prompt]
		_menu.hint.text = _notice if _notice_left > 0 else prompt
		if bag.boost_left > 0:
			_menu.hint.text += "      Cold brew   %ds" % ceili(bag.boost_left)


func _register(counter: Node3D, clip: AudioStream, db: float) -> void:
	var sound := counter.get_node_or_null("RegisterAudio") as AudioStreamPlayer3D
	if not sound:
		sound = AudioStreamPlayer3D.new()
		sound.name = "RegisterAudio"
		sound.process_mode = PROCESS_MODE_ALWAYS
		sound.unit_size = 6
		sound.position.y = 1.0
		sound.max_distance = 26
		counter.add_child(sound)
	sound.stream = clip
	Cue.play(sound, db)


func _available() -> bool:
	return is_instance_valid(_player) and _player.is_inside_tree() \
		and (not "controls_enabled" in _player or _player.controls_enabled) \
		and (not _player.has_method("is_swimming") or not _player.is_swimming())


func _nearest() -> Node3D:
	var closest: Node3D
	var distance := RANGE
	for node in get_tree().get_nodes_in_group(&"shop_counter"):
		if node is not Node3D or node.get_meta("shop_type", "") not in ["gear", "bar"]:
			continue
		var d := _player.global_position.distance_to(node.global_position)
		if d <= distance:
			closest = node
			distance = d
	return closest


func _valid_counter() -> bool:
	return _shop.is_empty() or (is_instance_valid(_counter) and _counter == _nearest() \
		and _counter.get_meta("shop_type") == _shop)


func _unhandled_input(event: InputEvent) -> void:
	if _menu.visible:
		if event.is_action_pressed("pause") or event.is_action_pressed("inventory"):
			_close()
		else:
			return
	elif get_tree().paused or not _available():
		return
	elif event.is_action_pressed("inventory"):
		_open(null)
	elif event.is_action_pressed("interact"):
		var counter := _nearest()
		if not counter:
			return
		_open(counter)
	else:
		return
	get_viewport().set_input_as_handled()


func _open(counter: Node3D) -> void:
	_counter = counter
	_shop = counter.get_meta("shop_type") if counter else ""
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_menu.open(bag, _shop, counter.get_meta("shop_name", "Shop") if counter else "Wardrobe")


func _close() -> void:
	_menu.hide()
	_counter = null
	_shop = ""
	get_tree().paused = false
	Input.mouse_mode = _mouse_mode


func _handle(id: String, action: String) -> void:
	if not _menu.visible or not _available() or not _valid_counter():
		return
	if action == "use":
		if bag.use_item(id, _player):
			if bag.catalog[id].slot == "drink":
				_commit("+25% sprint active")
			else:
				_commit("%s   /   Loadout updated" % bag.catalog[id].title)
		else:
			_menu.refresh("Cannot equip this right now")
		return
	var theft := action == "steal"
	if not bag.acquire(id, _shop, theft):
		return
	if theft:
		_register(_counter, preload("res://assets/audio/foley/alarm.wav"), -5)
		var position := _counter.global_position
		_close()
		_commit("Alarm triggered   /   %s stolen" % bag.catalog[id].title)
		get_tree().call_group(&"npc", &"notice", &"theft", position, _player)
		get_tree().call_group(&"wanted", &"report_crime", &"theft", position, true)
	else:
		_register(_counter, preload("res://assets/audio/foley/pay.wav"), -10)
		_commit("Purchased   /   %s" % bag.catalog[id].title)
