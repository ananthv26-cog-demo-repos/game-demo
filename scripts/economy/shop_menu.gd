extends ColorRect

signal request(id: String, action: String)
signal close_requested

const Inventory := preload("res://scripts/economy/inventory.gd")
const THEME := preload("res://themes/sf_cyberpunk_theme.tres")

var hint := Label.new()
var _bag: Inventory
var _shop: String
var _title: String
var _list := VBoxContainer.new()


func _ready() -> void:
	hide()
	color = Color("030d1aac")
	theme = THEME
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	panel.custom_minimum_size.x = 990
	panel.add_child(_list)
	_list.add_theme_constant_override("separation", 22)
	hint.theme = THEME
	hint.add_theme_stylebox_override("normal", THEME.get_stylebox("panel", "PanelContainer"))
	hint.add_theme_font_size_override("font_size", 23)
	hint.hide()
	get_parent().add_child(hint)
	hint.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = GROW_DIRECTION_BOTH
	hint.grow_vertical = GROW_DIRECTION_BEGIN
	hint.position.y -= 62


func open(bag: Inventory, shop: String, title: String) -> void:
	_bag = bag
	_shop = shop
	_title = title
	hint.hide()
	show()
	refresh()


func refresh(message := "") -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var header := _row()
	_label(header, _title, 39)
	_label(header, "$%d" % _bag.cash, 33, "AccentLabel")
	_button(header, "Esc   Close", close_requested.emit)
	var stats := "Wall grip" if _bag.catalog[_bag.outfit].climbing else "Light stride"
	_label(_list, "%s    /    %s    /    %s" % [
		_bag.catalog[_bag.outfit].title, stats,
		"Street shoes" if _bag.footwear.is_empty() else _bag.catalog[_bag.footwear].title,
	], 21, "AccentLabel")
	var focus: Button
	for id in _bag.catalog:
		var item: Dictionary = _bag.catalog[id]
		if _shop.is_empty() and not _bag.owned.has(id):
			continue
		if not _shop.is_empty() and item.shop != _shop:
			continue
		var row := _row()
		var info := VBoxContainer.new()
		info.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(info)
		_label(info, item.title, 28)
		_label(info, item.perk, 22)
		var primary: Button
		if _bag.owned.has(id):
			var action := "Equip"
			if id == _bag.outfit:
				action = "Wearing"
			elif id == _bag.footwear:
				action = "Remove"
			elif item.slot == "drink":
				action = "Drink" if _bag.boost_left <= 0 else "Boost active"
			primary = _button(row, action, request.emit.bind(id, "use"))
			primary.disabled = action in ["Wearing", "Boost active"]
		else:
			primary = _button(row, "Buy   $%d" % item.price, request.emit.bind(id, "buy"))
			primary.disabled = item.price > _bag.cash
			if primary.disabled:
				primary.text = "Need $%d more" % (item.price - _bag.cash)
			var steal := _button(row, "Steal", _confirm.bind(id))
			steal.add_theme_color_override("font_color", THEME.get_color("font_color", "HighlightLabel"))
		if not focus and not primary.disabled:
			focus = primary
	if message.is_empty():
		message = "Choose gear to wear" if _shop.is_empty() else "Stealing sets off the store alarm"
	_label(_list, message, 21, "AccentLabel")
	if focus:
		focus.grab_focus()


func _confirm(id: String) -> void:
	refresh("Alarm will alert witnesses and police. Confirm theft?")
	var warning := _row()
	_label(warning, _bag.catalog[id].title, 25, "HighlightLabel")
	_button(warning, "Cancel", refresh).grab_focus()
	_button(warning, "Confirm theft", request.emit.bind(id, "steal"))


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_list.add_child(row)
	return row


func _label(parent: Control, caption: String, size: int, style := "Label") -> void:
	var label := Label.new()
	label.text = caption
	label.theme_type_variation = style
	label.add_theme_font_size_override("font_size", size)
	if parent.get_child_count() == 0:
		label.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(label)


func _button(parent: Control, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.add_theme_font_size_override("font_size", 23)
	button.custom_minimum_size = Vector2(150, 52)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
