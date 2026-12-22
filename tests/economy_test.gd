extends SceneTree

const Inventory := preload("res://scripts/economy/inventory.gd")
const EconomyScript := preload("res://scripts/economy/economy.gd")

class Actor extends Node3D:
	var outfit := ""
	var controls_enabled := true
	var reports := 0
	var reactions := 0

	func set_outfit(id: String) -> bool:
		outfit = id
		return true

	func report_crime(kind: StringName, point: Vector3, witnessed: bool) -> void:
		if kind == &"theft" and point == Vector3.ZERO and witnessed:
			reports += 1

	func notice(kind: StringName, point: Vector3, actor: Node3D) -> void:
		if kind == &"theft" and point == Vector3.ZERO and actor == self:
			reactions += 1


var failures := 0
var shop: EconomyScript


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	shop = root.get_node("Economy")
	var args := OS.get_cmdline_user_args()
	shop.save_path = "user://shop_preview.cfg"
	if "--preview" in args:
		var scene: Node = load("res://scenes/test/lookdev_sf_dusk.tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		scene.get_node("LookdevHUD").hide()
	else:
		shop.save_path = "user://shop_test_%d.cfg" % OS.get_process_id()
	var player := Actor.new()
	root.add_child(player)
	for group in ["player", "wanted", "npc"]:
		player.add_to_group(group)
	var counter := Marker3D.new()
	counter.set_meta("shop_type", "bar" if "--bar" in args else "gear")
	counter.set_meta("shop_name", "Bay Coffee" if "--bar" in args else "Hyde Outfitters")
	root.add_child(counter)
	counter.add_to_group("shop_counter")
	if "--preview" in args:
		return
	await process_frame
	await process_frame
	var sound := counter.get_node("RegisterAudio") as AudioStreamPlayer3D
	_check(sound.stream == preload("res://assets/audio/foley/arrival.wav"), "counter in reach")
	var bag := shop.bag
	_check(player.outfit == "casual" and not player.get_meta("can_climb"), "ordinary streetwear")
	_check(not bag.use_item("climbing-suit", player), "locked suit")
	_check(not bag.acquire("coffee", "gear", true), "wrong store")
	_check(not bag.acquire("casual", "", false), "no duplicate")
	player.position.x = 3
	_press("interact")
	_check(not paused, "too far")
	player.position.x = 0
	_press("interact")
	_check(paused, "open shop")
	_click("Buy   $260")
	_check(sound.stream == preload("res://assets/audio/foley/pay.wav") and sound.can_process(), "purchase audible while paused")
	_check(bag.cash == 90 and player.outfit == "casual", "purchase without equipping")
	_check(not bag.acquire("runners", "gear", false), "insufficient cash")
	_click("Equip")
	_check(player.outfit == "climbing-suit" and player.get_meta("can_climb"), "suit enables grip")
	_click("Steal")
	_click("Cancel")
	_check(not bag.owned.has("runners") and player.reports == 0, "cancel theft")
	_click("Steal")
	_check(sound.stream == preload("res://assets/audio/foley/pay.wav"), "cancel does not sound alarm")
	_click("Confirm theft")
	_check(sound.stream == preload("res://assets/audio/foley/alarm.wav"), "alarm at robbed counter")
	_check(not paused and bag.cash == 90 and bag.owned.has("runners"), "theft closes shop without payment")
	_check(player.reports == 1 and player.reactions == 1, "one alarm and one reaction")
	var interrupted := FileAccess.open(shop.save_path + ".tmp", FileAccess.WRITE)
	interrupted.store_string("[inventory]\ncash=0")
	interrupted.close()
	var saved := Inventory.new()
	saved.restore(shop.save_path)
	_check(saved.cash == 90 and saved.outfit == "climbing-suit" and saved.owned.has("runners"), "reload after interruption")
	_press("inventory")
	_click("Equip")
	_check(player.outfit == "casual" and not player.get_meta("can_climb"), "remove grip")
	_check(not FileAccess.file_exists(shop.save_path + ".tmp"), "next save replaces interrupted write")
	DirAccess.rename_absolute(shop.save_path, shop.save_path + ".tmp")
	var recovered := Inventory.new()
	recovered.restore(shop.save_path)
	_check(recovered.cash == 90 and recovered.owned.has("runners") and FileAccess.file_exists(shop.save_path),
			"recover complete replacement if interrupted after destination removal")
	_press("pause")
	bag.use_item("runners", player)
	_check(is_equal_approx(player.get_meta("sprint_multiplier"), 1.3), "stack streetwear and runners")
	bag.acquire("fins", "gear", false)
	bag.use_item("fins", player)
	_check(is_equal_approx(player.get_meta("swim_multiplier"), 1.4), "fins grant swim perk")
	counter.set_meta("shop_type", "bar")
	_press("interact")
	_click("Buy   $8")
	_click("Drink")
	_press("pause")
	shop._process(0.5)
	_check(shop._menu.hint.text.contains("Cold brew   60s"), "countdown visible during drink notice")
	_check(is_equal_approx(player.get_meta("sprint_multiplier"), 1.35), "drink replaces no gear")
	shop._process(61.0)
	_check(is_equal_approx(player.get_meta("sprint_multiplier"), 1.1), "drink expires")
	shop.credit(50)
	_check(bag.cash == 52, "mission payout")
	shop.debit(120)
	_check(bag.cash == 0, "fine clamped")
	DirAccess.remove_absolute(shop.save_path)
	print("Economy suite: %d failures." % failures)
	quit(int(failures != 0))


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _click(caption: String) -> void:
	for button in shop.find_children("*", "Button", true, false):
		if button.text == caption and not button.disabled and button.is_visible_in_tree():
			button.pressed.emit()
			return
	_check(false, "missing action: " + caption)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
